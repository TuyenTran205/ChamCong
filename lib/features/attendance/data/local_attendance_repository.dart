import 'dart:async';

import 'package:cham_cong/core/database/app_database.dart';
import 'package:cham_cong/core/utils/formatters.dart';
import 'package:cham_cong/features/attendance/domain/attendance_models.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

class LocalAttendanceRepository implements IAttendanceRepository {
  final AppDatabase _database;
  final Uuid _uuid = const Uuid();

  LocalAttendanceRepository(this._database);

  @override
  Future<WorkCycle> getOrCreateCurrentCycle() {
    final now = DateTime.now();
    return getOrCreateCycleForMonth(now.year, now.month);
  }

  @override
  Future<WorkCycle> getOrCreateCycleForMonth(int year, int month) async {
    final existing = await _fetchCycleByMonth(year, month);
    if (existing != null) return existing;

    late WorkCycle created;
    await _database.db.transaction((txn) async {
      created = await _findOrCreateCycleInTxn(txn, year, month);
    });
    _database.notifyChanged();
    return created;
  }

  Future<WorkCycle> _findOrCreateCycleInTxn(
    DatabaseExecutor db,
    int year,
    int month,
  ) async {
    final existingRows = await db.query(
      'work_cycles',
      where: 'deleted_at IS NULL',
      orderBy: 'start_date DESC',
    );
    for (final row in existingRows) {
      final cycle = _mapCycle(row);
      if (cycle.startDate.year == year && cycle.startDate.month == month) {
        return cycle;
      }
    }

    final range = AppFormatters.computeCalendarMonthRange(year, month);
    final settingsRows = await db.query(
      'app_settings',
      where: 'id = ?',
      whereArgs: ['default'],
      limit: 1,
    );
    final s = settingsRows.isNotEmpty ? settingsRows.first : <String, Object?>{};
    final nowUtc = DateTime.now().toUtc();
    final cycleId = _uuid.v4();
    final workMode = (s['default_work_mode'] as String?) ?? 'collaborator';
    final targetDays = ((s['default_target_days'] as num?) ?? 10.0).toDouble();
    final baseSalary = (s['default_base_salary'] as int?) ?? 3000000;
    final allowance = (s['default_allowance'] as int?) ?? 0;
    final excessRule = (s['default_excess_rule'] as String?) ?? 'unitPrice';
    final savingsRate = ((s['default_savings_rate'] as num?) ?? 0.20).toDouble();

    await db.insert('work_cycles', {
      'id': cycleId,
      'name': range.label,
      'start_date': range.start.toIso8601String(),
      'end_date': range.end.toIso8601String(),
      'work_mode': workMode,
      'target_days': targetDays,
      'base_salary': baseSalary,
      'allowance': allowance,
      'excess_rule': excessRule,
      'savings_rate': savingsRate,
      'is_salary_settled': 0,
      'settled_amount': null,
      'created_at': nowUtc.toIso8601String(),
      'updated_at': nowUtc.toIso8601String(),
      'sync_status': 'pending',
    });

    final templates = await db.query(
      'recurring_fixed_templates',
      where: 'deleted_at IS NULL AND is_active = 1',
    );
    for (final tpl in templates) {
      await db.insert('recurring_fixed_records', {
        'id': _uuid.v4(),
        'cycle_id': cycleId,
        'template_id': tpl['id'] as String,
        'title': tpl['title'] as String,
        'amount': tpl['default_amount'] as int,
        'category_id': tpl['category_id'] as String,
        'due_day': tpl['due_day'] as int,
        'is_paid': 0,
        'paid_transaction_id': null,
        'created_at': nowUtc.toIso8601String(),
        'updated_at': nowUtc.toIso8601String(),
        'sync_status': 'pending',
      });
    }

    final createdRows = await db.query(
      'work_cycles',
      where: 'id = ?',
      whereArgs: [cycleId],
      limit: 1,
    );
    return _mapCycle(createdRows.first);
  }

