import 'package:cham_cong/core/database/app_database.dart';
import 'package:cham_cong/core/services/app_update_service.dart';
import 'package:cham_cong/core/services/notification_service.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/features/attendance/data/local_attendance_repository.dart';
import 'package:cham_cong/features/attendance/domain/attendance_models.dart';
import 'package:cham_cong/features/cashflow/data/local_cashflow_repository.dart';
import 'package:cham_cong/features/cashflow/domain/cashflow_models.dart';
import 'package:cham_cong/features/settings/data/local_settings_repository.dart';
import 'package:cham_cong/features/settings/domain/settings_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('appDatabaseProvider must be overridden in ProviderScope');
});

final notificationServiceProvider = Provider<INotificationService>((ref) {
  return LocalNotificationService();
});

final attendanceRepositoryProvider = Provider<IAttendanceRepository>((ref) {
  return LocalAttendanceRepository(ref.watch(appDatabaseProvider));
});

final cashflowRepositoryProvider = Provider<ICashflowRepository>((ref) {
  return LocalCashflowRepository(ref.watch(appDatabaseProvider));
});

final settingsRepositoryProvider = Provider<ISettingsRepository>((ref) {
  return LocalSettingsRepository(ref.watch(appDatabaseProvider));
});

final appSettingsProvider = StreamProvider<AppSettings>((ref) {
  return ref.watch(settingsRepositoryProvider).watchSettings();
});

final liquidGlassPaletteProvider = Provider<LiquidGlassPalette>((ref) {
  final settings = ref.watch(appSettingsProvider).value ?? const AppSettings();
  return LiquidGlassPalette.fromConfig(
    presetId: settings.bgPresetId,
    accentColor: _parseHexColor(settings.accentColorHex),
    customColors: settings.customBgColors.map((c) => Color(c)).toList(),
    customIsDark: settings.customIsDark,
    blurSigma: settings.glassBlurSigma,
    glassOpacity: settings.glassOpacity,
  );
});

class AvailableUpdateNotifier extends Notifier<ReleaseUpdateInfo?> {
  @override
  ReleaseUpdateInfo? build() => null;

  void setUpdate(ReleaseUpdateInfo? info) {
    state = info;
  }

  void clear() {
    state = null;
  }
}

final availableUpdateProvider =
    NotifierProvider<AvailableUpdateNotifier, ReleaseUpdateInfo?>(
  AvailableUpdateNotifier.new,
);

class SelectedMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  void setMonth(DateTime month) {
    state = DateTime(month.year, month.month, 1);
  }

  void shiftMonth(int delta) {
    state = DateTime(state.year, state.month + delta, 1);
  }
}

final selectedMonthProvider = NotifierProvider<SelectedMonthNotifier, DateTime>(
  SelectedMonthNotifier.new,
);

final currentCycleIdProvider = FutureProvider<String>((ref) async {
  final month = ref.watch(selectedMonthProvider);
  final cycle = await ref
      .watch(attendanceRepositoryProvider)
      .getOrCreateCycleForMonth(month.year, month.month);
  return cycle.id;
});

final monthlyTrendsProvider = StreamProvider<List<MonthlyCashflowPoint>>((ref) {
  final month = ref.watch(selectedMonthProvider);
  return ref
      .watch(cashflowRepositoryProvider)
      .watchMonthlyTrends(anchorMonth: month, months: 6);
});

final currentCycleProvider = StreamProvider<WorkCycle?>((ref) async* {
  final cycleId = await ref.watch(currentCycleIdProvider.future);
  yield* ref.watch(attendanceRepositoryProvider).watchCycle(cycleId);
});

final currentLogsProvider = StreamProvider<List<AttendanceLog>>((ref) async* {
  final cycleId = await ref.watch(currentCycleIdProvider.future);
  yield* ref.watch(attendanceRepositoryProvider).watchLogsForCycle(cycleId);
});

final previousCycleProvider = StreamProvider<WorkCycle?>((ref) async* {
  final month = ref.watch(selectedMonthProvider);
  final prev = DateTime(month.year, month.month - 1, 1);
  yield* ref.watch(attendanceRepositoryProvider).watchCycleByMonth(prev.year, prev.month);
});

final previousLogsProvider = StreamProvider<List<AttendanceLog>>((ref) async* {
  final month = ref.watch(selectedMonthProvider);
  final prev = DateTime(month.year, month.month - 1, 1);
  yield* ref.watch(attendanceRepositoryProvider).watchLogsByMonth(prev.year, prev.month);
});

final categoriesProvider = StreamProvider<List<CategoryItem>>((ref) {
  return ref.watch(cashflowRepositoryProvider).watchCategories();
});

final currentTransactionsProvider = StreamProvider<List<CashTransaction>>((ref) async* {
  final cycleId = await ref.watch(currentCycleIdProvider.future);
  yield* ref.watch(cashflowRepositoryProvider).watchTransactionsForCycle(cycleId);
});

final currentFixedRecordsProvider = StreamProvider<List<RecurringFixedRecord>>((ref) async* {
  final cycleId = await ref.watch(currentCycleIdProvider.future);
  yield* ref.watch(cashflowRepositoryProvider).watchFixedRecordsForCycle(cycleId);
});

final cashflowSummaryProvider = Provider<CashflowSummary?>((ref) {
  final cycle = ref.watch(currentCycleProvider).value;
  final logs = ref.watch(currentLogsProvider).value;
  final transactions = ref.watch(currentTransactionsProvider).value;
  final fixedRecords = ref.watch(currentFixedRecordsProvider).value;
  final categories = ref.watch(categoriesProvider).value;
  final settings = ref.watch(appSettingsProvider).value;
  final previousCycle = ref.watch(previousCycleProvider).value;
  final previousLogs = ref.watch(previousLogsProvider).value ?? const <AttendanceLog>[];

  if (cycle == null ||
      logs == null ||
      transactions == null ||
      fixedRecords == null ||
      categories == null ||
      settings == null) {
    return null;
  }

  final catMap = {for (final c in categories) c.id: c};
  return BudgetCalculator.compute(
    cycle: cycle,
    logs: logs,
    transactions: transactions,
    fixedRecords: fixedRecords,
    categoriesById: catMap,
    salaryPayNextMonth: settings.salaryPayNextMonth,
    salaryPayday: settings.salaryPayday,
    previousCycle: previousCycle,
    previousLogs: previousLogs,
  );
});

Color _parseHexColor(String hex) {
  final cleaned = hex.replaceAll('#', '').trim();
  if (cleaned.length == 6) {
    return Color(int.parse('FF$cleaned', radix: 16));
  }
  if (cleaned.length == 8) {
    return Color(int.parse(cleaned, radix: 16));
  }
  return const Color(0xFF4F46E5);
}
