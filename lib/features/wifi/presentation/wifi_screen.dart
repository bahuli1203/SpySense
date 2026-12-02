import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/wifi/data/wifi_scanner_service.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';
import 'package:uuid/uuid.dart';

/// Wi-Fi access point scanner, baseline comparator, and consent-gated local
/// discovery screen.
class WifiScreen extends ConsumerStatefulWidget {
  const WifiScreen({super.key, this.sessionId});

  final String? sessionId;

  @override
  ConsumerState<WifiScreen> createState() => _WifiScreenState();
}

class _WifiScreenState extends ConsumerState<WifiScreen> {
  final WifiScannerService _service = const WifiScannerService();
  bool _scanning = false;
  bool _discoveringLocal = false;
  ConnectedWifiSnapshot? _connected;
  List<WifiApObservation> _aps = const [];
  List<LocalServiceObservation> _services = const [];
  String? _unavailableReason;
  bool _needsPermissionSettings = false;
  String? _activeSessionId;

  @override
  void initState() {
    super.initState();
    _activeSessionId = widget.sessionId;
    _loadConnectedOnly();
  }

  Future<void> _loadConnectedOnly() async {
    final info = await _service.readConnectedInfo();
    if (mounted) {
      setState(() => _connected = info);
    }
  }

  Future<Set<String>> _loadKnownIdentifiers() async {
    final db = ref.read(databaseProvider);
    final profileId = await ref.read(activeProfileIdProvider.future);
    if (profileId == null) return const {};
    final known = await db.getKnownDevices(profileId);
    return known.map((k) => k.identifier.toLowerCase()).toSet();
  }

  Future<void> _runWifiScan() async {
    setState(() {
      _scanning = true;
      _unavailableReason = null;
      _needsPermissionSettings = false;
    });
    final knownIds = await _loadKnownIdentifiers();
    final outcome = await _service.scanAccessPoints(knownIdentifiers: knownIds);

    await _persistWifiObservations(outcome.accessPoints);

    if (!mounted) return;
    setState(() {
      _scanning = false;
      _connected = outcome.connected;
      _aps = outcome.accessPoints;
      _unavailableReason = outcome.unavailableReason;
      _needsPermissionSettings = outcome.needsPermissionSettings;
    });
  }

