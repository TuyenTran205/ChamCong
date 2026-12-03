import 'dart:ui';

import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum AppButtonVariant { primary, outline, secondary, danger }

enum StatusTone { success, warning, error, neutral, primary }

class LiquidGlassBackground extends StatelessWidget {
  final Widget child;

  const LiquidGlassBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final colors = glass.bgColors;
    final c0 = colors[0];
    final c1 = colors.length > 1 ? colors[1] : c0;
    final c2 = colors.length > 2 ? colors[2] : c1;

    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [c0, c1, c2],
                      ),
                    ),
                  ),
                ),
                // Richer ambient color blobs cached in one GPU layer for 120Hz scrolling
                Positioned(
                  top: -80,
                  left: -50,
                  child: _AmbientBlob(
                    size: 280,
                    color: glass.primary.withValues(alpha: glass.isDark ? 0.30 : 0.22),
                  ),
                ),
                Positioned(
                  top: 150,
                  right: -70,
                  child: _AmbientBlob(
                    size: 260,
                    color: Color.lerp(c1, glass.primary, 0.25)!
                        .withValues(alpha: glass.isDark ? 0.32 : 0.55),
                  ),
                ),
                Positioned(
                  bottom: -60,
                  left: 30,
                  child: _AmbientBlob(
                    size: 270,
                    color: Color.lerp(c2, glass.primary, 0.18)!
                        .withValues(alpha: glass.isDark ? 0.28 : 0.48),
                  ),
                ),
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _AmbientBlob extends StatelessWidget {
  final double size;
  final Color color;

  const _AmbientBlob({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool useBlur;
  final bool isMuted;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 20,
    this.useBlur = true,
    this.isMuted = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final radius = BorderRadius.circular(borderRadius);
    final surfaceColor = isMuted ? glass.glassSurfaceMuted : glass.glassSurface;
    final topSheen = glass.isDark
        ? Colors.white.withValues(alpha: (surfaceColor.a + 0.05).clamp(0.0, 1.0))
        : Colors.white.withValues(alpha: (surfaceColor.a + 0.14).clamp(0.0, 0.94));
    final bottomTint = Color.lerp(surfaceColor, glass.primary, glass.isDark ? 0.06 : 0.03)!;

    Widget content = Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: useBlur
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [topSheen, surfaceColor, bottomTint],
              )
            : null,
        color: useBlur ? null : surfaceColor,
        borderRadius: radius,
        border: Border.all(
          color: isMuted ? glass.border : glass.glassBorder,
          width: useBlur ? 1.15 : 1.0,
        ),
        boxShadow: useBlur
            ? [
                BoxShadow(
                  color: glass.primary.withValues(alpha: glass.isDark ? 0.14 : 0.06),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: glass.isDark ? 0.24 : 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: child,
    );

    if (useBlur && glass.blurSigma > 0.5) {
      content = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: glass.blurSigma,
            sigmaY: glass.blurSigma,
          ),
          child: content,
        ),
      );
    }

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: content,
        ),
      );
    }
    return content;
  }
}

class AppButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final AppButtonVariant variant;
  final VoidCallback? onPressed;
  final bool expand;
  final double minHeight;

  const AppButton({
    super.key,
    required this.label,
    this.icon,
    this.variant = AppButtonVariant.outline,
    this.onPressed,
    this.expand = false,
    this.minHeight = 44,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    late Color bg;
    late Color fg;
    BorderSide side = BorderSide.none;

    switch (variant) {
      case AppButtonVariant.primary:
        bg = glass.primary;
        fg = glass.primaryForeground;
        break;
      case AppButtonVariant.outline:
        bg = glass.glassSurface;
        fg = glass.foreground;
        side = BorderSide(color: glass.borderStrong, width: 1);
        break;
      case AppButtonVariant.secondary:
        bg = glass.secondary;
        fg = glass.foreground;
        break;
      case AppButtonVariant.danger:
        bg = glass.errorBg;
        fg = glass.error;
        break;
    }

    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 17, color: fg),
          const SizedBox(width: 7),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ],
    );

    return SizedBox(
      width: expand ? double.infinity : null,
      height: minHeight,
      child: Material(
        color: onPressed == null ? bg.withValues(alpha: 0.5) : bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: side,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: child,
          ),
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  final String label;
  final StatusTone tone;
  final IconData? icon;

  const StatusPill({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    late Color bg;
    late Color fg;
    switch (tone) {
      case StatusTone.success:
        bg = glass.successBg;
        fg = glass.success;
        break;
      case StatusTone.warning:
        bg = glass.warningBg;
        fg = glass.warning;
        break;
      case StatusTone.error:
        bg = glass.errorBg;
        fg = glass.error;
        break;
      case StatusTone.primary:
        bg = glass.primaryLight;
        fg = glass.primary;
        break;
      case StatusTone.neutral:
        bg = glass.neutralBg;
        fg = glass.neutral;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

InputDecoration glassInputDecoration(
  BuildContext context, {
  required String hint,
  String? label,
  String? suffixText,
}) {
  final glass = context.glass;
  return InputDecoration(
    labelText: label,
    hintText: hint,
    suffixText: suffixText,
    hintStyle: TextStyle(color: glass.muted, fontSize: 14),
    labelStyle: TextStyle(color: glass.muted, fontSize: 13),
    filled: true,
    fillColor: glass.glassSurfaceMuted,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: glass.borderStrong),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: glass.primary, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: glass.error),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: glass.error, width: 1.5),
    ),
  );
}

Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required String title,
  required Widget Function(BuildContext sheetContext) builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final glass = ctx.glass;
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              decoration: BoxDecoration(
                color: glass.isDark
                    ? const Color(0xFF13182B).withValues(alpha: 0.90)
                    : Colors.white.withValues(alpha: 0.90),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(
                  top: BorderSide(color: glass.glassBorder, width: 1),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: glass.borderStrong,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: glass.foreground,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            icon: Icon(Icons.close_rounded, color: glass.muted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      builder(ctx),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

Future<bool> showGlassConfirmDelete({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Xoá',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final glass = ctx.glass;
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: glass.isDark
                    ? const Color(0xFF151B30).withValues(alpha: 0.92)
                    : Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: glass.glassBorder, width: 1),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: glass.errorBg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(LucideIcons.trash2, size: 18, color: glass.error),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: glass.foreground,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    style: TextStyle(fontSize: 14, color: glass.muted, height: 1.45),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          label: 'Huỷ',
                          variant: AppButtonVariant.secondary,
                          expand: true,
                          onPressed: () => Navigator.of(ctx).pop(false),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          label: confirmLabel,
                          variant: AppButtonVariant.danger,
                          expand: true,
                          onPressed: () => Navigator.of(ctx).pop(true),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
  return result ?? false;
}

class SwipeToDeleteTile extends StatelessWidget {
  final Key itemKey;
  final String itemTitle;
  final String confirmMessage;
  final Future<void> Function() onDelete;
  final Widget child;

  const SwipeToDeleteTile({
    super.key,
    required this.itemKey,
    required this.itemTitle,
    required this.confirmMessage,
    required this.onDelete,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    return Dismissible(
      key: itemKey,
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => showGlassConfirmDelete(
        context: context,
        title: 'Xoá "$itemTitle"?',
        message: confirmMessage,
      ),
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: glass.errorBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.trash2, size: 17, color: glass.error),
            const SizedBox(width: 6),
            Text(
              'Xoá',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: glass.error,
              ),
            ),
          ],
        ),
      ),
      child: child,
    );
  }
}

