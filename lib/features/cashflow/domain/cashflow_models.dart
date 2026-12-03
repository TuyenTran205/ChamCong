import 'dart:math' as math;

import 'package:cham_cong/features/attendance/domain/attendance_models.dart';

enum CategoryGroup { fixed, dailyEssential, dailyFlexible, income, savings }

enum TransactionType { income, expense, savingsTransfer }

enum TransactionSource { manual, salarySettlement, fixedBill }

enum BudgetAlertLevel { safe, warning, error }

class CategoryItem {
  final String id;
  final String name;
  final CategoryGroup groupType;
  final String iconKey;
  final int sortOrder;
  final bool isSystem;

  const CategoryItem({
    required this.id,
    required this.name,
    required this.groupType,
    required this.iconKey,
    this.sortOrder = 0,
    this.isSystem = false,
  });
}

class RecurringFixedRecord {
  final String id;
  final String cycleId;
  final String templateId;
  final String title;
  final int amount;
  final String categoryId;
  final int dueDay;
  final bool isPaid;
  final String? paidTransactionId;

  const RecurringFixedRecord({
    required this.id,
    required this.cycleId,
    required this.templateId,
    required this.title,
    required this.amount,
    required this.categoryId,
    this.dueDay = 5,
    this.isPaid = false,
    this.paidTransactionId,
  });
}

class CashTransaction {
  final String id;
  final String cycleId;
  final String categoryId;
  final TransactionType type;
  final int amount;
  final String title;
  final String note;
  final DateTime occurredAt;
  final bool isWorkRelated;
  final TransactionSource source;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final SyncStatus syncStatus;

  const CashTransaction({
    required this.id,
    required this.cycleId,
    required this.categoryId,
    required this.type,
    required this.amount,
    required this.title,
    this.note = '',
    required this.occurredAt,
    this.isWorkRelated = false,
    this.source = TransactionSource.manual,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.syncStatus = SyncStatus.pending,
  });
}

class CashflowSummary {
  final int estimatedWorkSalary;
  final int actualIncome;
  final int projectedTotalIncome;
  final int totalExpense;
  final int fixedPlannedTotal;
  final int fixedPaidTotal;
  final int dailyExpenseTotal;
  final int dailyBudgetLimit;
  final int dailyBudgetRemaining;
  final int suggestedPerDay;
  final int savingsTarget;
  final int savingsTransferred;
  final int workRelatedExpenseTotal;
  final int remainingCashBalance;
  final int daysRemaining;
  final int cycleTotalDays;
  final String salarySourceLabel;

  const CashflowSummary({
    required this.estimatedWorkSalary,
    required this.actualIncome,
    required this.projectedTotalIncome,
    required this.totalExpense,
    required this.fixedPlannedTotal,
    required this.fixedPaidTotal,
    required this.dailyExpenseTotal,
    required this.dailyBudgetLimit,
    required this.dailyBudgetRemaining,
    required this.suggestedPerDay,
    required this.savingsTarget,
    required this.savingsTransferred,
    required this.workRelatedExpenseTotal,
    required this.remainingCashBalance,
    this.daysRemaining = 1,
    this.cycleTotalDays = 30,
    this.salarySourceLabel = '',
  });

  double get savingsProgress =>
      savingsTarget <= 0 ? 1.0 : (savingsTransferred / savingsTarget).clamp(0.0, 1.0);

  double get dailyBudgetProgress =>
      dailyBudgetLimit <= 0 ? (dailyExpenseTotal > 0 ? 1.0 : 0.0) : (dailyExpenseTotal / dailyBudgetLimit).clamp(0.0, 1.5);

  double get fixedProgress =>
      fixedPlannedTotal <= 0 ? 1.0 : (fixedPaidTotal / fixedPlannedTotal).clamp(0.0, 1.0);

  ({BudgetAlertLevel level, String label}) get budgetAlertStatus {
    if (dailyBudgetRemaining < 0 || (dailyBudgetLimit <= 0 && dailyExpenseTotal > 0)) {
      return (level: BudgetAlertLevel.error, label: 'Vượt mức');
    }
    if (dailyBudgetLimit <= 0 || dailyBudgetRemaining == 0 || suggestedPerDay <= 0) {
      return (level: BudgetAlertLevel.error, label: 'Hết hạn mức');
    }
    if (suggestedPerDay < 15000) {
      return (level: BudgetAlertLevel.error, label: 'Sắp cạn');
    }
    final baselinePerDay = dailyBudgetLimit / math.max(1, cycleTotalDays);
    if (dailyBudgetProgress >= 0.85) {
      return (level: BudgetAlertLevel.warning, label: 'Sắp chạm trần');
    }
    if (suggestedPerDay < 35000 ||
        (baselinePerDay > 0 && suggestedPerDay < baselinePerDay * 0.50)) {
      return (level: BudgetAlertLevel.warning, label: 'Thắt chặt chi');
    }
    return (level: BudgetAlertLevel.safe, label: 'An toàn');
  }
}

