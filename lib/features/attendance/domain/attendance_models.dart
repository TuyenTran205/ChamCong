import 'dart:math' as math;

enum SyncStatus { pending, synced, conflict }

enum WorkMode { collaborator, official }

enum ExcessRule { unitPrice, fixedCap }

enum SessionType { full, morning, afternoon, planned }

enum VerifyStatus { planned, pendingHr, matched, mismatch }

class WorkCycle {
  final String id;
  final String name;
  final DateTime startDate;
  final DateTime endDate;
  final WorkMode workMode;
  final double targetDays;
  final int baseSalary;
  final int allowance;
  final ExcessRule excessRule;
  final double savingsRate;
  final bool isSalarySettled;
  final int? settledAmount;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final SyncStatus syncStatus;

  const WorkCycle({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    required this.workMode,
    required this.targetDays,
    required this.baseSalary,
    this.allowance = 0,
    this.excessRule = ExcessRule.unitPrice,
    this.savingsRate = 0.20,
    this.isSalarySettled = false,
    this.settledAmount,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.syncStatus = SyncStatus.pending,
  });

  int get totalBasePackage => baseSalary + (workMode == WorkMode.official ? allowance : 0);

  int get unitDayPrice {
    if (targetDays <= 0) return 0;
    return (totalBasePackage / targetDays).round();
  }

  int calculateEstimatedSalary(double workedDays) {
    if (targetDays <= 0 || workedDays <= 0) return 0;
    final effectiveDays = excessRule == ExcessRule.fixedCap
        ? math.min(workedDays, targetDays)
        : workedDays;
    return (effectiveDays * unitDayPrice).round();
  }

  WorkCycle copyWith({
    String? name,
    DateTime? startDate,
    DateTime? endDate,
    WorkMode? workMode,
    double? targetDays,
    int? baseSalary,
    int? allowance,
    ExcessRule? excessRule,
    double? savingsRate,
    bool? isSalarySettled,
    int? settledAmount,
    bool clearSettledAmount = false,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
  }) {
    return WorkCycle(
      id: id,
      name: name ?? this.name,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      workMode: workMode ?? this.workMode,
      targetDays: targetDays ?? this.targetDays,
      baseSalary: baseSalary ?? this.baseSalary,
      allowance: allowance ?? this.allowance,
      excessRule: excessRule ?? this.excessRule,
      savingsRate: savingsRate ?? this.savingsRate,
      isSalarySettled: isSalarySettled ?? this.isSalarySettled,
      settledAmount: clearSettledAmount ? null : (settledAmount ?? this.settledAmount),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}

class AttendanceLog {
  final String id;
  final String cycleId;
  final String workDate; // YYYY-MM-DD
  final double dayValue; // 0.5 or 1.0
  final SessionType sessionType;
  final String? checkInTime; // HH:mm
  final String? checkOutTime; // HH:mm
  final VerifyStatus verifyStatus;
  final String note;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final SyncStatus syncStatus;

  const AttendanceLog({
    required this.id,
    required this.cycleId,
    required this.workDate,
    required this.dayValue,
    required this.sessionType,
    this.checkInTime,
    this.checkOutTime,
    required this.verifyStatus,
    this.note = '',
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.syncStatus = SyncStatus.pending,
  });

  bool get isWorked => sessionType != SessionType.planned && verifyStatus != VerifyStatus.planned;
}

abstract class IAttendanceRepository {
  Future<WorkCycle> getOrCreateCurrentCycle();
  Future<WorkCycle> getOrCreateCycleForMonth(int year, int month);
  Stream<WorkCycle?> watchCycle(String cycleId);
  Stream<WorkCycle?> watchCycleByMonth(int year, int month);
  Stream<List<AttendanceLog>> watchLogsForCycle(String cycleId);
  Stream<List<AttendanceLog>> watchLogsByMonth(int year, int month);
  Future<void> updateCycleConfig(WorkCycle cycle);
  Future<void> upsertAttendanceLog({
    required String cycleId,
    required String workDate,
    required double dayValue,
    required SessionType sessionType,
    String? checkInTime,
    String? checkOutTime,
    required VerifyStatus verifyStatus,
    String note = '',
  });
  Future<void> updateVerifyStatus(String logId, VerifyStatus status);
  Future<void> deleteAttendanceLog(String logId);
  Future<void> markCycleSettled(
    String cycleId,
    int settledAmount, {
    bool? payNextMonth,
    int? payday,
  });
}