/// Dynamic Liquid Glass app icon whose gradient and tint adapt visibly to the active background & accent theme.
class TimekeepingBrandIcon extends StatelessWidget {
  final double size;

  const TimekeepingBrandIcon({super.key, this.size = 40});

  Color _enrichIconColor(Color bg, Color accent, bool isDark, {bool secondaryStop = false}) {
    final hsl = HSLColor.fromColor(bg);
    if (isDark) {
      final base = HSLColor.fromAHSL(
        1.0,
        hsl.hue,
        (hsl.saturation * 1.15).clamp(0.30, 0.75),
        (hsl.lightness + 0.10).clamp(0.10, 0.28),
      ).toColor();
      return Color.lerp(base, accent, secondaryStop ? 0.34 : 0.18)!;
    }
    // Neutral light pastel (like pastel_mist #EEF2FF): follow user's chosen accent color visibly
    final isNeutralBluePastel = hsl.lightness > 0.90 && hsl.hue >= 195 && hsl.hue <= 245;
    if (isNeutralBluePastel || hsl.saturation < 0.12) {
      final accentHsl = HSLColor.fromColor(accent);
      if (secondaryStop) {
        return accentHsl
            .withLightness((accentHsl.lightness + 0.14).clamp(0.45, 0.68))
            .toColor();
      }
      return accent;
    }
    final vividBg = HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      (hsl.saturation * 1.15).clamp(0.58, 0.88),
      secondaryStop ? 0.62 : 0.52,
    ).toColor();
    return Color.lerp(vividBg, accent, secondaryStop ? 0.28 : 0.20)!;
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final bg0 = glass.bgColors.first;
    final bg1 = glass.bgColors.length > 1 ? glass.bgColors[1] : glass.primary;
    final c0 = _enrichIconColor(bg0, glass.primary, glass.isDark);
    final c1 = _enrichIconColor(bg1, glass.secondary, glass.isDark, secondaryStop: true);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c0, c1],
        ),
        border: Border.all(
          color: glass.isDark
              ? glass.primary.withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.92),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: c0.withValues(alpha: glass.isDark ? 0.45 : 0.30),
            blurRadius: size * 0.35,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 0.74,
            height: size * 0.74,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.36),
                width: 1,
              ),
            ),
          ),
          Icon(LucideIcons.clock, size: size * 0.52, color: Colors.white),
          Positioned(
            right: size * 0.12,
            bottom: size * 0.12,
            child: Container(
              width: size * 0.31,
              height: size * 0.31,
              decoration: BoxDecoration(
                color: glass.success,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: Icon(
                LucideIcons.check,
                size: size * 0.18,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MonthSwitcherPill extends StatelessWidget {
  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  const MonthSwitcherPill({
    super.key,
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final label = 'T${month.month.toString().padLeft(2, '0')}/${month.year}';
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: glass.glassSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: glass.glassBorder, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: onPrevious,
            icon: Icon(LucideIcons.chevronLeft, size: 16, color: glass.foreground),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: glass.foreground,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: onNext,
            icon: Icon(LucideIcons.chevronRight, size: 16, color: glass.foreground),
          ),
        ],
      ),
    );
  }
}