  Future<WorkCycle?> _fetchCycleByMonth(int year, int month) async {
    final rows = await _database.db.query(
      'work_cycles',
      where: 'deleted_at IS NULL',
      orderBy: 'start_date DESC',
    );
    for (final row in rows) {
      final cycle = _mapCycle(row);
      if (cycle.startDate.year == year && cycle.startDate.month == month) {
        return cycle;
      }
    }
    return null;
  }

  @override
  Stream<WorkCycle?> watchCycle(String cycleId) async* {
    yield await _fetchCycle(cycleId);
    await for (final _ in _database.changes) {
      yield await _fetchCycle(cycleId);
    }
  }

  @override
  Stream<WorkCycle?> watchCycleByMonth(int year, int month) async* {
    yield await _fetchCycleByMonth(year, month);
    await for (final _ in _database.changes) {
      yield await _fetchCycleByMonth(year, month);
    }
  }

  @override
  Stream<List<AttendanceLog>> watchLogsByMonth(int year, int month) async* {
    yield await _fetchLogsByMonth(year, month);
    await for (final _ in _database.changes) {
      yield await _fetchLogsByMonth(year, month);
    }
  }

  Future<List<AttendanceLog>> _fetchLogsByMonth(int year, int month) async {
    final cycle = await _fetchCycleByMonth(year, month);
    if (cycle == null) return const [];
    return _fetchLogs(cycle.id);
  }

