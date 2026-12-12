import 'dart:ui';

import 'package:cham_cong/core/database/app_database.dart';
import 'package:cham_cong/core/providers/app_providers.dart';
import 'package:cham_cong/core/services/app_icon_service.dart';
import 'package:cham_cong/core/services/app_update_service.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:cham_cong/features/attendance/presentation/attendance_screen.dart';
import 'package:cham_cong/features/cashflow/presentation/cashflow_screen.dart';
import 'package:cham_cong/features/dashboard/presentation/overview_screen.dart';
import 'package:cham_cong/features/onboarding/presentation/liquid_glass_intro_screen.dart';
import 'package:cham_cong/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final database = await AppDatabase.openLocal();
  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
      ],
      child: const TimekeepingApp(),
    ),
  );
}

class TimekeepingApp extends ConsumerWidget {
  const TimekeepingApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(liquidGlassPaletteProvider);
    final settingsAsync = ref.watch(appSettingsProvider);
    final settings = settingsAsync.value;

    SystemChrome.setApplicationSwitcherDescription(
      ApplicationSwitcherDescription(
        label: 'Timekeeping',
        primaryColor: palette.bgColors.first.toARGB32(),
      ),
    );
    if (settings != null) {
      AppIconService.syncLauncherIcon(settings, palette);
    }

    return MaterialApp(
      title: 'Timekeeping',
      debugShowCheckedModeBanner: false,
      theme: palette.toThemeData(),
      home: settings == null
          ? const LiquidGlassBackground(
              child: Scaffold(
                backgroundColor: Colors.transparent,
                body: Center(child: CircularProgressIndicator()),
              ),
            )
          : (settings.hasSeenIntro
              ? const MainShell()
              : const LiquidGlassIntroScreen()),
    );
  }
}

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  int _tabIndex = 0;
  bool _startupSynced = false;
  String? _notifiedUpdateTag;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initStartupReminders());
  }

  Future<void> _initStartupReminders() async {
    if (_startupSynced || !mounted) return;
    _startupSynced = true;
    final settings = await ref.read(settingsRepositoryProvider).getSettings();
    final notif = ref.read(notificationServiceProvider);
    await notif.requestPermissionOnStartup();
    await notif.syncReminders(enabled: settings.reminderEnabled);

    final update = await AppUpdateService.checkLatestRelease();
    if (update != null && mounted) {
      ref.read(availableUpdateProvider.notifier).setUpdate(update);
      if (_notifiedUpdateTag != update.tagName) {
        _notifiedUpdateTag = update.tagName;
        await notif.showUpdateAvailableNotification(
          tagName: update.tagName,
          releaseNotes: update.releaseNotes,
        );
      }
      if (mounted) {
        await showAppUpdateDialog(context, update);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;

    final pages = [
      RepaintBoundary(
        child: OverviewScreen(
          onGoToCashflow: () => setState(() => _tabIndex = 2),
          onGoToAttendance: () => setState(() => _tabIndex = 1),
        ),
      ),
      const RepaintBoundary(child: AttendanceScreen()),
      const RepaintBoundary(child: CashflowScreen()),
      const RepaintBoundary(child: SettingsScreen()),
    ];

    return LiquidGlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _tabIndex,
            children: pages,
          ),
        ),
        bottomNavigationBar: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: SafeArea(
            top: false,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: (glass.blurSigma + 8).clamp(14, 34),
                  sigmaY: (glass.blurSigma + 8).clamp(14, 34),
                ),
                child: Container(
                  height: 68,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: glass.isDark
                          ? [
                              const Color(0xFF202848).withValues(alpha: 0.62),
                              const Color(0xFF101528).withValues(alpha: 0.50),
                            ]
                          : [
                              Colors.white.withValues(alpha: 0.64),
                              Colors.white.withValues(alpha: 0.36),
                            ],
                    ),
                    border: Border.all(
                      color: glass.isDark
                          ? Colors.white.withValues(alpha: 0.20)
                          : Colors.white.withValues(alpha: 0.88),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: glass.isDark ? 0.38 : 0.08),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      _LiquidGlassNavItem(
                        icon: LucideIcons.layoutDashboard,
                        label: 'Tổng quan',
                        selected: _tabIndex == 0,
                        onTap: () => setState(() => _tabIndex = 0),
                      ),
                      _LiquidGlassNavItem(
                        icon: LucideIcons.calendarCheck,
                        label: 'Chấm công',
                        selected: _tabIndex == 1,
                        onTap: () => setState(() => _tabIndex = 1),
                      ),
                      _LiquidGlassNavItem(
                        icon: LucideIcons.wallet,
                        label: 'Dòng tiền',
                        selected: _tabIndex == 2,
                        onTap: () => setState(() => _tabIndex = 2),
                      ),
                      _LiquidGlassNavItem(
                        icon: LucideIcons.slidersHorizontal,
                        label: 'Cài đặt',
                        selected: _tabIndex == 3,
                        showBadge: ref.watch(availableUpdateProvider) != null,
                        onTap: () => setState(() => _tabIndex = 3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidGlassNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool showBadge;
  final VoidCallback onTap;

  const _LiquidGlassNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    this.showBadge = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final color = selected ? glass.primary : glass.muted;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      glass.primary.withValues(alpha: glass.isDark ? 0.28 : 0.16),
                      glass.primary.withValues(alpha: glass.isDark ? 0.14 : 0.07),
                    ],
                  )
                : null,
            border: selected
                ? Border.all(
                    color: glass.isDark
                        ? glass.primary.withValues(alpha: 0.45)
                        : Colors.white.withValues(alpha: 0.90),
                    width: 1,
                  )
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, size: 20, color: color),
                  if (showBadge)
                    Positioned(
                      right: -4,
                      top: -2,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: glass.error,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: glass.isDark ? const Color(0xFF14192D) : Colors.white,
                            width: 1.2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
