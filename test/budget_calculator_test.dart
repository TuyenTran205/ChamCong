import 'package:cham_cong/core/services/app_icon_service.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/utils/formatters.dart';
import 'package:cham_cong/features/attendance/domain/attendance_models.dart';
import 'package:cham_cong/features/cashflow/domain/cashflow_models.dart';
import 'package:cham_cong/features/settings/domain/settings_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WorkCycle & BudgetCalculator', () {
    final now = DateTime(2026, 12, 10);
    final cycle = WorkCycle(
      id: 'cycle-1',
      name: 'Tháng 12/2026',
      startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 31, 23, 59, 59),
      workMode: WorkMode.collaborator,
      targetDays: 10.0,
      baseSalary: 3000000,
      excessRule: ExcessRule.unitPrice,
      savingsRate: 0.20,
      createdAt: now,
      updatedAt: now,
    );

    test('calculates CTV 10 days = 3.000.000 đ and 7.5 days = 2.250.000 đ', () {
      expect(cycle.unitDayPrice, 300000);
      expect(cycle.calculateEstimatedSalary(7.5), 2250000);
      expect(cycle.calculateEstimatedSalary(10.0), 3000000);
      expect(cycle.calculateEstimatedSalary(11.0), 3300000);

      final capped = cycle.copyWith(excessRule: ExcessRule.fixedCap);
      expect(capped.calculateEstimatedSalary(11.0), 3000000);
    });

    test('computes savings target, fixed planned, daily limit, and per-day allowance', () {
      final logs = [
        AttendanceLog(
          id: 'l1',
          cycleId: cycle.id,
          workDate: '2026-12-01',
          dayValue: 1.0,
          sessionType: SessionType.full,
          verifyStatus: VerifyStatus.matched,
          createdAt: now,
          updatedAt: now,
        ),
        AttendanceLog(
          id: 'l2',
          cycleId: cycle.id,
          workDate: '2026-12-02',
          dayValue: 0.5,
          sessionType: SessionType.morning,
          verifyStatus: VerifyStatus.pendingHr,
          createdAt: now,
          updatedAt: now,
        ),
        AttendanceLog(
          id: 'l3',
          cycleId: cycle.id,
          workDate: '2026-12-04',
          dayValue: 1.0,
          sessionType: SessionType.planned,
          verifyStatus: VerifyStatus.planned,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final categories = {
        'cat_daily_food': const CategoryItem(
          id: 'cat_daily_food',
          name: 'Ăn uống',
          groupType: CategoryGroup.dailyEssential,
          iconKey: 'utensils',
        ),
        'cat_inc_extra': const CategoryItem(
          id: 'cat_inc_extra',
          name: 'Thu nhập phụ',
          groupType: CategoryGroup.income,
          iconKey: 'arrow_down_left',
        ),
      };

      final fixedRecords = [
        const RecurringFixedRecord(
          id: 'f1',
          cycleId: 'cycle-1',
          templateId: 't1',
          title: 'Internet',
          amount: 150000,
          categoryId: 'cat_fixed_net',
          isPaid: false,
        ),
      ];

      final txs = [
        CashTransaction(
          id: 'tx1',
          cycleId: cycle.id,
          categoryId: 'cat_inc_extra',
          type: TransactionType.income,
          amount: 500000,
          title: 'Bán bàn phím',
          occurredAt: now,
          createdAt: now,
          updatedAt: now,
        ),
        CashTransaction(
          id: 'tx2',
          cycleId: cycle.id,
          categoryId: 'cat_daily_food',
          type: TransactionType.expense,
          amount: 100000,
          title: 'Cơm trưa',
          occurredAt: now,
          isWorkRelated: true,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final summary = BudgetCalculator.compute(
        cycle: cycle,
        logs: logs,
        transactions: txs,
        fixedRecords: fixedRecords,
        categoriesById: categories,
        now: now,
      );

      // Worked = 1.5 days -> 450.000 đ (planned day not counted)
      expect(summary.estimatedWorkSalary, 450000);
      // Projected total income = 3.000.000 + 500.000 = 3.500.000 đ
      expect(summary.projectedTotalIncome, 3500000);
      // Savings target = 20% * 3.500.000 = 700.000 đ
      expect(summary.savingsTarget, 700000);
      // Daily budget limit = 3.500.000 - 700.000 - 150.000 = 2.650.000 đ
      expect(summary.dailyBudgetLimit, 2650000);
      expect(summary.dailyBudgetRemaining, 2550000);
      expect(summary.workRelatedExpenseTotal, 100000);
      // 22 days remaining from Dec 10 to Dec 31 inclusive
      expect(summary.suggestedPerDay, (2550000 / 22).round());
    });

    test('formats VND with dot separators and lowercase đ', () {
      expect(AppFormatters.formatVnd(3000000), '3.000.000 đ');
      expect(AppFormatters.formatVnd(42500, withUnit: false), '42.500');
      expect(AppFormatters.formatWorkDays(7.5), '7,5');
      expect(AppFormatters.formatWorkDays(10.0), '10');
      expect(AppFormatters.formatDigitsInput(500000), '500.000');
      expect(AppFormatters.parseVndDigits('500.000'), 500000);
      expect(AppFormatters.parseVndDigits('3.000.000'), 3000000);

      final formatter = ThousandsSeparatorInputFormatter();
      final result = formatter.formatEditUpdate(
        const TextEditingValue(text: '50.000'),
        const TextEditingValue(
          text: '50.0000',
          selection: TextSelection.collapsed(offset: 7),
        ),
      );
      expect(result.text, '500.000');
      expect(result.selection.baseOffset, 7);
    });

    test('computes custom cycle range when startDay is 25', () {
      final r = AppFormatters.computeCycleRange(DateTime(2026, 12, 2), 25);
      expect(r.start, DateTime(2026, 11, 25));
      expect(r.end.year, 2026);
      expect(r.end.month, 12);
      expect(r.end.day, 24);
    });

    test('deducts manual fixed expenses & extra savings and clamps future month daysRemaining', () {
      final janCycle = WorkCycle(
        id: 'cycle-jan',
        name: 'Tháng 01/2027',
        startDate: DateTime(2027, 1, 1),
        endDate: DateTime(2027, 1, 31, 23, 59, 59),
        workMode: WorkMode.collaborator,
        targetDays: 10.0,
        baseSalary: 3000000,
        excessRule: ExcessRule.unitPrice,
        savingsRate: 0.20,
        createdAt: now,
        updatedAt: now,
      );

      final categories = {
        'cat_fixed_other': const CategoryItem(
          id: 'cat_fixed_other',
          name: 'Cố định khác',
          groupType: CategoryGroup.fixed,
          iconKey: 'receipt',
        ),
        'cat_sav_fund': const CategoryItem(
          id: 'cat_sav_fund',
          name: 'Quỹ tiết kiệm',
          groupType: CategoryGroup.savings,
          iconKey: 'piggy_bank',
        ),
      };

      final txs = [
        CashTransaction(
          id: 'tx-fixed',
          cycleId: janCycle.id,
          categoryId: 'cat_fixed_other',
          type: TransactionType.expense,
          amount: 400000,
          title: 'Tiền điện đột xuất',
          occurredAt: DateTime(2027, 1, 5),
          createdAt: now,
          updatedAt: now,
        ),
        CashTransaction(
          id: 'tx-sav',
          cycleId: janCycle.id,
          categoryId: 'cat_sav_fund',
          type: TransactionType.savingsTransfer,
          amount: 800000, // exceeds 20% * 3tr = 600k target
          title: 'Gửi tiết kiệm thêm',
          occurredAt: DateTime(2027, 1, 6),
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final summary = BudgetCalculator.compute(
        cycle: janCycle,
        logs: const [],
        transactions: txs,
        fixedRecords: const [],
        categoriesById: categories,
        now: DateTime(2026, 12, 10),
      );

      // 3.000.000 - 800.000 (actual savings > 600k target) - 400.000 (manual fixed) = 1.800.000
      expect(summary.dailyBudgetLimit, 1800000);
      expect(summary.dailyBudgetRemaining, 1800000);
      // Future month uses its 31 days (Jan 1..31), not Dec 10..Jan 31
      expect(summary.daysRemaining, 31);
      expect(summary.suggestedPerDay, (1800000 / 31).round());
    });

    test('resolves Android launcher icon variant from background & accent settings', () {
      const mintSettings = AppSettings(bgPresetId: 'mint_breeze');
      final mintPalette = LiquidGlassPalette.fromConfig(
        presetId: 'mint_breeze',
        accentColor: const Color(0xFF4F46E5),
      );
      expect(AppIconService.resolveVariant(mintSettings, mintPalette), 'mint_breeze');

      const customPeachSettings = AppSettings(
        bgPresetId: 'custom',
        customBgColors: [0xFFFFF7ED, 0xFFFFE4E6, 0xFFFEF3C7],
        customIsDark: false,
      );
      final peachPalette = LiquidGlassPalette.fromConfig(
        presetId: 'custom',
        accentColor: const Color(0xFF4F46E5),
        customColors: const [Color(0xFFFFF7ED), Color(0xFFFFE4E6), Color(0xFFFEF3C7)],
        customIsDark: false,
      );
      expect(AppIconService.resolveVariant(customPeachSettings, peachPalette), 'warm_peach');

      const darkObsidianSettings = AppSettings(
        bgPresetId: 'custom',
        customBgColors: [0xFF071314, 0xFF0C1F21, 0xFF111827],
        customIsDark: true,
      );
      final obsidianPalette = LiquidGlassPalette.fromConfig(
        presetId: 'custom',
        accentColor: const Color(0xFF10B981),
        customColors: const [Color(0xFF071314), Color(0xFF0C1F21), Color(0xFF111827)],
        customIsDark: true,
      );
      expect(
        AppIconService.resolveVariant(darkObsidianSettings, obsidianPalette),
        'obsidian_emerald',
      );
    });

    test('triggers proper budget alerts for critically low, tight, exhausted, and overspent daily allowances', () {
      CashflowSummary buildSummary({
        required int limit,
        required int expense,
        required int daysRemaining,
      }) {
        final remaining = limit - expense;
        final perDay = remaining <= 0 ? 0 : (remaining / daysRemaining).round();
        return CashflowSummary(
          estimatedWorkSalary: 0,
          actualIncome: 3000000,
          projectedTotalIncome: 3000000,
          totalExpense: expense,
          fixedPlannedTotal: 0,
          fixedPaidTotal: 0,
          dailyExpenseTotal: expense,
          dailyBudgetLimit: limit,
          dailyBudgetRemaining: remaining,
          suggestedPerDay: perDay,
          savingsTarget: 600000,
          savingsTransferred: 0,
          workRelatedExpenseTotal: 0,
          remainingCashBalance: 3000000 - expense,
          daysRemaining: daysRemaining,
          cycleTotalDays: 31,
        );
      }

      // User's exact case: 50.000 / 29 days = 1.724 đ/day even if 0 spent from daily limit
      final critical = buildSummary(limit: 50000, expense: 0, daysRemaining: 29);
      expect(critical.suggestedPerDay, 1724);
      expect(critical.budgetAlertStatus.level, BudgetAlertLevel.error);
      expect(critical.budgetAlertStatus.label, 'Sắp cạn');

      // Exhausted 0 đ left
      final exhausted = buildSummary(limit: 0, expense: 0, daysRemaining: 29);
      expect(exhausted.budgetAlertStatus.level, BudgetAlertLevel.error);
      expect(exhausted.budgetAlertStatus.label, 'Hết hạn mức');

      // Overspent
      final overspent = buildSummary(limit: 2000000, expense: 2100000, daysRemaining: 29);
      expect(overspent.budgetAlertStatus.level, BudgetAlertLevel.error);
      expect(overspent.budgetAlertStatus.label, 'Vượt mức');

      // Tight daily (< 35k/day)
      final tight = buildSummary(limit: 2000000, expense: 1200000, daysRemaining: 29);
      expect(tight.budgetAlertStatus.level, BudgetAlertLevel.warning);
      expect(tight.budgetAlertStatus.label, 'Thắt chặt chi');

      // >= 85% monthly budget used
      final nearCap = buildSummary(limit: 2000000, expense: 1750000, daysRemaining: 5);
      expect(nearCap.budgetAlertStatus.level, BudgetAlertLevel.warning);
      expect(nearCap.budgetAlertStatus.label, 'Sắp chạm trần');

      // Healthy
      final safe = buildSummary(limit: 2040000, expense: 0, daysRemaining: 29);
      expect(safe.budgetAlertStatus.level, BudgetAlertLevel.safe);
      expect(safe.budgetAlertStatus.label, 'An toàn');
    });

    test('Option A uses previous month salary (paid 15th) for current month cashflow budget', () {
      final novCycle = WorkCycle(
        id: 'cycle-nov',
        name: 'Tháng 11/2026',
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 30, 23, 59, 59),
        workMode: WorkMode.collaborator,
        targetDays: 10.0,
        baseSalary: 3000000,
        excessRule: ExcessRule.unitPrice,
        savingsRate: 0.20,
        createdAt: now,
        updatedAt: now,
      );
      final novLogs = [
        for (var d = 1; d <= 8; d++)
          AttendanceLog(
            id: 'nov-$d',
            cycleId: novCycle.id,
            workDate: '2026-11-${d.toString().padLeft(2, '0')}',
            dayValue: 1.0,
            sessionType: SessionType.full,
            verifyStatus: VerifyStatus.matched,
            createdAt: now,
            updatedAt: now,
          ),
      ];

      // 8 Nov workdays * 300k = 2.400.000 đ drives Dec cashflow (paid 15/12)
      final decSummary = BudgetCalculator.compute(
        cycle: cycle,
        logs: const [],
        transactions: const [],
        fixedRecords: const [],
        categoriesById: const {},
        now: DateTime(2026, 12, 3),
        salaryPayNextMonth: true,
        salaryPayday: 15,
        previousCycle: novCycle,
        previousLogs: novLogs,
      );
      expect(decSummary.projectedTotalIncome, 2400000);
      expect(decSummary.savingsTarget, 480000);
      expect(decSummary.dailyBudgetLimit, 1920000);
      expect(decSummary.salarySourceLabel, contains('T11'));
      expect(decSummary.salarySourceLabel, contains('15/12'));

      // Once Nov is settled at 2.500.000 đ, Dec budget reflects settled 2.500.000 đ
      final settledDec = BudgetCalculator.compute(
        cycle: cycle,
        logs: const [],
        transactions: const [],
        fixedRecords: const [],
        categoriesById: const {},
        now: DateTime(2026, 12, 15),
        salaryPayNextMonth: true,
        salaryPayday: 15,
        previousCycle: novCycle.copyWith(isSalarySettled: true, settledAmount: 2500000),
        previousLogs: novLogs,
      );
      expect(settledDec.projectedTotalIncome, 2500000);
      expect(settledDec.salarySourceLabel, 'Lương T11 đã chốt (15/12)');

      // Fresh install with no Nov logs falls back to base package (3.000.000 đ)
      final fallbackDec = BudgetCalculator.compute(
        cycle: cycle,
        logs: const [],
        transactions: const [],
        fixedRecords: const [],
        categoriesById: const {},
        now: DateTime(2026, 12, 3),
        salaryPayNextMonth: true,
        salaryPayday: 15,
      );
      expect(fallbackDec.projectedTotalIncome, 3000000);
    });

    test('preserves full deficit in dailyBudgetRemaining when fixed + savings exceed income', () {
      final novCycle = WorkCycle(
        id: 'cycle-nov-2',
        name: 'Tháng 11/2026',
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 30, 23, 59, 59),
        workMode: WorkMode.collaborator,
        targetDays: 10.0,
        baseSalary: 3000000,
        createdAt: now,
        updatedAt: now,
      );
      final novLogs = [
        AttendanceLog(
          id: 'n1',
          cycleId: novCycle.id,
          workDate: '2026-11-25',
          dayValue: 1.0,
          sessionType: SessionType.full,
          verifyStatus: VerifyStatus.matched,
          createdAt: now,
          updatedAt: now,
        ),
        AttendanceLog(
          id: 'n2',
          cycleId: novCycle.id,
          workDate: '2026-11-27',
          dayValue: 1.0,
          sessionType: SessionType.full,
          verifyStatus: VerifyStatus.matched,
          createdAt: now,
          updatedAt: now,
        ),
      ];
      final fixed = [
        const RecurringFixedRecord(
          id: 'fx1',
          cycleId: 'cycle-1',
          templateId: 't1',
          title: 'Tiền nhà, điện',
          amount: 2300000,
          categoryId: 'cat_fixed_rent',
          isPaid: true,
        ),
        const RecurringFixedRecord(
          id: 'fx2',
          cycleId: 'cycle-1',
          templateId: 't2',
          title: 'Sạc xe điện',
          amount: 150000,
          categoryId: 'cat_fixed_util',
          isPaid: true,
        ),
      ];
      final cats = {
        'cat_fixed_rent': const CategoryItem(
          id: 'cat_fixed_rent',
          name: 'Nhà trọ',
          groupType: CategoryGroup.fixed,
          iconKey: 'home',
        ),
        'cat_fixed_util': const CategoryItem(
          id: 'cat_fixed_util',
          name: 'Điện nước',
          groupType: CategoryGroup.fixed,
          iconKey: 'zap',
        ),
        'cat_daily_food': const CategoryItem(
          id: 'cat_daily_food',
          name: 'Ăn uống',
          groupType: CategoryGroup.dailyEssential,
          iconKey: 'utensils',
        ),
        'cat_sav_fund': const CategoryItem(
          id: 'cat_sav_fund',
          name: 'Quỹ tiết kiệm',
          groupType: CategoryGroup.savings,
          iconKey: 'piggy_bank',
        ),
      };
      final txs = [
        CashTransaction(
          id: 't-fx1',
          cycleId: cycle.id,
          categoryId: 'cat_fixed_rent',
          type: TransactionType.expense,
          amount: 2300000,
          title: 'Tiền nhà, điện',
          source: TransactionSource.fixedBill,
          occurredAt: now,
          createdAt: now,
          updatedAt: now,
        ),
        CashTransaction(
          id: 't-fx2',
          cycleId: cycle.id,
          categoryId: 'cat_fixed_util',
          type: TransactionType.expense,
          amount: 150000,
          title: 'Sạc xe điện',
          source: TransactionSource.fixedBill,
          occurredAt: now,
          createdAt: now,
          updatedAt: now,
        ),
        CashTransaction(
          id: 't-sav',
          cycleId: cycle.id,
          categoryId: 'cat_sav_fund',
          type: TransactionType.savingsTransfer,
          amount: 500000,
          title: 'Quỹ tiết kiệm',
          occurredAt: now,
          createdAt: now,
          updatedAt: now,
        ),
        CashTransaction(
          id: 't-d1',
          cycleId: cycle.id,
          categoryId: 'cat_daily_food',
          type: TransactionType.expense,
          amount: 70000,
          title: 'Cơm trưa',
          occurredAt: now,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      // Income 600k - Fixed 2.45M - Savings 500k - Daily 70k = -2.420.000 đ
      final summary = BudgetCalculator.compute(
        cycle: cycle.copyWith(savingsRate: 0.05),
        logs: const [],
        transactions: txs,
        fixedRecords: fixed,
        categoriesById: cats,
        now: DateTime(2026, 12, 3),
        salaryPayNextMonth: true,
        salaryPayday: 15,
        previousCycle: novCycle,
        previousLogs: novLogs,
      );
      expect(summary.projectedTotalIncome, 600000);
      expect(summary.dailyBudgetLimit, 0);
      expect(summary.dailyBudgetRemaining, -2420000);
      expect(summary.remainingCashBalance, -2420000);
      expect(summary.budgetAlertStatus.level, BudgetAlertLevel.error);
      expect(summary.budgetAlertStatus.label, 'Vượt mức');
    });
  });
}
