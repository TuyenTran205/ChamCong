import 'package:cham_cong/core/providers/app_providers.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/utils/formatters.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:cham_cong/features/attendance/domain/attendance_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Future<void> showAttendanceSheet({
  required BuildContext context,
  required WidgetRef ref,
  required String cycleId,
  required DateTime date,
  AttendanceLog? existing,
}) {
  return showGlassSheet<void>(
    context: context,
    title: 'Chấm công · ${AppFormatters.weekdayShortVi(date)}, ${AppFormatters.formatDayMonth(date)}',
    builder: (ctx) => _AttendanceSheetBody(
      cycleId: cycleId,
      date: date,
      existing: existing,
    ),
  );
}

class _AttendanceSheetBody extends ConsumerStatefulWidget {
  final String cycleId;
  final DateTime date;
  final AttendanceLog? existing;

  const _AttendanceSheetBody({
    required this.cycleId,
    required this.date,
    this.existing,
  });

  @override
  ConsumerState<_AttendanceSheetBody> createState() => _AttendanceSheetBodyState();
}

class _AttendanceSheetBodyState extends ConsumerState<_AttendanceSheetBody> {
  late SessionType _sessionType;
  late VerifyStatus _verifyStatus;
  late double _plannedValue;
  late TextEditingController _checkInCtrl;
  late TextEditingController _checkOutCtrl;
  late TextEditingController _noteCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _sessionType = ex?.sessionType ?? SessionType.full;
    _verifyStatus = ex?.verifyStatus ?? VerifyStatus.pendingHr;
    _plannedValue = ex?.dayValue ?? 1.0;
    final nowTime = AppFormatters.formatTimeHm(DateTime.now());
    _checkInCtrl = TextEditingController(
      text: ex?.checkInTime ?? (_sessionType == SessionType.planned ? '' : nowTime),
    );
    _checkOutCtrl = TextEditingController(text: ex?.checkOutTime ?? '');
    _noteCtrl = TextEditingController(text: ex?.note ?? '');
  }

  @override
  void dispose() {
    _checkInCtrl.dispose();
    _checkOutCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  double get _effectiveDayValue {
    switch (_sessionType) {
      case SessionType.full:
        return 1.0;
      case SessionType.morning:
      case SessionType.afternoon:
        return 0.5;
      case SessionType.planned:
        return _plannedValue;
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final repo = ref.read(attendanceRepositoryProvider);
    final effectiveStatus = _sessionType == SessionType.planned
        ? VerifyStatus.planned
        : (_verifyStatus == VerifyStatus.planned ? VerifyStatus.pendingHr : _verifyStatus);

    await repo.upsertAttendanceLog(
      cycleId: widget.cycleId,
      workDate: AppFormatters.formatDateKey(widget.date),
      dayValue: _effectiveDayValue,
      sessionType: _sessionType,
      checkInTime: _checkInCtrl.text.trim().isEmpty ? null : _checkInCtrl.text.trim(),
      checkOutTime: _checkOutCtrl.text.trim().isEmpty ? null : _checkOutCtrl.text.trim(),
      verifyStatus: effectiveStatus,
      note: _noteCtrl.text.trim(),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ex = widget.existing;
    if (ex == null || _saving) return;
    setState(() => _saving = true);
    await ref.read(attendanceRepositoryProvider).deleteAttendanceLog(ex.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Loại buổi làm (đối soát vân tay)',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: glass.muted),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _SessionChip(
              label: '1.0 Cả ngày',
              selected: _sessionType == SessionType.full,
              onTap: () => setState(() {
                _sessionType = SessionType.full;
                if (_verifyStatus == VerifyStatus.planned) _verifyStatus = VerifyStatus.pendingHr;
              }),
            ),
            _SessionChip(
              label: '0.5 Sáng',
              selected: _sessionType == SessionType.morning,
              onTap: () => setState(() {
                _sessionType = SessionType.morning;
                if (_verifyStatus == VerifyStatus.planned) _verifyStatus = VerifyStatus.pendingHr;
              }),
            ),
            _SessionChip(
              label: '0.5 Chiều',
              selected: _sessionType == SessionType.afternoon,
              onTap: () => setState(() {
                _sessionType = SessionType.afternoon;
                if (_verifyStatus == VerifyStatus.planned) _verifyStatus = VerifyStatus.pendingHr;
              }),
            ),
            _SessionChip(
              label: 'Dự kiến',
              selected: _sessionType == SessionType.planned,
              onTap: () => setState(() {
                _sessionType = SessionType.planned;
                _verifyStatus = VerifyStatus.planned;
              }),
            ),
          ],
        ),
        if (_sessionType == SessionType.planned) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Text('Số công dự kiến:', style: TextStyle(fontSize: 13, color: glass.muted)),
              const SizedBox(width: 10),
              _SessionChip(
                label: '0.5 ngày',
                selected: _plannedValue == 0.5,
                onTap: () => setState(() => _plannedValue = 0.5),
              ),
              const SizedBox(width: 8),
              _SessionChip(
                label: '1.0 ngày',
                selected: _plannedValue == 1.0,
                onTap: () => setState(() => _plannedValue = 1.0),
              ),
            ],
          ),
        ] else ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _checkInCtrl,
                  decoration: glassInputDecoration(
                    context,
                    label: 'Giờ bấm vào',
                    hint: '08:30',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _checkOutCtrl,
                  decoration: glassInputDecoration(
                    context,
                    label: 'Giờ bấm ra',
                    hint: '17:30',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Trạng thái đối soát HR',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: glass.muted),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SessionChip(
                label: 'Chờ đối soát',
                selected: _verifyStatus == VerifyStatus.pendingHr,
                onTap: () => setState(() => _verifyStatus = VerifyStatus.pendingHr),
              ),
              _SessionChip(
                label: 'Đã khớp HR',
                selected: _verifyStatus == VerifyStatus.matched,
                onTap: () => setState(() => _verifyStatus = VerifyStatus.matched),
              ),
              _SessionChip(
                label: 'Lệch bảng công',
                selected: _verifyStatus == VerifyStatus.mismatch,
                onTap: () => setState(() => _verifyStatus = VerifyStatus.mismatch),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        TextField(
          controller: _noteCtrl,
          maxLines: 2,
          decoration: glassInputDecoration(
            context,
            label: 'Ghi chú công việc',
            hint: 'Ví dụ: Họp tuần, xử lý module thanh toán...',
          ),
        ),
        const SizedBox(height: 18),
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
                label: _saving ? 'Đang lưu...' : 'Lưu chấm công',
                icon: LucideIcons.fingerprint,
                variant: AppButtonVariant.primary,
                expand: true,
                onPressed: _saving ? null : _save,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SessionChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SessionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return Material(
      color: selected ? glass.primary : glass.neutralBg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: selected ? glass.primaryForeground : glass.foreground,
            ),
          ),
        ),
      ),
    );
  }
}
