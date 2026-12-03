import 'package:cham_cong/core/providers/app_providers.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/utils/formatters.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:cham_cong/features/attendance/domain/attendance_models.dart';
import 'package:cham_cong/features/attendance/presentation/attendance_sheet.dart';
import 'package:cham_cong/features/attendance/presentation/ctv_config_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  DateTime _selectedDate = DateTime.now();

  void _shiftMonth(int delta) {
    ref.read(selectedMonthProvider.notifier).shiftMonth(delta);
    final nextMonth = ref.read(selectedMonthProvider);
    final now = DateTime.now();
    setState(() {
      if (nextMonth.year == now.year && nextMonth.month == now.month) {
        _selectedDate = now;
      } else {
        _selectedDate = DateTime(nextMonth.year, nextMonth.month, 1);
      }
    });
  }

  Future<void> _settleSalary(
    WorkCycle cycle,
    int estimatedSalary,
    bool payNextMonth,
    int payday,
  ) async {
    final ctrl = TextEditingController(
      text: AppFormatters.formatDigitsInput(estimatedSalary),
    );
    final nextMonth = DateTime(cycle.startDate.year, cycle.startDate.month + 1, 1);
    final nextLabel = 'Tháng ${nextMonth.month.toString().padLeft(2, '0')}/${nextMonth.year}';
    final explanation = payNextMonth
        ? 'Xác nhận lương thực nhận cho ${cycle.name}. Khoản thu này sẽ tự động cộng vào sổ Dòng tiền $nextLabel (ngày $payday).'
        : 'Xác nhận số tiền thực nhận từ công ty để cộng vào sổ Thu nhập ${cycle.name}.';

    final confirmed = await showGlassSheet<int>(
      context: context,
      title: 'Chốt nhận lương ${cycle.name}',
      builder: (ctx) {
        final glass = ctx.glass;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              explanation,
              style: TextStyle(fontSize: 13, color: glass.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorInputFormatter()],
              decoration: glassInputDecoration(
                ctx,
                label: 'Số tiền thực nhận (đ)',
                hint: '3.000.000',
                suffixText: 'đ',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Huỷ',
                    variant: AppButtonVariant.secondary,
                    expand: true,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: 'Xác nhận nhận tiền',
                    variant: AppButtonVariant.primary,
                    expand: true,
                    onPressed: () {
                      final amount = AppFormatters.parseVndDigits(ctrl.text) ?? estimatedSalary;
                      Navigator.of(ctx).pop(amount);
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );

    if (confirmed != null) {
      await ref.read(attendanceRepositoryProvider).markCycleSettled(cycle.id, confirmed);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              payNextMonth
                  ? 'Đã chốt lương ${cycle.name}: ${AppFormatters.formatVnd(confirmed)} (ghi thu vào $nextLabel)'
                  : 'Đã chốt nhận lương ${AppFormatters.formatVnd(confirmed)}',
            ),
          ),
        );
      }
    }
  }

  Future<void> _exportCsv(WorkCycle cycle) async {
    final csv = await ref.read(settingsRepositoryProvider).exportAttendanceCsv(cycle.id);
    await SharePlus.instance.share(
      ShareParams(
        text: csv,
        subject: 'Bang_cong_doi_soat_${cycle.name}.csv',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final cycle = ref.watch(currentCycleProvider).value;
    final visibleMonth = ref.watch(selectedMonthProvider);
    final logs = ref.watch(currentLogsProvider).value ?? [];
    final settings = ref.watch(appSettingsProvider).value;
    final summary = ref.watch(cashflowSummaryProvider);

    if (cycle == null || summary == null || settings == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final activeDate = (_selectedDate.year == visibleMonth.year &&
            _selectedDate.month == visibleMonth.month)
        ? _selectedDate
        : DateTime(visibleMonth.year, visibleMonth.month, 1);

    final monthPrefix =
        '${visibleMonth.year.toString().padLeft(4, '0')}-${visibleMonth.month.toString().padLeft(2, '0')}-';
    final monthLogs = logs.where((l) => l.workDate.startsWith(monthPrefix)).toList();
    final logByDate = {for (final l in monthLogs) l.workDate: l};
    final workedDays = logByDate.values
        .where((l) => l.isWorked)
        .fold<double>(0.0, (sum, l) => sum + l.dayValue);
    final selectedKey = AppFormatters.formatDateKey(activeDate);
    final selectedLog = logByDate[selectedKey];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 108),
      children: [
        // Compact 1-row Header
        Row(
          children: [
            Expanded(
              child: Text(
                'Chấm công · ${cycle.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: glass.foreground,
                ),
              ),
            ),
            AppButton(
              label: 'Xuất CSV',
              icon: LucideIcons.download,
              variant: AppButtonVariant.outline,
              minHeight: 34,
              onPressed: () => _exportCsv(cycle),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Compact Cycle Summary Card
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => showCtvConfigSheet(
                        context: context,
                        cycle: cycle,
                        settings: settings,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                'Định mức ${AppFormatters.formatWorkDays(cycle.targetDays)} ngày = ${AppFormatters.formatVnd(cycle.totalBasePackage)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: glass.muted),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: glass.primaryLight,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Icon(LucideIcons.pencil, size: 12, color: glass.primary),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '${AppFormatters.formatWorkDays(workedDays)} / ${AppFormatters.formatWorkDays(cycle.targetDays)} ngày',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: glass.foreground,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              cycle.isSalarySettled
                                  ? '· Đã chốt ${AppFormatters.formatVnd(cycle.settledAmount ?? summary.estimatedWorkSalary)}'
                                  : '· ${AppFormatters.formatVnd(summary.estimatedWorkSalary)}',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: cycle.isSalarySettled ? glass.success : glass.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppButton(
                label: cycle.isSalarySettled ? 'Đã chốt' : 'Chốt lương',
                icon: LucideIcons.circleCheck,
                variant: AppButtonVariant.outline,
                minHeight: 34,
                onPressed: () => _settleSalary(
                  cycle,
                  summary.estimatedWorkSalary,
                  settings.salaryPayNextMonth,
                  settings.salaryPayday,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Compact 6-Row Fixed Calendar Card (placed above Selected Day Action Card)
        GlassCard(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: () => _shiftMonth(-1),
                    icon: Icon(LucideIcons.chevronLeft, size: 17, color: glass.foreground),
                  ),
                  Text(
                    'T${visibleMonth.month.toString().padLeft(2, '0')}/${visibleMonth.year}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: glass.foreground,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: () => _shiftMonth(1),
                    icon: Icon(LucideIcons.chevronRight, size: 17, color: glass.foreground),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        alignment: WrapAlignment.end,
                        children: [
                          _LegendDot(color: glass.primary, label: '1.0'),
                          _LegendDot(
                            color: glass.primary.withValues(alpha: 0.22),
                            borderColor: glass.primary.withValues(alpha: 0.55),
                            label: '0.5',
                          ),
                          _LegendDot(
                            color: glass.neutralBg,
                            borderColor: glass.muted.withValues(alpha: 0.65),
                            label: 'Dự kiến',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']
                    .map(
                      (d) => Expanded(
                        child: Center(
                          child: Text(
                            d,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: glass.muted,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 3),
              _CalendarGrid(
                month: visibleMonth,
                selectedDate: activeDate,
                logByDate: logByDate,
                onSelectDate: (date) => setState(() => _selectedDate = date),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Selected Day Quick Action Card (sits right below compact calendar, above bottom nav bar)
        GlassCard(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${AppFormatters.weekdayShortVi(activeDate)}, ${AppFormatters.formatFullDate(activeDate)}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: glass.foreground,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          selectedLog == null
                              ? 'Chưa ghi nhận bấm vân tay ngày này'
                              : '${_describeLog(selectedLog)}${selectedLog.checkInTime != null ? ' · ${selectedLog.checkInTime} → ${selectedLog.checkOutTime ?? '—'}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: glass.muted),
                        ),
                      ],
                    ),
                  ),
                  _buildStatusPill(selectedLog),
                ],
              ),
              if (selectedLog != null && selectedLog.note.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Ghi chú: ${selectedLog.note}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: glass.muted),
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: selectedLog == null ? 'Ghi công ngày này' : 'Chỉnh sửa chi tiết',
                      icon: LucideIcons.fingerprint,
                      variant: AppButtonVariant.primary,
                      expand: true,
                      minHeight: 36,
                      onPressed: () => showAttendanceSheet(
                        context: context,
                        ref: ref,
                        cycleId: cycle.id,
                        date: activeDate,
                        existing: selectedLog,
                      ),
                    ),
                  ),
                  if (selectedLog != null && selectedLog.isWorked) ...[
                    const SizedBox(width: 8),
                    AppButton(
                      label: selectedLog.verifyStatus == VerifyStatus.matched
                          ? 'Đã khớp HR'
                          : 'Khớp HR',
                      icon: LucideIcons.check,
                      variant: AppButtonVariant.outline,
                      minHeight: 36,
                      onPressed: () => ref.read(attendanceRepositoryProvider).updateVerifyStatus(
                            selectedLog.id,
                            selectedLog.verifyStatus == VerifyStatus.matched
                                ? VerifyStatus.pendingHr
                                : VerifyStatus.matched,
                          ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        if (monthLogs.isNotEmpty) ...[
          const SizedBox(height: 10),
          _RecentMonthLogsCard(
            logs: monthLogs,
            selectedDate: activeDate,
            onSelectDate: (date) => setState(() => _selectedDate = date),
            onEditLog: (log) => showAttendanceSheet(
              context: context,
              ref: ref,
              cycleId: cycle.id,
              date: DateTime.parse(log.workDate),
              existing: log,
            ),
          ),
        ],
      ],
    );
  }

  String _describeLog(AttendanceLog log) {
    final typeLabel = switch (log.sessionType) {
      SessionType.full => 'Cả ngày (1.0 công)',
      SessionType.morning => 'Buổi sáng (0.5 công)',
      SessionType.afternoon => 'Buổi chiều (0.5 công)',
      SessionType.planned => 'Lịch dự kiến (${AppFormatters.formatWorkDays(log.dayValue)} công)',
    };
    return typeLabel;
  }

  Widget _buildStatusPill(AttendanceLog? log) {
    if (log == null) {
      return const StatusPill(label: 'Chưa chấm', tone: StatusTone.neutral);
    }
    return switch (log.verifyStatus) {
      VerifyStatus.matched => const StatusPill(label: 'Đã khớp HR', tone: StatusTone.success),
      VerifyStatus.pendingHr => const StatusPill(label: 'Chờ đối soát', tone: StatusTone.warning),
      VerifyStatus.mismatch => const StatusPill(label: 'Lệch công', tone: StatusTone.error),
      VerifyStatus.planned => const StatusPill(label: 'Dự kiến', tone: StatusTone.neutral),
    };
  }
}

class _CalendarGrid extends StatelessWidget {
  final DateTime month;
  final DateTime selectedDate;
  final Map<String, AttendanceLog> logByDate;
  final ValueChanged<DateTime> onSelectDate;

  const _CalendarGrid({
    required this.month,
    required this.selectedDate,
    required this.logByDate,
    required this.onSelectDate,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final firstWeekday = month.weekday; // 1 = Mon .. 7 = Sun
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final totalCells = (firstWeekday - 1) + daysInMonth;
    final itemCount = ((totalCells / 7).ceil()) * 7;
    final nowKey = AppFormatters.formatDateKey(DateTime.now());
    final selectedKey = AppFormatters.formatDateKey(selectedDate);

    return GridView.builder(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: itemCount,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: 3,
        crossAxisSpacing: 5,
        mainAxisExtent: 33,
      ),
      itemBuilder: (ctx, index) {
        final dayNum = index - (firstWeekday - 1) + 1;
        if (dayNum < 1 || dayNum > daysInMonth) {
          return const SizedBox.shrink();
        }
        final date = DateTime(month.year, month.month, dayNum);
        final key = AppFormatters.formatDateKey(date);
        final log = logByDate[key];
        final isSelected = key == selectedKey;
        final isToday = key == nowKey;

        Color bg = Colors.transparent;
        Color fg = glass.foreground;
        Border? border;

        if (log != null) {
          if (log.sessionType == SessionType.planned) {
            bg = glass.neutralBg;
            fg = glass.muted;
          } else if (log.dayValue >= 1.0) {
            bg = glass.primary;
            fg = glass.primaryForeground;
          } else {
            bg = glass.primary.withValues(alpha: 0.22);
            fg = glass.primary;
            border = Border.all(
              color: glass.primary.withValues(alpha: 0.45),
              width: 1,
            );
          }
        }
        if (isSelected) {
          border = Border.all(color: glass.foreground, width: 1.6);
        } else if (isToday) {
          border = Border.all(color: glass.primary, width: 1.2);
        }

        return InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () => onSelectDate(date),
          child: Container(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(11),
              border: border,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$dayNum',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: (log != null || isToday || isSelected)
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: fg,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (isToday) ...[
                  const SizedBox(height: 2),
                  Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: log != null && log.dayValue >= 1.0
                          ? glass.primaryForeground
                          : glass.warning,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final Color? borderColor;
  final String label;

  const _LegendDot({
    required this.color,
    this.borderColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: borderColor != null ? Border.all(color: borderColor!, width: 1) : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 12, color: glass.muted)),
      ],
    );
  }
}

class _RecentMonthLogsCard extends StatelessWidget {
  final List<AttendanceLog> logs;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onSelectDate;
  final ValueChanged<AttendanceLog> onEditLog;

  const _RecentMonthLogsCard({
    required this.logs,
    required this.selectedDate,
    required this.onSelectDate,
    required this.onEditLog,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final sorted = [...logs]..sort((a, b) => b.workDate.compareTo(a.workDate));
    final visible = sorted.take(5).toList();
    final selectedKey = AppFormatters.formatDateKey(selectedDate);

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Nhật ký công trong tháng',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: glass.foreground,
                  ),
                ),
              ),
              Text(
                '${logs.length} ngày',
                style: TextStyle(fontSize: 12, color: glass.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < visible.length; i++) ...[
            if (i > 0) Divider(height: 1, color: glass.border),
            _buildRow(context, visible[i], visible[i].workDate == selectedKey),
          ],
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, AttendanceLog log, bool isSelected) {
    final glass = context.glass;
    final date = DateTime.parse(log.workDate);
    final label = switch (log.sessionType) {
      SessionType.full => 'Cả ngày (1.0)',
      SessionType.morning => 'Buổi sáng (0.5)',
      SessionType.afternoon => 'Buổi chiều (0.5)',
      SessionType.planned => 'Dự kiến (${AppFormatters.formatWorkDays(log.dayValue)})',
    };
    final tone = switch (log.verifyStatus) {
      VerifyStatus.matched => StatusTone.success,
      VerifyStatus.pendingHr => StatusTone.warning,
      VerifyStatus.mismatch => StatusTone.error,
      VerifyStatus.planned => StatusTone.neutral,
    };
    final statusText = switch (log.verifyStatus) {
      VerifyStatus.matched => 'Đã khớp',
      VerifyStatus.pendingHr => 'Chờ HR',
      VerifyStatus.mismatch => 'Lệch công',
      VerifyStatus.planned => 'Dự kiến',
    };

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        onSelectDate(date);
        onEditLog(log);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: isSelected
            ? BoxDecoration(
                color: glass.primaryLight,
                borderRadius: BorderRadius.circular(10),
              )
            : null,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${AppFormatters.weekdayShortVi(date)}, ${AppFormatters.formatDayMonth(date)} · $label',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: glass.foreground,
                    ),
                  ),
                  if (log.checkInTime != null || log.note.isNotEmpty)
                    Text(
                      [
                        if (log.checkInTime != null)
                          '${log.checkInTime} → ${log.checkOutTime ?? '—'}',
                        if (log.note.isNotEmpty) log.note,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: glass.muted),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusPill(label: statusText, tone: tone),
          ],
        ),
      ),
    );
  }
}
