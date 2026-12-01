import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/dashboard/data/dashboard_modules.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';

/// Privacy consent controls, diagnostics links, and delete-all-local-data.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmDeleteAll(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete All Local Data?'),
        content: const Text(
          'This permanently deletes all scan sessions, optical crops, '
          'known-device profiles, PDF reports, and research logs stored on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: SpySenseColors.statusAttention,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Everything'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await ref.read(databaseProvider).deleteAllData();
    try {
      final docs = await getApplicationDocumentsDirectory();
      for (final sub in ['reports', 'optical_crops', 'research_exports']) {
        final dir = Directory(p.join(docs.path, sub));
        if (dir.existsSync()) {
          await dir.delete(recursive: true);
        }
      }
    } catch (_) {}

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All local SpySense data deleted.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final consentAsync = ref.watch(networkDiscoveryConsentProvider);
    final metaAsync = ref.watch(deviceMetadataProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Privacy')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CyberCard(
              gradient: SpySenseColors.heroGradient,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('On-Device Privacy Guarantee', style: textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(AppConstants.localOnlyNotice, style: textTheme.bodyMedium),
                  const SizedBox(height: 10),
                  metaAsync.when(
                    data: (m) => Text(
                      'Device: ${m.phoneModel} • ${m.androidVersion} • v${m.appVersion}',
                      style: textTheme.bodySmall,
                    ),
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            CyberCard(
              child: consentAsync.when(
                data: (consented) => SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Authorised Local-Network Discovery'),
                  subtitle: const Text(
                    'Require explicit confirmation before running mDNS/SSDP discovery.',
                  ),
                  value: consented,
                  onChanged: (v) => ref.read(databaseProvider).setSetting(
                        'authorised_network_consent',
                        v ? 'true' : 'false',
                      ),
                ),
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => const SizedBox.shrink(),
              ),
            ),
            const SizedBox(height: 12),
            CyberCard(
              onTap: () => context.push(SpySenseRoutes.capabilities),
              child: const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.verified_user_outlined),
                title: Text('Device Capabilities & Permissions'),
                trailing: Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: 10),
            CyberCard(
              onTap: () => context.push(SpySenseRoutes.onboarding),
              child: const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.info_outline_rounded),
                title: Text('Onboarding & Methodology Guide'),
                trailing: Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: 20),
            CyberCard(
              borderColor: SpySenseColors.statusAttention.withValues(alpha: 0.45),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Danger Zone',
                    style: textTheme.titleMedium?.copyWith(
                      color: SpySenseColors.statusAttention,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Remove all locally stored scans, optical thumbnails, baselines, PDF reports, and research logs.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: SpySenseColors.statusAttention,
                      ),
                      onPressed: () => _confirmDeleteAll(context, ref),
                      icon: const Icon(Icons.delete_forever_rounded),
                      label: const Text('Delete All Local Data'),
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
