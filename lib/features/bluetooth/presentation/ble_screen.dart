import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/bluetooth/data/ble_scanner_service.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';
import 'package:uuid/uuid.dart';

/// Bluetooth Low Energy advertising scanner with evidence-based tagging.
class BleScreen extends ConsumerStatefulWidget {
  const BleScreen({super.key, this.sessionId});

  final String? sessionId;

  @override
  ConsumerState<BleScreen> createState() => _BleScreenState();
}

class _BleScreenState extends ConsumerState<BleScreen> {
  final BleScannerService _service = const BleScannerService();
  bool _scanning = false;
  List<BleObservedDevice> _devices = const [];
  String? _unavailableReason;
  bool _bluetoothTurnedOff = false;
  bool _needsPermissionSettings = false;
  String? _activeSessionId;

  @override
  void initState() {
    super.initState();
    _activeSessionId = widget.sessionId;
  }

  Future<Set<String>> _loadKnownIds() async {
    final profileId = await ref.read(activeProfileIdProvider.future);
    if (profileId == null) return const {};
    final known = await ref.read(databaseProvider).getKnownDevices(profileId);
    return known.map((k) => k.identifier.toLowerCase()).toSet();
  }

  Future<void> _runScan() async {
    setState(() {
      _scanning = true;
      _unavailableReason = null;
      _bluetoothTurnedOff = false;
      _needsPermissionSettings = false;
    });
    final knownIds = await _loadKnownIds();
    final outcome = await _service.scan(knownIdentifiers: knownIds);

    await _persistDevices(outcome.devices);

    if (!mounted) return;
    setState(() {
      _scanning = false;
      _devices = outcome.devices;
      _unavailableReason = outcome.unavailableReason;
      _bluetoothTurnedOff = outcome.bluetoothTurnedOff;
      _needsPermissionSettings = outcome.needsPermissionSettings;
    });
  }

  Future<void> _persistDevices(List<BleObservedDevice> devices) async {
    if (devices.isEmpty) return;
    final db = ref.read(databaseProvider);
    final sessionId = _activeSessionId ??= const Uuid().v4();
    final existing = await db.getScanSessions();
    if (!existing.any((s) => s.id == sessionId)) {
      final meta = await ref.read(deviceMetadataProvider.future);
      await db.upsertScanSession(
        ScanSessionRecord(
          id: sessionId,
          startedAt: DateTime.now(),
          durationSeconds: 0,
          phoneModel: meta.phoneModel,
          androidVersion: meta.androidVersion,
          modulesExecutedJson: jsonEncode(['ble']),
          roomCoveragePercent: 0,
          summaryNotes: 'Bluetooth LE scan session',
        ),
      );
    }

    for (final dev in devices) {
      await db.insertDeviceObservation(
        DeviceObservationRecord(
          id: 'ble_${sessionId}_${dev.deviceId}',
          sessionId: sessionId,
          sourceType: 'ble',
          identifier: dev.deviceId,
          displayName: dev.name,
          rssi: dev.rssi,
          securityOrCategory: dev.activityHint,
          rawMetadataJson: jsonEncode({
            'serviceUuids': dev.serviceUuids,
            'manufacturerData': dev.manufacturerDataHex
                .map((k, v) => MapEntry(k.toString(), v)),
            'evidenceReason': dev.evidenceReason,
            'connectable': dev.connectable,
          }),
          isKnown: dev.isKnown,
          observedAt: DateTime.now(),
        ),
      );
    }
  }

  Future<void> _markKnown(BleObservedDevice device) async {
    final db = ref.read(databaseProvider);
    var profileId = await ref.read(activeProfileIdProvider.future);
    if (profileId == null) {
      profileId = const Uuid().v4();
      await db.upsertLocationProfile(
        LocationProfileRecord(
          id: profileId,
          name: 'Default Location',
          notes: 'Created while saving known BLE device',
          createdAt: DateTime.now(),
        ),
      );
      await db.setSetting('active_profile_id', profileId);
    }
    await db.upsertKnownDevice(
      KnownDeviceRecord(
        id: const Uuid().v4(),
        profileId: profileId,
        sourceType: 'ble',
        identifier: device.deviceId,
        displayName: device.name,
        notes: 'Category: ${device.category.label}',
        createdAt: DateTime.now(),
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved "${device.name}" as Known.')),
      );
      await _runScan();
    }
  }

