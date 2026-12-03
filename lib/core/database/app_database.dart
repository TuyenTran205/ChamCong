import 'dart:async';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

class AppDatabase {
  final Database db;

  /// Broadcast stream triggered whenever any table is mutated so Riverpod streams refresh reactively.
  final StreamController<void> _changeController = StreamController<void>.broadcast();
  Stream<void> get changes => _changeController.stream;

  AppDatabase._(this.db);

  void notifyChanged() {
    if (!_changeController.isClosed) {
      _changeController.add(null);
    }
  }

  static Future<AppDatabase> openLocal() async {
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, 'cham_cong_local.sqlite');
    final database = await openDatabase(
      dbPath,
      version: 4,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createSchema(db);
        await _seedInitialData(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE app_settings ADD COLUMN has_seen_intro INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 3) {
          await _migrateLogsToCalendarMonthCycles(db);
        }
        if (oldVersion < 4) {
          await db.execute(
            'ALTER TABLE app_settings ADD COLUMN salary_payday INTEGER NOT NULL DEFAULT 15',
          );
          await db.execute(
            'ALTER TABLE app_settings ADD COLUMN salary_pay_next_month INTEGER NOT NULL DEFAULT 1',
          );
        }
      },
    );
    return AppDatabase._(database);
  }

  static Future<AppDatabase> openInMemory() async {
    final database = await openDatabase(
      inMemoryDatabasePath,
      version: 4,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createSchema(db);
        await _seedInitialData(db);
      },
    );
    return AppDatabase._(database);
  }

  /// Exposed for migration testing: moves cross-month attendance logs to their calendar-month
  /// cycle and soft-deletes duplicate active logs sharing the same (cycle_id, work_date).
  static Future<void> migrateLogsToCalendarMonthCycles(Database db) =>
      _migrateLogsToCalendarMonthCycles(db);

  static Future<void> _migrateLogsToCalendarMonthCycles(Database db) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final cycleRows = await db.query(
      'work_cycles',
      where: 'deleted_at IS NULL',
      orderBy: 'start_date DESC',
    );
    final settingsRows = await db.query(
      'app_settings',
      where: 'id = ?',
      whereArgs: ['default'],
      limit: 1,
    );
    final s = settingsRows.isNotEmpty ? settingsRows.first : <String, Object?>{};

    final cycleByMonth = <String, String>{};
    for (final c in cycleRows) {
      final start = DateTime.tryParse(c['start_date'] as String? ?? '');
      if (start == null) continue;
      final key = '${start.year}-${start.month.toString().padLeft(2, '0')}';
      cycleByMonth.putIfAbsent(key, () => c['id'] as String);
    }

    final logRows = await db.query(
      'attendance_logs',
      where: 'deleted_at IS NULL',
      orderBy: 'updated_at DESC',
    );
    final seenDateInCycle = <String>{};
    const uuid = Uuid();

    for (final log in logRows) {
      final logId = log['id'] as String;
      final workDate = (log['work_date'] as String?) ?? '';
      final parts = workDate.split('-');
      if (parts.length != 3) continue;
      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      if (year == null || month == null || month < 1 || month > 12) continue;

      final monthKey = '$year-${month.toString().padLeft(2, '0')}';
      var targetCycleId = cycleByMonth[monthKey];
      if (targetCycleId == null) {
        targetCycleId = uuid.v4();
        final start = DateTime(year, month, 1);
        final end = DateTime(year, month + 1, 0, 23, 59, 59);
        await db.insert('work_cycles', {
          'id': targetCycleId,
          'name': 'Tháng ${month.toString().padLeft(2, '0')}/$year',
          'start_date': start.toIso8601String(),
          'end_date': end.toIso8601String(),
          'work_mode': (s['default_work_mode'] as String?) ?? 'collaborator',
          'target_days': ((s['default_target_days'] as num?) ?? 10.0).toDouble(),
          'base_salary': (s['default_base_salary'] as int?) ?? 3000000,
          'allowance': (s['default_allowance'] as int?) ?? 0,
          'excess_rule': (s['default_excess_rule'] as String?) ?? 'unitPrice',
          'savings_rate': ((s['default_savings_rate'] as num?) ?? 0.20).toDouble(),
          'is_salary_settled': 0,
          'settled_amount': null,
          'created_at': nowIso,
          'updated_at': nowIso,
          'sync_status': 'pending',
        });
        cycleByMonth[monthKey] = targetCycleId;
      }

      final dedupeKey = '$targetCycleId|$workDate';
      if (seenDateInCycle.contains(dedupeKey)) {
        await db.update(
          'attendance_logs',
          {'deleted_at': nowIso, 'updated_at': nowIso, 'sync_status': 'pending'},
          where: 'id = ?',
          whereArgs: [logId],
        );
      } else {
        seenDateInCycle.add(dedupeKey);
        if (log['cycle_id'] != targetCycleId) {
          await db.update(
            'attendance_logs',
            {'cycle_id': targetCycleId, 'updated_at': nowIso, 'sync_status': 'pending'},
            where: 'id = ?',
            whereArgs: [logId],
          );
        }
      }
    }
  }

  Future<void> close() async {
    await _changeController.close();
    await db.close();
  }

  static Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE work_cycles (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        work_mode TEXT NOT NULL DEFAULT 'collaborator',
        target_days REAL NOT NULL DEFAULT 10.0,
        base_salary INTEGER NOT NULL DEFAULT 3000000,
        allowance INTEGER NOT NULL DEFAULT 0,
        excess_rule TEXT NOT NULL DEFAULT 'unitPrice',
        savings_rate REAL NOT NULL DEFAULT 0.20,
        is_salary_settled INTEGER NOT NULL DEFAULT 0,
        settled_amount INTEGER,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending'
      )
    ''');

    await db.execute('''
      CREATE TABLE attendance_logs (
        id TEXT PRIMARY KEY,
        cycle_id TEXT NOT NULL,
        work_date TEXT NOT NULL,
        day_value REAL NOT NULL,
        session_type TEXT NOT NULL,
        check_in_time TEXT,
        check_out_time TEXT,
        verify_status TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        FOREIGN KEY (cycle_id) REFERENCES work_cycles (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        group_type TEXT NOT NULL,
        icon_key TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        is_system INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending'
      )
    ''');

    await db.execute('''
      CREATE TABLE recurring_fixed_templates (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        default_amount INTEGER NOT NULL,
        category_id TEXT NOT NULL,
        due_day INTEGER NOT NULL DEFAULT 5,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        FOREIGN KEY (category_id) REFERENCES categories (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE recurring_fixed_records (
        id TEXT PRIMARY KEY,
        cycle_id TEXT NOT NULL,
        template_id TEXT NOT NULL,
        title TEXT NOT NULL,
        amount INTEGER NOT NULL,
        category_id TEXT NOT NULL,
        due_day INTEGER NOT NULL DEFAULT 5,
        is_paid INTEGER NOT NULL DEFAULT 0,
        paid_transaction_id TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        FOREIGN KEY (cycle_id) REFERENCES work_cycles (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        cycle_id TEXT NOT NULL,
        category_id TEXT NOT NULL,
        type TEXT NOT NULL,
        amount INTEGER NOT NULL,
        title TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        occurred_at TEXT NOT NULL,
        is_work_related INTEGER NOT NULL DEFAULT 0,
        source TEXT NOT NULL DEFAULT 'manual',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        FOREIGN KEY (cycle_id) REFERENCES work_cycles (id),
        FOREIGN KEY (category_id) REFERENCES categories (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        id TEXT PRIMARY KEY,
        bg_preset_id TEXT NOT NULL DEFAULT 'pastel_mist',
        custom_bg_colors_json TEXT NOT NULL DEFAULT '[4293851903,4292932350,4294174975]',
        custom_is_dark INTEGER NOT NULL DEFAULT 0,
        accent_color_hex TEXT NOT NULL DEFAULT '#4F46E5',
        glass_blur_sigma REAL NOT NULL DEFAULT 20.0,
        glass_opacity REAL NOT NULL DEFAULT 0.68,
        default_work_mode TEXT NOT NULL DEFAULT 'collaborator',
        default_target_days REAL NOT NULL DEFAULT 10.0,
        default_base_salary INTEGER NOT NULL DEFAULT 3000000,
        default_allowance INTEGER NOT NULL DEFAULT 0,
        default_excess_rule TEXT NOT NULL DEFAULT 'unitPrice',
        default_cycle_start_day INTEGER NOT NULL DEFAULT 1,
        default_savings_rate REAL NOT NULL DEFAULT 0.20,
        salary_payday INTEGER NOT NULL DEFAULT 15,
        salary_pay_next_month INTEGER NOT NULL DEFAULT 1,
        reminder_enabled INTEGER NOT NULL DEFAULT 1,
        has_seen_intro INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _seedInitialData(Database db) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    const uuid = Uuid();

    await db.insert('app_settings', {
      'id': 'default',
      'bg_preset_id': 'pastel_mist',
      'custom_bg_colors_json': '[4293851903,4292932350,4294174975]',
      'custom_is_dark': 0,
      'accent_color_hex': '#4F46E5',
      'glass_blur_sigma': 20.0,
      'glass_opacity': 0.68,
      'default_work_mode': 'collaborator',
      'default_target_days': 10.0,
      'default_base_salary': 3000000,
      'default_allowance': 0,
      'default_excess_rule': 'unitPrice',
      'default_cycle_start_day': 1,
      'default_savings_rate': 0.20,
      'salary_payday': 15,
      'salary_pay_next_month': 1,
      'reminder_enabled': 1,
      'has_seen_intro': 0,
      'updated_at': nowIso,
    });

    final defaults = [
      ('cat_fixed_rent', 'Nhà trọ / Gia đình', 'fixed', 'home', 1),
      ('cat_fixed_util', 'Điện & Nước', 'fixed', 'zap', 2),
      ('cat_fixed_net', 'Internet Wi-Fi', 'fixed', 'wifi', 3),
      ('cat_fixed_mobile', 'Cước 4G / Điện thoại', 'fixed', 'smartphone', 4),
      ('cat_fixed_parking', 'Gửi xe / Vé tháng', 'fixed', 'car', 5),
      ('cat_daily_food', 'Ăn uống', 'dailyEssential', 'utensils', 10),
      ('cat_daily_commute', 'Đi lại / Xăng xe', 'dailyEssential', 'fuel', 11),
      ('cat_daily_health', 'Nhu yếu phẩm / Y tế', 'dailyEssential', 'heart_pulse', 12),
      ('cat_flex_coffee', 'Cà phê / Trà sữa', 'dailyFlexible', 'coffee', 20),
      ('cat_flex_shop', 'Mua sắm cá nhân', 'dailyFlexible', 'shopping_bag', 21),
      ('cat_flex_fun', 'Giải trí / Bạn bè', 'dailyFlexible', 'sparkles', 22),
      ('cat_flex_other', 'Phát sinh khác', 'dailyFlexible', 'receipt', 23),
      ('cat_inc_salary', 'Lương công chính', 'income', 'briefcase', 30),
      ('cat_inc_extra', 'Thu nhập phụ', 'income', 'arrow_down_left', 31),
      ('cat_sav_fund', 'Quỹ tiết kiệm', 'savings', 'piggy_bank', 40),
    ];

    for (final (id, name, group, icon, order) in defaults) {
      await db.insert('categories', {
        'id': id,
        'name': name,
        'group_type': group,
        'icon_key': icon,
        'sort_order': order,
        'is_system': 1,
        'created_at': nowIso,
        'updated_at': nowIso,
        'sync_status': 'pending',
      });
    }

    final starterTemplates = [
      ('Internet Wi-Fi', 150000, 'cat_fixed_net', 5),
      ('Cước 4G tháng', 90000, 'cat_fixed_mobile', 10),
      ('Gửi xe tháng', 120000, 'cat_fixed_parking', 1),
    ];

    for (final (title, amount, catId, due) in starterTemplates) {
      await db.insert('recurring_fixed_templates', {
        'id': uuid.v4(),
        'title': title,
        'default_amount': amount,
        'category_id': catId,
        'due_day': due,
        'is_active': 1,
        'created_at': nowIso,
        'updated_at': nowIso,
        'sync_status': 'pending',
      });
    }
  }
}
