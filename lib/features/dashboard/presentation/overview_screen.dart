import 'package:cham_cong/core/providers/app_providers.dart';
import 'package:cham_cong/core/services/app_update_service.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/utils/category_icons.dart';
import 'package:cham_cong/core/utils/formatters.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:cham_cong/features/attendance/domain/attendance_models.dart';
import 'package:cham_cong/features/attendance/presentation/attendance_sheet.dart';
import 'package:cham_cong/features/attendance/presentation/ctv_config_sheet.dart';
import 'package:cham_cong/features/cashflow/domain/cashflow_models.dart';
import 'package:cham_cong/features/cashflow/presentation/transaction_sheet.dart';
import 'package:cham_cong/features/cashflow/presentation/voice_transaction_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class OverviewScreen extends ConsumerWidget {
  final VoidCallback onGoToCashflow;
  final VoidCallback onGoToAttendance;

  const OverviewScreen({
    super.key,
    required this.onGoToCashflow,
    required this.onGoToAttendance,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final glass = context.glass;
    final cycle = ref.watch(currentCycleProvider).value;
    final selectedMonth = ref.watch(selectedMonthProvider);
    final logs = ref.watch(currentLogsProvider).value ?? [];
    final transactions = ref.watch(currentTransactionsProvider).value ?? [];
    final categories = ref.watch(categoriesProvider).value ?? [];
    final settings = ref.watch(appSettingsProvider).value;
    final summary = ref.watch(cashflowSummaryProvider);
    final availableUpdate = ref.watch(availableUpdateProvider);

    if (cycle == null || summary == null || settings == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final catMap = {for (final c in categories) c.id: c};
    final monthPrefix =
        '${cycle.startDate.year.toString().padLeft(4, '0')}-${cycle.startDate.month.toString().padLeft(2, '0')}-';
    final seenDates = <String>{};
    var workedDays = 0.0;
    for (final l in logs) {
      if (!l.workDate.startsWith(monthPrefix)) continue;
      if (!seenDates.add(l.workDate)) continue;
      if (l.isWorked) workedDays += l.dayValue;
    }
    final workProgress = cycle.targetDays <= 0
        ? 0.0
        : (workedDays / cycle.targetDays).clamp(0.0, 1.0);
    final remainingDays = (cycle.targetDays - workedDays).clamp(0.0, 999.0);
    final now = DateTime.now();
    final isCurrentMonth =
        selectedMonth.year == now.year && selectedMonth.month == now.month;
    final quickDate = isCurrentMonth
        ? now
        : DateTime(selectedMonth.year, selectedMonth.month, 1);
    final quickKey = AppFormatters.formatDateKey(quickDate);
    final todayLog = logs.where((l) => l.workDate == quickKey).firstOrNull;

    final alert = summary.budgetAlertStatus;
    final budgetTone = switch (alert.level) {
      BudgetAlertLevel.error => StatusTone.error,
      BudgetAlertLevel.warning => StatusTone.warning,
      BudgetAlertLevel.safe => StatusTone.success,
    };
    final budgetLabel = alert.label;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 108),
      children: [
        // Header with dynamic Timekeeping icon & month switcher
        Row(
          children: [
            const TimekeepingBrandIcon(size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cycle.workMode == WorkMode.collaborator
                        ? 'Timekeeping · CTV'
                        : 'Timekeeping · Chính thức',
                    style: TextStyle(fontSize: 12, color: glass.muted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tổng quan',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w600,
                      color: glass.foreground,
                    ),
                  ),
                ],
              ),
            ),
            MonthSwitcherPill(
              month: selectedMonth,
              onPrevious: () => ref.read(selectedMonthProvider.notifier).shiftMonth(-1),
              onNext: () => ref.read(selectedMonthProvider.notifier).shiftMonth(1),
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (availableUpdate != null) ...[
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            onTap: () => showAppUpdateDialog(context, availableUpdate),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: glass.primaryLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(LucideIcons.download, size: 17, color: glass.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Có bản cập nhật mới ${availableUpdate.tagName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: glass.foreground,
                        ),
                      ),
                      Text(
                        'Chạm để tải & cập nhật trực tiếp, giữ nguyên dữ liệu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: glass.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(label: 'Cập nhật', tone: StatusTone.primary),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Card 1: Compact Attendance Progress (flattened, no nested borders)
        GlassCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
          onTap: onGoToAttendance,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      cycle.workMode == WorkMode.collaborator
                          ? 'Tiến độ công CTV · Lương ${AppFormatters.formatVnd(cycle.totalBasePackage)}'
                          : 'Tiến độ ngày công · ${AppFormatters.formatVnd(cycle.totalBasePackage)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: glass.muted,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cấu hình lương & định mức',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                    onPressed: () => showCtvConfigSheet(
                      context: context,
                      cycle: cycle,
                      settings: settings,
                    ),
                    icon: Icon(LucideIcons.pencil, size: 15, color: glass.primary),
                  ),
                  const SizedBox(width: 4),
                  StatusPill(
                    label: '${(workProgress * 100).round()}%',
                    tone: workProgress >= 1.0 ? StatusTone.success : StatusTone.primary,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    AppFormatters.formatWorkDays(workedDays),
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: glass.foreground,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '/ ${AppFormatters.formatWorkDays(cycle.targetDays)} ngày',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: glass.muted,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          'Tạm tính: ${AppFormatters.formatVnd(summary.estimatedWorkSalary)}',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: glass.foreground,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: workProgress,
                  minHeight: 5,
                  backgroundColor: glass.foreground.withValues(alpha: 0.08),
                  valueColor: AlwaysStoppedAnimation(
                    workProgress >= 1.0 ? glass.success : glass.primary,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                remainingDays > 0
                    ? 'Còn thiếu ${AppFormatters.formatWorkDays(remainingDays)} ngày công trong tháng'
                    : 'Đã đạt định mức công tháng này',
                style: TextStyle(fontSize: 12, color: glass.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Card 2: Daily Budget & Quick Actions (top-level GlassCard, zero nested card clutter)
        GlassCard(
          padding: const EdgeInsets.all(16),
          onTap: onGoToCashflow,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Còn được tiêu hàng ngày',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: glass.muted,
                      ),
                    ),
                  ),
                  StatusPill(label: budgetLabel, tone: budgetTone),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    AppFormatters.formatVnd(summary.suggestedPerDay, withUnit: false),
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: alert.level == BudgetAlertLevel.error
                          ? glass.error
                          : (alert.level == BudgetAlertLevel.warning
                              ? glass.warning
                              : glass.foreground),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'đ/ngày',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: glass.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                summary.dailyBudgetRemaining >= 0
                    ? 'Còn tiêu tháng này: ${AppFormatters.formatVnd(summary.dailyBudgetRemaining)} (÷ ${summary.daysRemaining} ngày)'
                    : 'Đã vượt hạn mức tiêu tháng: ${AppFormatters.formatVnd(summary.dailyBudgetRemaining.abs())}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: summary.dailyBudgetRemaining >= 0 ? glass.muted : glass.error,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (summary.salarySourceLabel.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  'Nguồn chi tiêu: ${summary.salarySourceLabel}',
                  style: TextStyle(fontSize: 12, color: glass.muted),
                ),
              ],
              const SizedBox(height: 10),
              Divider(height: 1, color: glass.border),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _MiniMetric(
                      label: 'Thu dự kiến',
                      value: AppFormatters.formatVnd(summary.projectedTotalIncome),
                    ),
                  ),
                  Expanded(
                    child: _MiniMetric(
                      label: 'Đã chi',
                      value: AppFormatters.formatVnd(summary.totalExpense),
                    ),
                  ),
                  Expanded(
                    child: _MiniMetric(
                      label: 'Giữ tiết kiệm',
                      value: AppFormatters.formatVnd(
                        summary.savingsTransferred > summary.savingsTarget
                            ? summary.savingsTransferred
                            : summary.savingsTarget,
                      ),
                      valueColor: glass.success,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: todayLog != null && todayLog.isWorked ? 'Sửa công' : 'Chấm công',
                      icon: LucideIcons.fingerprint,
                      variant: AppButtonVariant.primary,
                      expand: true,
                      minHeight: 42,
                      onPressed: () => showAttendanceSheet(
                        context: context,
                        ref: ref,
                        cycleId: cycle.id,
                        date: quickDate,
                        existing: todayLog,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton(
                      label: 'Ghi thu / chi',
                      icon: LucideIcons.plus,
                      variant: AppButtonVariant.outline,
                      expand: true,
                      minHeight: 42,
                      onPressed: () => showTransactionSheet(
                        context: context,
                        cycleId: cycle.id,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Card 3: 3 Financial Buckets Card (clear shortfall display & slimmer 5px bars)
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Phân bổ dòng tiền tháng',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: glass.foreground,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: onGoToCashflow,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                      child: Text(
                        'Xem chi tiết',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: glass.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _BucketBar(
                title: 'Khoản cố định tháng',
                current: summary.fixedPaidTotal,
                target: summary.fixedPlannedTotal,
                barColor: glass.primary,
                subtitle: summary.fixedPlannedTotal == 0
                    ? 'Chưa khai báo khoản cố định'
                    : 'Còn phải đóng: ${AppFormatters.formatVnd((summary.fixedPlannedTotal - summary.fixedPaidTotal).clamp(0, 999999999))}',
              ),
              const SizedBox(height: 12),
              _BucketBar(
                title: 'Chi tiêu hàng ngày',
                current: summary.dailyExpenseTotal,
                target: summary.dailyBudgetLimit,
                valueTextOverride: summary.dailyBudgetLimit <= 0 && summary.dailyBudgetRemaining < 0
                    ? 'Chi ${AppFormatters.formatVnd(summary.dailyExpenseTotal)} (Hạn mức âm)'
                    : null,
                barColor: summary.dailyBudgetRemaining < 0 ? glass.error : glass.primary,
                subtitle: summary.dailyBudgetRemaining >= 0
                    ? 'Còn lại ${AppFormatters.formatVnd(summary.dailyBudgetRemaining)} trong hạn mức'
                    : (summary.dailyBudgetLimit <= 0
                        ? 'Cố định & Tiết kiệm vượt thu tháng · Tổng vượt ${AppFormatters.formatVnd(summary.dailyBudgetRemaining.abs())}'
                        : 'Đã vượt ${AppFormatters.formatVnd(summary.dailyBudgetRemaining.abs())}'),
              ),
              const SizedBox(height: 12),
              _BucketBar(
                title: 'Quỹ tiết kiệm (${(cycle.savingsRate * 100).round()}%)',
                current: summary.savingsTransferred,
                target: summary.savingsTarget,
                barColor: glass.success,
                subtitle: summary.savingsTransferred >= summary.savingsTarget
                    ? 'Đã trích đủ mục tiêu chu kỳ này'
                    : 'Còn cần trích ${AppFormatters.formatVnd((summary.savingsTarget - summary.savingsTransferred).clamp(0, 999999999))}',
                highlightValue: summary.savingsTransferred >= summary.savingsTarget,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Recent Transactions Card
        GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Mua gì & chi gì gần đây',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: glass.foreground,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Ghi bằng giọng nói',
                          onPressed: () => showVoiceTransactionSheet(
                            context: context,
                            cycleId: cycle.id,
                          ),
                          icon: Icon(LucideIcons.mic, size: 16, color: glass.primary),
                        ),
                        GestureDetector(
                          onTap: onGoToCashflow,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                            child: Text(
                              'Tất cả',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: glass.muted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (transactions.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                  child: Center(
                    child: Text(
                      'Chưa có khoản thu chi nào trong chu kỳ này',
                      style: TextStyle(fontSize: 13, color: glass.muted),
                    ),
                  ),
                )
              else
                ...transactions.take(4).map((tx) {
                  final cat = catMap[tx.categoryId];
                  final isIncome = tx.type == TransactionType.income;
                  final isSavings = tx.type == TransactionType.savingsTransfer;
                  final iconBg = isIncome
                      ? glass.successBg
                      : (isSavings ? glass.primaryLight : glass.primaryLight);
                  final iconColor = isIncome ? glass.success : glass.primary;
                  final amountText = isIncome
                      ? AppFormatters.formatVnd(tx.amount, showPlus: true)
                      : (isSavings
                          ? AppFormatters.formatVnd(tx.amount)
                          : '-${AppFormatters.formatVnd(tx.amount)}');

                  return SwipeToDeleteTile(
                    itemKey: ValueKey('ov_tx_${tx.id}'),
                    itemTitle: tx.title,
                    confirmMessage:
                        'Khoản "${tx.title}" (${AppFormatters.formatVnd(tx.amount)}) sẽ bị xoá khỏi tháng này.',
                    onDelete: () =>
                        ref.read(cashflowRepositoryProvider).deleteTransaction(tx.id),
                    child: InkWell(
                      onTap: () => showTransactionSheet(
                        context: context,
                        cycleId: cycle.id,
                        existing: tx,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: iconBg,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                categoryIconFromKey(cat?.iconKey ?? 'receipt'),
                                size: 18,
                                color: iconColor,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tx.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: glass.foreground,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${cat?.name ?? 'Khác'} · ${AppFormatters.formatDayMonth(tx.occurredAt)} ${AppFormatters.formatTimeHm(tx.occurredAt)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: glass.muted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              amountText,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isIncome
                                    ? glass.success
                                    : (isSavings ? glass.primary : glass.foreground),
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _MiniMetric({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: glass.muted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: valueColor ?? glass.foreground,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _BucketBar extends StatelessWidget {
  final String title;
  final int current;
  final int target;
  final String? valueTextOverride;
  final Color barColor;
  final String subtitle;
  final bool highlightValue;

  const _BucketBar({
    required this.title,
    required this.current,
    required this.target,
    this.valueTextOverride,
    required this.barColor,
    required this.subtitle,
    this.highlightValue = false,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final ratio = target <= 0 ? (current > 0 ? 1.0 : 0.0) : (current / target).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: glass.foreground,
                ),
              ),
            ),
            Text(
              valueTextOverride ??
                  '${AppFormatters.formatVnd(current, withUnit: false)} / ${AppFormatters.formatVnd(target)}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: highlightValue ? glass.success : glass.foreground,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 5,
            backgroundColor: glass.foreground.withValues(alpha: 0.08),
            valueColor: AlwaysStoppedAnimation(barColor),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: glass.muted),
        ),
      ],
    );
  }
}