  Color _categoryColor(BleDeviceCategory category) {
    switch (category) {
      case BleDeviceCategory.trackerLike:
        return SpySenseColors.statusWarning;
      case BleDeviceCategory.audioCandidate:
        return SpySenseColors.cyanHighlight;
      case BleDeviceCategory.wearable:
        return SpySenseColors.electricBlue;
      case BleDeviceCategory.unknown:
        return SpySenseColors.textSecondary;
    }
  }

  String _friendlyCategory(BleDeviceCategory category) {
    switch (category) {
      case BleDeviceCategory.trackerLike:
        return 'Possible Tracker';
      case BleDeviceCategory.audioCandidate:
        return 'Audio Device';
      case BleDeviceCategory.wearable:
        return 'Watch / Band';
      case BleDeviceCategory.unknown:
        return 'Other Gadget';
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Bluetooth Check')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CyberCard(
              gradient: SpySenseColors.heroGradient,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Nearby Bluetooth Gadgets', style: textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(
                    'Checks for active Bluetooth devices close to you, such as trackers, wireless audio, or smart gadgets.',
                    style: textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _scanning ? null : _runScan,
                      icon: const Icon(Icons.bluetooth_searching_rounded),
                      label: Text(
                        _scanning ? 'Checking Nearby (5s)...' : 'Check Nearby Bluetooth',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_unavailableReason != null) ...[
              const SizedBox(height: 12),
              CyberCard(
                borderColor: SpySenseColors.statusWarning.withValues(alpha: 0.45),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _unavailableReason!,
                      style: textTheme.bodyMedium?.copyWith(
                        color: SpySenseColors.statusWarning,
                      ),
                    ),
                    if (_bluetoothTurnedOff || _needsPermissionSettings) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        children: [
                          if (_bluetoothTurnedOff)
                            FilledButton(
                              onPressed: () async {
                                try {
                                  await FlutterBluePlus.turnOn();
                                  await _runScan();
                                } catch (_) {}
                              },
                              child: const Text('Turn On Bluetooth'),
                            ),
                          if (_needsPermissionSettings)
                            OutlinedButton(
                              onPressed: openAppSettings,
                              child: const Text('Open App Settings'),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Found Nearby (${_devices.length})',
              style: textTheme.titleLarge?.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 8),
            if (_devices.isEmpty)
              const CyberCard(
                child: Text(
                  'No Bluetooth gadgets checked yet. Tap "Check Nearby Bluetooth" to see what is broadcasting around you.',
                ),
              )
            else
              for (final dev in _devices) ...[
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: _categoryColor(dev.category).withValues(alpha: 0.4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              dev.name == 'Unnamed BLE Device'
                                  ? 'Unnamed Gadget'
                                  : dev.name,
                              style: textTheme.titleMedium,
                            ),
                          ),
                          StatusPill(
                            label: dev.activityHint,
                            color: dev.activityHint.contains('Camera')
                                ? SpySenseColors.statusAttention
                                : _categoryColor(dev.category),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Distance hint: ${BleScannerService.proximityLabel(dev.rssi)}',
                        style: textTheme.bodySmall?.copyWith(
                          color: SpySenseColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          StatusPill(
                            label: dev.isKnown ? 'Trusted' : 'New / Unfamiliar',
                            color: dev.isKnown
                                ? SpySenseColors.statusSuccess
                                : SpySenseColors.statusNeutral,
                          ),
                          const Spacer(),
                          if (!dev.isKnown)
                            OutlinedButton.icon(
                              onPressed: () => _markKnown(dev),
                              icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                              label: const Text('Mark Trusted'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }
}
