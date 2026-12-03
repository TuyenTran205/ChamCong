import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/features/settings/domain/settings_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppIconService {
  static const MethodChannel _channel = MethodChannel('com.chamcong/app_icon');
  static String? _lastSyncedVariant;

  /// Resolves the Android launcher icon variant matching the user's background & accent settings.
  static String resolveVariant(AppSettings settings, LiquidGlassPalette palette) {
    final preset = settings.bgPresetId;
    if (preset == 'mint_breeze' ||
        preset == 'warm_peach' ||
        preset == 'lavender_sky' ||
        preset == 'midnight_glass' ||
        preset == 'obsidian_emerald') {
      return preset;
    }

    if (preset == 'custom' || palette.isDark) {
      final hsl = HSLColor.fromColor(palette.bgColors.first);
      final hue = hsl.hue;
      if (palette.isDark) {
        return (hue >= 130 && hue <= 200) ? 'obsidian_emerald' : 'midnight_glass';
      }
      if (hue >= 120 && hue <= 195) return 'mint_breeze';
      if (hue < 55 || hue >= 330) return 'warm_peach';
      if (hue >= 255 && hue < 330) return 'lavender_sky';
      return 'pastel_mist';
    }

    // Light neutral pastel preset: follow user's chosen accent if non-indigo.
    final accentHex = settings.accentColorHex.toUpperCase();
    if (accentHex == '#0D9488') return 'mint_breeze';
    if (accentHex == '#EA580C') return 'warm_peach';
    if (accentHex == '#7C3AED') return 'lavender_sky';
    return 'pastel_mist';
  }

  /// Switches the Android launcher icon alias safely; no-op on non-Android or test hosts.
  static Future<void> syncLauncherIcon(AppSettings settings, LiquidGlassPalette palette) async {
    final variant = resolveVariant(settings, palette);
    if (_lastSyncedVariant == variant) return;
    _lastSyncedVariant = variant;
    try {
      await _channel.invokeMethod<bool>('setIconVariant', {'variant': variant});
    } on MissingPluginException {
      // Running in widget tests or non-Android platform without the native channel.
    } on PlatformException {
      // Ignore launcher alias errors gracefully on unsupported ROMs.
    }
  }
}
