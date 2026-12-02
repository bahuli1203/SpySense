import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/optical/data/optical_feature_extractor.dart';
import 'package:spy_sense/features/room_sweep/data/room_sweep_service.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';

/// Automatic live-camera + motion-tracked room sweep that normalizes frames,
/// compensates for screen/torch glare, and scores every place in the room.
class RoomSweepScreen extends ConsumerStatefulWidget {
  const RoomSweepScreen({super.key, this.sessionId});

  final String? sessionId;

  @override
  ConsumerState<RoomSweepScreen> createState() => _RoomSweepScreenState();
}

class _RoomSweepScreenState extends ConsumerState<RoomSweepScreen> {
  final RoomSweepTracker _tracker = RoomSweepTracker();
  final OpticalFeatureExtractor _extractor = const OpticalFeatureExtractor();

  StreamSubscription<GyroscopeEvent>? _gyroSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;

  CameraController? _cameraController;
  bool _initializingCamera = true;
  bool _torchOn = false;
  bool _torchSupported = true;
  bool _autoDetectEnabled = true;
  bool _processingFrame = false;
  bool _capturingCloser = false;
  String? _cameraError;
  PermissionStatus? _cameraPermission;

  DateTime? _lastGyroTime;
  DateTime _lastFrameAnalyzedAt = DateTime.fromMillisecondsSinceEpoch(0);
  double? _accelY;
  double? _accelZ;
  double _latestMotionMag = 0.0;

  bool _screenGlareWarning = false;
  String _liveLightingLabel = 'Good';
  OpticalCandidateResult? _latestLiveHit;
  final Map<int, OpticalCandidateResult> _bestResultBySector = {};
  bool _savingAndClosing = false;

  @override
  void initState() {
    super.initState();
    _startSensors();
    _initCamera();
  }

