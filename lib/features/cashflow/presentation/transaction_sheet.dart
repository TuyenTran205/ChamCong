import 'package:cham_cong/core/providers/app_providers.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/utils/category_icons.dart';
import 'package:cham_cong/core/utils/formatters.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:cham_cong/features/cashflow/domain/cashflow_models.dart';
import 'package:cham_cong/features/cashflow/presentation/voice_transaction_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Future<void> showTransactionSheet({
  required BuildContext context,
  required String cycleId,
  CashTransaction? existing,
  TransactionType initialType = TransactionType.expense,
  int? initialAmount,
  String? initialTitle,
  String? initialCategoryId,
  bool? initialIsWorkRelated,
}) {
  return showGlassSheet<void>(
    context: context,
    title: existing == null ? 'Ghi thu / chi mới' : 'Chỉnh sửa giao dịch',
    builder: (ctx) => _TransactionSheetBody(
      cycleId: cycleId,
      existing: existing,
      initialType: existing?.type ?? initialType,
      initialAmount: initialAmount,
      initialTitle: initialTitle,
      initialCategoryId: initialCategoryId,
      initialIsWorkRelated: initialIsWorkRelated,
    ),
  );
}

class _TransactionSheetBody extends ConsumerStatefulWidget {
  final String cycleId;
  final CashTransaction? existing;
  final TransactionType initialType;
  final int? initialAmount;
  final String? initialTitle;
  final String? initialCategoryId;
  final bool? initialIsWorkRelated;

  const _TransactionSheetBody({
    required this.cycleId,
    this.existing,
    required this.initialType,
    this.initialAmount,
    this.initialTitle,
    this.initialCategoryId,
    this.initialIsWorkRelated,
  });

  @override
  ConsumerState<_TransactionSheetBody> createState() => _TransactionSheetBodyState();
}

class _TransactionSheetBodyState extends ConsumerState<_TransactionSheetBody> {
  late TransactionType _type;
  String? _selectedCategoryId;
  late TextEditingController _amountCtrl;
  late TextEditingController _titleCtrl;
  late TextEditingController _noteCtrl;
  late bool _isWorkRelated;
  bool _saving = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _type = ex?.type ?? widget.initialType;
    _selectedCategoryId = ex?.categoryId ?? widget.initialCategoryId;
    final startAmount = ex?.amount ?? widget.initialAmount;
    _amountCtrl = TextEditingController(
      text: startAmount != null ? AppFormatters.formatDigitsInput(startAmount) : '',
    );
    _titleCtrl = TextEditingController(text: ex?.title ?? widget.initialTitle ?? '');
    _noteCtrl = TextEditingController(text: ex?.note ?? '');
    _isWorkRelated = ex?.isWorkRelated ?? widget.initialIsWorkRelated ?? false;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _titleCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  List<CategoryItem> _filterCategories(List<CategoryItem> all) {
    switch (_type) {
      case TransactionType.income:
        return all.where((c) => c.groupType == CategoryGroup.income).toList();
      case TransactionType.savingsTransfer:
        return all.where((c) => c.groupType == CategoryGroup.savings).toList();
      case TransactionType.expense:
        return all
            .where((c) =>
                c.groupType == CategoryGroup.dailyEssential ||
                c.groupType == CategoryGroup.dailyFlexible ||
                c.groupType == CategoryGroup.fixed)
            .toList();
    }
  }

  void _addQuickAmount(int delta) {
    final current = AppFormatters.parseVndDigits(_amountCtrl.text) ?? 0;
    _amountCtrl.text = AppFormatters.formatDigitsInput(current + delta);
  }

