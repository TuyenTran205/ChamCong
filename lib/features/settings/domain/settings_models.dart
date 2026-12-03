import 'package:cham_cong/features/attendance/domain/attendance_models.dart';

class AppSettings {
  final String bgPresetId;
  final List<int> customBgColors;
  final bool customIsDark;
  final String accentColorHex;
  final double glassBlurSigma;
  final double glassOpacity;
  final WorkMode defaultWorkMode;
  final double defaultTargetDays;
  final int defaultBaseSalary;
  final int defaultAllowance;
  final ExcessRule defaultExcessRule;
  final int defaultCycleStartDay;
  final double defaultSavingsRate;
  final int salaryPayday;
  final bool salaryPayNextMonth;
  final bool reminderEnabled;
  final bool hasSeenIntro;

  const AppSettings({
    this.bgPresetId = 'pastel_mist',
    this.customBgColors = const [0xFFEEF2FF, 0xFFE0F2FE, 0xFFF3E8FF],
    this.customIsDark = false,
    this.accentColorHex = '#4F46E5',
    this.glassBlurSigma = 20.0,
    this.glassOpacity = 0.68,
    this.defaultWorkMode = WorkMode.collaborator,
    this.defaultTargetDays = 10.0,
    this.defaultBaseSalary = 3000000,
    this.defaultAllowance = 0,
    this.defaultExcessRule = ExcessRule.unitPrice,
    this.defaultCycleStartDay = 1,
    this.defaultSavingsRate = 0.20,
    this.salaryPayday = 15,
    this.salaryPayNextMonth = true,
    this.reminderEnabled = true,
    this.hasSeenIntro = false,
  });

  AppSettings copyWith({
    String? bgPresetId,
    List<int>? customBgColors,
    bool? customIsDark,
    String? accentColorHex,
    double? glassBlurSigma,
    double? glassOpacity,
    WorkMode? defaultWorkMode,
    double? defaultTargetDays,
    int? defaultBaseSalary,
    int? defaultAllowance,
    ExcessRule? defaultExcessRule,
    int? defaultCycleStartDay,
    double? defaultSavingsRate,
    int? salaryPayday,
    bool? salaryPayNextMonth,
    bool? reminderEnabled,
    bool? hasSeenIntro,
  }) {
    return AppSettings(
      bgPresetId: bgPresetId ?? this.bgPresetId,
      customBgColors: customBgColors ?? this.customBgColors,
      customIsDark: customIsDark ?? this.customIsDark,
      accentColorHex: accentColorHex ?? this.accentColorHex,
      glassBlurSigma: glassBlurSigma ?? this.glassBlurSigma,
      glassOpacity: glassOpacity ?? this.glassOpacity,
      defaultWorkMode: defaultWorkMode ?? this.defaultWorkMode,
      defaultTargetDays: defaultTargetDays ?? this.defaultTargetDays,
      defaultBaseSalary: defaultBaseSalary ?? this.defaultBaseSalary,
      defaultAllowance: defaultAllowance ?? this.defaultAllowance,
      defaultExcessRule: defaultExcessRule ?? this.defaultExcessRule,
      defaultCycleStartDay: defaultCycleStartDay ?? this.defaultCycleStartDay,
      defaultSavingsRate: defaultSavingsRate ?? this.defaultSavingsRate,
      salaryPayday: salaryPayday ?? this.salaryPayday,
      salaryPayNextMonth: salaryPayNextMonth ?? this.salaryPayNextMonth,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      hasSeenIntro: hasSeenIntro ?? this.hasSeenIntro,
    );
  }
}

abstract class ISettingsRepository {
  Stream<AppSettings> watchSettings();
  Future<AppSettings> getSettings();
  Future<void> saveSettings(AppSettings settings);
  Future<String> exportAllAsJson();
  Future<int> importAllFromJson(String rawJson);
  Future<String> exportAttendanceCsv(String cycleId);
}
