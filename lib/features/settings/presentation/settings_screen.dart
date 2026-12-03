import 'package:cham_cong/core/providers/app_providers.dart';
import 'package:cham_cong/core/services/app_update_service.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/utils/formatters.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:cham_cong/features/attendance/domain/attendance_models.dart';
import 'package:cham_cong/features/settings/domain/settings_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

enum _SettingsSection { salary, appearance, system }

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  _SettingsSection _section = _SettingsSection.salary;
  final _targetDaysCtrl = TextEditingController();
  final _baseSalaryCtrl = TextEditingController();
  final _allowanceCtrl = TextEditingController();
  WorkMode _workMode = WorkMode.collaborator;
  ExcessRule _excessRule = ExcessRule.unitPrice;
  double _savingsRate = 0.20;
  bool _salaryPayNextMonth = true;
  int _salaryPayday = 15;
  String? _lastSyncedCycleSig;
  bool _savingCycle = false;
  bool _checkingUpdate = false;
  AppVersionInfo? _installedVersion;
  List<DateTime> _scheduledCashflowSlots = const [];

  static const List<Color> _customSwatches = [
    Color(0xFFEEF2FF),
    Color(0xFFE0F2FE),
    Color(0xFFECFDF5),
    Color(0xFFFFF7ED),
    Color(0xFFFCE7F3),
    Color(0xFFEDE9FE),
    Color(0xFF090D1F),
    Color(0xFF111834),
    Color(0xFF0F172A),
    Color(0xFF071314),
    Color(0xFF1E1B4B),
    Color(0xFF31102F),
  ];

  @override
  void initState() {
    super.initState();
    AppUpdateService.getInstalledVersion().then((v) {
      if (mounted) setState(() => _installedVersion = v);
    });
  }

  @override
  void dispose() {
    _targetDaysCtrl.dispose();
    _baseSalaryCtrl.dispose();
    _allowanceCtrl.dispose();
    super.dispose();
  }

  void _syncFromData(WorkCycle cycle, AppSettings settings) {
    final sig =
        '${cycle.id}:${cycle.workMode.name}:${cycle.targetDays}:${cycle.baseSalary}:${cycle.allowance}:${cycle.excessRule.name}:${cycle.savingsRate}:${settings.salaryPayNextMonth}:${settings.salaryPayday}';
    if (_lastSyncedCycleSig == sig) return;
    _workMode = cycle.workMode;
    _excessRule = cycle.excessRule;
    _targetDaysCtrl.text = AppFormatters.formatWorkDays(cycle.targetDays).replaceAll(',', '.');
    _baseSalaryCtrl.text = AppFormatters.formatDigitsInput(cycle.baseSalary);
    _allowanceCtrl.text = AppFormatters.formatDigitsInput(cycle.allowance);
    _savingsRate = cycle.savingsRate;
    _salaryPayNextMonth = settings.salaryPayNextMonth;
    _salaryPayday = settings.salaryPayday;
    _lastSyncedCycleSig = sig;
  }

  Future<void> _saveWorkAndFinanceConfig(WorkCycle cycle, AppSettings settings) async {
    final targetDays = double.tryParse(_targetDaysCtrl.text.replaceAll(',', '.').trim()) ?? 10.0;
    final baseSalary = AppFormatters.parseVndDigits(_baseSalaryCtrl.text) ?? 3000000;
    final allowance = AppFormatters.parseVndDigits(_allowanceCtrl.text) ?? 0;

    setState(() => _savingCycle = true);

    final updatedCycle = cycle.copyWith(
      workMode: _workMode,
      targetDays: targetDays > 0 ? targetDays : 10.0,
      baseSalary: baseSalary > 0 ? baseSalary : 3000000,
      allowance: allowance >= 0 ? allowance : 0,
      excessRule: _excessRule,
      savingsRate: _savingsRate,
    );
    await ref.read(attendanceRepositoryProvider).updateCycleConfig(updatedCycle);

    await ref.read(settingsRepositoryProvider).saveSettings(
          settings.copyWith(
            defaultWorkMode: _workMode,
            defaultTargetDays: updatedCycle.targetDays,
            defaultBaseSalary: updatedCycle.baseSalary,
            defaultAllowance: updatedCycle.allowance,
            defaultExcessRule: _excessRule,
            defaultCycleStartDay: 1,
            defaultSavingsRate: _savingsRate,
            salaryPayNextMonth: _salaryPayNextMonth,
            salaryPayday: _salaryPayday,
          ),
        );

    if (mounted) {
      setState(() => _savingCycle = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã lưu ${cycle.name}: ${AppFormatters.formatWorkDays(updatedCycle.targetDays)} ngày = ${AppFormatters.formatVnd(updatedCycle.totalBasePackage)}',
          ),
        ),
      );
    }
  }

  Future<void> _updateThemeSettings(AppSettings next) async {
    await ref.read(settingsRepositoryProvider).saveSettings(next);
  }

  Future<void> _toggleReminders(AppSettings settings, bool enabled) async {
    await ref.read(settingsRepositoryProvider).saveSettings(
          settings.copyWith(reminderEnabled: enabled),
        );
    final notif = ref.read(notificationServiceProvider);
    if (enabled) {
      await notif.requestPermissionOnStartup();
    }
    final slots = await notif.syncReminders(enabled: enabled);
    if (mounted) {
      setState(() => _scheduledCashflowSlots = slots);
    }
  }

  Future<void> _rescheduleRandomReminders() async {
    final notif = ref.read(notificationServiceProvider);
    await notif.requestPermissionOnStartup();
    final slots = await notif.syncReminders(enabled: true);
    if (mounted) {
      setState(() => _scheduledCashflowSlots = slots);
      final first = slots.isNotEmpty ? AppFormatters.formatTimeHm(slots.first) : '—';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã đặt lịch 8h sáng chấm công & nhắc thu chi ngẫu nhiên (lần tới: $first)',
          ),
        ),
      );
    }
  }

  Future<void> _exportBackup() async {
    final jsonText = await ref.read(settingsRepositoryProvider).exportAllAsJson();
    await SharePlus.instance.share(
      ShareParams(
        text: jsonText,
        subject: 'Timekeeping_Backup_${AppFormatters.formatDateKey(DateTime.now())}.json',
      ),
    );
  }

  Future<void> _checkUpdates() async {
    setState(() => _checkingUpdate = true);
    final update = await AppUpdateService.checkLatestRelease();
    if (!mounted) return;
    setState(() => _checkingUpdate = false);
    if (update != null) {
      await showAppUpdateDialog(context, update);
    } else {
      final verLabel = _installedVersion?.displayLabel ?? 'v1.0.1';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bạn đang dùng bản mới nhất ($verLabel).')),
      );
    }
  }

  Future<void> _showRestoreDialog() async {
    final jsonCtrl = TextEditingController();
    String? errorMsg;
    var restoring = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final glass = ctx.glass;
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 18),
              child: GlassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Khôi phục dữ liệu (JSON)',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: glass.foreground,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Dán nội dung từ tệp đã xuất bằng nút "Xuất sao lưu toàn bộ (JSON)". Dữ liệu hiện tại trên máy sẽ được thay bằng bản sao lưu này.',
                      style: TextStyle(fontSize: 12, color: glass.muted),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: jsonCtrl,
                      maxLines: 5,
                      style: TextStyle(fontSize: 12, color: glass.foreground),
                      decoration: glassInputDecoration(
                        ctx,
                        label: 'Nội dung JSON sao lưu',
                        hint: '{\n  "app_settings": [...],\n  "work_cycles": [...]\n}',
                      ),
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 6),
                      Text(errorMsg!, style: TextStyle(fontSize: 12, color: glass.error)),
                    ],
                    const SizedBox(height: 10),
                    AppButton(
                      label: 'Dán từ bộ nhớ tạm',
                      icon: LucideIcons.clipboardPaste,
                      variant: AppButtonVariant.secondary,
                      onPressed: restoring
                          ? null
                          : () async {
                              final clip = await Clipboard.getData(Clipboard.kTextPlain);
                              if (clip?.text != null && clip!.text!.trim().isNotEmpty) {
                                setModalState(() {
                                  jsonCtrl.text = clip.text!;
                                  errorMsg = null;
                                });
                              } else {
                                setModalState(
                                  () => errorMsg = 'Bộ nhớ tạm hiện chưa có nội dung JSON.',
                                );
                              }
                            },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            label: 'Huỷ',
                            variant: AppButtonVariant.outline,
                            onPressed: restoring ? null : () => Navigator.of(ctx).pop(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: AppButton(
                            label: restoring ? 'Đang nạp...' : 'Khôi phục',
                            icon: LucideIcons.rotateCcw,
                            variant: AppButtonVariant.primary,
                            onPressed: restoring
                                ? null
                                : () async {
                                    setModalState(() {
                                      restoring = true;
                                      errorMsg = null;
                                    });
                                    try {
                                      final count = await ref
                                          .read(settingsRepositoryProvider)
                                          .importAllFromJson(jsonCtrl.text);
                                      if (ctx.mounted) Navigator.of(ctx).pop();
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Đã khôi phục thành công $count bản ghi dữ liệu!',
                                            ),
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      setModalState(() {
                                        restoring = false;
                                        errorMsg = e.toString().replaceFirst('FormatException: ', '');
                                      });
                                    }
                                  },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    jsonCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final cycle = ref.watch(currentCycleProvider).value;
    final settings = ref.watch(appSettingsProvider).value;

    if (cycle == null || settings == null) {
      return const Center(child: CircularProgressIndicator());
    }

    _syncFromData(cycle, settings);

    final previewTarget =
        double.tryParse(_targetDaysCtrl.text.replaceAll(',', '.').trim()) ?? cycle.targetDays;
    final previewSalary = (AppFormatters.parseVndDigits(_baseSalaryCtrl.text) ?? cycle.baseSalary) +
        (_workMode == WorkMode.official
            ? (AppFormatters.parseVndDigits(_allowanceCtrl.text) ?? 0)
            : 0);
    final previewUnit = previewTarget > 0 ? (previewSalary / previewTarget).round() : 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: [
        // Compact Header + Dynamic Icon Summary
        Row(
          children: [
            const TimekeepingBrandIcon(size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Timekeeping · ${cycle.name}', style: TextStyle(fontSize: 12, color: glass.muted)),
                  const SizedBox(height: 2),
                  Text(
                    'Cài đặt',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: glass.foreground,
                    ),
                  ),
                ],
              ),
            ),
            if (_section == _SettingsSection.salary)
              StatusPill(
                label: '${AppFormatters.formatVnd(previewUnit)}/ngày',
                tone: StatusTone.primary,
              ),
          ],
        ),
        const SizedBox(height: 14),

        // Clean 3-Segment Section Switcher (reduces scrolling clutter)
        GlassCard(
          padding: const EdgeInsets.all(5),
          borderRadius: 16,
          child: Row(
            children: [
              _SectionTab(
                label: 'Công & Lương',
                icon: LucideIcons.briefcase,
                selected: _section == _SettingsSection.salary,
                onTap: () => setState(() => _section = _SettingsSection.salary),
              ),
              _SectionTab(
                label: 'Giao diện',
                icon: LucideIcons.palette,
                selected: _section == _SettingsSection.appearance,
                onTap: () => setState(() => _section = _SettingsSection.appearance),
              ),
              _SectionTab(
                label: 'Hệ thống',
                icon: LucideIcons.bellRing,
                selected: _section == _SettingsSection.system,
                onTap: () => setState(() => _section = _SettingsSection.system),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (_section == _SettingsSection.salary)
          _buildSalarySection(context, cycle, settings, previewSalary, previewTarget),
        if (_section == _SettingsSection.appearance)
          _buildAppearanceSection(context, settings),
        if (_section == _SettingsSection.system)
          _buildSystemSection(context, settings),
      ],
    );
  }

  Widget _buildSalarySection(
    BuildContext context,
    WorkCycle cycle,
    AppSettings settings,
    int previewSalary,
    double previewTarget,
  ) {
    final glass = context.glass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Định mức ${cycle.name}',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: glass.foreground),
              ),
              const SizedBox(height: 2),
              Text(
                'Chu kỳ tính riêng từ ${AppFormatters.formatDayMonth(cycle.startDate)} đến ${AppFormatters.formatDayMonth(cycle.endDate)}.',
                style: TextStyle(fontSize: 12, color: glass.muted),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: glass.neutralBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ModeTab(
                        label: 'CTV (Theo công)',
                        selected: _workMode == WorkMode.collaborator,
                        onTap: () => setState(() {
                          _workMode = WorkMode.collaborator;
                          if (_targetDaysCtrl.text == '22' || _targetDaysCtrl.text == '26') {
                            _targetDaysCtrl.text = '10';
                          }
                        }),
                      ),
                    ),
                    Expanded(
                      child: _ModeTab(
                        label: 'Chính thức',
                        selected: _workMode == WorkMode.official,
                        onTap: () => setState(() {
                          _workMode = WorkMode.official;
                          if (_targetDaysCtrl.text == '10') {
                            _targetDaysCtrl.text = '22';
                          }
                        }),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _targetDaysCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: glassInputDecoration(
                        context,
                        label: 'Công chuẩn / tháng',
                        hint: '10',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _baseSalaryCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsSeparatorInputFormatter()],
                      onChanged: (_) => setState(() {}),
                      decoration: glassInputDecoration(
                        context,
                        label: 'Mức lương tháng (đ)',
                        hint: '3.000.000',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final (i, item) in [
                    ('3tr', 3000000),
                    ('4tr', 4000000),
                    ('5tr', 5000000),
                    ('8tr', 8000000),
                    ('10tr', 10000000),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: _GlassChoicePill(
                        label: item.$1,
                        selected: AppFormatters.parseVndDigits(_baseSalaryCtrl.text) == item.$2,
                        onTap: () => setState(
                          () => _baseSalaryCtrl.text = AppFormatters.formatDigitsInput(item.$2),
                        ),
                      ),
                    ),
                  ],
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
                    label: 'Phụ cấp cố định hàng tháng (đ)',
                    hint: '0',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'Khi đi dư hoặc thiếu công',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: glass.foreground),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _GlassChoicePill(
                      label: 'Nhân đơn giá ngày',
                      selected: _excessRule == ExcessRule.unitPrice,
                      onTap: () => setState(() => _excessRule = ExcessRule.unitPrice),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _GlassChoicePill(
                      label: 'Khoán trần tối đa',
                      selected: _excessRule == ExcessRule.fixedCap,
                      onTap: () => setState(() => _excessRule = ExcessRule.fixedCap),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Tiết kiệm & Kỳ nhận lương',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: glass.foreground),
              ),
              const SizedBox(height: 10),
              Text(
                'Quỹ tiết kiệm: ${(_savingsRate * 100).round()}% (${AppFormatters.formatVnd((previewSalary * _savingsRate).round())})',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: glass.foreground),
              ),
              Slider(
                value: _savingsRate,
                min: 0.05,
                max: 0.50,
                divisions: 9,
                activeColor: glass.primary,
                onChanged: (v) => setState(() => _savingsRate = v),
              ),
              const SizedBox(height: 4),
              Text(
                'Thời điểm nhận lương thực tế',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: glass.foreground),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _GlassChoicePill(
                      label: 'Ngày $_salaryPayday tháng sau',
                      selected: _salaryPayNextMonth,
                      onTap: () => setState(() => _salaryPayNextMonth = true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _GlassChoicePill(
                      label: 'Ngay trong tháng',
                      selected: !_salaryPayNextMonth,
                      onTap: () => setState(() => _salaryPayNextMonth = false),
                    ),
                  ),
                ],
              ),
              if (_salaryPayNextMonth) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final (i, day) in [5, 10, 15, 20, 25].indexed) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: _GlassChoicePill(
                          label: 'Ngày $day',
                          selected: _salaryPayday == day,
                          onTap: () => setState(() => _salaryPayday = day),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 14),
              AppButton(
                label: _savingCycle ? 'Đang lưu...' : 'Lưu cấu hình tháng này',
                icon: LucideIcons.check,
                variant: AppButtonVariant.primary,
                expand: true,
                onPressed: _savingCycle ? null : () => _saveWorkAndFinanceConfig(cycle, settings),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAppearanceSection(BuildContext context, AppSettings settings) {
    final glass = context.glass;
    return Column(
      children: [
        // Live Dynamic App Icon & Theme Preview
        GlassCard(
          child: Row(
            children: [
              const TimekeepingBrandIcon(size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Icon & Nền Timekeeping',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: glass.foreground,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Biểu tượng trong app & thanh đa nhiệm đổi màu ngay; icon màn hình chính tự đồng bộ theo chủ đề.',
                      style: TextStyle(fontSize: 12, color: glass.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bảng màu nền Liquid Glass',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: glass.foreground),
              ),
              const SizedBox(height: 10),
              for (final rowStart in [0, 3]) ...[
                if (rowStart > 0) const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var col = 0; col < 3; col++) ...[
                      if (col > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _buildPresetTile(
                          context,
                          LiquidGlassPresets.presets[rowStart + col],
                          settings.bgPresetId == LiquidGlassPresets.presets[rowStart + col].id,
                          settings,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => _updateThemeSettings(settings.copyWith(bgPresetId: 'custom')),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: settings.bgPresetId == 'custom' ? glass.primary : glass.borderStrong,
                      width: settings.bgPresetId == 'custom' ? 2 : 1,
                    ),
                    color: glass.glassSurfaceMuted,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 30,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          gradient: LinearGradient(
                            colors: settings.customBgColors.map((c) => Color(c)).toList(),
                          ),
                        ),
                        child: Center(
                          child: Icon(
                            LucideIcons.sparkles,
                            size: 14,
                            color: settings.customIsDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tự phối màu nền riêng',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: settings.bgPresetId == 'custom'
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: glass.foreground,
                              ),
                            ),
                            Text(
                              'Tùy chọn sắc độ góc trên và góc dưới',
                              style: TextStyle(fontSize: 12, color: glass.muted),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        settings.bgPresetId == 'custom'
                            ? LucideIcons.circleCheck
                            : LucideIcons.chevronRight,
                        size: 16,
                        color: settings.bgPresetId == 'custom' ? glass.primary : glass.muted,
                      ),
                    ],
                  ),
                ),
              ),
              if (settings.bgPresetId == 'custom') ...[
                const SizedBox(height: 14),
                _CustomColorStopPicker(
                  label: 'Màu góc trên',
                  selectedColor: Color(settings.customBgColors[0]),
                  swatches: _customSwatches,
                  onPick: (c) {
                    final list = [...settings.customBgColors];
                    list[0] = c.toARGB32();
                    _updateThemeSettings(
                      settings.copyWith(
                        customBgColors: list,
                        customIsDark: c.computeLuminance() < 0.28,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                _CustomColorStopPicker(
                  label: 'Màu góc dưới',
                  selectedColor: Color(settings.customBgColors.length > 1
                      ? settings.customBgColors[1]
                      : settings.customBgColors[0]),
                  swatches: _customSwatches,
                  onPick: (c) {
                    final list = [...settings.customBgColors];
                    if (list.length > 1) {
                      list[1] = c.toARGB32();
                    } else {
                      list.add(c.toARGB32());
                    }
                    if (list.length > 2) list[2] = c.toARGB32();
                    _updateThemeSettings(settings.copyWith(customBgColors: list));
                  },
                ),
              ],
              const SizedBox(height: 14),
              Text(
                'Màu nhấn chính (Accent)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: glass.foreground),
              ),
              const SizedBox(height: 8),
              Row(
                children: LiquidGlassPresets.accents.map((acc) {
                  final hex =
                      '#${acc.color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
                  final isSel = settings.accentColorHex.toUpperCase() == hex;
                  return Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: GestureDetector(
                      onTap: () => _updateThemeSettings(settings.copyWith(accentColorHex: hex)),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: acc.color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: isSel ? 0.95 : 0.65),
                            width: isSel ? 2.5 : 1.5,
                          ),
                          boxShadow: isSel
                              ? [
                                  BoxShadow(
                                    color: acc.color.withValues(alpha: 0.45),
                                    blurRadius: 10,
                                    spreadRadius: 1,
                                  ),
                                ]
                              : null,
                        ),
                        child: isSel
                            ? const Icon(LucideIcons.check, size: 17, color: Colors.white)
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Text(
                'Độ mờ kính (${settings.glassBlurSigma.round()}px)',
                style: TextStyle(fontSize: 12, color: glass.muted),
              ),
              Slider(
                value: settings.glassBlurSigma,
                min: 6,
                max: 28,
                activeColor: glass.primary,
                onChanged: (v) => _updateThemeSettings(settings.copyWith(glassBlurSigma: v)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSystemSection(BuildContext context, AppSettings settings) {
    final glass = context.glass;
    return Column(
      children: [
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Thông báo & Nhắc nhở',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: glass.foreground),
              ),
              const SizedBox(height: 6),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Bật nhắc nhở tự động',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: glass.foreground),
                ),
                subtitle: Text(
                  '• 08:00 sáng: Nhắc chấm công\n• 06:00–24:00 (ngẫu nhiên): Nhắc ghi thu chi',
                  style: TextStyle(fontSize: 12, color: glass.muted, height: 1.4),
                ),
                value: settings.reminderEnabled,
                activeTrackColor: glass.primary,
                onChanged: (v) => _toggleReminders(settings, v),
              ),
              if (_scheduledCashflowSlots.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Giờ nhắc thu chi gần nhất: ${_scheduledCashflowSlots.take(3).map((d) => '${AppFormatters.formatDayMonth(d)} ${AppFormatters.formatTimeHm(d)}').join(' · ')}',
                  style: TextStyle(fontSize: 12, color: glass.primary),
                ),
              ],
              const SizedBox(height: 10),
              if (settings.reminderEnabled)
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        label: 'Đặt giờ ngẫu nhiên mới',
                        icon: LucideIcons.bell,
                        variant: AppButtonVariant.outline,
                        expand: true,
                        onPressed: _rescheduleRandomReminders,
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppButton(
                      label: 'Thử ngay',
                      variant: AppButtonVariant.secondary,
                      onPressed: () =>
                          ref.read(notificationServiceProvider).sendTestNotification(),
                    ),
                  ],
                )
              else
                AppButton(
                  label: 'Thử gửi thông báo mẫu',
                  icon: LucideIcons.bell,
                  variant: AppButtonVariant.secondary,
                  expand: true,
                  onPressed: () =>
                      ref.read(notificationServiceProvider).sendTestNotification(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Giới thiệu & Sao lưu dữ liệu',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: glass.foreground),
              ),
              const SizedBox(height: 6),
              Text(
                'Phiên bản ${_installedVersion?.displayLabel ?? 'v1.0.1'} · Dữ liệu lưu cục bộ trên máy, hỗ trợ cập nhật trực tiếp từ GitHub (${AppUpdateService.githubOwner}/${AppUpdateService.githubRepo}) mà không mất dữ liệu.',
                style: TextStyle(fontSize: 12, color: glass.muted),
              ),
              const SizedBox(height: 12),
              AppButton(
                label: _checkingUpdate ? 'Đang kiểm tra...' : 'Kiểm tra cập nhật mới',
                icon: LucideIcons.refreshCw,
                variant: AppButtonVariant.primary,
                expand: true,
                onPressed: _checkingUpdate ? null : _checkUpdates,
              ),
              const SizedBox(height: 10),
              AppButton(
                label: 'Xem lại Intro Liquid Glass',
                icon: LucideIcons.sparkles,
                variant: AppButtonVariant.outline,
                expand: true,
                onPressed: () => _updateThemeSettings(settings.copyWith(hasSeenIntro: false)),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'Xuất JSON',
                      icon: LucideIcons.download,
                      variant: AppButtonVariant.outline,
                      onPressed: _exportBackup,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppButton(
                      label: 'Khôi phục JSON',
                      icon: LucideIcons.rotateCcw,
                      variant: AppButtonVariant.outline,
                      onPressed: _showRestoreDialog,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPresetTile(
    BuildContext context,
    BackgroundPreset preset,
    bool selected,
    AppSettings settings,
  ) {
    final glass = context.glass;
    return GestureDetector(
      onTap: () => _updateThemeSettings(settings.copyWith(bgPresetId: preset.id)),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? glass.primary : glass.borderStrong,
            width: selected ? 2 : 1,
          ),
          color: glass.glassSurfaceMuted,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 28,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                gradient: LinearGradient(colors: preset.colors),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 32,
              child: Align(
                alignment: Alignment.topLeft,
                child: Text(
                  preset.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.25,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: glass.foreground,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SectionTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            color: selected ? glass.primary : Colors.transparent,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: selected ? glass.primaryForeground : glass.muted,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? glass.primaryForeground : glass.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? glass.glassSurface : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          border: selected
              ? Border.all(color: glass.primary.withValues(alpha: 0.45), width: 1.2)
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? glass.primary : glass.muted,
          ),
        ),
      ),
    );
  }
}

class _GlassChoicePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _GlassChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return Material(
      color: selected ? glass.primary : glass.glassSurface,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: selected ? null : Border.all(color: glass.borderStrong, width: 1),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? glass.primaryForeground : glass.foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomColorStopPicker extends StatelessWidget {
  final String label;
  final Color selectedColor;
  final List<Color> swatches;
  final ValueChanged<Color> onPick;

  const _CustomColorStopPicker({
    required this.label,
    required this.selectedColor,
    required this.swatches,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: glass.muted)),
        const SizedBox(height: 6),
        SizedBox(
          height: 32,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: swatches.map((c) {
              final sel = c.toARGB32() == selectedColor.toARGB32();
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => onPick(c),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: sel ? glass.primary : glass.borderStrong,
                        width: sel ? 2.5 : 1,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
