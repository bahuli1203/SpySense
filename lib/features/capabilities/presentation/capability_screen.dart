import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/capabilities/data/capability_service.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';

final capabilityReportProvider =
    FutureProvider.autoDispose<CapabilityReport>((ref) {
  return const CapabilityService().checkAll();
});

/// Live hardware, sensor, ML model, and permission diagnostics screen.
class CapabilityScreen extends ConsumerWidget {
  const CapabilityScreen({super.key});

  Color _stateColor(CapabilityState state) {
    switch (state) {
      case CapabilityState.available:
        return SpySenseColors.statusSuccess;
      case CapabilityState.needsRuntimeInit:
        return SpySenseColors.statusNeutral;
      case CapabilityState.permissionRequired:
        return SpySenseColors.statusWarning;
      case CapabilityState.unavailable:
        return SpySenseColors.statusAttention;
    }
  }

  String _stateLabel(CapabilityState state) {
    switch (state) {
      case CapabilityState.available:
        return 'Available';
      case CapabilityState.needsRuntimeInit:
        return 'Runtime Check';
      case CapabilityState.permissionRequired:
        return 'Needs Permission';
      case CapabilityState.unavailable:
        return 'Unavailable';
    }
  }

  Future<void> _requestPermission(
    BuildContext context,
    WidgetRef ref,
    Permission permission,
  ) async {
    if (permission == Permission.bluetoothScan) {
      await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
      ].request();
    } else if (permission == Permission.locationWhenInUse) {
      await [
        Permission.locationWhenInUse,
        Permission.nearbyWifiDevices,
      ].request();
    } else {
      await permission.request();
    }
    ref.invalidate(capabilityReportProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = ref.watch(capabilityReportProvider);
    final classifierAsync = ref.watch(reflectionClassifierProvider);
    final deviceAsync = ref.watch(deviceMetadataProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Device Capabilities'),
        actions: [
          IconButton(
            tooltip: 'Re-check capabilities',
            onPressed: () => ref.invalidate(capabilityReportProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            deviceAsync.when(
              data: (meta) => CyberCard(
                gradient: SpySenseColors.heroGradient,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(meta.phoneModel, style: textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(
                      '${meta.androidVersion} • App ${meta.appVersion}',
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    classifierAsync.when(
                      data: (model) => StatusPill(
                        label: model == null
                            ? 'Optical ML Model Unavailable'
                            : 'ML Model Ready (${model.treeCount} trees)',
                        color: model == null
                            ? SpySenseColors.statusAttention
                            : SpySenseColors.statusSuccess,
                        icon: Icons.psychology_outlined,
                      ),
                      loading: () => const StatusPill(
                        label: 'Loading ML Classifier...',
                        color: SpySenseColors.statusNeutral,
                      ),
                      error: (_, _) => const StatusPill(
                        label: 'Optical ML Model Unavailable',
                        color: SpySenseColors.statusAttention,
                      ),
                    ),
                  ],
                ),
              ),
              loading: () => const CyberCard(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => CyberCard(
                child: Text('Unable to load device metadata: $err'),
              ),
            ),
            const SizedBox(height: 16),
            reportAsync.when(
              data: (report) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Verified Hardware & Permissions (${report.availableCount}/${report.items.length})',
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  for (final item in report.items) ...[
                    CyberCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.title,
                                  style: textTheme.titleMedium,
                                ),
                              ),
                              StatusPill(
                                label: _stateLabel(item.state),
                                color: _stateColor(item.state),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(item.detail, style: textTheme.bodyMedium),
                          if (item.state == CapabilityState.permissionRequired &&
                              item.permission != null) ...[
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: () => _requestPermission(
                                context,
                                ref,
                                item.permission!,
                              ),
                              icon: const Icon(Icons.lock_open_rounded, size: 16),
                              label: const Text('Grant Permission'),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => CyberCard(
                child: Text('Capability probe failed: $err'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
