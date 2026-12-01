import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/bluetooth/presentation/ble_screen.dart';
import 'package:spy_sense/features/dashboard/data/dashboard_modules.dart';
import 'package:spy_sense/features/fusion/data/evidence_fusion_engine.dart';
import 'package:spy_sense/features/optical/presentation/optical_screen.dart';
import 'package:spy_sense/features/room_sweep/presentation/room_sweep_screen.dart';
import 'package:spy_sense/features/wifi/presentation/wifi_screen.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';
import 'package:uuid/uuid.dart';

/// Guided multi-module inspection workspace running Optical, Wi-Fi, BLE,
/// Room Sweep, and Evidence Fusion inside one tracked ScanSession.
class InspectionSessionScreen extends ConsumerStatefulWidget {
  const InspectionSessionScreen({super.key});

  @override
  ConsumerState<InspectionSessionScreen> createState() =>
      _InspectionSessionScreenState();
}

class _InspectionSessionScreenState
    extends ConsumerState<InspectionSessionScreen> {
  final String _sessionId = const Uuid().v4();
  final DateTime _startedAt = DateTime.now();
  final Set<String> _executedModules = {};
  double _coveragePercent = 0.0;
  List<EvaluatedCandidate> _candidates = const [];
  bool _fusing = false;

  Future<void> _ensureSessionRow() async {
    final db = ref.read(databaseProvider);
    final meta = await ref.read(deviceMetadataProvider.future);
    final activeProfileId = await ref.read(activeProfileIdProvider.future);
    final duration = DateTime.now().difference(_startedAt).inSeconds;
    await db.upsertScanSession(
      ScanSessionRecord(
        id: _sessionId,
        startedAt: _startedAt,
        completedAt: DateTime.now(),
        durationSeconds: duration,
        profileId: activeProfileId,
        phoneModel: meta.phoneModel,
        androidVersion: meta.androidVersion,
        modulesExecutedJson: jsonEncode(_executedModules.toList()),
        roomCoveragePercent: _coveragePercent,
        summaryNotes:
            'Guided session with ${_candidates.length} evaluated candidate(s).',
      ),
    );
  }

  Future<void> _launchModule(String moduleId, Widget screen) async {
    await _ensureSessionRow();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    _executedModules.add(moduleId);
    await _runFusion();
  }

  Future<void> _runFusion() async {
    setState(() => _fusing = true);
    final db = ref.read(databaseProvider);
    final optical = await db.getOpticalObservations(_sessionId);
    final devices = await db.getDeviceObservations(_sessionId);

    const manager = DetectionCandidateManager();
    final fused = manager.fuse(
      optical: optical,
      devices: devices,
      roomCoveragePercent: _coveragePercent,
    );

    await _ensureSessionRow();
    await db.replaceDetectionCandidates(
      _sessionId,
      manager.toDatabaseRecords(sessionId: _sessionId, candidates: fused),
    );

    if (!mounted) return;
    setState(() {
      _candidates = fused;
      _fusing = false;
    });
  }

  Color _attentionColor(AttentionLevel level) {
    switch (level) {
      case AttentionLevel.high:
        return SpySenseColors.statusAttention;
      case AttentionLevel.medium:
        return SpySenseColors.statusWarning;
      case AttentionLevel.low:
        return SpySenseColors.statusNeutral;
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final profilesAsync = ref.watch(locationProfilesProvider);
    final activeProfileAsync = ref.watch(activeProfileIdProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Guided Inspection'),
        actions: [
          IconButton(
            tooltip: 'Open Reports',
            onPressed: () => context.push(SpySenseRoutes.reports),
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CyberCard(
              gradient: SpySenseColors.heroGradient,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Session $_sessionId', style: textTheme.bodySmall),
                  const SizedBox(height: 6),
                  Text('Run Inspection Modules', style: textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(
                    'Execute each module you wish to include, then fuse '
                    'observations into uncalibrated attention tiers.',
                    style: textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  profilesAsync.when(
                    data: (profiles) {
                      final activeId = activeProfileAsync.value;
                      final activeName = profiles
                          .where((p) => p.id == activeId)
                          .map((p) => p.name)
                          .firstOrNull;
                      return Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Baseline Profile: ${activeName ?? "None selected"}',
                              style: textTheme.bodySmall?.copyWith(
                                color: SpySenseColors.cyanHighlight,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                context.push(SpySenseRoutes.knownDevices),
                            child: const Text('Manage'),
                          ),
                        ],
                      );
                    },
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _ModuleActionButton(
                  icon: Icons.camera_alt_outlined,
                  label: '1. Optical Scan',
                  done: _executedModules.contains('optical'),
                  onPressed: () => _launchModule(
                    'optical',
                    OpticalScreen(sessionId: _sessionId),
                  ),
                ),
                _ModuleActionButton(
                  icon: Icons.wifi_tethering_rounded,
                  label: '2. Wi-Fi Scan',
                  done: _executedModules.contains('wifi'),
                  onPressed: () => _launchModule(
                    'wifi',
                    WifiScreen(sessionId: _sessionId),
                  ),
                ),
                _ModuleActionButton(
                  icon: Icons.bluetooth_searching_rounded,
                  label: '3. BLE Scan',
                  done: _executedModules.contains('ble'),
                  onPressed: () => _launchModule(
                    'ble',
                    BleScreen(sessionId: _sessionId),
                  ),
                ),
                _ModuleActionButton(
                  icon: Icons.threesixty_rounded,
                  label: '4. Room Sweep',
                  done: _executedModules.contains('room_sweep'),
                  onPressed: () => _launchModule(
                    'room_sweep',
                    const RoomSweepScreen(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            CyberCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Estimated Room Sweep Coverage (${_coveragePercent.toStringAsFixed(0)}%)',
                    style: textTheme.titleMedium,
                  ),
                  Slider(
                    value: _coveragePercent,
                    min: 0,
                    max: 100,
                    divisions: 12,
                    label: '${_coveragePercent.toStringAsFixed(0)}%',
                    onChanged: (v) => setState(() => _coveragePercent = v),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _fusing ? null : _runFusion,
                      icon: const Icon(Icons.hub_outlined),
                      label: Text(
                        _fusing
                            ? 'Running Evidence Fusion...'
                            : 'Fuse Observations & Save Session',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Fused Candidates (${_candidates.length})',
              style: textTheme.titleLarge?.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 8),
            if (_candidates.isEmpty)
              const CyberCard(
                child: Text(
                  'No observations fused in this session yet. Run any module above and tap "Fuse Observations".',
                ),
              )
            else
              for (final c in _candidates) ...[
                CyberCard(
                  borderColor:
                      _attentionColor(c.attentionLevel).withValues(alpha: 0.45),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(c.title, style: textTheme.titleMedium),
                          ),
                          StatusPill(
                            label: c.attentionLevel.displayLabel,
                            color: _attentionColor(c.attentionLevel),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(c.explanation, style: textTheme.bodyMedium),
                      const SizedBox(height: 8),
                      for (final ev in c.supportingEvidence)
                        Text('• $ev', style: textTheme.bodySmall),
                      const SizedBox(height: 6),
                      Text(
                        'Uncertainty: ${c.uncertaintyNotes}',
                        style: textTheme.bodySmall?.copyWith(
                          color: SpySenseColors.statusWarning,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 12),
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

class _ModuleActionButton extends StatelessWidget {
  const _ModuleActionButton({
    required this.icon,
    required this.label,
    required this.done,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool done;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(
        done ? Icons.check_circle_rounded : icon,
        size: 18,
        color: done ? SpySenseColors.statusSuccess : SpySenseColors.cyanHighlight,
      ),
      label: Text(label),
    );
  }
}
