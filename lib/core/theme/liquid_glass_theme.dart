import 'package:flutter/material.dart';

class BackgroundPreset {
  final String id;
  final String name;
  final bool isDark;
  final List<Color> colors;

  const BackgroundPreset({
    required this.id,
    required this.name,
    required this.isDark,
    required this.colors,
  });
}

class AccentOption {
  final String id;
  final String name;
  final Color color;

  const AccentOption({
    required this.id,
    required this.name,
    required this.color,
  });
}

class LiquidGlassPresets {
  static const List<BackgroundPreset> presets = [
    BackgroundPreset(
      id: 'pastel_mist',
      name: 'Sương Mai Pastel',
      isDark: false,
      colors: [Color(0xFFEEF2FF), Color(0xFFE0F2FE), Color(0xFFF3E8FF)],
    ),
    BackgroundPreset(
      id: 'mint_breeze',
      name: 'Bạc Hà Mát',
      isDark: false,
      colors: [Color(0xFFECFDF5), Color(0xFFE0F2FE), Color(0xFFF0FDFA)],
    ),
    BackgroundPreset(
      id: 'warm_peach',
      name: 'Hoàng Hôn Ấm',
      isDark: false,
      colors: [Color(0xFFFFF7ED), Color(0xFFFFE4E6), Color(0xFFFEF3C7)],
    ),
    BackgroundPreset(
      id: 'lavender_sky',
      name: 'Oải Hương Nhẹ',
      isDark: false,
      colors: [Color(0xFFF5F3FF), Color(0xFFFCE7F3), Color(0xFFE0E7FF)],
    ),
    BackgroundPreset(
      id: 'midnight_glass',
      name: 'Đêm Navy Kính',
      isDark: true,
      colors: [Color(0xFF090D1F), Color(0xFF111834), Color(0xFF1E1B4B)],
    ),
    BackgroundPreset(
      id: 'obsidian_emerald',
      name: 'Ngọc Lục Bảo Tối',
      isDark: true,
      colors: [Color(0xFF071314), Color(0xFF0C1F21), Color(0xFF111827)],
    ),
  ];

  static const List<AccentOption> accents = [
    AccentOption(id: 'indigo', name: 'Chàm', color: Color(0xFF4F46E5)),
    AccentOption(id: 'teal', name: 'Xanh ngọc', color: Color(0xFF0D9488)),
    AccentOption(id: 'orange', name: 'Cam', color: Color(0xFFEA580C)),
    AccentOption(id: 'violet', name: 'Tím', color: Color(0xFF7C3AED)),
    AccentOption(id: 'blue', name: 'Xanh dương', color: Color(0xFF2563EB)),
  ];

  static BackgroundPreset findPreset(String id) {
    return presets.firstWhere(
      (p) => p.id == id,
      orElse: () => presets.first,
    );
  }
}

class LiquidGlassPalette extends ThemeExtension<LiquidGlassPalette> {
  final bool isDark;
  final List<Color> bgColors;
  final Color glassSurface;
  final Color glassSurfaceMuted;
  final Color glassBorder;
  final Color glassHighlight;
  final Color foreground;
  final Color muted;
  final Color border;
  final Color borderStrong;
  final Color primary;
  final Color primaryForeground;
  final Color primaryLight;
  final Color secondary;
  final Color success;
  final Color successBg;
  final Color warning;
  final Color warningBg;
  final Color error;
  final Color errorBg;
  final Color neutral;
  final Color neutralBg;
  final double blurSigma;

  const LiquidGlassPalette({
    required this.isDark,
    required this.bgColors,
    required this.glassSurface,
    required this.glassSurfaceMuted,
    required this.glassBorder,
    required this.glassHighlight,
    required this.foreground,
    required this.muted,
    required this.border,
    required this.borderStrong,
    required this.primary,
    required this.primaryForeground,
    required this.primaryLight,
    required this.secondary,
    required this.success,
    required this.successBg,
    required this.warning,
    required this.warningBg,
    required this.error,
    required this.errorBg,
    required this.neutral,
    required this.neutralBg,
    required this.blurSigma,
  });

