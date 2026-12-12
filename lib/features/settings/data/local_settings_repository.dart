import 'dart:convert';

import 'package:cham_cong/core/database/app_database.dart';
import 'package:cham_cong/features/attendance/domain/attendance_models.dart';
import 'package:cham_cong/features/settings/domain/settings_models.dart';

class LocalSettingsRepository implements ISettingsRepository {
  final AppDatabase _database;

  LocalSettingsRepository(this._database);

  @override
  Future<AppSettings> getSettings() async {
    final rows = await _database.db.query(
      'app_settings',
      where: 'id = ?',
      whereArgs: ['default'],
      limit: 1,
    );
    if (rows.isEmpty) return const AppSettings();
    return _mapSettings(rows.first);
  }

  @override
  Stream<AppSettings> watchSettings() async* {
    yield await getSettings();
    await for (final _ in _database.changes) {
      yield await getSettings();
    }
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await _database.db.update(
      'app_settings',
      {
        'bg_preset_id': settings.bgPresetId,
        'custom_bg_colors_json': jsonEncode(settings.customBgColors),
        'custom_is_dark': settings.customIsDark ? 1 : 0,
        'accent_color_hex': settings.accentColorHex,
        'glass_blur_sigma': settings.glassBlurSigma,
        'glass_opacity': settings.glassOpacity,
        'default_work_mode': settings.defaultWorkMode.name,
        'default_target_days': settings.defaultTargetDays,
        'default_base_salary': settings.defaultBaseSalary,
        'default_allowance': settings.defaultAllowance,
        'default_excess_rule': settings.defaultExcessRule.name,
        'default_cycle_start_day': settings.defaultCycleStartDay,
        'default_savings_rate': settings.defaultSavingsRate,
        'salary_payday': settings.salaryPayday,
        'salary_pay_next_month': settings.salaryPayNextMonth ? 1 : 0,
        'reminder_enabled': settings.reminderEnabled ? 1 : 0,
        'has_seen_intro': settings.hasSeenIntro ? 1 : 0,
        'updated_at': nowIso,
      },
      where: 'id = ?',
      whereArgs: ['default'],
    );
    _database.notifyChanged();
  }

  @override
  Future<String> exportAllAsJson() async {
    final cycles = await _database.db.query('work_cycles');
    final logs = await _database.db.query('attendance_logs');
    final categories = await _database.db.query('categories');
    final templates = await _database.db.query('recurring_fixed_templates');
    final records = await _database.db.query('recurring_fixed_records');
    final transactions = await _database.db.query('transactions');
    final settings = await _database.db.query('app_settings');

    return const JsonEncoder.withIndent('  ').convert({
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'schema_version': 1,
      'app_settings': settings,
      'work_cycles': cycles,
      'attendance_logs': logs,
      'categories': categories,
      'recurring_fixed_templates': templates,
      'recurring_fixed_records': records,
      'transactions': transactions,
    });
  }

  @override
  Future<int> importAllFromJson(String rawJson) async {
    final decoded = jsonDecode(rawJson.trim());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Tệp sao lưu không đúng định dạng JSON.');
    }
    final rawCycles = decoded['work_cycles'];
    final rawSettings = decoded['app_settings'];
    if (rawCycles is! List || rawCycles.isEmpty || rawSettings is! List || rawSettings.isEmpty) {
      throw const FormatException(
        'Bản sao lưu trống hoặc thiếu dữ liệu chu kỳ/cài đặt nên đã huỷ nạp để bảo vệ dữ liệu hiện tại.',
      );
    }

    const deleteOrder = [
      'transactions',
      'recurring_fixed_records',
      'recurring_fixed_templates',
      'attendance_logs',
      'categories',
      'work_cycles',
      'app_settings',
    ];
    const insertOrder = [
      'app_settings',
      'work_cycles',
      'categories',
      'recurring_fixed_templates',
      'recurring_fixed_records',
      'attendance_logs',
      'transactions',
    ];

