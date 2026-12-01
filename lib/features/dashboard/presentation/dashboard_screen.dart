import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/models/inspection_module.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/dashboard/data/dashboard_modules.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';
import 'package:spy_sense/shared/widgets/spy_sense_logo.dart';

/// Primary SpySense command dashboard displaying inspection modules and live status.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final sessionsAsync = ref.watch(scanSessionsProvider);
    final classifierAsync = ref.watch(reflectionClassifierProvider);

    final lastSession = sessionsAsync.value?.firstOrNull;
    final mlModel = classifierAsync.value;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const SpySenseLogo(size: 34, showGlow: false),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppConstants.appName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const Text(
                    'Smart Privacy Scanner',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: SpySenseColors.cyanHighlight,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'How SpySense Works',
            onPressed: () => context.push(SpySenseRoutes.onboarding),
            icon: const Icon(Icons.help_outline_rounded),
          ),
          IconButton(
            tooltip: 'Device Capabilities',
            onPressed: () => context.push(SpySenseRoutes.capabilities),
            icon: const Icon(Icons.verified_user_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _HeroInspectionCard(
                    mlReady: mlModel != null,
                    mlLoading: classifierAsync.isLoading,
                    onStartInspection: () =>
                        context.push(SpySenseRoutes.newInspection),
                    onCheckCapabilities: () =>
                        context.push(SpySenseRoutes.capabilities),
                  ),
                  const SizedBox(height: 14),
                  _StatusOverviewRow(
                    lastInspectionLabel: lastSession == null
                        ? 'None recorded'
                        : lastSession.startedAt
                            .toLocal()
                            .toString()
                            .substring(0, 16),
                    lastInspectionCaption: lastSession == null
                        ? 'Tap for reports'
                        : 'Coverage ${lastSession.roomCoveragePercent.toStringAsFixed(0)}%',
                    mlStatusLabel: classifierAsync.isLoading
                        ? 'Loading ML...'
                        : (mlModel != null ? 'ML Ready' : 'ML Unavailable'),
                    mlStatusAccent: mlModel != null
                        ? SpySenseColors.statusSuccess
                        : SpySenseColors.statusWarning,
                    onCapabilitiesTap: () =>
                        context.push(SpySenseRoutes.capabilities),
                    onHistoryTap: () => context.push(SpySenseRoutes.reports),
                  ),
                  const SizedBox(height: 22),
                  const _SectionHeader(
                    title: 'Inspection Modules',
                    trailing: '4 Sensors',
                  ),
                  const SizedBox(height: 12),
                  _ModuleGrid(modules: DashboardModules.scanModules),
                  const SizedBox(height: 22),
                  const _SectionHeader(
                    title: 'Workspace & Tools',
                    trailing: 'On-Device',
                  ),
                  const SizedBox(height: 12),
                  _ModuleGrid(modules: DashboardModules.managementModules),
                  const SizedBox(height: 20),
                  CyberCard(
                    borderColor:
                        SpySenseColors.statusWarning.withValues(alpha: 0.35),
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.shield_outlined,
                          size: 18,
                          color: SpySenseColors.statusWarning,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            AppConstants.privacyDisclaimer,
                            style: textTheme.bodySmall?.copyWith(
                              color: SpySenseColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroInspectionCard extends StatelessWidget {
  const _HeroInspectionCard({
    required this.mlReady,
    required this.mlLoading,
    required this.onStartInspection,
    required this.onCheckCapabilities,
  });

  final bool mlReady;
  final bool mlLoading;
  final VoidCallback onStartInspection;
  final VoidCallback onCheckCapabilities;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return CyberCard(
      onTap: onStartInspection,
      gradient: SpySenseColors.heroGradient,
      borderColor: SpySenseColors.cyanHighlight.withValues(alpha: 0.4),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                const StatusPill(
                  label: 'Local-Only Engine',
                  color: SpySenseColors.cyanHighlight,
                  icon: Icons.lock_outline_rounded,
                ),
                StatusPill(
                  label: mlLoading
                      ? 'Loading Classifier'
                      : (mlReady ? 'Offline RF Model Ready' : 'ML Offline'),
                  color: mlReady
                      ? SpySenseColors.statusSuccess
                      : SpySenseColors.violetSoft,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Start New Inspection',
            style: textTheme.headlineMedium?.copyWith(fontSize: 24),
          ),
          const SizedBox(height: 6),
          Text(
            'Run a guided room privacy check across optical reflections, '
            'Wi-Fi access points, Bluetooth LE beacons, and directional sweep.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onStartInspection,
                  icon: const Icon(Icons.radar_rounded, size: 20),
                  label: const Text(
                    'Scan Now',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: OutlinedButton.icon(
                  onPressed: onCheckCapabilities,
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: const Text(
                    'Capabilities',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusOverviewRow extends StatelessWidget {
  const _StatusOverviewRow({
    required this.lastInspectionLabel,
    required this.lastInspectionCaption,
    required this.mlStatusLabel,
    required this.mlStatusAccent,
    required this.onCapabilitiesTap,
    required this.onHistoryTap,
  });

  final String lastInspectionLabel;
  final String lastInspectionCaption;
  final String mlStatusLabel;
  final Color mlStatusAccent;
  final VoidCallback onCapabilitiesTap;
  final VoidCallback onHistoryTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: CyberCard(
            onTap: onHistoryTap,
            padding: const EdgeInsets.all(14),
            child: _MetricContent(
              icon: Icons.history_rounded,
              accent: SpySenseColors.statusNeutral,
              label: 'Last Inspection',
              value: lastInspectionLabel,
              caption: lastInspectionCaption,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: CyberCard(
            onTap: onCapabilitiesTap,
            padding: const EdgeInsets.all(14),
            child: _MetricContent(
              icon: Icons.memory_rounded,
              accent: mlStatusAccent,
              label: 'Module Availability',
              value: mlStatusLabel,
              caption: 'Tap to check hardware',
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricContent extends StatelessWidget {
  const _MetricContent({
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
    required this.caption,
  });

  final IconData icon;
  final Color accent;
  final String label;
  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: textTheme.bodySmall?.copyWith(
                  color: SpySenseColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: textTheme.titleMedium?.copyWith(color: accent),
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          caption,
          style: textTheme.bodySmall,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.trailing,
  });

  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleLarge?.copyWith(fontSize: 18),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          trailing,
          style: textTheme.bodySmall?.copyWith(
            color: SpySenseColors.cyanHighlight,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ModuleGrid extends StatelessWidget {
  const _ModuleGrid({required this.modules});

  final List<InspectionModule> modules;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth >= 900
            ? 4
            : (constraints.maxWidth >= 600 ? 3 : 2);

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: modules.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 152,
          ),
          itemBuilder: (context, index) {
            final module = modules[index];
            return _ModuleCard(
              module: module,
              onTap: () => context.push(module.route),
            );
          },
        );
      },
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.module,
    required this.onTap,
  });

  final InspectionModule module;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return CyberCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: module.accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: module.accentColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(module.icon, color: module.accentColor, size: 22),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  module.phaseLabel,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: SpySenseColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          Text(
            module.title,
            style: textTheme.titleMedium?.copyWith(fontSize: 15),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            module.subtitle,
            style: textTheme.bodySmall?.copyWith(
              color: SpySenseColors.textSecondary,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