  Future<void> _save(List<CategoryItem> filteredCats) async {
    final rawAmount = AppFormatters.parseVndDigits(_amountCtrl.text);
    if (rawAmount == null || rawAmount <= 0) {
      setState(() => _errorMsg = 'Nhập số tiền lớn hơn 0 đ.');
      return;
    }
    final catId = (_selectedCategoryId != null &&
            filteredCats.any((c) => c.id == _selectedCategoryId))
        ? _selectedCategoryId!
        : (filteredCats.isNotEmpty ? filteredCats.first.id : 'cat_flex_other');

    final defaultTitle = filteredCats
        .firstWhere(
          (c) => c.id == catId,
          orElse: () => const CategoryItem(
            id: 'cat_flex_other',
            name: 'Giao dịch',
            groupType: CategoryGroup.dailyFlexible,
            iconKey: 'receipt',
          ),
        )
        .name;
    final title = _titleCtrl.text.trim().isEmpty ? defaultTitle : _titleCtrl.text.trim();

    setState(() {
      _saving = true;
      _errorMsg = null;
    });

    final repo = ref.read(cashflowRepositoryProvider);
    final ex = widget.existing;
    if (ex == null) {
      await repo.addTransaction(
        cycleId: widget.cycleId,
        categoryId: catId,
        type: _type,
        amount: rawAmount,
        title: title,
        note: _noteCtrl.text.trim(),
        isWorkRelated: _type == TransactionType.expense ? _isWorkRelated : false,
      );
    } else {
      await repo.updateTransaction(
        CashTransaction(
          id: ex.id,
          cycleId: ex.cycleId,
          categoryId: catId,
          type: _type,
          amount: rawAmount,
          title: title,
          note: _noteCtrl.text.trim(),
          occurredAt: ex.occurredAt,
          isWorkRelated: _type == TransactionType.expense ? _isWorkRelated : false,
          source: ex.source,
          createdAt: ex.createdAt,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ex = widget.existing;
    if (ex == null || _saving) return;
    setState(() => _saving = true);
    await ref.read(cashflowRepositoryProvider).deleteTransaction(ex.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final allCats = ref.watch(categoriesProvider).value ?? [];
    final filteredCats = _filterCategories(allCats);

    final activeCatId = (_selectedCategoryId != null &&
            filteredCats.any((c) => c.id == _selectedCategoryId))
        ? _selectedCategoryId!
        : (filteredCats.isNotEmpty ? filteredCats.first.id : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.existing == null) ...[
          AppButton(
            label: 'Nhập nhanh bằng giọng nói',
            icon: LucideIcons.mic,
            variant: AppButtonVariant.outline,
            expand: true,
            minHeight: 40,
            onPressed: () {
              Navigator.of(context).pop();
              showVoiceTransactionSheet(context: context, cycleId: widget.cycleId);
            },
          ),
          const SizedBox(height: 12),
        ],
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: glass.neutralBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              _TypeSegment(
                label: 'Chi tiêu',
                selected: _type == TransactionType.expense,
                onTap: () => setState(() => _type = TransactionType.expense),
              ),
              _TypeSegment(
                label: 'Thu nhập',
                selected: _type == TransactionType.income,
                onTap: () => setState(() => _type = TransactionType.income),
              ),
              _TypeSegment(
                label: 'Tiết kiệm',
                selected: _type == TransactionType.savingsTransfer,
                onTap: () => setState(() => _type = TransactionType.savingsTransfer),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _amountCtrl,
          keyboardType: TextInputType.number,
          inputFormatters: [ThousandsSeparatorInputFormatter()],
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: glass.foreground,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          decoration: glassInputDecoration(
            context,
            label: 'Số tiền',
            hint: 'Ví dụ: 45.000',
            suffixText: 'đ',
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (lbl, val) in [
              ('+30k', 30000),
              ('+50k', 50000),
              ('+100k', 100000),
              ('+500k', 500000),
            ])
              ActionChip(
                label: Text(lbl, style: TextStyle(fontSize: 12, color: glass.foreground)),
                backgroundColor: glass.neutralBg,
                side: BorderSide.none,
                onPressed: () => _addQuickAmount(val),
              ),
          ],
        ),
        if (_errorMsg != null) ...[
          const SizedBox(height: 6),
          Text(_errorMsg!, style: TextStyle(fontSize: 12, color: glass.error)),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _titleCtrl,
          decoration: glassInputDecoration(
            context,
            label: _type == TransactionType.income ? 'Nguồn thu' : 'Mua gì / Chi gì',
            hint: _type == TransactionType.income
                ? 'Ví dụ: Bán đồ cũ, thưởng...'
                : 'Ví dụ: Cơm trưa, đổ xăng, tai nghe...',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _noteCtrl,
          decoration: glassInputDecoration(
            context,
            label: 'Ghi chú (không bắt buộc)',
            hint: 'Thêm chi tiết nếu cần',
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Danh mục',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: glass.muted),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: filteredCats.map((cat) {
            final isSel = cat.id == activeCatId;
            return Material(
              color: isSel ? glass.primary : glass.neutralBg,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() => _selectedCategoryId = cat.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        categoryIconFromKey(cat.iconKey),
                        size: 14,
                        color: isSel ? glass.primaryForeground : glass.foreground,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        cat.name,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: isSel ? glass.primaryForeground : glass.foreground,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        if (_type == TransactionType.expense) ...[
          const SizedBox(height: 10),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Gắn tag: Chi phí đi làm',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: glass.foreground),
            ),
            subtitle: Text(
              'Giúp thống kê xăng xe, cơm trưa hôm lên công ty',
              style: TextStyle(fontSize: 12, color: glass.muted),
            ),
            value: _isWorkRelated,
            activeTrackColor: glass.primary,
            onChanged: (v) => setState(() => _isWorkRelated = v),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            if (widget.existing != null) ...[
              AppButton(
                label: 'Xoá',
                icon: LucideIcons.trash2,
                variant: AppButtonVariant.danger,
                onPressed: _saving ? null : _delete,
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: AppButton(
                label: _saving ? 'Đang lưu...' : (widget.existing == null ? 'Lưu giao dịch' : 'Cập nhật'),
                icon: LucideIcons.check,
                variant: AppButtonVariant.primary,
                expand: true,
                onPressed: _saving ? null : () => _save(filteredCats),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TypeSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TypeSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? glass.glassSurface : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? glass.foreground : glass.muted,
            ),
          ),
        ),
      ),
    );
  }
}
