import 'package:cham_cong/core/providers/app_providers.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class LiquidGlassIntroScreen extends ConsumerStatefulWidget {
  final VoidCallback? onCompleted;

  const LiquidGlassIntroScreen({super.key, this.onCompleted});

  @override
  ConsumerState<LiquidGlassIntroScreen> createState() => _LiquidGlassIntroScreenState();
}

class _LiquidGlassIntroScreenState extends ConsumerState<LiquidGlassIntroScreen> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;
  bool _finishing = false;

  static const _slides = [
    (
      icon: LucideIcons.fingerprint,
      badge: 'Bước 1 / 3 · Chấm công',
      title: 'Chấm công CTV & đối soát vân tay',
      desc:
          'Ghi nhận linh hoạt 0.5 hoặc 1.0 công, giờ vào/ra và theo dõi tiến độ định mức tháng. Dễ dàng tùy chỉnh mức lương CTV hoặc chuyển sang chế độ Chính thức.',
    ),
    (
      icon: LucideIcons.mic,
      badge: 'Bước 2 / 3 · Dòng tiền & Giọng nói',
      title: 'Ghi thu chi bằng giọng nói trong 3 giây',
      desc:
          'Chỉ cần nói “Cơm trưa 45k đi làm”, Timekeeping tự hiểu số tiền và danh mục. Tách rõ khoản cố định, chi tiêu hàng ngày và quỹ tiết kiệm.',
    ),
    (
      icon: LucideIcons.bellRing,
      badge: 'Bước 3 / 3 · Nhắc nhở & Liquid Glass',
      title: 'Nhắc đúng giờ, đổi màu nền tùy thích',
      desc:
          'Tự động nhắc chấm công lúc 8h sáng, nhắc ghi thu chi trong khung 6h–24h và cho phép đổi bảng màu nền Liquid Glass theo phong cách riêng.',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finishIntro() async {
    if (_finishing) return;
    setState(() => _finishing = true);

    final settings = await ref.read(settingsRepositoryProvider).getSettings();
    final notif = ref.read(notificationServiceProvider);
    await notif.requestPermissionOnStartup();
    await notif.syncReminders(enabled: settings.reminderEnabled);

    await ref.read(settingsRepositoryProvider).saveSettings(
          settings.copyWith(hasSeenIntro: true),
        );

    if (mounted) {
      setState(() => _finishing = false);
      widget.onCompleted?.call();
    }
  }

  void _nextOrFinish() {
    if (_pageIndex < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finishIntro();
    }
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final isLast = _pageIndex == _slides.length - 1;

    return LiquidGlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              children: [
                // Top Brand Row + Skip
                Row(
                  children: [
                    const TimekeepingBrandIcon(size: 42),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Timekeeping',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: glass.foreground,
                            ),
                          ),
                          Text(
                            'Chấm công & Dòng tiền cá nhân',
                            style: TextStyle(fontSize: 12, color: glass.muted),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _finishing ? null : _finishIntro,
                      child: Text(
                        'Bỏ qua',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: glass.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Main Liquid Glass PageView
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: _slides.length,
                    onPageChanged: (idx) => setState(() => _pageIndex = idx),
                    itemBuilder: (ctx, idx) {
                      final slide = _slides[idx];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: GlassCard(
                          borderRadius: 28,
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 92,
                                height: 92,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      glass.primary.withValues(alpha: 0.24),
                                      glass.primary.withValues(alpha: 0.08),
                                    ],
                                  ),
                                  border: Border.all(color: glass.glassBorder, width: 1.5),
                                ),
                                child: Icon(slide.icon, size: 40, color: glass.primary),
                              ),
                              const SizedBox(height: 24),
                              StatusPill(label: slide.badge, tone: StatusTone.primary),
                              const SizedBox(height: 14),
                              Text(
                                slide.title,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w600,
                                  color: glass.foreground,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                slide.desc,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: glass.muted,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 18),

                // Indicator pills
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(_slides.length, (i) {
                    final active = i == _pageIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: active ? 26 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: active ? glass.primary : glass.foreground.withValues(alpha: 0.18),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 18),

                // Primary CTA
                AppButton(
                  label: _finishing
                      ? 'Đang chuẩn bị...'
                      : (isLast ? 'Bắt đầu & Cấp quyền thông báo' : 'Tiếp tục'),
                  icon: isLast ? LucideIcons.check : LucideIcons.arrowRight,
                  variant: AppButtonVariant.primary,
                  expand: true,
                  minHeight: 48,
                  onPressed: _finishing ? null : _nextOrFinish,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
