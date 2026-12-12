import 'package:cham_cong/core/database/app_database.dart';
import 'package:cham_cong/core/services/app_update_service.dart';
import 'package:cham_cong/features/attendance/data/local_attendance_repository.dart';
import 'package:cham_cong/features/attendance/domain/attendance_models.dart';
import 'package:cham_cong/features/cashflow/data/local_cashflow_repository.dart';
import 'package:cham_cong/features/cashflow/domain/cashflow_models.dart';
import 'package:cham_cong/features/settings/data/local_settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Local SQLite Repositories', () {
    late AppDatabase db;
    late LocalAttendanceRepository attendanceRepo;
    late LocalCashflowRepository cashflowRepo;
    late LocalSettingsRepository settingsRepo;

    setUp(() async {
      db = await AppDatabase.openInMemory();
      attendanceRepo = LocalAttendanceRepository(db);
      cashflowRepo = LocalCashflowRepository(db);
      settingsRepo = LocalSettingsRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('seeds categories, templates, and creates default 10-day 3tr cycle', () async {
      final cycle = await attendanceRepo.getOrCreateCurrentCycle();
      expect(cycle.workMode, WorkMode.collaborator);
      expect(cycle.targetDays, 10.0);
      expect(cycle.baseSalary, 3000000);

      final cats = await cashflowRepo.watchCategories().first;
      expect(cats.length, greaterThanOrEqualTo(10));

      final fixed = await cashflowRepo.watchFixedRecordsForCycle(cycle.id).first;
      expect(fixed.length, 3);
    });

    test('upserts attendance logs, toggles fixed bill, and settles salary', () async {
      final cycle = await attendanceRepo.getOrCreateCurrentCycle();
      await attendanceRepo.upsertAttendanceLog(
        cycleId: cycle.id,
        workDate: '2026-12-01',
        dayValue: 1.0,
        sessionType: SessionType.full,
        checkInTime: '08:30',
        checkOutTime: '17:30',
        verifyStatus: VerifyStatus.pendingHr,
      );
      await attendanceRepo.upsertAttendanceLog(
        cycleId: cycle.id,
        workDate: '2026-12-02',
        dayValue: 0.5,
        sessionType: SessionType.morning,
        checkInTime: '08:30',
        verifyStatus: VerifyStatus.matched,
      );

      final logs = await attendanceRepo.watchLogsForCycle(cycle.id).first;
      expect(logs.length, 2);

      // Toggle first fixed bill paid -> creates expense transaction
      final fixed = await cashflowRepo.watchFixedRecordsForCycle(cycle.id).first;
      await cashflowRepo.toggleFixedRecordPaid(fixed.first, true);
      var txs = await cashflowRepo.watchTransactionsForCycle(cycle.id).first;
      expect(txs.length, 1);
      expect(txs.first.source, TransactionSource.fixedBill);

      // Untoggle -> soft-deletes linked transaction
      final updatedFixed = await cashflowRepo.watchFixedRecordsForCycle(cycle.id).first;
      await cashflowRepo.toggleFixedRecordPaid(updatedFixed.first, false);
      txs = await cashflowRepo.watchTransactionsForCycle(cycle.id).first;
      expect(txs, isEmpty);

      // Edit fixed record & verify updated title/amount
      await cashflowRepo.updateRecurringFixedRecord(
        record: updatedFixed.first,
        title: 'Internet Fiber',
        amount: 220000,
        categoryId: updatedFixed.first.categoryId,
      );
      final editedFixed = await cashflowRepo.watchFixedRecordsForCycle(cycle.id).first;
      expect(editedFixed.any((r) => r.title == 'Internet Fiber' && r.amount == 220000), true);

      // Edit CTV salary config from 3tr -> 5tr
      await attendanceRepo.updateCycleConfig(cycle.copyWith(baseSalary: 5000000));
      final updatedCycle = await attendanceRepo.watchCycle(cycle.id).first;
      expect(updatedCycle?.baseSalary, 5000000);
      expect(updatedCycle?.unitDayPrice, 500000);

      // Settle salary with Option A (default: paid 15th next month) -> inserts tx into next month
      await attendanceRepo.markCycleSettled(cycle.id, 3000000);
      final settledCycle = await attendanceRepo.watchCycle(cycle.id).first;
      expect(settledCycle?.isSalarySettled, true);
      expect(settledCycle?.settledAmount, 3000000);

      final nextMonth = DateTime(cycle.startDate.year, cycle.startDate.month + 1, 1);
      final nextCycle = await attendanceRepo.getOrCreateCycleForMonth(
        nextMonth.year,
        nextMonth.month,
      );
      final nextTxs = await cashflowRepo.watchTransactionsForCycle(nextCycle.id).first;
      expect(nextTxs.length, 1);
      expect(nextTxs.first.type, TransactionType.income);
      expect(nextTxs.first.amount, 3000000);
      expect(nextTxs.first.occurredAt.day, 15);

      // Same cycle settlement when payNextMonth is false moves tx cleanly to same cycle
      await attendanceRepo.markCycleSettled(cycle.id, 3200000, payNextMonth: false);
      txs = await cashflowRepo.watchTransactionsForCycle(cycle.id).first;
      final nextTxsAfter = await cashflowRepo.watchTransactionsForCycle(nextCycle.id).first;
      expect(nextTxsAfter, isEmpty);
      expect(txs.length, 1);
      expect(txs.first.type, TransactionType.income);
      expect(txs.first.amount, 3200000);
    });

    test('persists background preset and exports valid JSON', () async {
      final initial = await settingsRepo.getSettings();
      expect(initial.bgPresetId, 'pastel_mist');

      await settingsRepo.saveSettings(
        initial.copyWith(
          bgPresetId: 'midnight_glass',
          accentColorHex: '#0D9488',
          defaultWorkMode: WorkMode.official,
          defaultTargetDays: 22.0,
          defaultBaseSalary: 12000000,
        ),
      );

      final reloaded = await settingsRepo.getSettings();
      expect(reloaded.bgPresetId, 'midnight_glass');
      expect(reloaded.accentColorHex, '#0D9488');
      expect(reloaded.defaultWorkMode, WorkMode.official);
      expect(reloaded.defaultTargetDays, 22.0);
      expect(reloaded.defaultBaseSalary, 12000000);

      final backupJson = await settingsRepo.exportAllAsJson();
      expect(backupJson, contains('"schema_version": 1'));
      expect(backupJson, contains('midnight_glass'));
    });

    test('isolates attendance and salary strictly by calendar month (Nov vs Dec)', () async {
      final novCycle = await attendanceRepo.getOrCreateCycleForMonth(2026, 11);
      final decCycle = await attendanceRepo.getOrCreateCycleForMonth(2026, 12);

      expect(novCycle.id, isNot(decCycle.id));
      expect(novCycle.startDate, DateTime(2026, 11, 1));
      expect(novCycle.endDate, DateTime(2026, 11, 30, 23, 59, 59));
      expect(decCycle.startDate, DateTime(2026, 12, 1));
      expect(decCycle.endDate, DateTime(2026, 12, 31, 23, 59, 59));

      await attendanceRepo.upsertAttendanceLog(
        cycleId: novCycle.id,
        workDate: '2026-11-18',
        dayValue: 1.0,
        sessionType: SessionType.full,
        verifyStatus: VerifyStatus.matched,
      );
      await attendanceRepo.upsertAttendanceLog(
        cycleId: novCycle.id,
        workDate: '2026-11-25',
        dayValue: 1.0,
        sessionType: SessionType.full,
        verifyStatus: VerifyStatus.matched,
      );
      await attendanceRepo.upsertAttendanceLog(
        cycleId: decCycle.id,
        workDate: '2026-12-02',
        dayValue: 0.5,
        sessionType: SessionType.morning,
        verifyStatus: VerifyStatus.pendingHr,
      );

      final novLogs = await attendanceRepo.watchLogsForCycle(novCycle.id).first;
      final decLogs = await attendanceRepo.watchLogsForCycle(decCycle.id).first;
      expect(novLogs.length, 2);
      expect(decLogs.length, 1);

      // Add manual expense & savings in Nov and Dec to verify monthly trends
      await cashflowRepo.addTransaction(
        cycleId: novCycle.id,
        categoryId: 'cat_flex_shop',
        type: TransactionType.expense,
        amount: 250000,
        title: 'Bữa trưa tháng 11',
        occurredAt: DateTime(2026, 11, 18),
      );
      await cashflowRepo.addTransaction(
        cycleId: novCycle.id,
        categoryId: 'cat_sav_fund',
        type: TransactionType.savingsTransfer,
        amount: 350000,
        title: 'Tiết kiệm tháng 11',
        occurredAt: DateTime(2026, 11, 20),
      );
      await cashflowRepo.addTransaction(
        cycleId: decCycle.id,
        categoryId: 'cat_flex_shop',
        type: TransactionType.expense,
        amount: 100000,
        title: 'Cà phê tháng 12',
        occurredAt: DateTime(2026, 12, 2),
      );

      final trends = await cashflowRepo
          .watchMonthlyTrends(anchorMonth: DateTime(2026, 12, 1), months: 6)
          .first;
      expect(trends.length, 6);
      final novPoint = trends.firstWhere((p) => p.year == 2026 && p.month == 11);
      final decPoint = trends.firstWhere((p) => p.year == 2026 && p.month == 12);

      // Option A: Nov work (2 days = 600k) is paid into Dec; Nov has no Oct cycle -> 0 income
      expect(novPoint.totalIncome, 0);
      expect(novPoint.totalExpense, 250000);
      expect(novPoint.totalSavings, 350000);

      // Dec receives Nov's 600k salary on Dec 15; Dec's 0.5 day (150k) rolls to Jan next year
      expect(decPoint.totalIncome, 600000);
      expect(decPoint.totalExpense, 100000);
      expect(decPoint.totalSavings, 0);

      // Settle Nov -> moves settled 650k income directly into Dec ledger
      await attendanceRepo.markCycleSettled(novCycle.id, 650000);
      final decTxs = await cashflowRepo.watchTransactionsForCycle(decCycle.id).first;
      expect(
        decTxs.any((t) => t.source == TransactionSource.salarySettlement && t.amount == 650000),
        true,
      );
    });

    test('repairs stray cross-month logs & duplicate dates so month count stays exact', () async {
      final decCycle = await attendanceRepo.getOrCreateCycleForMonth(2026, 12);

      // 3 distinct December work days
      await attendanceRepo.upsertAttendanceLog(
        cycleId: decCycle.id,
        workDate: '2026-12-01',
        dayValue: 1.0,
        sessionType: SessionType.full,
        verifyStatus: VerifyStatus.matched,
      );
      await attendanceRepo.upsertAttendanceLog(
        cycleId: decCycle.id,
        workDate: '2026-12-02',
        dayValue: 1.0,
        sessionType: SessionType.full,
        verifyStatus: VerifyStatus.matched,
      );
      await attendanceRepo.upsertAttendanceLog(
        cycleId: decCycle.id,
        workDate: '2026-12-03',
        dayValue: 1.0,
        sessionType: SessionType.full,
        verifyStatus: VerifyStatus.matched,
      );

      // Simulate legacy stray Nov log AND duplicate Dec 01 row trapped inside decCycle
      await db.db.insert('attendance_logs', {
        'id': 'stray-nov',
        'cycle_id': decCycle.id,
        'work_date': '2026-11-28',
        'day_value': 1.0,
        'session_type': 'full',
        'verify_status': 'matched',
        'note': '',
        'created_at': '2026-11-28T08:00:00Z',
        'updated_at': '2026-11-28T08:00:00Z',
        'sync_status': 'pending',
      });
      await db.db.insert('attendance_logs', {
        'id': 'dup-dec-01',
        'cycle_id': decCycle.id,
        'work_date': '2026-12-01',
        'day_value': 1.0,
        'session_type': 'full',
        'verify_status': 'matched',
        'note': '',
        'created_at': '2026-12-01T08:00:00Z',
        'updated_at': '2026-12-01T08:00:00Z',
        'sync_status': 'pending',
      });

      // Even before migration, watchLogsForCycle strictly filters & deduplicates to 3 Dec days
      final preMigrationLogs = await attendanceRepo.watchLogsForCycle(decCycle.id).first;
      expect(preMigrationLogs.length, 3);

      // Run v3 DB migration -> moves stray-nov to Nov cycle & soft-deletes duplicate Dec 01
      await AppDatabase.migrateLogsToCalendarMonthCycles(db.db);
      final novCycle = await attendanceRepo.getOrCreateCycleForMonth(2026, 11);
      final novLogs = await attendanceRepo.watchLogsForCycle(novCycle.id).first;
      final decLogs = await attendanceRepo.watchLogsForCycle(decCycle.id).first;

      expect(novLogs.map((e) => e.workDate), ['2026-11-28']);
      expect(decLogs.length, 3);
      expect(decLogs.fold<double>(0, (s, l) => s + l.dayValue), 3.0);

      // Upserting a Nov date while passing decCycle.id auto-routes to novCycle
      await attendanceRepo.upsertAttendanceLog(
        cycleId: decCycle.id,
        workDate: '2026-11-29',
        dayValue: 1.0,
        sessionType: SessionType.full,
        verifyStatus: VerifyStatus.matched,
      );
      final decAfter = await attendanceRepo.watchLogsForCycle(decCycle.id).first;
      final novAfter = await attendanceRepo.watchLogsForCycle(novCycle.id).first;
      expect(decAfter.length, 3);
      expect(novAfter.length, 2);
    });

    test('restores full SQLite backup via importAllFromJson cleanly', () async {
      final cycle = await attendanceRepo.getOrCreateCycleForMonth(2026, 12);
      await attendanceRepo.upsertAttendanceLog(
        cycleId: cycle.id,
        workDate: '2026-12-03',
        dayValue: 1.0,
        sessionType: SessionType.full,
        verifyStatus: VerifyStatus.matched,
      );
      await settingsRepo.saveSettings(
        (await settingsRepo.getSettings()).copyWith(
          bgPresetId: 'obsidian_emerald',
          accentColorHex: '#0D9488',
        ),
      );
      final snapshot = await settingsRepo.exportAllAsJson();

      // Mutate current DB state, then restore snapshot
      await settingsRepo.saveSettings(
        (await settingsRepo.getSettings()).copyWith(bgPresetId: 'pastel_mist'),
      );
      await attendanceRepo.upsertAttendanceLog(
        cycleId: cycle.id,
        workDate: '2026-12-04',
        dayValue: 1.0,
        sessionType: SessionType.full,
        verifyStatus: VerifyStatus.pendingHr,
      );

      final restoredRows = await settingsRepo.importAllFromJson(snapshot);
      expect(restoredRows, greaterThan(0));

      final restoredSettings = await settingsRepo.getSettings();
      expect(restoredSettings.bgPresetId, 'obsidian_emerald');
      expect(restoredSettings.accentColorHex, '#0D9488');

      final restoredLogs = await attendanceRepo.watchLogsForCycle(cycle.id).first;
      expect(restoredLogs.map((e) => e.workDate), ['2026-12-03']);

      // Invalid/empty backup must fail before wiping current DB records
      await expectLater(
        settingsRepo.importAllFromJson('{"app_settings": [], "work_cycles": []}'),
        throwsA(isA<FormatException>()),
      );
      final stillIntact = await attendanceRepo.watchLogsForCycle(cycle.id).first;
      expect(stillIntact.map((e) => e.workDate), ['2026-12-03']);
    });
  });

  test('AppUpdateService compares semantic versions and build codes accurately', () {
    expect(AppUpdateService.isVersionNewer('v1.0.2', '1.0.1', currentBuild: 2), isTrue);
    expect(AppUpdateService.isVersionNewer('v1.1.0', '1.0.9', currentBuild: 2), isTrue);
    expect(AppUpdateService.isVersionNewer('v1.0.1+3', '1.0.1', currentBuild: 2), isTrue);
    expect(AppUpdateService.isVersionNewer('v1.0.1', '1.0.1', currentBuild: 2), isFalse);
    expect(AppUpdateService.isVersionNewer('v1.0.0', '1.0.1', currentBuild: 2), isFalse);
  });
}
