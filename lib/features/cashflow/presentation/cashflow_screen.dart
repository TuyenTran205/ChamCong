import 'package:cham_cong/core/providers/app_providers.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/utils/category_icons.dart';
import 'package:cham_cong/core/utils/formatters.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:cham_cong/features/cashflow/domain/cashflow_models.dart';
import 'package:cham_cong/features/cashflow/presentation/cashflow_charts.dart';
import 'package:cham_cong/features/cashflow/presentation/transaction_sheet.dart';
import 'package:cham_cong/features/cashflow/presentation/voice_transaction_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum _CashflowFilter { all, fixed, daily, workTag, savings, income }

class CashflowScreen extends ConsumerStatefulWidget {
  const CashflowScreen({super.key});

  @override
  ConsumerState<CashflowScreen> createState() => _CashflowScreenState();
}

class _CashflowScreenState extends ConsumerState<CashflowScreen> {
  _CashflowFilter _filter = _CashflowFilter.all;

  Future<void> _showFixedModal(
    String cycleId,
    List<CategoryItem> allCats, {
    RecurringFixedRecord? existing,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final amountCtrl = TextEditingController(
      text: existing != null ? AppFormatters.formatDigitsInput(existing.amount) : '',
    );
    final fixedCats = allCats.where((c) => c.groupType == CategoryGroup.fixed).toList();
    var selectedCatId = existing?.categoryId ??
        (fixedCats.isNotEmpty ? fixedCats.first.id : 'cat_fixed_other');

    await showGlassSheet<void>(
      context: context,
      title: existing == null
          ? 'Thêm khoản cố định hàng tháng'
          : 'Sửa khoản cố định tháng',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final glass = ctx.glass;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: glassInputDecoration(
                  ctx,
                  label: 'Tên khoản cố định',
                  hint: 'Ví dụ: Tiền nhà, Điện nước, Gửi xe...',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsSeparatorInputFormatter()],
                decoration: glassInputDecoration(
                  ctx,
                  label: 'Số tiền dự kiến (đ)',
                  hint: 'Ví dụ: 150.000',
                  suffixText: 'đ',
                ),
              ),
              if (fixedCats.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: fixedCats.map((c) {
                    final sel = c.id == selectedCatId;
                    return ChoiceChip(
                      label: Text(c.name, style: const TextStyle(fontSize: 12)),
                      selected: sel,
                      selectedColor: glass.primary,
                      labelStyle: TextStyle(
                        color: sel ? glass.primaryForeground : glass.foreground,
                      ),
                      onSelected: (_) => setModalState(() => selectedCatId = c.id),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  if (existing != null) ...[
                    AppButton(
                      label: 'Xoá',
                      icon: LucideIcons.trash2,
                      variant: AppButtonVariant.danger,
                      onPressed: () async {
                        final ok = await showGlassConfirmDelete(
                          context: ctx,
                          title: 'Xoá "${existing.title}"?',
                          message:
                              'Khoản cố định này sẽ bị xoá khỏi chu kỳ hiện tại và các tháng tiếp theo.',
                        );
                        if (!ok) return;
                        await ref
                            .read(cashflowRepositoryProvider)
                            .deleteRecurringFixedRecord(existing.id);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: AppButton(
                      label: existing == null ? 'Thêm khoản cố định' : 'Lưu thay đổi',
                      icon: existing == null ? LucideIcons.plus : LucideIcons.check,
                      variant: AppButtonVariant.primary,
                      expand: true,
                      onPressed: () async {
                        final title = titleCtrl.text.trim();
                        final amount = AppFormatters.parseVndDigits(amountCtrl.text) ?? 0;
                        if (title.isEmpty || amount <= 0) return;
                        final repo = ref.read(cashflowRepositoryProvider);
                        if (existing == null) {
                          await repo.addRecurringFixedTemplate(
                            cycleId: cycleId,
                            title: title,
                            amount: amount,
                            categoryId: selectedCatId,
                          );
                        } else {
                          await repo.updateRecurringFixedRecord(
                            record: existing,
                            title: title,
                            amount: amount,
                            categoryId: selectedCatId,
                          );
                        }
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final cycle = ref.watch(currentCycleProvider).value;
    final selectedMonth = ref.watch(selectedMonthProvider);
    final transactions = ref.watch(currentTransactionsProvider).value ?? [];
    final fixedRecords = ref.watch(currentFixedRecordsProvider).value ?? [];
    final categories = ref.watch(categoriesProvider).value ?? [];
    final summary = ref.watch(cashflowSummaryProvider);
    final trends = ref.watch(monthlyTrendsProvider).value ?? const [];

    if (cycle == null || summary == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final catMap = {for (final c in categories) c.id: c};
    final filtered = _filterTransactions(transactions, catMap, _filter);
    const previewLimit = 5;
    final previewItems = filtered.take(previewLimit).toList();

    final paidFixedCount = fixedRecords.where((r) => r.isPaid).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 108),
      children: [
        // Header + Month Switcher + Voice + Add
        Row(
          children: [
            Expanded(
              child: Text(
                'Dòng tiền',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: glass.foreground,
                ),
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
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Ghi bằng giọng nói',
                icon: LucideIcons.mic,
                variant: AppButtonVariant.outline,
                expand: true,
                minHeight: 40,
                onPressed: () => showVoiceTransactionSheet(
                  context: context,
                  cycleId: cycle.id,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppButton(
                label: 'Thêm thu / chi',
                icon: LucideIcons.plus,
                variant: AppButtonVariant.primary,
                expand: true,
                minHeight: 40,
                onPressed: () => showTransactionSheet(
                  context: context,
                  cycleId: cycle.id,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Compact 3-Column Summary Strip (saves vertical space so Fixed Bills & Ledger stay visible)
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _CashflowCompactMetric(
                      label: 'Tổng Thu',
                      value: AppFormatters.formatVnd(summary.projectedTotalIncome),
                    ),
                  ),
                  Container(width: 1, height: 30, color: glass.border),
                  Expanded(
                    child: _CashflowCompactMetric(
                      label: 'Tổng Chi',
                      value: AppFormatters.formatVnd(summary.totalExpense),
                    ),
                  ),
                  Container(width: 1, height: 30, color: glass.border),
                  Expanded(
                    child: _CashflowCompactMetric(
                      label: 'Còn lại',
                      value: AppFormatters.formatVnd(summary.remainingCashBalance),
                      valueColor: summary.remainingCashBalance >= 0 ? glass.success : glass.error,
                    ),
                  ),
                ],
              ),
              if (summary.salarySourceLabel.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  summary.salarySourceLabel,
                  style: TextStyle(fontSize: 12, color: glass.muted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Recurring Fixed Monthly Bills Card (placed right at top so it's never buried)
        GlassCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Khoản cố định tháng',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: glass.foreground,
                          ),
                        ),
                        Text(
                          '$paidFixedCount / ${fixedRecords.length} đã đóng · Vuốt trái để xoá',
                          style: TextStyle(fontSize: 12, color: glass.muted),
                        ),
                      ],
                    ),
                  ),
                  AppButton(
                    label: 'Thêm',
                    icon: LucideIcons.plus,
                    variant: AppButtonVariant.outline,
                    minHeight: 34,
                    onPressed: () => _showFixedModal(cycle.id, categories),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (fixedRecords.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Center(
                    child: Text(
                      'Chưa có khoản cố định hàng tháng nào',
                      style: TextStyle(fontSize: 13, color: glass.muted),
                    ),
                  ),
                )
              else
                ...fixedRecords.map((rec) {
                  return SwipeToDeleteTile(
                    itemKey: ValueKey('fixed_${rec.id}'),
                    itemTitle: rec.title,
                    confirmMessage:
                        'Khoản cố định "${rec.title}" (${AppFormatters.formatVnd(rec.amount)}) sẽ bị xoá.',
                    onDelete: () => ref
                        .read(cashflowRepositoryProvider)
                        .deleteRecurringFixedRecord(rec.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => ref
                                  .read(cashflowRepositoryProvider)
                                  .toggleFixedRecordPaid(rec, !rec.isPaid),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        color: rec.isPaid ? glass.primary : Colors.transparent,
                                        borderRadius: BorderRadius.circular(6),
                                        border: rec.isPaid
                                            ? null
                                            : Border.all(color: glass.borderStrong, width: 1.5),
                                      ),
                                      child: rec.isPaid
                                          ? Icon(LucideIcons.check,
                                              size: 13, color: glass.primaryForeground)
                                          : null,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        rec.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight:
                                              rec.isPaid ? FontWeight.w400 : FontWeight.w500,
                                          color: rec.isPaid ? glass.muted : glass.foreground,
                                          decoration:
                                              rec.isPaid ? TextDecoration.lineThrough : null,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      AppFormatters.formatVnd(rec.amount),
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: rec.isPaid ? glass.muted : glass.warning,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Sửa khoản cố định',
                            onPressed: () => _showFixedModal(
                              cycle.id,
                              categories,
                              existing: rec,
                            ),
                            icon: Icon(LucideIcons.pencil, size: 15, color: glass.muted),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Transactions Ledger Card (shows up to 5 latest + button to open full searchable sheet)
        GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sổ thu – chi tháng',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: glass.foreground,
                            ),
                          ),
                          Text(
                            filtered.length > previewLimit
                                ? 'Hiện $previewLimit/${filtered.length} khoản mới nhất · Vuốt trái xoá'
                                : '${filtered.length} khoản · Vuốt trái xoá',
                            style: TextStyle(fontSize: 12, color: glass.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _openFullLedgerSheet(cycle.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: glass.primaryLight,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.search, size: 13, color: glass.primary),
                            const SizedBox(width: 5),
                            Text(
                              'Tất cả (${filtered.length})',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: glass.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _CashflowFilterStrip(
                selected: _filter,
                onSelected: (f) => setState(() => _filter = f),
              ),
              const SizedBox(height: 8),
              if (previewItems.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  child: Center(
                    child: Text(
                      'Không có giao dịch nào trong mục đang lọc',
                      style: TextStyle(fontSize: 13, color: glass.muted),
                    ),
                  ),
                )
              else
                ...previewItems.map(
                  (tx) => _CashflowTransactionTile(
                    tx: tx,
                    category: catMap[tx.categoryId],
                    cycleId: cycle.id,
                    onDelete: () =>
                        ref.read(cashflowRepositoryProvider).deleteTransaction(tx.id),
                  ),
                ),
              if (filtered.length > previewLimit) ...[
                Divider(height: 1, color: glass.border),
                InkWell(
                  onTap: () => _openFullLedgerSheet(cycle.id),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Xem toàn bộ ${filtered.length} khoản & Tìm kiếm',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: glass.primary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(LucideIcons.arrowRight, size: 15, color: glass.primary),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Analytics Charts below Daily Operational Sections
        ExpenseDonutChartCard(
          transactions: transactions,
          categoriesById: catMap,
        ),
        const SizedBox(height: 12),
        MonthlyTrendBarChartCard(points: trends),
      ],
    );
  }

  Future<void> _openFullLedgerSheet(String cycleId) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FullCashflowLedgerSheet(
        cycleId: cycleId,
        initialFilter: _filter,
      ),
    );
  }
}

List<CashTransaction> _filterTransactions(
  List<CashTransaction> transactions,
  Map<String, CategoryItem> catMap,
  _CashflowFilter filter, {
  String query = '',
}) {
  final q = query.trim().toLowerCase();
  return transactions.where((tx) {
    final cat = catMap[tx.categoryId];
    final matchesGroup = switch (filter) {
      _CashflowFilter.all => true,
      _CashflowFilter.fixed =>
        tx.source == TransactionSource.fixedBill || cat?.groupType == CategoryGroup.fixed,
      _CashflowFilter.daily =>
        tx.type == TransactionType.expense &&
            tx.source != TransactionSource.fixedBill &&
            cat?.groupType != CategoryGroup.fixed,
      _CashflowFilter.workTag => tx.isWorkRelated,
      _CashflowFilter.savings => tx.type == TransactionType.savingsTransfer,
      _CashflowFilter.income => tx.type == TransactionType.income,
    };
    if (!matchesGroup) return false;
    if (q.isEmpty) return true;
    final catName = (cat?.name ?? '').toLowerCase();
    return tx.title.toLowerCase().contains(q) ||
        tx.note.toLowerCase().contains(q) ||
        catName.contains(q);
  }).toList();
}

class _CashflowFilterStrip extends StatelessWidget {
  final _CashflowFilter selected;
  final ValueChanged<_CashflowFilter> onSelected;

  const _CashflowFilterStrip({
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final (f, label) in [
            (_CashflowFilter.all, 'Tất cả'),
            (_CashflowFilter.daily, 'Chi hàng ngày'),
            (_CashflowFilter.fixed, 'Cố định tháng'),
            (_CashflowFilter.workTag, 'Tag: Đi làm'),
            (_CashflowFilter.savings, 'Tiết kiệm'),
            (_CashflowFilter.income, 'Thu nhập'),
          ])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: selected == f ? glass.primary : glass.glassSurface,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => onSelected(f),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: selected == f
                          ? null
                          : Border.all(color: glass.borderStrong, width: 1),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: selected == f ? glass.primaryForeground : glass.foreground,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CashflowTransactionTile extends StatelessWidget {
  final CashTransaction tx;
  final CategoryItem? category;
  final String cycleId;
  final Future<void> Function() onDelete;

  const _CashflowTransactionTile({
    required this.tx,
    required this.category,
    required this.cycleId,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final isIncome = tx.type == TransactionType.income;
    final isSavings = tx.type == TransactionType.savingsTransfer;
    final amountText = isIncome
        ? AppFormatters.formatVnd(tx.amount, showPlus: true)
        : (isSavings
            ? AppFormatters.formatVnd(tx.amount)
            : '-${AppFormatters.formatVnd(tx.amount)}');

    return SwipeToDeleteTile(
      itemKey: ValueKey('tx_${tx.id}'),
      itemTitle: tx.title,
      confirmMessage:
          'Khoản "${tx.title}" (${AppFormatters.formatVnd(tx.amount)}) sẽ bị xoá khỏi tháng này.',
      onDelete: onDelete,
      child: InkWell(
        onTap: () => showTransactionSheet(
          context: context,
          cycleId: cycleId,
          existing: tx,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: (isIncome || isSavings) ? glass.successBg : glass.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  categoryIconFromKey(category?.iconKey ?? 'receipt'),
                  size: 17,
                  color: (isIncome || isSavings) ? glass.success : glass.primary,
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
                    const SizedBox(height: 1),
                    Text(
                      '${category?.name ?? 'Khác'} · ${AppFormatters.formatDayMonth(tx.occurredAt)}${tx.isWorkRelated ? ' · Đi làm' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: glass.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                amountText,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: (isIncome || isSavings) ? glass.success : glass.foreground,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FullCashflowLedgerSheet extends ConsumerStatefulWidget {
  final String cycleId;
  final _CashflowFilter initialFilter;

  const _FullCashflowLedgerSheet({
    required this.cycleId,
    required this.initialFilter,
  });

  @override
  ConsumerState<_FullCashflowLedgerSheet> createState() =>
      _FullCashflowLedgerSheetState();
}

class _FullCashflowLedgerSheetState
    extends ConsumerState<_FullCashflowLedgerSheet> {
  late _CashflowFilter _filter;
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final transactions = ref.watch(currentTransactionsProvider).value ?? [];
    final categories = ref.watch(categoriesProvider).value ?? [];
    final catMap = {for (final c in categories) c.id: c};
    final filtered = _filterTransactions(
      transactions,
      catMap,
      _filter,
      query: _searchCtrl.text,
    );

    return DraggableScrollableSheet(
      initialChildSize: 0.84,
      minChildSize: 0.52,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: glass.isDark
                ? const Color(0xFF14192D).withValues(alpha: 0.96)
                : Colors.white.withValues(alpha: 0.95),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(color: glass.glassBorder, width: 1),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: glass.borderStrong,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Toàn bộ sổ thu – chi tháng',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: glass.foreground,
                              ),
                            ),
                            Text(
                              '${filtered.length} khoản · Vuốt trái xoá · Chạm để sửa',
                              style: TextStyle(fontSize: 12, color: glass.muted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(LucideIcons.x, size: 20, color: glass.muted),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: glassInputDecoration(
                      context,
                      label: 'Tìm khoản thu chi',
                      hint: 'Nhập tên khoản, danh mục hoặc ghi chú...',
                    ).copyWith(
                      prefixIcon: Icon(LucideIcons.search, size: 16, color: glass.muted),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              onPressed: () => setState(() => _searchCtrl.clear()),
                              icon: Icon(LucideIcons.x, size: 15, color: glass.muted),
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _CashflowFilterStrip(
                  selected: _filter,
                  onSelected: (f) => setState(() => _filter = f),
                ),
                const SizedBox(height: 8),
                Divider(height: 1, color: glass.border),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            'Không tìm thấy khoản thu – chi phù hợp',
                            style: TextStyle(fontSize: 13, color: glass.muted),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.only(bottom: 24),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              Divider(height: 1, color: glass.border),
                          itemBuilder: (_, idx) {
                            final tx = filtered[idx];
                            return _CashflowTransactionTile(
                              tx: tx,
                              category: catMap[tx.categoryId],
                              cycleId: widget.cycleId,
                              onDelete: () => ref
                                  .read(cashflowRepositoryProvider)
                                  .deleteTransaction(tx.id),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CashflowCompactMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _CashflowCompactMetric({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: glass.muted)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: valueColor ?? glass.foreground,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