    var restoredRows = 0;
    await _database.db.transaction((txn) async {
      final allowedColsByTable = <String, Set<String>>{};
      for (final table in insertOrder) {
        final info = await txn.rawQuery('PRAGMA table_info($table)');
        allowedColsByTable[table] = {
          for (final col in info)
            if (col['name'] is String) col['name'] as String,
        };
      }

      for (final table in deleteOrder) {
        await txn.delete(table);
      }

      for (final table in insertOrder) {
        final rawRows = decoded[table];
        if (rawRows is! List) continue;
        final validCols = allowedColsByTable[table] ?? const <String>{};
        for (final item in rawRows) {
          if (item is! Map) continue;
          final sanitized = <String, Object?>{};
          for (final entry in item.entries) {
            final key = entry.key.toString();
            if (validCols.contains(key)) {
              sanitized[key] = entry.value;
            }
          }
          if (sanitized.isNotEmpty) {
            await txn.insert(table, sanitized);
            restoredRows++;
          }
        }
      }
    });

    _database.notifyChanged();
    return restoredRows;
  }

  @override
  Future<String> exportAttendanceCsv(String cycleId) async {
    final rows = await _database.db.query(
      'attendance_logs',
      where: 'cycle_id = ? AND deleted_at IS NULL',
      whereArgs: [cycleId],
      orderBy: 'work_date ASC',
    );
    final buffer = StringBuffer('Ngay,Cong,Ca,GioVao,GioRa,TrangThaiDoiSoat,GhiChu\n');
    for (final r in rows) {
      final note = ((r['note'] as String?) ?? '').replaceAll('"', '""');
      buffer.writeln(
        '${r['work_date']},${r['day_value']},${r['session_type']},'
        '${r['check_in_time'] ?? ''},${r['check_out_time'] ?? ''},'
        '${r['verify_status']},"$note"',
      );
    }
    return buffer.toString();
  }

  AppSettings _mapSettings(Map<String, Object?> row) {
    final rawColors = jsonDecode((row['custom_bg_colors_json'] as String?) ?? '[]') as List<dynamic>;
    final customColors = rawColors.map((e) => e as int).toList();
    return AppSettings(
      bgPresetId: (row['bg_preset_id'] as String?) ?? 'pastel_mist',
      customBgColors: customColors.isEmpty
          ? const [0xFFEEF2FF, 0xFFE0F2FE, 0xFFF3E8FF]
          : customColors,
      customIsDark: ((row['custom_is_dark'] as int?) ?? 0) == 1,
      accentColorHex: (row['accent_color_hex'] as String?) ?? '#4F46E5',
      glassBlurSigma: ((row['glass_blur_sigma'] as num?) ?? 20.0).toDouble(),
      glassOpacity: ((row['glass_opacity'] as num?) ?? 0.68).toDouble(),
      defaultWorkMode: WorkMode.values.byName((row['default_work_mode'] as String?) ?? 'collaborator'),
      defaultTargetDays: ((row['default_target_days'] as num?) ?? 10.0).toDouble(),
      defaultBaseSalary: (row['default_base_salary'] as int?) ?? 3000000,
      defaultAllowance: (row['default_allowance'] as int?) ?? 0,
      defaultExcessRule: ExcessRule.values.byName((row['default_excess_rule'] as String?) ?? 'unitPrice'),
      defaultCycleStartDay: (row['default_cycle_start_day'] as int?) ?? 1,
      defaultSavingsRate: ((row['default_savings_rate'] as num?) ?? 0.20).toDouble(),
      salaryPayday: (row['salary_payday'] as int?) ?? 15,
      salaryPayNextMonth: ((row['salary_pay_next_month'] as int?) ?? 1) == 1,
      reminderEnabled: ((row['reminder_enabled'] as int?) ?? 1) == 1,
      hasSeenIntro: ((row['has_seen_intro'] as int?) ?? 0) == 1,
    );
  }
}
