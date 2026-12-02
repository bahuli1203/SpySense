import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/optical/data/optical_feature_extractor.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';
import 'package:uuid/uuid.dart';

/// Guided camera + flashlight reflection inspection with bundled `best_model.joblib`
/// pure-Dart classification.
class OpticalScreen extends ConsumerStatefulWidget {
  const OpticalScreen({
    super.key,
    this.sessionId,
  });

  /// Optional active scan session ID when launched from guided inspection.
  final String? sessionId;

  @override
  ConsumerState<OpticalScreen> createState() => _OpticalScreenState();
}

class _OpticalScreenState extends ConsumerState<OpticalScreen> {
  static const List<String> _angleSteps = [
    'Straight Ahead',
    'Slightly Left',
    'Slightly Right',
    'From Above / Below',
  ];

  CameraController? _cameraController;
  bool _initializing = true;
  bool _torchOn = false;
  bool _torchSupported = true;
  bool _capturing = false;
  int _angleStepIndex = 0;
  String? _unavailableReason;
  PermissionStatus? _cameraPermission;

  StreamSubscription<GyroscopeEvent>? _gyroSub;
  double _latestMotionMagnitude = 0.0;
  String _latestOrientation = 'Unknown';

  final List<OpticalCandidateResult> _candidates = [];
  OpticalImageQuality? _lastQuality;
  String? _activeSessionId;

  @override
  void initState() {
    super.initState();
    _activeSessionId = widget.sessionId;
    _startMotionListener();
    _initCamera();
  }

  void _startMotionListener() {
    try {
      _gyroSub = gyroscopeEventStream().listen(
        (event) {
          final mag = math.sqrt(
            event.x * event.x + event.y * event.y + event.z * event.z,
          );
          _latestMotionMagnitude = (mag / 3.0).clamp(0.0, 1.0);
          _latestOrientation =
              'gx=${event.x.toStringAsFixed(2)}, gy=${event.y.toStringAsFixed(2)}, gz=${event.z.toStringAsFixed(2)}';
        },
        onError: (_) {},
      );
    } catch (_) {
      // Sensor stream unavailable on host.
    }
  }

