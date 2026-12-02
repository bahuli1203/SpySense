import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/dashboard/data/dashboard_modules.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';

class _OnboardingSlide {
  const _OnboardingSlide({
    required this.stepBadge,
    required this.title,
    required this.description,
    required this.tip,
    required this.icon,
    required this.accent,
  });

  final String stepBadge;
  final String title;
  final String description;
  final String tip;
  final IconData icon;
  final Color accent;
}

/// Clean, animated 4-slide walkthrough written in everyday language.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  final PageController _pageController = PageController();
  late final AnimationController _pulseController;
  int _currentIndex = 0;

  static const List<_OnboardingSlide> _slides = [
    _OnboardingSlide(
      stepBadge: 'Step 1 & 2',
      title: 'Spot Hidden Lenses',
      description:
          'Slowly pan your phone around the room with the flashlight on. '
          'Tiny camera lenses reflect light differently than walls or screens, '
          'and SpySense scores every area automatically.',
      tip: 'Mirrors, screws, and glass can also shine—always check flagged spots with your eyes.',
      icon: Icons.threesixty_rounded,
      accent: SpySenseColors.electricBlue,
    ),
    _OnboardingSlide(
      stepBadge: 'Step 3',
      title: 'Check Wi-Fi & Devices',
      description:
          'See nearby Wi-Fi networks and look for gadgets connected to the '
          'Wi-Fi you are using—including smart TVs or devices advertising video streams.',
      tip: 'You can mark your own router and phone as Trusted so unfamiliar items stand out.',
      icon: Icons.wifi_tethering_rounded,
      accent: SpySenseColors.statusNeutral,
    ),
    _OnboardingSlide(
      stepBadge: 'Step 4',
      title: 'Find Nearby Trackers',
      description:
          'Check for active Bluetooth trackers, wireless mics, or smart gadgets '
          'close to you and see simple distance hints like Very Close or Nearby.',
      tip: 'Devices that are turned off or not broadcasting cannot be seen.',
      icon: Icons.bluetooth_searching_rounded,
      accent: SpySenseColors.statusSuccess,
    ),
    _OnboardingSlide(
      stepBadge: '100% Private',
      title: 'Stays on Your Phone',
      description:
          'Everything stays strictly on your device—no account, no cloud upload, '
          'and you can create a simple PDF summary with 1–2 photos anytime.',
      tip: AppConstants.privacyDisclaimer,
      icon: Icons.verified_user_outlined,
      accent: SpySenseColors.statusWarning,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    try {
      await ref
          .read(databaseProvider)
          .setSetting('onboarding_completed', 'true');
    } catch (_) {}
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(SpySenseRoutes.dashboard);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isLast = _currentIndex == _slides.length - 1;

    return Scaffold(
      appBar: AppBar(
        title: const Text('How SpySense Works'),
        actions: [
          TextButton(
            onPressed: _completeOnboarding,
            child: const Text('Skip'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _slides.length,
                onPageChanged: (index) {
                  setState(() => _currentIndex = index);
                },
                itemBuilder: (context, index) {
                  final slide = _slides[index];
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedBuilder(
                          animation: _pulseController,
                          builder: (context, _) {
                            final scale = 1.0 + 0.04 * _pulseController.value;
                            return Center(
                              child: Transform.scale(
                                scale: scale,
                                child: Container(
                                  width: 112,
                                  height: 112,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: slide.accent.withValues(alpha: 0.10),
                                    border: Border.all(
                                      color: slide.accent.withValues(alpha: 0.28),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Icon(
                                    slide.icon,
                                    size: 48,
                                    color: slide.accent,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 22),
                        Center(
                          child: StatusPill(
                            label: slide.stepBadge,
                            color: slide.accent,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          slide.title,
                          textAlign: TextAlign.center,
                          style: textTheme.headlineMedium?.copyWith(
                            fontSize: 26,
                          ),
                        ),
                        const SizedBox(height: 12),
                        CyberCard(
                          padding: const EdgeInsets.all(18),
                          child: Text(
                            slide.description,
                            textAlign: TextAlign.center,
                            style: textTheme.bodyMedium?.copyWith(
                              color: SpySenseColors.textPrimary,
                              fontSize: 15,
                              height: 1.55,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        CyberCard(
                          padding: const EdgeInsets.all(14),
                          borderColor: slide.accent.withValues(alpha: 0.25),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.lightbulb_outline_rounded,
                                size: 18,
                                color: slide.accent,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  slide.tip,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: SpySenseColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_slides.length, (i) {
                      final active = i == _currentIndex;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active
                              ? SpySenseColors.electricBlue
                              : SpySenseColors.borderSubtle,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: isLast
                          ? _completeOnboarding
                          : () {
                              _pageController.nextPage(
                                duration: const Duration(milliseconds: 280),
                                curve: Curves.easeOutCubic,
                              );
                            },
                      child: Text(isLast ? 'Get Started' : 'Next'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