  void _startSensors() {
    try {
      _accelSub = accelerometerEventStream().listen(
        (e) {
          _accelY = e.y;
          _accelZ = e.z;
        },
        onError: (_) {},
      );
    } catch (_) {}

    try {
      _gyroSub = gyroscopeEventStream().listen(
        (e) {
          final now = DateTime.now();
          final dt = _lastGyroTime == null
              ? 0.02
              : now.difference(_lastGyroTime!).inMicroseconds / 1e6;
          _lastGyroTime = now;
          final mag = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
          _latestMotionMag = (mag / 3.0).clamp(0.0, 1.0);

          _tracker.updateMotion(
            gyroZRadPerSec: e.y.abs() > e.z.abs() ? e.y : e.z,
            dtSeconds: dt,
            accelY: _accelY,
            accelZ: _accelZ,
          );
          if (mounted) setState(() {});
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  Future<void> _initCamera() async {
    setState(() {
      _initializingCamera = true;
      _cameraError = null;
    });

    try {
      var perm = await Permission.camera.status;
      if (!perm.isGranted) {
        perm = await Permission.camera.request();
      }
      _cameraPermission = perm;
      if (!perm.isGranted) {
        if (!mounted) return;
        setState(() {
          _initializingCamera = false;
          _cameraError =
              'Camera access is needed so SpySense can automatically check the room for hidden lenses.';
        });
        return;
      }

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _initializingCamera = false;
          _cameraError = 'No camera was found on this device.';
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
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await controller.initialize();

      try {
        await controller.setFlashMode(FlashMode.torch);
        _torchOn = true;
      } catch (_) {
        _torchSupported = false;
        _torchOn = false;
      }

      if (!mounted) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      setState(() => _initializingCamera = false);
      await _startLiveStream(controller);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializingCamera = false;
        _cameraError = 'Could not start the camera. Please try again.';
      });
    }
  }

  Future<void> _startLiveStream(CameraController controller) async {
    if (controller.value.isStreamingImages) return;
    try {
      await controller.startImageStream((CameraImage image) {
        if (!_autoDetectEnabled || _processingFrame || _capturingCloser) return;
        final now = DateTime.now();
        if (now.difference(_lastFrameAnalyzedAt).inMilliseconds < 450) return;
        _lastFrameAnalyzedAt = now;
        _processLiveImage(image);
      });
    } catch (_) {
      // Image stream not supported on some emulators; manual closer scan still works.
    }
  }

  Future<void> _processLiveImage(CameraImage image) async {
    if (image.planes.isEmpty) return;
    _processingFrame = true;
    try {
      final yPlane = image.planes.first;
      final classifier = ref.read(reflectionClassifierProvider).value;
      final currentPlace = _tracker.sectors[_tracker.currentSectorIndex];

      final result = _extractor.analyzeLiveLumaFrame(
        yPlaneBytes: yPlane.bytes,
        width: image.width,
        height: image.height,
        rowStride: yPlane.bytesPerRow,
        classifier: classifier,
        angleLabel: currentPlace.label,
        torchUsed: _torchOn,
        cameraOrientation: currentPlace.label,
        motionMagnitude: _latestMotionMag,
      );

      if (!mounted) return;
      setState(() {
        if (result == null) {
          _tracker.recordClearFrameInCurrentSector();
          _screenGlareWarning = false;
        } else {
          _tracker.recordDetectionInCurrentSector(result);
          _recordBestCandidateForSector(_tracker.currentSectorIndex, result);
          _latestLiveHit = result;
          _screenGlareWarning = result.quality.screenGlareDetected;
          _liveLightingLabel = result.quality.lightingLabel;
        }
      });
    } finally {
      _processingFrame = false;
    }
  }

  Future<void> _toggleTorch() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    final next = !_torchOn;
    try {
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      setState(() => _torchOn = next);
    } catch (_) {
      setState(() => _torchSupported = false);
    }
  }

  Future<void> _scanCurrentSpotCloser() async {
    final controller = _cameraController;
    if (controller == null ||
        !controller.value.isInitialized ||
        _capturingCloser) {
      return;
    }
    setState(() => _capturingCloser = true);

    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }

      await controller.setFlashMode(FlashMode.off);
      final offShot = await controller.takePicture();
      final offBytes = await offShot.readAsBytes();

      if (_torchSupported) {
        await controller.setFlashMode(FlashMode.torch);
      }
      final onShot = await controller.takePicture();
      final onBytes = await onShot.readAsBytes();

      final classifier = ref.read(reflectionClassifierProvider).value;
      final currentPlace = _tracker.sectors[_tracker.currentSectorIndex];
      final results = await _extractor.analyzeBurst(
        frameBytesList: [onBytes],
        torchOffReferenceBytes: offBytes,
        classifier: classifier,
        angleLabel: currentPlace.label,
        torchUsed: _torchSupported,
        cameraOrientation: currentPlace.label,
        motionMagnitude: _latestMotionMag,
        maxCandidates: 3,
      );

      if (!mounted) return;
      setState(() {
        if (results.isEmpty) {
          _tracker.recordClearFrameInCurrentSector();
        } else {
          for (final r in results) {
            _tracker.recordDetectionInCurrentSector(r);
            _recordBestCandidateForSector(_tracker.currentSectorIndex, r);
          }
          _latestLiveHit = results.first;
          _screenGlareWarning = results.first.quality.screenGlareDetected;
          _liveLightingLabel = results.first.quality.lightingLabel;
        }
      });

      if (_torchOn && _torchSupported) {
        await controller.setFlashMode(FlashMode.torch);
      } else {
        await controller.setFlashMode(FlashMode.off);
      }
      await _startLiveStream(controller);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not capture a closer check. Hold steady and try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _capturingCloser = false);
    }
  }

  void _recordBestCandidateForSector(int sectorIdx, OpticalCandidateResult hit) {
    final newCamProb =
        hit.prediction?.classScores[ReflectionClass.cameraLens.rawLabel] ?? 0.0;
    final existing = _bestResultBySector[sectorIdx];
    final oldCamProb =
        existing?.prediction?.classScores[ReflectionClass.cameraLens.rawLabel] ??
            -1.0;
    if (newCamProb >= oldCamProb) {
      _bestResultBySector[sectorIdx] = hit;
    }
  }

  Future<void> _finishAndSave() async {
    if (_savingAndClosing) return;
    setState(() => _savingAndClosing = true);
    try {
      final sessionId = widget.sessionId;
      if (sessionId != null && _bestResultBySector.isNotEmpty) {
        final sorted = _bestResultBySector.values.toList()
          ..sort((a, b) {
            final pa = a.prediction?.classScores[ReflectionClass.cameraLens.rawLabel] ?? 0.0;
            final pb = b.prediction?.classScores[ReflectionClass.cameraLens.rawLabel] ?? 0.0;
            return pb.compareTo(pa);
          });
        final topTwo = sorted.take(2).toList();
        final db = ref.read(databaseProvider);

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

        for (final item in topTwo) {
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
              classScoresJson: jsonEncode(
                item.prediction?.classScores ?? const <String, double>{},
              ),
              imputedFeaturesJson: jsonEncode(
                item.prediction?.imputedFeatures ?? const <String>[],
              ),
              cropImagePath: cropPath,
              cameraOrientation: item.cameraOrientation,
            ),
          );
        }
      }
      if (mounted) {
        Navigator.of(context).pop(_tracker.coveragePercent);
      }
    } finally {
      if (mounted) setState(() => _savingAndClosing = false);
    }
  }

  @override
  void dispose() {
    _gyroSub?.cancel();
    _accelSub?.cancel();
    _cameraController?.dispose();
    super.dispose();
  }

  Color _probColor(double prob) {
    if (prob >= 0.60) return SpySenseColors.statusAttention;
    if (prob >= 0.30) return SpySenseColors.statusWarning;
    return SpySenseColors.statusSuccess;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final currentSector = _tracker.sectors[_tracker.currentSectorIndex];
    final overallProb = _tracker.overallCameraProbability;
    final ranked = _tracker.rankedPlaces;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Room Sweep'),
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
          IconButton(
            tooltip: 'Start Over',
            onPressed: () {
              setState(() {
                _tracker.reset();
                _bestResultBySector.clear();
                _latestLiveHit = null;
                _screenGlareWarning = false;
              });
            },
            icon: const Icon(Icons.restart_alt_rounded),
          ),
          if (widget.sessionId != null)
            TextButton(
              onPressed: _savingAndClosing ? null : _finishAndSave,
              child: Text(_savingAndClosing ? 'Saving...' : 'Done'),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            _buildLiveCameraCard(textTheme, currentSector),
            const SizedBox(height: 14),
            _buildRoomScoreCard(textTheme, currentSector, overallProb),
            const SizedBox(height: 16),
            Text(
              'Probability by Place in This Room',
              style: textTheme.titleLarge?.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 4),
            Text(
              'Every area is scored automatically as you pan your phone around.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            for (final place in ranked) ...[
              _PlaceProbabilityCard(
                place: place,
                isCurrent: place.index == currentSector.index,
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLiveCameraCard(TextTheme textTheme, SweepSector currentSector) {
    if (_initializingCamera) {
      return const CyberCard(
        padding: EdgeInsets.all(36),
        child: Center(
          child: Column(
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Starting camera & auto-detection...'),
            ],
          ),
        ),
      );
    }

    if (_cameraError != null || _cameraController == null) {
      return CyberCard(
        borderColor: SpySenseColors.statusWarning.withValues(alpha: 0.45),
        child: Column(
          children: [
            const Icon(
              Icons.videocam_off_outlined,
              size: 38,
              color: SpySenseColors.statusWarning,
            ),
            const SizedBox(height: 10),
            Text('Camera Needed for Auto-Sweep', style: textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              _cameraError ?? 'Unable to open camera.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              children: [
                FilledButton(
                  onPressed: _initCamera,
                  child: const Text('Try Again'),
                ),
                if (_cameraPermission != null &&
                    _cameraPermission!.isPermanentlyDenied)
                  OutlinedButton(
                    onPressed: openAppSettings,
                    child: const Text('Open Settings'),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    final liveProb =
        _latestLiveHit?.prediction?.classScores[ReflectionClass.cameraLens.rawLabel] ??
            0.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Stack(
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: CameraPreview(_cameraController!),
          ),
          // Subtle aiming reticle
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _probColor(liveProb).withValues(alpha: 0.75),
                      width: 2,
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Top status pills
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: Row(
              children: [
                StatusPill(
                  label: _autoDetectEnabled ? 'Auto-Detecting' : 'Paused',
                  color: _autoDetectEnabled
                      ? SpySenseColors.statusSuccess
                      : SpySenseColors.textMuted,
                  icon: Icons.sensors_rounded,
                ),
                const Spacer(),
                StatusPill(
                  label: 'Light: $_liveLightingLabel',
                  color: _screenGlareWarning
                      ? SpySenseColors.statusWarning
                      : SpySenseColors.cyanHighlight,
                ),
              ],
            ),
          ),
          // Bottom guidance & glare alert
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.82),
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_screenGlareWarning)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        'Screen or mirror glare detected — tilt slightly to avoid false reflection.',
                        style: const TextStyle(
                          color: SpySenseColors.statusWarning,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  Text(
                    'Looking at: ${currentSector.label}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoomScoreCard(
    TextTheme textTheme,
    SweepSector currentSector,
    double overallProb,
  ) {
    final pct = (overallProb * 100).round();
    final color = _probColor(overallProb);

    return CyberCard(
      gradient: SpySenseColors.heroGradient,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 112,
                height: 112,
                child: CustomPaint(
                  painter: _SectorSpherePainter(
                    sectors: _tracker.sectors,
                    currentSectorIndex: currentSector.index,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Highest Room Chance',
                      style: textTheme.bodySmall?.copyWith(
                        color: SpySenseColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: overallProb),
                      duration: const Duration(milliseconds: 400),
                      curve: Curves.easeOutCubic,
                      builder: (context, val, _) => Text(
                        '${(val * 100).round()}%',
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          color: color,
                          height: 1.05,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _tracker.overallVerdict,
                      style: textTheme.bodyMedium?.copyWith(
                        color: SpySenseColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: _tracker.completedCount / 12.0,
              minHeight: 8,
              backgroundColor: SpySenseColors.navySurface,
              valueColor: const AlwaysStoppedAnimation<Color>(
                SpySenseColors.cyanHighlight,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '${_tracker.completedCount} of 12 areas checked',
                style: textTheme.bodySmall?.copyWith(
                  color: SpySenseColors.cyanHighlight,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                _tracker.nextIncompleteGuidance,
                style: textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: (_cameraController == null || _capturingCloser)
                      ? null
                      : _scanCurrentSpotCloser,
                  icon: _capturingCloser
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.center_focus_strong_rounded, size: 18),
                  label: Text(
                    _capturingCloser ? 'Checking...' : 'Check This Spot Closer',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () {
                  setState(() => _autoDetectEnabled = !_autoDetectEnabled);
                },
                child: Text(_autoDetectEnabled ? 'Pause' : 'Resume'),
              ),
            ],
          ),
          if (widget.sessionId != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _savingAndClosing ? null : _finishAndSave,
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(
                  _savingAndClosing
                      ? 'Saving...'
                      : 'Done — Save & Go to Next Step',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlaceProbabilityCard extends StatelessWidget {
  const _PlaceProbabilityCard({
    required this.place,
    required this.isCurrent,
  });

  final SweepSector place;
  final bool isCurrent;

  Color _statusColor() {
    if (!place.completed && place.framesAnalyzed == 0) {
      return SpySenseColors.textMuted;
    }
    if (place.cameraProbability >= 0.60) return SpySenseColors.statusAttention;
    if (place.cameraProbability >= 0.30) return SpySenseColors.statusWarning;
    return SpySenseColors.statusSuccess;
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
    final color = _statusColor();
    final pct = (place.cameraProbability * 100).round();

    return CyberCard(
      borderColor: isCurrent
          ? SpySenseColors.cyanHighlight.withValues(alpha: 0.7)
          : color.withValues(alpha: 0.35),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (place.bestCropBytes != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    place.bestCropBytes!,
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            place.label,
                            style: textTheme.titleMedium?.copyWith(fontSize: 15),
                          ),
                        ),
                        if (isCurrent)
                          const StatusPill(
                            label: 'Now',
                            color: SpySenseColors.cyanHighlight,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          place.riskLabel,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        if (place.completed || place.framesAnalyzed > 0) ...[
                          Text(
                            ' • $pct% camera chance',
                            style: textTheme.bodySmall?.copyWith(
                              color: SpySenseColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (place.completed || place.framesAnalyzed > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: place.cameraProbability.clamp(0.03, 1.0),
                minHeight: 6,
                backgroundColor: SpySenseColors.navySurface,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ],
          if (place.classProbabilities.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in place.classProbabilities.entries)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: SpySenseColors.navySurface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_friendlyClassName(entry.key)}: ${(entry.value * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 11,
                        color: SpySenseColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SectorSpherePainter extends CustomPainter {
  _SectorSpherePainter({
    required this.sectors,
    required this.currentSectorIndex,
  });

  final List<SweepSector> sectors;
  final int currentSectorIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width * 0.48;
    final innerR = size.width * 0.25;

    for (final s in sectors) {
      final startAngle = (-math.pi / 2) + (s.azimuthIndex * (math.pi / 3));
      const sweepAngle = math.pi / 3 - 0.06;
      final rOuter = s.elevationIndex == 0 ? innerR : outerR;
      final rInner = s.elevationIndex == 0 ? 10.0 : innerR + 3.0;

      final isCurrent = s.index == currentSectorIndex;
      Color fillColor;
      if (s.cameraProbability >= 0.60) {
        fillColor = SpySenseColors.statusAttention.withValues(alpha: 0.65);
      } else if (s.cameraProbability >= 0.30) {
        fillColor = SpySenseColors.statusWarning.withValues(alpha: 0.55);
      } else if (s.completed) {
        fillColor = SpySenseColors.statusSuccess.withValues(alpha: 0.4);
      } else {
        fillColor = SpySenseColors.cardElevated;
      }

      if (isCurrent) {
        fillColor = SpySenseColors.cyanHighlight.withValues(alpha: 0.55);
      }

      final path = Path()
        ..addArc(Rect.fromCircle(center: center, radius: rOuter), startAngle, sweepAngle)
        ..arcTo(
          Rect.fromCircle(center: center, radius: rInner),
          startAngle + sweepAngle,
          -sweepAngle,
          false,
        )
        ..close();

      canvas.drawPath(path, Paint()..color = fillColor);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isCurrent ? 2.0 : 1.0
          ..color = isCurrent
              ? SpySenseColors.cyanHighlight
              : SpySenseColors.borderSubtle,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SectorSpherePainter oldDelegate) {
    return oldDelegate.currentSectorIndex != currentSectorIndex ||
        oldDelegate.sectors != sectors;
  }
}