class BudgetCalculator {
  static double _sumWorkedDaysForCycle(WorkCycle cycle, List<AttendanceLog> logs) {
    final monthPrefix =
        '${cycle.startDate.year.toString().padLeft(4, '0')}-${cycle.startDate.month.toString().padLeft(2, '0')}-';
    final seenWorkDates = <String>{};
    var total = 0.0;
    for (final l in logs) {
      if (!l.workDate.startsWith(monthPrefix)) continue;
      if (!seenWorkDates.add(l.workDate)) continue;
      if (l.isWorked) {
        total += l.dayValue;
      }
    }
    return total;
  }

  static CashflowSummary compute({
    required WorkCycle cycle,
    required List<AttendanceLog> logs,
    required List<CashTransaction> transactions,
    required List<RecurringFixedRecord> fixedRecords,
    required Map<String, CategoryItem> categoriesById,
    DateTime? now,
    bool salaryPayNextMonth = false,
    int salaryPayday = 15,
    WorkCycle? previousCycle,
    List<AttendanceLog> previousLogs = const [],
  }) {
    final current = now ?? DateTime.now();
    final workedDays = _sumWorkedDaysForCycle(cycle, logs);

    final estimatedSalary = cycle.isSalarySettled
        ? (cycle.settledAmount ?? cycle.calculateEstimatedSalary(workedDays))
        : cycle.calculateEstimatedSalary(workedDays);

    var actualIncome = 0;
    var extraIncome = 0;
    var settlementTxIncome = 0;
    var totalExpense = 0;
    var dailyExpense = 0;
    var fixedTxExpense = 0;
    var unplannedFixedTxExpense = 0;
    var savingsTransferred = 0;
    var workRelatedExpense = 0;

    for (final tx in transactions) {
      if (tx.type == TransactionType.income) {
        actualIncome += tx.amount;
        if (tx.source == TransactionSource.salarySettlement) {
          settlementTxIncome += tx.amount;
        } else {
          extraIncome += tx.amount;
        }
      } else if (tx.type == TransactionType.savingsTransfer) {
        savingsTransferred += tx.amount;
      } else if (tx.type == TransactionType.expense) {
        totalExpense += tx.amount;
        if (tx.isWorkRelated) {
          workRelatedExpense += tx.amount;
        }
        final cat = categoriesById[tx.categoryId];
        if (tx.source == TransactionSource.fixedBill || cat?.groupType == CategoryGroup.fixed) {
          fixedTxExpense += tx.amount;
          if (tx.source != TransactionSource.fixedBill) {
            unplannedFixedTxExpense += tx.amount;
          }
        } else {
          dailyExpense += tx.amount;
        }
      }
    }

    late int projectedSalaryBase;
    late String salarySourceLabel;
    if (!salaryPayNextMonth) {
      projectedSalaryBase = cycle.isSalarySettled
          ? (cycle.settledAmount ?? estimatedSalary)
          : math.max(cycle.totalBasePackage, estimatedSalary);
      salarySourceLabel = cycle.isSalarySettled
          ? 'Đã chốt lương ${cycle.name}'
          : 'Gói lương ${cycle.name}';
    } else {
      final prevMonth = DateTime(cycle.startDate.year, cycle.startDate.month - 1, 1);
      final prevLabel = 'T${prevMonth.month.toString().padLeft(2, '0')}';
      final paydayLabel =
          '${salaryPayday.toString().padLeft(2, '0')}/${cycle.startDate.month.toString().padLeft(2, '0')}';
      final prevWorkedDays = previousCycle == null
          ? 0.0
          : _sumWorkedDaysForCycle(previousCycle, previousLogs);

      if (settlementTxIncome > 0) {
        projectedSalaryBase = settlementTxIncome;
        salarySourceLabel = 'Lương $prevLabel đã nhận ($paydayLabel)';
      } else if (previousCycle != null && previousCycle.isSalarySettled) {
        projectedSalaryBase = previousCycle.settledAmount ??
            previousCycle.calculateEstimatedSalary(prevWorkedDays);
        salarySourceLabel = 'Lương $prevLabel đã chốt ($paydayLabel)';
      } else if (previousCycle != null && prevWorkedDays > 0) {
        projectedSalaryBase = previousCycle.calculateEstimatedSalary(prevWorkedDays);
        salarySourceLabel = 'Lương $prevLabel tạm tính (nhận $paydayLabel)';
      } else {
        projectedSalaryBase = cycle.totalBasePackage;
        salarySourceLabel = 'Ước tính gói (nhận $paydayLabel từ $prevLabel)';
      }
    }
    final projectedTotalIncome = projectedSalaryBase + extraIncome;

    final fixedPlannedFromRecords = fixedRecords.fold<int>(0, (s, r) => s + r.amount);
    final fixedPlannedTotal = fixedPlannedFromRecords + unplannedFixedTxExpense;
    final fixedPaidFromRecords = fixedRecords
        .where((r) => r.isPaid)
        .fold<int>(0, (s, r) => s + r.amount);
    final fixedPaidTotal = math.max(fixedPaidFromRecords, fixedTxExpense);

    final savingsTarget = (projectedTotalIncome * cycle.savingsRate).round();
    final effectiveSavingsReserved = math.max(savingsTarget, savingsTransferred);
    final rawAvailableForDaily =
        projectedTotalIncome - effectiveSavingsReserved - fixedPlannedTotal;
    final dailyBudgetLimit = math.max(0, rawAvailableForDaily);
    final dailyBudgetRemaining = rawAvailableForDaily - dailyExpense;

    final startDayOnly = DateTime(cycle.startDate.year, cycle.startDate.month, cycle.startDate.day);
    final endDayOnly = DateTime(cycle.endDate.year, cycle.endDate.month, cycle.endDate.day);
    final todayOnly = DateTime(current.year, current.month, current.day);
    final effectiveDay = todayOnly.isBefore(startDayOnly) ? startDayOnly : todayOnly;
    final cycleTotalDays = math.max(1, endDayOnly.difference(startDayOnly).inDays + 1);
    final daysRemaining = math.max(1, endDayOnly.difference(effectiveDay).inDays + 1);
    final suggestedPerDay = dailyBudgetRemaining <= 0
        ? 0
        : (dailyBudgetRemaining / daysRemaining).round();

    final remainingCashBalance = projectedTotalIncome - totalExpense - savingsTransferred;

    return CashflowSummary(
      estimatedWorkSalary: estimatedSalary,
      actualIncome: actualIncome,
      projectedTotalIncome: projectedTotalIncome,
      totalExpense: totalExpense,
      fixedPlannedTotal: fixedPlannedTotal,
      fixedPaidTotal: fixedPaidTotal,
      dailyExpenseTotal: dailyExpense,
      dailyBudgetLimit: dailyBudgetLimit,
      dailyBudgetRemaining: dailyBudgetRemaining,
      suggestedPerDay: suggestedPerDay,
      savingsTarget: savingsTarget,
      savingsTransferred: savingsTransferred,
      workRelatedExpenseTotal: workRelatedExpense,
      remainingCashBalance: remainingCashBalance,
      daysRemaining: daysRemaining,
      cycleTotalDays: cycleTotalDays,
      salarySourceLabel: salarySourceLabel,
    );
  }
}