  factory LiquidGlassPalette.fromConfig({
    required String presetId,
    required Color accentColor,
    List<Color>? customColors,
    bool customIsDark = false,
    double blurSigma = 20.0,
    double glassOpacity = 0.68,
  }) {
    final isCustom = presetId == 'custom' && customColors != null && customColors.length >= 2;
    final preset = LiquidGlassPresets.findPreset(presetId);
    final isDark = isCustom ? customIsDark : preset.isDark;
    final bgColors = isCustom
        ? (customColors.length >= 3
            ? customColors.take(3).toList()
            : [customColors[0], customColors[1], customColors[0]])
        : preset.colors;

    final clampedOpacity = glassOpacity.clamp(0.45, 0.90);
    final resolvedPrimary = isDark ? _lightenForDark(accentColor) : accentColor;
    final primaryFg = resolvedPrimary.computeLuminance() > 0.45
        ? const Color(0xFF090D1F)
        : Colors.white;

    if (isDark) {
      return LiquidGlassPalette(
        isDark: true,
        bgColors: bgColors,
        glassSurface: const Color(0xFF14192D).withValues(alpha: clampedOpacity),
        glassSurfaceMuted: const Color(0xFF1D243E).withValues(alpha: 0.55),
        glassBorder: Colors.white.withValues(alpha: 0.14),
        glassHighlight: Colors.white.withValues(alpha: 0.18),
        foreground: const Color(0xFFE9EDF5),
        muted: const Color(0xFF9BA4B8),
        border: const Color(0xFFA0B4DC).withValues(alpha: 0.14),
        borderStrong: const Color(0xFFA0B4DC).withValues(alpha: 0.24),
        primary: resolvedPrimary,
        primaryForeground: primaryFg,
        primaryLight: resolvedPrimary.withValues(alpha: 0.16),
        secondary: Colors.white.withValues(alpha: 0.10),
        success: const Color(0xFF34D399),
        successBg: const Color(0xFF10B981).withValues(alpha: 0.18),
        warning: const Color(0xFFFBBF24),
        warningBg: const Color(0xFFF59E0B).withValues(alpha: 0.18),
        error: const Color(0xFFF87171),
        errorBg: const Color(0xFFEF4444).withValues(alpha: 0.18),
        neutral: const Color(0xFF9CA3AF),
        neutralBg: Colors.white.withValues(alpha: 0.08),
        blurSigma: blurSigma,
      );
    }

    return LiquidGlassPalette(
      isDark: false,
      bgColors: bgColors,
      glassSurface: Colors.white.withValues(alpha: clampedOpacity),
      glassSurfaceMuted: Colors.white.withValues(alpha: 0.52),
      glassBorder: Colors.white.withValues(alpha: 0.80),
      glassHighlight: Colors.white.withValues(alpha: 0.90),
      foreground: const Color(0xFF18181B),
      muted: const Color(0xFF5C5C66),
      border: const Color(0xFF18181B).withValues(alpha: 0.08),
      borderStrong: const Color(0xFF18181B).withValues(alpha: 0.14),
      primary: resolvedPrimary,
      primaryForeground: primaryFg,
      primaryLight: resolvedPrimary.withValues(alpha: 0.11),
      secondary: const Color(0xFFE7E8EC).withValues(alpha: 0.85),
      success: const Color(0xFF007A55),
      successBg: const Color(0xFFECFDF5),
      warning: const Color(0xFFB45309),
      warningBg: const Color(0xFFFFFBEB),
      error: const Color(0xFFDC2626),
      errorBg: const Color(0xFFFEF2F2),
      neutral: const Color(0xFF52525B),
      neutralBg: const Color(0xFFF4F4F5),
      blurSigma: blurSigma,
    );
  }

  static Color _lightenForDark(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness((hsl.lightness + 0.18).clamp(0.55, 0.78)).toColor();
  }

  ThemeData toThemeData() {
    final brightness = isDark ? Brightness.dark : Brightness.light;
    const fontFamily = 'Inter';
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: bgColors.first,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        brightness: brightness,
        primary: primary,
        onPrimary: primaryForeground,
        surface: glassSurface,
        onSurface: foreground,
        error: error,
      ),
      textTheme: TextTheme(
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          color: foreground,
          height: 1.25,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: foreground,
          height: 1.3,
        ),
        bodyMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: foreground,
          height: 1.4,
        ),
        bodySmall: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: muted,
          height: 1.35,
        ),
      ).apply(fontFamily: fontFamily),
      extensions: [this],
    );
  }

  @override
  LiquidGlassPalette copyWith({
    bool? isDark,
    List<Color>? bgColors,
    Color? glassSurface,
    Color? glassSurfaceMuted,
    Color? glassBorder,
    Color? glassHighlight,
    Color? foreground,
    Color? muted,
    Color? border,
    Color? borderStrong,
    Color? primary,
    Color? primaryForeground,
    Color? primaryLight,
    Color? secondary,
    Color? success,
    Color? successBg,
    Color? warning,
    Color? warningBg,
    Color? error,
    Color? errorBg,
    Color? neutral,
    Color? neutralBg,
    double? blurSigma,
  }) {
    return LiquidGlassPalette(
      isDark: isDark ?? this.isDark,
      bgColors: bgColors ?? this.bgColors,
      glassSurface: glassSurface ?? this.glassSurface,
      glassSurfaceMuted: glassSurfaceMuted ?? this.glassSurfaceMuted,
      glassBorder: glassBorder ?? this.glassBorder,
      glassHighlight: glassHighlight ?? this.glassHighlight,
      foreground: foreground ?? this.foreground,
      muted: muted ?? this.muted,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      primary: primary ?? this.primary,
      primaryForeground: primaryForeground ?? this.primaryForeground,
      primaryLight: primaryLight ?? this.primaryLight,
      secondary: secondary ?? this.secondary,
      success: success ?? this.success,
      successBg: successBg ?? this.successBg,
      warning: warning ?? this.warning,
      warningBg: warningBg ?? this.warningBg,
      error: error ?? this.error,
      errorBg: errorBg ?? this.errorBg,
      neutral: neutral ?? this.neutral,
      neutralBg: neutralBg ?? this.neutralBg,
      blurSigma: blurSigma ?? this.blurSigma,
    );
  }

  @override
  LiquidGlassPalette lerp(covariant ThemeExtension<LiquidGlassPalette>? other, double t) {
    if (other is! LiquidGlassPalette) return this;
    return t < 0.5 ? this : other;
  }
}

extension LiquidGlassContextX on BuildContext {
  LiquidGlassPalette get glass => Theme.of(this).extension<LiquidGlassPalette>()!;
}
