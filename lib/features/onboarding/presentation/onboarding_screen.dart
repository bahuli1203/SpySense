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
    required this.title,
    required this.subtitle,
    required this.description,
    required this.limitation,
    required this.icon,
    required this.accent,
  });

  final String title;
  final String subtitle;
  final String description;
  final String limitation;
  final IconData icon;
  final Color accent;
}

/// Interactive onboarding explaining SpySense inspection modules and limits.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  static const List<_OnboardingSlide> _slides = [
    _OnboardingSlide(
      title: 'Optical Inspection',
      subtitle: 'Camera & Flashlight Glint Analysis',
      description:
          'Uses your phone camera and torch to inspect reflective glints across '
          'multiple angles, extracts 8 optical features in Dart, and classifies '
          'candidates with your bundled ML classifier.',
      limitation:
          'Bright glints can come from screws, mirrors, glass, LEDs, or polished '
          'metal. A camera-lens prediction is only an indicator requiring manual check.',
      icon: Icons.camera_alt_outlined,
      accent: SpySenseColors.cyanHighlight,
    ),
    _OnboardingSlide(
      title: 'Wi-Fi Scanning',
      subtitle: 'Nearby Access Points & Authorised Discovery',
      description:
          'Lists nearby Wi-Fi access points, reads connected network details, '
          'compares against saved baselines, and supports consent-gated local '
          'mDNS/SSDP discovery on networks you are authorised to inspect.',
      limitation:
          'Android OS throttles Wi-Fi scans and restricts details without '
          'location/nearby permissions. SpySense never performs packet sniffing '
          'or unauthorised scanning.',
      icon: Icons.wifi_tethering_rounded,
      accent: SpySenseColors.electricBlue,
    ),
    _OnboardingSlide(
      title: 'Bluetooth LE Scanning',
      subtitle: 'Advertising Beacons & Evidence Tags',
      description:
          'Observes advertising BLE peripherals, RSSI, service UUIDs, and '
          'manufacturer payloads, applying evidence-backed tags while keeping '
          'unverified devices honestly labeled Unknown.',
      limitation:
          'Non-advertising or powered-off devices cannot be seen, and RSSI '
          'alone cannot measure exact physical distance.',
      icon: Icons.bluetooth_searching_rounded,
      accent: SpySenseColors.violetSoft,
    ),
    _OnboardingSlide(
      title: 'Guided Room Sweep',
      subtitle: 'Motion-Sensor Directional Coverage',
      description:
          'Tracks accelerometer, gyroscope, and magnetometer motion to divide '
          'your viewing sphere into 12 directional sectors and record manual '
          'candidate markers.',
      limitation:
          'Phone motion sensors drift over time and track orientation coverage '
          'rather than exact room coordinates.',
      icon: Icons.threesixty_rounded,
      accent: SpySenseColors.statusSuccess,
    ),
    _OnboardingSlide(
      title: 'Privacy & Honest Limits',
      subtitle: '100% On-Device • Zero Cloud Upload',
      description:
          'All scans, ML classification, Drift SQLite history, and PDF reports '
          'stay strictly on your phone. Permissions are requested only when you '
          'choose to use a module.',
      limitation: AppConstants.privacyDisclaimer,
      icon: Icons.shield_outlined,
      accent: SpySenseColors.statusWarning,
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    try {
      await ref
          .read(databaseProvider)
          .setSetting('onboarding_completed', 'true');
    } catch (_) {
      // Allow navigation even if storage fails in restricted environments.
    }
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
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CyberCard(
                          gradient: SpySenseColors.heroGradient,
                          borderColor: slide.accent.withValues(alpha: 0.45),
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            children: [
                              Container(
                                width: 76,
                                height: 76,
                                decoration: BoxDecoration(
                                  color: slide.accent.withValues(alpha: 0.16),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: slide.accent.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Icon(
                                  slide.icon,
                                  size: 38,
                                  color: slide.accent,
                                ),
                              ),
                              const SizedBox(height: 18),
                              StatusPill(
                                label:
                                    'Module ${index + 1} of ${_slides.length}',
                                color: slide.accent,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                slide.title,
                                textAlign: TextAlign.center,
                                style: textTheme.headlineMedium,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                slide.subtitle,
                                textAlign: TextAlign.center,
                                style: textTheme.titleMedium?.copyWith(
                                  color: slide.accent,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                slide.description,
                                textAlign: TextAlign.center,
                                style: textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        CyberCard(
                          borderColor: SpySenseColors.statusWarning
                              .withValues(alpha: 0.4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.info_outline_rounded,
                                color: SpySenseColors.statusWarning,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  slide.limitation,
                                  style: textTheme.bodyMedium,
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
              child: Row(
                children: [
                  Row(
                    children: List.generate(_slides.length, (i) {
                      final active = i == _currentIndex;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.only(right: 6),
                        width: active ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active
                              ? SpySenseColors.cyanHighlight
                              : SpySenseColors.borderSubtle,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      );
                    }),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: () {
                      if (isLast) {
                        _completeOnboarding();
                      } else {
                        _pageController.nextPage(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                        );
                      }
                    },
                    icon: Icon(
                      isLast
                          ? Icons.check_circle_outline_rounded
                          : Icons.arrow_forward_rounded,
                      size: 18,
                    ),
                    label: Text(isLast ? 'Finish' : 'Next'),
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
