import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/dashboard/data/dashboard_modules.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';
import 'package:spy_sense/shared/widgets/spy_sense_logo.dart';

/// Clean, uncluttered home screen centered around the 4-step room check.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final sessionsAsync = ref.watch(scanSessionsProvider);
    final lastSession = sessionsAsync.value?.firstOrNull;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const SpySenseLogo(size: 30, showGlow: false),
            const SizedBox(width: 10),
            Text(
              AppConstants.appName,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'How It Works',
            onPressed: () => context.push(SpySenseRoutes.onboarding),
            icon: const Icon(Icons.help_outline_rounded),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push(SpySenseRoutes.settings),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            CyberCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const StatusPill(
                    label: 'Private • Stays on Your Phone',
                    color: SpySenseColors.statusSuccess,
                    icon: Icons.lock_outline_rounded,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Check This Room',
                    style: textTheme.headlineMedium?.copyWith(fontSize: 26),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Follow 4 simple steps to check for hidden camera reflections, '
                    'unfamiliar Wi-Fi networks, and nearby trackers.',
                    style: textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () =>
                          context.push(SpySenseRoutes.newInspection),
                      icon: const Icon(Icons.play_arrow_rounded, size: 22),
                      label: const Text('Start 4-Step Room Check'),
                    ),
                  ),
                  if (lastSession != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Last check: ${lastSession.startedAt.toLocal().toString().substring(0, 16)}',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'How the 4-Step Check Works',
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            CyberCard(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
              child: Column(
                children: [
                  _StepRow(
                    stepNumber: '1',
                    title: 'Room Sweep',
                    subtitle: 'Slowly point your camera around the room',
                    onTap: () => context.push(SpySenseRoutes.roomSweep),
                  ),
                  const Divider(height: 1, color: SpySenseColors.borderSubtle),
                  _StepRow(
                    stepNumber: '2',
                    title: 'Close-Up Lens Check',
                    subtitle: 'Check any shiny spot closer with flash',
                    onTap: () => context.push(SpySenseRoutes.optical),
                  ),
                  const Divider(height: 1, color: SpySenseColors.borderSubtle),
                  _StepRow(
                    stepNumber: '3',
                    title: 'Wi-Fi Check',
                    subtitle: 'See unfamiliar networks nearby',
                    onTap: () => context.push(SpySenseRoutes.wifi),
                  ),
                  const Divider(height: 1, color: SpySenseColors.borderSubtle),
                  _StepRow(
                    stepNumber: '4',
                    title: 'Bluetooth Check',
                    subtitle: 'Spot nearby trackers or wireless gadgets',
                    onTap: () => context.push(SpySenseRoutes.bluetooth),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            CyberCard(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.description_outlined, size: 20),
                    title: const Text('Past Reports'),
                    subtitle: const Text('View or share saved room summaries'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push(SpySenseRoutes.reports),
                  ),
                  const Divider(height: 1, color: SpySenseColors.borderSubtle),
                  ListTile(
                    leading: const Icon(Icons.devices_other_rounded, size: 20),
                    title: const Text('Trusted Devices'),
                    subtitle: const Text('Save your own Wi-Fi and gadgets'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push(SpySenseRoutes.knownDevices),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              AppConstants.privacyDisclaimer,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.stepNumber,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String stepNumber;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: SpySenseColors.cardElevated,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: SpySenseColors.borderSubtle),
              ),
              alignment: Alignment.center,
              child: Text(
                stepNumber,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: SpySenseColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleMedium?.copyWith(fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: textTheme.bodySmall),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: SpySenseColors.textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
