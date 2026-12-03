import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/bluetooth/presentation/ble_screen.dart';
import 'package:spy_sense/features/fusion/data/evidence_fusion_engine.dart';
import 'package:spy_sense/features/optical/presentation/optical_screen.dart';
import 'package:spy_sense/features/reports/data/pdf_report_service.dart';
import 'package:spy_sense/features/room_sweep/presentation/room_sweep_screen.dart';
import 'package:spy_sense/features/wifi/presentation/wifi_screen.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';
import 'package:uuid/uuid.dart';

/// Guided 4-step room check that flows from Room Sweep -> Close-Up Lens Check
/// -> Wi-Fi Check -> Bluetooth Check, ending with a pure probability score and
/// an optional 1-2 photo layman report.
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

  List<OpticalObservationRecord> _opticalRecords = const [];
  List<DeviceObservationRecord> _deviceRecords = const [];
  List<EvaluatedCandidate> _candidates = const [];
  double _sessionProbability = 0.0;
  bool _includePhotosInReport = true;
  bool _updating = false;
  bool _creatingReport = false;

  Future<ScanSessionRecord> _ensureSessionRow() async {
    final db = ref.read(databaseProvider);
    final meta = await ref.read(deviceMetadataProvider.future);
    final activeProfileId = await ref.read(activeProfileIdProvider.future);
    final duration = DateTime.now().difference(_startedAt).inSeconds;
    final record = ScanSessionRecord(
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
          'Room Check (${(_sessionProbability * 100).round()}% chance)',
    );
    await db.upsertScanSession(record);
    return record;
  }

  Future<void> _launchStep(String stepId, Widget screen) async {
    await _ensureSessionRow();
    if (!mounted) return;
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(builder: (_) => screen),
    );
    if (result is double && stepId == 'room_sweep') {
      _coveragePercent = result.clamp(0.0, 100.0);
    }
    _executedModules.add(stepId);
    await _refreshSessionSummary();
  }

  Future<void> _refreshSessionSummary() async {
    setState(() => _updating = true);
    final db = ref.read(databaseProvider);
    final optical = await db.getOpticalObservations(_sessionId);
    final devices = await db.getDeviceObservations(_sessionId);

    const manager = DetectionCandidateManager();
    final fused = manager.fuse(
      optical: optical,
      devices: devices,
      roomCoveragePercent: _coveragePercent,
    );

    final prob = _computePureSessionProbability(optical, devices);
    _sessionProbability = prob;

    await _ensureSessionRow();
    await db.replaceDetectionCandidates(
      _sessionId,
      manager.toDatabaseRecords(sessionId: _sessionId, candidates: fused),
    );

    if (!mounted) return;
    setState(() {
      _opticalRecords = optical;
      _deviceRecords = devices;
      _candidates = fused;
      _updating = false;
    });
  }

  /// Computes a clean 0..1 session probability from optical camera scores and
  /// unfamiliar tracker/network signals.
  double _computePureSessionProbability(
    List<OpticalObservationRecord> optical,
    List<DeviceObservationRecord> devices,
  ) {
    var peakOptical = 0.0;
    for (final o in optical) {
      double camScore = 0.0;
      try {
        final decoded = jsonDecode(o.classScoresJson) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          if (ReflectionClass.fromRawLabel(entry.key).isCameraLike) {
            camScore += (entry.value as num?)?.toDouble() ?? 0.0;
          }
        }
        camScore = camScore.clamp(0.0, 1.0);
      } catch (_) {}
      if (o.predictedClass != null &&
          ReflectionClass.fromRawLabel(o.predictedClass!).isCameraLike &&
          o.topScore != null) {
        camScore = math.max(camScore, o.topScore!);
      }
      if (camScore > peakOptical) peakOptical = camScore;
    }

    final unknownTrackers = devices
        .where(
          (d) =>
              !d.isKnown &&
              d.sourceType == 'ble' &&
              d.securityOrCategory.toLowerCase().contains('tracker'),
        )
        .length;
    final unknownWifi = devices
        .where((d) => !d.isKnown && d.sourceType == 'wifi')
        .length;
    final videoWifiDevices = devices
        .where(
          (d) =>
              !d.isKnown &&
              (d.sourceType == 'wifi_device' ||
                  d.sourceType == 'mdns' ||
                  d.sourceType == 'ssdp') &&
              d.securityOrCategory.toLowerCase().contains('video'),
        )
        .length;

    var combined = peakOptical;
    if (videoWifiDevices > 0) {
      combined = math.max(combined, 0.45);
    }
    if (unknownTrackers > 0) {
      combined = math.max(combined, 0.35);
      if (peakOptical >= 0.25) {
        combined = (combined + 0.15).clamp(0.0, 1.0);
      }
    } else if (unknownWifi > 0 && combined < 0.15) {
      combined = math.max(combined, 0.10);
    }
    return combined.clamp(0.0, 1.0);
  }

  List<OpticalObservationRecord> _topPhotoObservations() {
    final withPhotos = _opticalRecords
        .where((o) => o.cropImagePath != null && File(o.cropImagePath!).existsSync())
        .toList();
    withPhotos.sort((a, b) => (b.topScore ?? 0.0).compareTo(a.topScore ?? 0.0));
    return withPhotos.take(2).toList();
  }

  Future<void> _createSimpleReport() async {
    setState(() => _creatingReport = true);
    try {
      final session = await _ensureSessionRow();
      const pdfService = PdfReportService();
      final db = ref.read(databaseProvider);
      final candidates = await db.getDetectionCandidates(_sessionId);

      final bytes = await pdfService.buildReportBytes(
        session: session,
        optical: _opticalRecords,
        devices: _deviceRecords,
        candidates: candidates,
        includePhotos: _includePhotosInReport,
      );
      await pdfService.saveReportToLocalStorage(session: session, bytes: bytes);

      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Room Check Report')),
            body: PdfPreview(
              build: (_) async => bytes,
              pdfFileName: 'spysense_room_check.pdf',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _creatingReport = false);
    }
  }

  Color _probColor(double p) {
    if (p >= 0.50) return SpySenseColors.statusAttention;
    if (p >= 0.25) return SpySenseColors.statusWarning;
    return SpySenseColors.statusSuccess;
  }

  String _probHeadline(double p) {
    if (_executedModules.isEmpty) {
      return 'Follow steps 1 to 4 below to check this room.';
    }
    if (p >= 0.50) {
      return 'High Chance — Please look closely at the flagged spot.';
    }
    if (p >= 0.25) {
      return 'Worth Checking — A reflection or tracker stood out.';
    }
    return 'Low Chance — Everything looks normal so far.';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final probColor = _probColor(_sessionProbability);
    final topPhotos = _topPhotoObservations();

    final step1Done = _executedModules.contains('room_sweep');
    final step2Done = _executedModules.contains('optical');
    final step3Done = _executedModules.contains('wifi');
    final step4Done = _executedModules.contains('ble');

    return Scaffold(
      appBar: AppBar(title: const Text('4-Step Room Check')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            CyberCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Session Probability',
                        style: textTheme.bodySmall?.copyWith(
                          color: SpySenseColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${_executedModules.length} of 4 steps done',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(
                      begin: 0,
                      end: _executedModules.isEmpty ? 0.0 : _sessionProbability,
                    ),
                    duration: const Duration(milliseconds: 550),
                    curve: Curves.easeOutCubic,
                    builder: (context, animProb, _) {
                      final animPct = (animProb * 100).round();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                _executedModules.isEmpty ? '—' : '$animPct%',
                                style: TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.w800,
                                  color: _executedModules.isEmpty
                                      ? SpySenseColors.textPrimary
                                      : probColor,
                                ),
                              ),
                              const SizedBox(width: 10),
                              if (_executedModules.isNotEmpty)
                                Expanded(
                                  child: Text(
                                    'hidden camera likelihood',
                                    style: textTheme.bodySmall,
                                  ),
                                ),
                            ],
                          ),
                          if (_executedModules.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: animProb.clamp(0.03, 1.0),
                                minHeight: 7,
                                backgroundColor: SpySenseColors.cardElevated,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  probColor,
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _probHeadline(_sessionProbability),
                    style: textTheme.bodyMedium?.copyWith(
                      color: SpySenseColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text('Follow Steps in Order', style: textTheme.titleMedium),
            const SizedBox(height: 10),
            _GuidedStepCard(
              stepNumber: 1,
              title: 'Room Sweep',
              description:
                  'Slowly pan your phone around the room. Reflections are detected and scored automatically.',
              done: step1Done,
              isNext: !step1Done,
              onPressed: () => _launchStep(
                'room_sweep',
                RoomSweepScreen(sessionId: _sessionId),
              ),
            ),
            const SizedBox(height: 10),
            _GuidedStepCard(
              stepNumber: 2,
              title: 'Close-Up Lens Check',
              description:
                  'Point closely at any mirror, clock, vent, or shiny dot you want to double-check.',
              done: step2Done,
              isNext: step1Done && !step2Done,
              onPressed: () => _launchStep(
                'optical',
                OpticalScreen(sessionId: _sessionId),
              ),
            ),
            const SizedBox(height: 10),
            _GuidedStepCard(
              stepNumber: 3,
              title: 'Wi-Fi Check',
              description:
                  'Look for unfamiliar Wi-Fi networks or smart devices close to this room.',
              done: step3Done,
              isNext: step1Done && step2Done && !step3Done,
              onPressed: () => _launchStep(
                'wifi',
                WifiScreen(sessionId: _sessionId),
              ),
            ),
            const SizedBox(height: 10),
            _GuidedStepCard(
              stepNumber: 4,
              title: 'Bluetooth Check',
              description:
                  'Check for nearby Bluetooth trackers or wireless gadgets.',
              done: step4Done,
              isNext: step1Done && step2Done && step3Done && !step4Done,
              onPressed: () => _launchStep(
                'ble',
                BleScreen(sessionId: _sessionId),
              ),
            ),
            if (topPhotos.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                'Captured Reflection Photos (${topPhotos.length})',
                style: textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final photo in topPhotos) ...[
                    Expanded(
                      child: CyberCard(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(
                                File(photo.cropImagePath!),
                                height: 96,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              photo.angleLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (photo != topPhotos.last) const SizedBox(width: 10),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 18),
            CyberCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Simple Room Report', style: textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Creates an easy-to-read summary you can save or share.',
                    style: textTheme.bodySmall,
                  ),
                  if (topPhotos.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Include 1–2 reflection photos in report',
                        style: TextStyle(fontSize: 14),
                      ),
                      value: _includePhotosInReport,
                      onChanged: (v) =>
                          setState(() => _includePhotosInReport = v),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: (_updating || _creatingReport)
                          ? null
                          : _createSimpleReport,
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: Text(
                        _creatingReport
                            ? 'Creating Report...'
                            : 'Create Simple Report',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_candidates.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Highlights Found (${_candidates.length})',
                style: textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final c in _candidates.take(4)) ...[
                CyberCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.title,
                          style: textTheme.bodyMedium?.copyWith(
                            color: SpySenseColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusPill(
                        label: c.attentionLevel == AttentionLevel.high
                            ? 'Check Closely'
                            : (c.attentionLevel == AttentionLevel.medium
                                ? 'Worth a Look'
                                : 'Normal'),
                        color: c.attentionLevel == AttentionLevel.high
                            ? SpySenseColors.statusAttention
                            : (c.attentionLevel == AttentionLevel.medium
                                ? SpySenseColors.statusWarning
                                : SpySenseColors.statusSuccess),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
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

class _GuidedStepCard extends StatelessWidget {
  const _GuidedStepCard({
    required this.stepNumber,
    required this.title,
    required this.description,
    required this.done,
    required this.isNext,
    required this.onPressed,
  });

  final int stepNumber;
  final String title;
  final String description;
  final bool done;
  final bool isNext;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return CyberCard(
      onTap: onPressed,
      borderColor: isNext
          ? SpySenseColors.electricBlue.withValues(alpha: 0.65)
          : (done
              ? SpySenseColors.statusSuccess.withValues(alpha: 0.45)
              : SpySenseColors.borderSubtle),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: done
                  ? SpySenseColors.statusSuccess.withValues(alpha: 0.16)
                  : SpySenseColors.cardElevated,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: done
                ? const Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: SpySenseColors.statusSuccess,
                  )
                : Text(
                    '$stepNumber',
                    style: const TextStyle(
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
                Text(
                  title,
                  style: textTheme.titleMedium?.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text(description, style: textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          isNext
              ? FilledButton(
                  onPressed: onPressed,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                  ),
                  child: const Text('Start'),
                )
              : OutlinedButton(
                  onPressed: onPressed,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  child: Text(done ? 'Redo' : 'Open'),
                ),
        ],
      ),
    );
  }
}
