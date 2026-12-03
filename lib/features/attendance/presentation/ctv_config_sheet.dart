import 'package:cham_cong/core/providers/app_providers.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/utils/formatters.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:cham_cong/features/attendance/domain/attendance_models.dart';
import 'package:cham_cong/features/settings/domain/settings_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Future<void> showCtvConfigSheet({
  required BuildContext context,
  required WorkCycle cycle,
  required AppSettings settings,
}) {
  return showGlassSheet<void>(
    context: context,
    title: 'Cấu hình lương & định mức công',
    builder: (ctx) => _CtvConfigSheetBody(cycle: cycle, settings: settings),
  );
}

class _CtvConfigSheetBody extends ConsumerStatefulWidget {
  final WorkCycle cycle;
  final AppSettings settings;

  const _CtvConfigSheetBody({required this.cycle, required this.settings});

  @override
  ConsumerState<_CtvConfigSheetBody> createState() => _CtvConfigSheetBodyState();
}

class _CtvConfigSheetBodyState extends ConsumerState<_CtvConfigSheetBody> {
  late WorkMode _workMode;
  late ExcessRule _excessRule;
  late TextEditingController _daysCtrl;
  late TextEditingController _salaryCtrl;
  late TextEditingController _allowanceCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _workMode = widget.cycle.workMode;
    _excessRule = widget.cycle.excessRule;
    _daysCtrl = TextEditingController(
      text: AppFormatters.formatWorkDays(widget.cycle.targetDays).replaceAll(',', '.'),
    );
    _salaryCtrl = TextEditingController(
      text: AppFormatters.formatDigitsInput(widget.cycle.baseSalary),
    );
    _allowanceCtrl = TextEditingController(
      text: AppFormatters.formatDigitsInput(widget.cycle.allowance),
    );
  }

  @override
  void dispose() {
    _daysCtrl.dispose();
    _salaryCtrl.dispose();
    _allowanceCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final targetDays = double.tryParse(_daysCtrl.text.replaceAll(',', '.').trim()) ?? 10.0;
    final baseSalary = AppFormatters.parseVndDigits(_salaryCtrl.text) ?? 3000000;
    final allowance = AppFormatters.parseVndDigits(_allowanceCtrl.text) ?? 0;

    setState(() => _saving = true);

    final updatedCycle = widget.cycle.copyWith(
      workMode: _workMode,
      targetDays: targetDays > 0 ? targetDays : 10.0,
      baseSalary: baseSalary > 0 ? baseSalary : 3000000,
      allowance: allowance >= 0 ? allowance : 0,
      excessRule: _excessRule,
    );

    await ref.read(attendanceRepositoryProvider).updateCycleConfig(updatedCycle);
    await ref.read(settingsRepositoryProvider).saveSettings(
          widget.settings.copyWith(
            defaultWorkMode: _workMode,
            defaultTargetDays: updatedCycle.targetDays,
            defaultBaseSalary: updatedCycle.baseSalary,
            defaultAllowance: updatedCycle.allowance,
            defaultExcessRule: _excessRule,
          ),
        );

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final days = double.tryParse(_daysCtrl.text.replaceAll(',', '.').trim()) ?? 10.0;
    final salary = (AppFormatters.parseVndDigits(_salaryCtrl.text) ?? 3000000) +
        (_workMode == WorkMode.official
            ? (AppFormatters.parseVndDigits(_allowanceCtrl.text) ?? 0)
            : 0);
    final unitPrice = days > 0 ? (salary / days).round() : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: glass.neutralBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              _SegmentBtn(
                label: 'CTV (Theo công)',
                selected: _workMode == WorkMode.collaborator,
                onTap: () => setState(() => _workMode = WorkMode.collaborator),
              ),
              _SegmentBtn(
                label: 'Chính thức',
                selected: _workMode == WorkMode.official,
                onTap: () => setState(() => _workMode = WorkMode.official),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _daysCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: glassInputDecoration(
                  context,
                  label: 'Số công / tháng',
                  hint: '10',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _salaryCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsSeparatorInputFormatter()],
                onChanged: (_) => setState(() {}),
                decoration: glassInputDecoration(
                  context,
                  label: 'Mức lương (đ)',
                  hint: '3.000.000',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (lbl, val) in [
              ('3 triệu', 3000000),
              ('4 triệu', 4000000),
              ('5 triệu', 5000000),
              ('8 triệu', 8000000),
              ('10 triệu', 10000000),
            ])
              ActionChip(
                label: Text(lbl, style: TextStyle(fontSize: 12, color: glass.foreground)),
                backgroundColor: glass.neutralBg,
                side: BorderSide.none,
                onPressed: () =>
                    setState(() => _salaryCtrl.text = AppFormatters.formatDigitsInput(val)),
              ),
          ],
        ),
        if (_workMode == WorkMode.official) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _allowanceCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsSeparatorInputFormatter()],
            onChanged: (_) => setState(() {}),
            decoration: glassInputDecoration(
              context,
              label: 'Phụ cấp hàng tháng (đ)',
              hint: '0',
            ),
          ),
        ],
        const SizedBox(height: 12),
        GlassCard(
          useBlur: false,
          isMuted: true,
          borderRadius: 12,
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Đơn giá 1 ngày công:', style: TextStyle(fontSize: 13, color: glass.muted)),
              Text(
                '${AppFormatters.formatVnd(unitPrice)}/ngày',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: glass.primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AppButton(
          label: _saving ? 'Đang lưu...' : 'Lưu mức lương mới',
          icon: LucideIcons.check,
          variant: AppButtonVariant.primary,
          expand: true,
          onPressed: _saving ? null : _save,
        ),
      ],
    );
  }
}

class _SegmentBtn extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentBtn({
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