  Future<void> _initCamera() async {
    setState(() {
      _initializing = true;
      _unavailableReason = null;
    });

    try {
      var perm = await Permission.camera.status;
      if (!perm.isGranted) {
        perm = await Permission.camera.request();
      }
      _cameraPermission = perm;
      if (!perm.isGranted) {
        setState(() {
          _initializing = false;
          _unavailableReason =
              'Camera permission is ${perm.name}. Grant camera access to run optical inspection.';
        });
        return;
      }

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          _initializing = false;
          _unavailableReason = 'No camera sensors available on this device.';
        });
        return;
      }

      final rear = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        rear,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      try {
        await controller.setFlashMode(FlashMode.off);
      } catch (_) {
        _torchSupported = false;
      }

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _cameraController = controller;
        _initializing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _unavailableReason = 'Camera initialization failed: $e';
      });
    }
  }

  Future<void> _toggleTorch() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    final next = !_torchOn;
    try {
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      setState(() => _torchOn = next);
    } catch (e) {
      setState(() => _torchSupported = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Torch control unsupported on this camera: $e'),
          ),
        );
      }
    }
  }

  Future<void> _captureBurstAndClassify({required bool burstWithFlashDiff}) async {
    final controller = _cameraController;
    if (controller == null ||
        !controller.value.isInitialized ||
        _capturing) {
      return;
    }

    setState(() => _capturing = true);

    try {
      final frameBytes = <Uint8List>[];
      Uint8List? offReferenceBytes;

      if (burstWithFlashDiff && _torchSupported) {
        await controller.setFlashMode(FlashMode.off);
        final offShot = await controller.takePicture();
        offReferenceBytes = await offShot.readAsBytes();

        await controller.setFlashMode(FlashMode.torch);
        setState(() => _torchOn = true);
        for (var i = 0; i < 3; i++) {
          final shot = await controller.takePicture();
          frameBytes.add(await shot.readAsBytes());
        }
        await controller.setFlashMode(FlashMode.off);
        setState(() => _torchOn = false);
      } else {
        final count = burstWithFlashDiff ? 3 : 1;
        for (var i = 0; i < count; i++) {
          final shot = await controller.takePicture();
          frameBytes.add(await shot.readAsBytes());
        }
      }

      final classifier = ref.read(reflectionClassifierProvider).value;
      const extractor = OpticalFeatureExtractor();
      final results = await extractor.analyzeBurst(
        frameBytesList: frameBytes,
        torchOffReferenceBytes: offReferenceBytes,
        classifier: classifier,
        angleLabel: _angleSteps[_angleStepIndex],
        torchUsed: burstWithFlashDiff ? _torchSupported : _torchOn,
        cameraOrientation: _latestOrientation,
        motionMagnitude:
            _latestOrientation == 'Unknown' ? null : _latestMotionMagnitude,
      );

      // Check quality even if zero glints were extracted.
      OpticalImageQuality? quality;
      if (results.isNotEmpty) {
        quality = results.first.quality;
      }

      await _persistOpticalResults(results);

      if (!mounted) return;
      setState(() {
        _lastQuality = quality;
        _candidates.insertAll(0, results);
        if (results.isNotEmpty) {
          _angleStepIndex = (_angleStepIndex + 1) % _angleSteps.length;
        }
      });

      if (results.isEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No concentrated reflection glints extracted in this frame. '
              'Try inspecting another angle closer to reflective surfaces.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Optical capture failed: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _capturing = false);
      }
    }
  }

  Future<void> _persistOpticalResults(List<OpticalCandidateResult> results) async {
    if (results.isEmpty) return;
    final db = ref.read(databaseProvider);
    final meta = await ref.read(deviceMetadataProvider.future);
    final sessionId = _activeSessionId ??= const Uuid().v4();

    final existingSessions = await db.getScanSessions();
    if (!existingSessions.any((s) => s.id == sessionId)) {
      await db.upsertScanSession(
        ScanSessionRecord(
          id: sessionId,
          startedAt: DateTime.now(),
          durationSeconds: 0,
          phoneModel: meta.phoneModel,
          androidVersion: meta.androidVersion,
          modulesExecutedJson: jsonEncode(['optical']),
          roomCoveragePercent: 0,
          summaryNotes: 'Optical inspection session',
        ),
      );
    }

    Directory? cropDir;
    try {
      final appDir = await getApplicationDocumentsDirectory();
      cropDir = Directory(p.join(appDir.path, 'optical_crops'));
      if (!cropDir.existsSync()) {
        cropDir.createSync(recursive: true);
      }
    } catch (_) {
      cropDir = null;
    }

    for (final item in results) {
      String? cropPath;
      if (cropDir != null && item.cropPngBytes.isNotEmpty) {
        cropPath = p.join(cropDir.path, '${item.candidateId}.png');
        await File(cropPath).writeAsBytes(item.cropPngBytes);
      }

      await db.insertOpticalObservation(
        OpticalObservationRecord(
          id: item.candidateId,
          sessionId: sessionId,
          capturedAt: item.capturedAt,
          angleLabel: item.angleLabel,
          torchUsed: item.torchUsed,
          qualityScore: item.quality.qualityScore,
          brightnessDiff: item.features.brightnessDiff ?? 0.0,
          glintArea: item.features.glintArea ?? 0.0,
          glintCircularity: item.features.glintCircularity ?? 0.0,
          glintAspectRatio: item.features.glintAspectRatio ?? 1.0,
          glintIntensity: item.features.glintIntensity ?? 0.0,
          persistence: item.features.persistence ?? 0.0,
          angleConsistency: item.features.angleConsistency ?? 0.0,
          motionMagnitude: item.features.motionMagnitude ?? 0.0,
          predictedClass: item.prediction?.predictedClass.rawLabel,
          topScore: item.prediction?.topScore,
          classScoresJson:
              jsonEncode(item.prediction?.classScores ?? const <String, double>{}),
          imputedFeaturesJson:
              jsonEncode(item.prediction?.imputedFeatures ?? const <String>[]),
          cropImagePath: cropPath,
          cameraOrientation: item.cameraOrientation,
        ),
      );
    }
  }

  @override
  void dispose() {
    _gyroSub?.cancel();
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final classifierAsync = ref.watch(reflectionClassifierProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lens Finder'),
        actions: [
          if (_cameraController != null && _torchSupported)
            IconButton(
              tooltip: _torchOn ? 'Turn Flashlight Off' : 'Turn Flashlight On',
              onPressed: _toggleTorch,
              icon: Icon(
                _torchOn ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
                color: _torchOn ? SpySenseColors.cyanHighlight : null,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            classifierAsync.when(
              data: (model) => CyberCard(
                borderColor: model == null
                    ? SpySenseColors.statusAttention.withValues(alpha: 0.45)
                    : SpySenseColors.cyanHighlight.withValues(alpha: 0.35),
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      model == null
                          ? Icons.warning_amber_rounded
                          : Icons.auto_awesome_rounded,
                      color: model == null
                          ? SpySenseColors.statusAttention
                          : SpySenseColors.cyanHighlight,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        model == null
                            ? 'Smart lens scoring is currently unavailable on this device.'
                            : 'Smart Lens Scanner Ready — brightness & screen glare are automatically adjusted.',
                        style: textTheme.bodySmall?.copyWith(
                          color: SpySenseColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => const SizedBox.shrink(),
            ),
            const SizedBox(height: 12),
            _buildCameraArea(textTheme),
            const SizedBox(height: 12),
            CyberCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.explore_outlined,
                        size: 18,
                        color: SpySenseColors.cyanHighlight,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Step ${_angleStepIndex + 1} of ${_angleSteps.length}: ${_angleSteps[_angleStepIndex]}',
                          style: textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Point slowly at vents, smoke detectors, picture frames, clocks, or mirrors. '
                    'Deep Check compares a flash photo with a normal photo to spot hidden lenses.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: (_cameraController == null || _capturing)
                              ? null
                              : () => _captureBurstAndClassify(
                                  burstWithFlashDiff: true),
                          icon: _capturing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.burst_mode_rounded, size: 18),
                          label: Text(
                            _capturing ? 'Checking...' : 'Deep Check (Flash)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: OutlinedButton.icon(
                          onPressed: (_cameraController == null || _capturing)
                              ? null
                              : () => _captureBurstAndClassify(
                                  burstWithFlashDiff: false),
                          icon: const Icon(Icons.camera_rounded, size: 18),
                          label: const Text('Quick Photo'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_lastQuality != null) ...[
              const SizedBox(height: 12),
              CyberCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lighting: ${_lastQuality!.lightingLabel} • '
                      'Clarity ${(_lastQuality!.qualityScore * 100).round()}%',
                      style: textTheme.titleMedium?.copyWith(fontSize: 14),
                    ),
                    if (_lastQuality!.warnings.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _lastQuality!.warnings.join(' '),
                        style: textTheme.bodySmall?.copyWith(
                          color: SpySenseColors.statusWarning,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Spotted Reflections (${_candidates.length})',
              style: textTheme.titleLarge?.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 10),
            if (_candidates.isEmpty)
              const CyberCard(
                child: Text(
                  'No reflections checked yet. Point the camera at a spot you want to inspect and tap Deep Check.',
                ),
              )
            else
              for (final candidate in _candidates) ...[
                _CandidateResultCard(candidate: candidate),
                const SizedBox(height: 12),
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

  Widget _buildCameraArea(TextTheme textTheme) {
    if (_initializing) {
      return const CyberCard(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_unavailableReason != null || _cameraController == null) {
      return CyberCard(
        borderColor: SpySenseColors.statusWarning.withValues(alpha: 0.45),
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(
              Icons.no_photography_outlined,
              size: 40,
              color: SpySenseColors.statusWarning,
            ),
            const SizedBox(height: 12),
            Text(
              'Camera Unavailable',
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              _unavailableReason ?? 'Unable to open camera preview.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              children: [
                OutlinedButton(
                  onPressed: _initCamera,
                  child: const Text('Retry Camera'),
                ),
                if (_cameraPermission != null &&
                    _cameraPermission!.isPermanentlyDenied)
                  OutlinedButton(
                    onPressed: openAppSettings,
                    child: const Text('Open App Settings'),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        alignment: Alignment.bottomLeft,
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: CameraPreview(_cameraController!),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: Colors.black54,
            child: Text(
              'Flashlight: ${_torchSupported ? (_torchOn ? "On" : "Off") : "Not available"} • '
              'Angle: ${_angleSteps[_angleStepIndex]}',
              style: const TextStyle(fontSize: 12, color: Colors.white),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _CandidateResultCard extends StatelessWidget {
  const _CandidateResultCard({required this.candidate});

  final OpticalCandidateResult candidate;

  Color _classColor(ReflectionClass? cls) {
    switch (cls) {
      case ReflectionClass.cameraLens:
        return SpySenseColors.statusAttention;
      case ReflectionClass.mirror:
      case ReflectionClass.glassBead:
      case ReflectionClass.metal:
        return SpySenseColors.cyanHighlight;
      case ReflectionClass.led:
        return SpySenseColors.statusWarning;
      case null:
        return SpySenseColors.textMuted;
    }
  }

  String _friendlyClassName(String raw) {
    switch (raw) {
      case 'camera_lens':
        return 'Hidden Camera';
      case 'glass_bead':
        return 'Glass / Decor';
      case 'led':
        return 'Indicator Light';
      case 'metal':
        return 'Metal / Screw';
      case 'mirror':
        return 'Mirror / Screen';
      default:
        return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final pred = candidate.prediction;
    final color = _classColor(pred?.predictedClass);

    return CyberCard(
      borderColor: color.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  candidate.cropPngBytes,
                  width: 68,
                  height: 68,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pred == null
                          ? 'Reflection Spotted'
                          : 'Most Likely: ${_friendlyClassName(pred.predictedClass.rawLabel)}',
                      style: textTheme.titleMedium?.copyWith(color: color),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Angle: ${candidate.angleLabel} • '
                      '${candidate.capturedAt.toLocal().toIso8601String().substring(11, 19)}',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (pred != null)
                StatusPill(
                  label: 'Top Match: ${(pred.topScore * 100).round()}%',
                  color: color,
                ),
              StatusPill(
                label: candidate.torchUsed ? 'Flash Used' : 'Room Light',
                color: SpySenseColors.electricBlue,
              ),
              if (candidate.glareSuppressed)
                const StatusPill(
                  label: 'Glare Filtered',
                  color: SpySenseColors.statusWarning,
                ),
            ],
          ),
          if (pred != null) ...[
            const SizedBox(height: 12),
            Text(
              'All Probabilities',
              style: textTheme.bodySmall?.copyWith(
                color: SpySenseColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            for (final entry in pred.classScores.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 112,
                      child: Text(
                        _friendlyClassName(entry.key),
                        style: textTheme.bodySmall?.copyWith(
                          color: SpySenseColors.textPrimary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: entry.value.clamp(0.02, 1.0),
                          minHeight: 6,
                          backgroundColor: SpySenseColors.navySurface,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            entry.key == 'camera_lens'
                                ? SpySenseColors.statusAttention
                                : SpySenseColors.cyanHighlight,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 36,
                      child: Text(
                        '${(entry.value * 100).round()}%',
                        textAlign: TextAlign.right,
                        style: textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: SpySenseColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 6),
          Text(
            pred?.predictedClass == ReflectionClass.cameraLens
                ? 'Look closely at this spot in person—other shiny surfaces can sometimes look similar.'
                : 'Everyday objects like mirrors, screws, lights, and glass often reflect your flashlight.',
            style: textTheme.bodySmall?.copyWith(
              color: SpySenseColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