class MonthlyCashflowPoint {
  final int year;
  final int month;
  final String label;
  final int totalIncome;
  final int totalExpense;
  final int totalSavings;

  const MonthlyCashflowPoint({
    required this.year,
    required this.month,
    required this.label,
    required this.totalIncome,
    required this.totalExpense,
    required this.totalSavings,
  });
}

abstract class ICashflowRepository {
  Stream<List<CategoryItem>> watchCategories();
  Stream<List<CashTransaction>> watchTransactionsForCycle(String cycleId);
  Stream<List<RecurringFixedRecord>> watchFixedRecordsForCycle(String cycleId);
  Stream<List<MonthlyCashflowPoint>> watchMonthlyTrends({
    required DateTime anchorMonth,
    int months = 6,
  });
  Future<void> addTransaction({
    required String cycleId,
    required String categoryId,
    required TransactionType type,
    required int amount,
    required String title,
    String note = '',
    DateTime? occurredAt,
    bool isWorkRelated = false,
    TransactionSource source = TransactionSource.manual,
  });
  Future<void> updateTransaction(CashTransaction transaction);
  Future<void> deleteTransaction(String transactionId);
  Future<void> toggleFixedRecordPaid(RecurringFixedRecord record, bool isPaid);
  Future<void> addRecurringFixedTemplate({
    required String cycleId,
    required String title,
    required int amount,
    required String categoryId,
    int dueDay = 5,
  });
  Future<void> updateRecurringFixedRecord({
    required RecurringFixedRecord record,
    required String title,
    required int amount,
    required String categoryId,
  });
  Future<void> deleteRecurringFixedRecord(String recordId);
}
