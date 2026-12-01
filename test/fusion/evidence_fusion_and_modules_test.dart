import 'package:flutter_test/flutter_test.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/features/bluetooth/data/ble_scanner_service.dart';
import 'package:spy_sense/features/fusion/data/evidence_fusion_engine.dart';
import 'package:spy_sense/features/room_sweep/data/room_sweep_service.dart';

void main() {
  group('BleScannerService evidence classification', () {
    test('classifies audio, wearable, tracker-like, and preserves Unknown', () {
      final tracker = BleScannerService.classifyAdvertisement(
        serviceUuids: ['0000feed-0000-1000-8000-00805f9b34fb'],
        manufacturerData: const {},
      );
      expect(tracker.category, BleDeviceCategory.trackerLike);

      final appleFindMy = BleScannerService.classifyAdvertisement(
        serviceUuids: const [],
        manufacturerData: {
          0x004C: [0x12, 0x19, 0x00],
        },
      );
      expect(appleFindMy.category, BleDeviceCategory.trackerLike);

      final audio = BleScannerService.classifyAdvertisement(
        serviceUuids: ['0000110b-0000-1000-8000-00805f9b34fb'],
        manufacturerData: const {},
      );
      expect(audio.category, BleDeviceCategory.audioCandidate);

      final wearable = BleScannerService.classifyAdvertisement(
        serviceUuids: ['0000180d-0000-1000-8000-00805f9b34fb'],
        manufacturerData: const {},
      );
      expect(wearable.category, BleDeviceCategory.wearable);

      final unknown = BleScannerService.classifyAdvertisement(
        serviceUuids: const [],
        manufacturerData: const {},
      );
      expect(unknown.category, BleDeviceCategory.unknown);
    });
  });

  group('RoomSweepTracker', () {
    test('tracks 12 sectors, motion coverage, and candidate markers', () {
      final tracker = RoomSweepTracker();
      expect(tracker.sectors.length, 12);
      expect(tracker.completedCount, 0);

      // Rotate across all 6 azimuth wedges in lower band and upper band
      for (var i = 0; i < 6; i++) {
        tracker.yawDeg = i * 60.0 + 10.0;
        tracker.updateMotion(
          gyroZRadPerSec: 0.0,
          dtSeconds: 0.02,
          accelY: 9.8,
          accelZ: 0.0,
        );
      }
      expect(tracker.completedCount, 6);
      expect(tracker.coveragePercent, closeTo(50.0, 1e-6));

      tracker.addCandidateMarkerInCurrentSector();
      expect(
        tracker.sectors[tracker.currentSectorIndex].candidateMarkerCount,
        1,
      );
    });
  });

  group('DetectionCandidateManager Evidence Fusion', () {
    test('deduplicates correlated observations and never claims calibration', () {
      final now = DateTime.now();
      final optical = [
        OpticalObservationRecord(
          id: 'o1',
          sessionId: 's1',
          capturedAt: now,
          angleLabel: 'Center',
          torchUsed: true,
          qualityScore: 0.85,
          brightnessDiff: 120,
          glintArea: 22,
          glintCircularity: 0.88,
          glintAspectRatio: 1.05,
          glintIntensity: 240,
          persistence: 1.0,
          angleConsistency: 0.9,
          motionMagnitude: 0.1,
          predictedClass: 'camera_lens',
          topScore: 0.72,
          classScoresJson: '{}',
          imputedFeaturesJson: '[]',
          cameraOrientation: 'steady',
        ),
        // Duplicate observation from same angle & predicted class
        OpticalObservationRecord(
          id: 'o2',
          sessionId: 's1',
          capturedAt: now,
          angleLabel: 'Center',
          torchUsed: true,
          qualityScore: 0.84,
          brightnessDiff: 118,
          glintArea: 21,
          glintCircularity: 0.86,
          glintAspectRatio: 1.06,
          glintIntensity: 238,
          persistence: 1.0,
          angleConsistency: 0.9,
          motionMagnitude: 0.1,
          predictedClass: 'camera_lens',
          topScore: 0.70,
          classScoresJson: '{}',
          imputedFeaturesJson: '[]',
          cameraOrientation: 'steady',
        ),
      ];

      final devices = [
        DeviceObservationRecord(
          id: 'd1',
          sessionId: 's1',
          sourceType: 'ble',
          identifier: 'AA:BB:CC:DD:EE:FF',
          displayName: 'Unnamed BLE Device',
          rssi: -62,
          securityOrCategory: 'Unknown',
          rawMetadataJson: '{}',
          isKnown: false,
          observedAt: now,
        ),
      ];

      const manager = DetectionCandidateManager();
      final fused = manager.fuse(
        optical: optical,
        devices: devices,
        roomCoveragePercent: 50.0,
      );

      // Correlated optical observations collapsed into 1 candidate + 1 BLE candidate
      expect(fused.length, 2);
      expect(fused.first.attentionLevel, AttentionLevel.high);
      expect(fused.first.isCalibrated, isFalse);
      expect(fused.first.uncertaintyNotes, contains('double-counting'));
      expect(fused.last.attentionLevel, AttentionLevel.low);
      expect(fused.last.explanation, contains('Unknown'));
    });
  });
}
