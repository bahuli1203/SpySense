import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';
import 'package:uuid/uuid.dart';

/// Location profile and baseline known-device management screen.
class KnownDevicesScreen extends ConsumerStatefulWidget {
  const KnownDevicesScreen({super.key});

  @override
  ConsumerState<KnownDevicesScreen> createState() => _KnownDevicesScreenState();
}

class _KnownDevicesScreenState extends ConsumerState<KnownDevicesScreen> {
  Future<void> _createProfileDialog() async {
    final nameCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Location Profile'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Location Name (e.g., Home Study, Hotel Room)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notesCtrl,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (created == true && nameCtrl.text.trim().isNotEmpty) {
      final db = ref.read(databaseProvider);
      final id = const Uuid().v4();
      await db.upsertLocationProfile(
        LocationProfileRecord(
          id: id,
          name: nameCtrl.text.trim(),
          notes: notesCtrl.text.trim(),
          createdAt: DateTime.now(),
        ),
      );
      await db.setSetting('active_profile_id', id);
    }
    nameCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _addKnownDeviceDialog(String profileId) async {
    final nameCtrl = TextEditingController();
    final idCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var sourceType = 'wifi';

    final added = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Mark Known Device'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: sourceType,
                decoration: const InputDecoration(labelText: 'Source Type'),
                items: const [
                  DropdownMenuItem(value: 'wifi', child: Text('Wi-Fi (BSSID)')),
                  DropdownMenuItem(value: 'ble', child: Text('Bluetooth LE')),
                  DropdownMenuItem(value: 'mdns', child: Text('mDNS / SSDP')),
                ],
                onChanged: (v) {
                  if (v != null) setModalState(() => sourceType = v);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Device Label'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: idCtrl,
                decoration: const InputDecoration(
                  labelText: 'Identifier (BSSID / BLE ID)',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (added == true && idCtrl.text.trim().isNotEmpty) {
      await ref.read(databaseProvider).upsertKnownDevice(
            KnownDeviceRecord(
              id: const Uuid().v4(),
              profileId: profileId,
              sourceType: sourceType,
              identifier: idCtrl.text.trim(),
              displayName: nameCtrl.text.trim().isEmpty
                  ? idCtrl.text.trim()
                  : nameCtrl.text.trim(),
              notes: notesCtrl.text.trim(),
              createdAt: DateTime.now(),
            ),
          );
      setState(() {});
    }
    nameCtrl.dispose();
    idCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _saveLatestSessionAsBaseline(String profileId) async {
    final db = ref.read(databaseProvider);
    final sessions = await db.getScanSessions();
    if (sessions.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No scan session recorded yet to import as baseline.'),
          ),
        );
      }
      return;
    }

    final devices = await db.getDeviceObservations(sessions.first.id);
    if (devices.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Latest scan session has no Wi-Fi/BLE observations.'),
          ),
        );
      }
      return;
    }

    for (final dev in devices) {
      await db.upsertKnownDevice(
        KnownDeviceRecord(
          id: '${profileId}_${dev.sourceType}_${dev.identifier}'.hashCode.toString(),
          profileId: profileId,
          sourceType: dev.sourceType,
          identifier: dev.identifier,
          displayName: dev.displayName,
          notes: 'Imported from baseline scan',
          createdAt: DateTime.now(),
        ),
      );
    }

    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saved ${devices.length} observed device(s) into profile baseline.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profilesAsync = ref.watch(locationProfilesProvider);
    final activeIdAsync = ref.watch(activeProfileIdProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Known Devices & Baselines'),
        actions: [
          IconButton(
            tooltip: 'New Profile',
            onPressed: _createProfileDialog,
            icon: const Icon(Icons.add_location_alt_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: profilesAsync.when(
          data: (profiles) {
            final activeId = activeIdAsync.value;
            if (profiles.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: CyberCard(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.devices_other_rounded,
                          size: 40,
                          color: SpySenseColors.cyanHighlight,
                        ),
                        const SizedBox(height: 12),
                        Text('No Location Profiles', style: textTheme.titleLarge),
                        const SizedBox(height: 6),
                        Text(
                          'Create a location profile to save baselines and mark known devices. New devices in future scans are highlighted neutrally, never automatically treated as threats.',
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _createProfileDialog,
                          icon: const Icon(Icons.add),
                          label: const Text('Create Profile'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            final selectedProfile = profiles.firstWhere(
              (p) => p.id == activeId,
              orElse: () => profiles.first,
            );

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('Location Profiles', style: textTheme.titleMedium),
                const SizedBox(height: 8),
                for (final p in profiles) ...[
                  CyberCard(
                    onTap: () => ref
                        .read(databaseProvider)
                        .setSetting('active_profile_id', p.id),
                    borderColor: p.id == selectedProfile.id
                        ? SpySenseColors.cyanHighlight.withValues(alpha: 0.6)
                        : SpySenseColors.borderSubtle,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.name, style: textTheme.titleMedium),
                              if (p.notes.isNotEmpty)
                                Text(p.notes, style: textTheme.bodySmall),
                            ],
                          ),
                        ),
                        if (p.id == selectedProfile.id)
                          const StatusPill(
                            label: 'Active',
                            color: SpySenseColors.cyanHighlight,
                          ),
                        IconButton(
                          tooltip: 'Delete Profile',
                          onPressed: () => ref
                              .read(databaseProvider)
                              .deleteLocationProfile(p.id),
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => _addKnownDeviceDialog(selectedProfile.id),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add Known Device'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _saveLatestSessionAsBaseline(selectedProfile.id),
                      icon: const Icon(Icons.save_alt_rounded, size: 18),
                      label: const Text('Save Latest Scan Baseline'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FutureBuilder<List<KnownDeviceRecord>>(
                  future: ref
                      .read(databaseProvider)
                      .getKnownDevices(selectedProfile.id),
                  builder: (context, snap) {
                    final devices = snap.data ?? const [];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Known Devices in "${selectedProfile.name}" (${devices.length})',
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        if (devices.isEmpty)
                          const CyberCard(
                            child: Text('No known devices saved in this profile yet.'),
                          )
                        else
                          for (final d in devices) ...[
                            CyberCard(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          d.displayName,
                                          style: textTheme.titleMedium,
                                        ),
                                        Text(
                                          '${d.sourceType.toUpperCase()} • ${d.identifier}',
                                          style: textTheme.bodySmall,
                                        ),
                                        if (d.notes.isNotEmpty)
                                          Text(d.notes, style: textTheme.bodySmall),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Remove',
                                    onPressed: () async {
                                      await ref
                                          .read(databaseProvider)
                                          .deleteKnownDevice(d.id);
                                      setState(() {});
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                      ],
                    );
                  },
                ),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Failed to load profiles: $e')),
        ),
      ),
    );
  }
}