  Future<WorkCycle?> _fetchCycle(String cycleId) async {
    final rows = await _database.db.query(
      'work_cycles',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [cycleId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _mapCycle(rows.first);
  }

  @override
  Stream<List<AttendanceLog>> watchLogsForCycle(String cycleId) async* {
    yield await _fetchLogs(cycleId);
    await for (final _ in _database.changes) {
      yield await _fetchLogs(cycleId);
    }
  }

  Future<List<AttendanceLog>> _fetchLogs(String cycleId) async {
    final cycle = await _fetchCycle(cycleId);
    final monthPrefix = cycle == null
        ? null
        : '${cycle.startDate.year.toString().padLeft(4, '0')}-${cycle.startDate.month.toString().padLeft(2, '0')}-';
    final rows = await _database.db.query(
      'attendance_logs',
      where: monthPrefix != null
          ? 'cycle_id = ? AND work_date LIKE ? AND deleted_at IS NULL'
          : 'cycle_id = ? AND deleted_at IS NULL',
      whereArgs: monthPrefix != null ? [cycleId, '$monthPrefix%'] : [cycleId],
      orderBy: 'work_date DESC, updated_at DESC',
    );
    final seenDates = <String>{};
    final result = <AttendanceLog>[];
    for (final row in rows) {
      final log = _mapLog(row);
      if (seenDates.add(log.workDate)) {
        result.add(log);
      }
    }
    return result;
  }

  @override
  Future<void> updateCycleConfig(WorkCycle cycle) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await _database.db.update(
      'work_cycles',
      {
        'name': cycle.name,
        'start_date': cycle.startDate.toIso8601String(),
        'end_date': cycle.endDate.toIso8601String(),
        'work_mode': cycle.workMode.name,
        'target_days': cycle.targetDays,
        'base_salary': cycle.baseSalary,
        'allowance': cycle.allowance,
        'excess_rule': cycle.excessRule.name,
        'savings_rate': cycle.savingsRate,
        'updated_at': nowIso,
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [cycle.id],
    );
    _database.notifyChanged();
  }

  @override
  Future<void> upsertAttendanceLog({
    required String cycleId,
    required String workDate,
    required double dayValue,
    required SessionType sessionType,
    String? checkInTime,
    String? checkOutTime,
    required VerifyStatus verifyStatus,
    String note = '',
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    var targetCycleId = cycleId;
    final parts = workDate.split('-');
    if (parts.length == 3) {
      final logYear = int.tryParse(parts[0]);
      final logMonth = int.tryParse(parts[1]);
      if (logYear != null && logMonth != null) {
        final currentCycle = await _fetchCycle(cycleId);
        if (currentCycle == null ||
            currentCycle.startDate.year != logYear ||
            currentCycle.startDate.month != logMonth) {
          targetCycleId = (await getOrCreateCycleForMonth(logYear, logMonth)).id;
        }
      }
    }

    final existing = await _database.db.query(
      'attendance_logs',
      where: 'cycle_id = ? AND work_date = ? AND deleted_at IS NULL',
      whereArgs: [targetCycleId, workDate],
      limit: 1,
    );

    if (existing.isEmpty) {
      await _database.db.insert('attendance_logs', {
        'id': _uuid.v4(),
        'cycle_id': targetCycleId,
        'work_date': workDate,
        'day_value': dayValue,
        'session_type': sessionType.name,
        'check_in_time': checkInTime,
        'check_out_time': checkOutTime,
        'verify_status': verifyStatus.name,
        'note': note,
        'created_at': nowIso,
        'updated_at': nowIso,
        'sync_status': 'pending',
      });
    } else {
      await _database.db.update(
        'attendance_logs',
        {
          'day_value': dayValue,
          'session_type': sessionType.name,
          'check_in_time': checkInTime,
          'check_out_time': checkOutTime,
          'verify_status': verifyStatus.name,
          'note': note,
          'updated_at': nowIso,
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    }
    _database.notifyChanged();
  }

  @override
  Future<void> updateVerifyStatus(String logId, VerifyStatus status) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await _database.db.update(
      'attendance_logs',
      {
        'verify_status': status.name,
        'updated_at': nowIso,
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [logId],
    );
    _database.notifyChanged();
  }

  @override
  Future<void> deleteAttendanceLog(String logId) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await _database.db.update(
      'attendance_logs',
      {
        'deleted_at': nowIso,
        'updated_at': nowIso,
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [logId],
    );
    _database.notifyChanged();
  }

  @override
  Future<void> markCycleSettled(
    String cycleId,
    int settledAmount, {
    bool? payNextMonth,
    int? payday,
  }) async {
    final now = DateTime.now();
    final nowUtcIso = now.toUtc().toIso8601String();
    await _database.db.transaction((txn) async {
      final cycleRows = await txn.query(
        'work_cycles',
        where: 'id = ?',
        whereArgs: [cycleId],
        limit: 1,
      );
      if (cycleRows.isEmpty) return;
      final sourceCycle = _mapCycle(cycleRows.first);

      final settingsRows = await txn.query(
        'app_settings',
        where: 'id = ?',
        whereArgs: ['default'],
        limit: 1,
      );
      final s = settingsRows.isNotEmpty ? settingsRows.first : <String, Object?>{};
      final useNextMonth = payNextMonth ?? (((s['salary_pay_next_month'] as int?) ?? 1) == 1);
      final effectivePayday = payday ?? ((s['salary_payday'] as int?) ?? 15);

      await txn.update(
        'work_cycles',
        {
          'is_salary_settled': 1,
          'settled_amount': settledAmount,
          'updated_at': nowUtcIso,
          'sync_status': 'pending',
        },
        where: 'id = ?',
        whereArgs: [cycleId],
      );

      late String targetCycleId;
      late DateTime occurredAt;
      late String note;
      if (useNextMonth) {
        final nextMonthStart = DateTime(
          sourceCycle.startDate.year,
          sourceCycle.startDate.month + 1,
          1,
        );
        final targetCycle = await _findOrCreateCycleInTxn(
          txn,
          nextMonthStart.year,
          nextMonthStart.month,
        );
        targetCycleId = targetCycle.id;
        final lastDay = DateTime(nextMonthStart.year, nextMonthStart.month + 1, 0).day;
        final clampedDay = effectivePayday.clamp(1, lastDay);
        occurredAt = DateTime(nextMonthStart.year, nextMonthStart.month, clampedDay, 9, 0);
        note =
            'Nhận ngày ${clampedDay.toString().padLeft(2, '0')}/${nextMonthStart.month.toString().padLeft(2, '0')} · [$cycleId]';
      } else {
        targetCycleId = cycleId;
        occurredAt = now;
        note = 'Chốt đối soát công trong tháng · [$cycleId]';
      }

      final title = 'Lương công ${sourceCycle.name}';
      final existingSalaryTxs = await txn.query(
        'transactions',
        where:
            'source = ? AND deleted_at IS NULL AND (note LIKE ? OR cycle_id = ?)',
        whereArgs: ['salarySettlement', '%[$cycleId]%', cycleId],
        orderBy: 'updated_at DESC',
      );

      if (existingSalaryTxs.isEmpty) {
        await txn.insert('transactions', {
          'id': _uuid.v4(),
          'cycle_id': targetCycleId,
          'category_id': 'cat_inc_salary',
          'type': 'income',
          'amount': settledAmount,
          'title': title,
          'note': note,
          'occurred_at': occurredAt.toIso8601String(),
          'is_work_related': 1,
          'source': 'salarySettlement',
          'created_at': nowUtcIso,
          'updated_at': nowUtcIso,
          'sync_status': 'pending',
        });
      } else {
        final keepId = existingSalaryTxs.first['id'] as String;
        await txn.update(
          'transactions',
          {
            'cycle_id': targetCycleId,
            'amount': settledAmount,
            'title': title,
            'note': note,
            'occurred_at': occurredAt.toIso8601String(),
            'updated_at': nowUtcIso,
            'sync_status': 'pending',
          },
          where: 'id = ?',
          whereArgs: [keepId],
        );
        for (var i = 1; i < existingSalaryTxs.length; i++) {
          await txn.update(
            'transactions',
            {'deleted_at': nowUtcIso, 'updated_at': nowUtcIso, 'sync_status': 'pending'},
            where: 'id = ?',
            whereArgs: [existingSalaryTxs[i]['id']],
          );
        }
      }
    });
    _database.notifyChanged();
  }

  WorkCycle _mapCycle(Map<String, Object?> row) {
    return WorkCycle(
      id: row['id'] as String,
      name: row['name'] as String,
      startDate: DateTime.parse(row['start_date'] as String),
      endDate: DateTime.parse(row['end_date'] as String),
      workMode: WorkMode.values.byName(row['work_mode'] as String),
      targetDays: (row['target_days'] as num).toDouble(),
      baseSalary: row['base_salary'] as int,
      allowance: (row['allowance'] as int?) ?? 0,
      excessRule: ExcessRule.values.byName((row['excess_rule'] as String?) ?? 'unitPrice'),
      savingsRate: ((row['savings_rate'] as num?) ?? 0.20).toDouble(),
      isSalarySettled: ((row['is_salary_settled'] as int?) ?? 0) == 1,
      settledAmount: row['settled_amount'] as int?,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      deletedAt: row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String) : null,
      syncStatus: SyncStatus.values.byName((row['sync_status'] as String?) ?? 'pending'),
    );
  }

  AttendanceLog _mapLog(Map<String, Object?> row) {
    return AttendanceLog(
      id: row['id'] as String,
      cycleId: row['cycle_id'] as String,
      workDate: row['work_date'] as String,
      dayValue: (row['day_value'] as num).toDouble(),
      sessionType: SessionType.values.byName(row['session_type'] as String),
      checkInTime: row['check_in_time'] as String?,
      checkOutTime: row['check_out_time'] as String?,
      verifyStatus: VerifyStatus.values.byName(row['verify_status'] as String),
      note: (row['note'] as String?) ?? '',
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      deletedAt: row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String) : null,
      syncStatus: SyncStatus.values.byName((row['sync_status'] as String?) ?? 'pending'),
    );
  }
}
