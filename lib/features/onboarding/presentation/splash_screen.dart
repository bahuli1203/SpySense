import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/features/dashboard/data/dashboard_modules.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';
import 'package:spy_sense/shared/widgets/spy_sense_logo.dart';

/// Animated launch screen presenting the SpySense emblem, name, and tagline.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    this.autoNavigateDelay = const Duration(milliseconds: 2200),
  });

  /// Delay before transitioning automatically to the Dashboard.
  /// Set to `null` in tests or previews that inspect the splash screen directly.
  final Duration? autoNavigateDelay;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeIn;
  Timer? _navigationTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _fadeIn = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );

    final delay = widget.autoNavigateDelay;
    if (delay != null) {
      _navigationTimer = Timer(delay, _goToDashboard);
    }
  }

  void _goToDashboard() {
    if (!mounted) return;
    context.go(SpySenseRoutes.dashboard);
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.25),
            radius: 1.15,
            colors: [
              Color(0xFF13224A),
              SpySenseColors.navySurface,
              SpySenseColors.navyDeep,
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: Column(
              children: [
                const Align(
                  alignment: Alignment.centerRight,
                  child: StatusPill(
                    label: '100% On-Device',
                    color: SpySenseColors.cyanHighlight,
                    icon: Icons.lock_outline_rounded,
                  ),
                ),
                const Spacer(),
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    return Opacity(
                      opacity: 0.35 + 0.65 * _fadeIn.value.clamp(0.0, 1.0),
                      child: SpySenseLogo(
                        size: 132,
                        pulseValue: _controller.value,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 28),
                ShaderMask(
                  shaderCallback: (bounds) {
                    return SpySenseColors.accentGradient.createShader(bounds);
                  },
                  child: const Text(
                    AppConstants.appName,
                    style: TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'SMART PRIVACY SCANNER',
                  style: textTheme.labelLarge?.copyWith(
                    color: SpySenseColors.textSecondary,
                    letterSpacing: 2.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  AppConstants.tagline,
                  textAlign: TextAlign.center,
                  style: textTheme.titleMedium?.copyWith(
                    color: SpySenseColors.cyanHighlight,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: 180,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: const LinearProgressIndicator(
                      minHeight: 4,
                      backgroundColor: SpySenseColors.cardElevated,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        SpySenseColors.cyanHighlight,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: _goToDashboard,
                  child: const Text('Enter Dashboard'),
                ),
                const SizedBox(height: 8),
                Text(
                  AppConstants.privacyDisclaimer,
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