  Future<void> _runAuthorisedDiscovery() async {
    final consented =
        await ref.read(networkDiscoveryConsentProvider.future);
    if (!consented) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Enable authorised network discovery consent above first.',
            ),
          ),
        );
      }
      return;
    }

    setState(() => _discoveringLocal = true);
    final knownIds = await _loadKnownIdentifiers();
    final services = await _service.discoverAuthorisedLocalServices(
      knownIdentifiers: knownIds,
      localIpv4: _connected?.ipv4,
    );
    await _persistLocalServices(services);
    if (!mounted) return;
    setState(() {
      _discoveringLocal = false;
      _services = services;
    });
  }

  Future<String> _ensureSessionId() async {
    if (_activeSessionId != null) return _activeSessionId!;
    final id = const Uuid().v4();
    _activeSessionId = id;
    final db = ref.read(databaseProvider);
    final meta = await ref.read(deviceMetadataProvider.future);
    await db.upsertScanSession(
      ScanSessionRecord(
        id: id,
        startedAt: DateTime.now(),
        durationSeconds: 0,
        phoneModel: meta.phoneModel,
        androidVersion: meta.androidVersion,
        modulesExecutedJson: jsonEncode(['wifi']),
        roomCoveragePercent: 0,
        summaryNotes: 'Wi-Fi inspection session',
      ),
    );
    return id;
  }

  Future<void> _persistWifiObservations(List<WifiApObservation> aps) async {
    if (aps.isEmpty) return;
    final sessionId = await _ensureSessionId();
    final db = ref.read(databaseProvider);
    for (final ap in aps) {
      await db.insertDeviceObservation(
        DeviceObservationRecord(
          id: 'wifi_${sessionId}_${ap.bssid}',
          sessionId: sessionId,
          sourceType: 'wifi',
          identifier: ap.bssid,
          displayName: ap.ssid,
          rssi: ap.rssi,
          frequencyMhz: ap.frequencyMhz,
          securityOrCategory: ap.capabilities,
          rawMetadataJson: jsonEncode({
            'ssid': ap.ssid,
            'bssid': ap.bssid,
            'frequency': ap.frequencyMhz,
            'capabilities': ap.capabilities,
          }),
          isKnown: ap.isKnown,
          observedAt: DateTime.now(),
        ),
      );
    }
  }

  Future<void> _persistLocalServices(
    List<LocalServiceObservation> services,
  ) async {
    if (services.isEmpty) return;
    final sessionId = await _ensureSessionId();
    final db = ref.read(databaseProvider);
    for (final s in services) {
      await db.insertDeviceObservation(
        DeviceObservationRecord(
          id: 'svc_${sessionId}_${s.identifier.hashCode}',
          sessionId: sessionId,
          sourceType: 'wifi_device',
          identifier: s.identifier,
          displayName: s.displayName,
          securityOrCategory: s.activityHint,
          rawMetadataJson: jsonEncode({'detail': s.detail, 'protocol': s.protocol}),
          isKnown: s.isKnown,
          observedAt: DateTime.now(),
        ),
      );
    }
  }

  Future<void> _markAsKnown({
    required String sourceType,
    required String identifier,
    required String displayName,
  }) async {
    final db = ref.read(databaseProvider);
    var profileId = await ref.read(activeProfileIdProvider.future);
    if (profileId == null) {
      profileId = const Uuid().v4();
      await db.upsertLocationProfile(
        LocationProfileRecord(
          id: profileId,
          name: 'Default Location',
          notes: 'Created while saving known Wi-Fi device',
          createdAt: DateTime.now(),
        ),
      );
      await db.setSetting('active_profile_id', profileId);
    }
    await db.upsertKnownDevice(
      KnownDeviceRecord(
        id: const Uuid().v4(),
        profileId: profileId,
        sourceType: sourceType,
        identifier: identifier,
        displayName: displayName,
        notes: 'Marked known during Wi-Fi scan',
        createdAt: DateTime.now(),
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved "$displayName" to Known Devices.')),
      );
      await _runWifiScan();
    }
  }

  @override
  Widget build(BuildContext context) {
    final consentAsync = ref.watch(networkDiscoveryConsentProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Wi-Fi Check')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CyberCard(
              gradient: SpySenseColors.heroGradient,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your Current Wi-Fi', style: textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    (_connected?.ssid != null &&
                            _connected!.ssid!.isNotEmpty &&
                            !_connected!.ssid!.contains('unknown'))
                        ? 'Connected to: ${_connected!.ssid!.replaceAll('"', '')}'
                        : 'Not connected to Wi-Fi right now',
                    style: textTheme.bodyMedium?.copyWith(
                      color: SpySenseColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _scanning ? null : _runWifiScan,
                      icon: const Icon(Icons.wifi_find_rounded),
                      label: Text(
                        _scanning ? 'Checking Nearby Wi-Fi...' : 'Check Nearby Wi-Fi',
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
                    if (_needsPermissionSettings) ...[
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: openAppSettings,
                        child: const Text('Open App Settings'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Nearby Networks (${_aps.length})',
              style: textTheme.titleLarge?.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 8),
            if (_aps.isEmpty)
              const CyberCard(
                child: Text(
                  'No Wi-Fi networks checked yet. Tap "Check Nearby Wi-Fi" to see what networks are close by.',
                ),
              )
            else
              for (final ap in _aps) ...[
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: ap.isKnown
                      ? SpySenseColors.statusSuccess.withValues(alpha: 0.35)
                      : SpySenseColors.statusNeutral.withValues(alpha: 0.35),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(ap.ssid, style: textTheme.titleMedium),
                          ),
                          StatusPill(
                            label: ap.isKnown ? 'Trusted' : 'Unfamiliar',
                            color: ap.isKnown
                                ? SpySenseColors.statusSuccess
                                : SpySenseColors.statusNeutral,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Signal: ${WifiScannerService.signalStrengthLabel(ap.rssi)}',
                        style: textTheme.bodySmall?.copyWith(
                          color: SpySenseColors.textSecondary,
                        ),
                      ),
                      if (!ap.isKnown) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => _markAsKnown(
                            sourceType: 'wifi',
                            identifier: ap.bssid,
                            displayName: ap.ssid,
                          ),
                          icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                          label: const Text('Mark as Trusted'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 18),
            CyberCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Smart Home & Network Devices',
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Looks for smart TVs, speakers, or cameras connected to your current Wi-Fi. '
                    'Only use this on a network you are allowed to check.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  consentAsync.when(
                    data: (consented) => SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'I have permission to check this Wi-Fi',
                      ),
                      value: consented,
                      onChanged: (v) async {
                        await ref.read(databaseProvider).setSetting(
                              'authorised_network_consent',
                              v ? 'true' : 'false',
                            );
                      },
                    ),
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: _discoveringLocal ? null : _runAuthorisedDiscovery,
                    icon: const Icon(Icons.devices_rounded, size: 18),
                    label: Text(
                      _discoveringLocal
                          ? 'Looking for Devices...'
                          : 'Find Devices on This Wi-Fi',
                    ),
                  ),
                  if (_services.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    for (final s in _services)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.displayName,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: SpySenseColors.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    s.detail,
                                    style: textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusPill(
                              label: s.activityHint,
                              color: s.activityHint.contains('Video')
                                  ? SpySenseColors.statusAttention
                                  : (s.activityHint.contains('Media')
                                      ? SpySenseColors.statusWarning
                                      : SpySenseColors.statusNeutral),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
