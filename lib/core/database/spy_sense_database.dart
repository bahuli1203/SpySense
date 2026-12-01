import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

/// Domain models stored in the local Drift SQLite database.
class ScanSessionRecord {
  const ScanSessionRecord({
    required this.id,
    required this.startedAt,
    this.completedAt,
    required this.durationSeconds,
    this.profileId,
    required this.phoneModel,
    required this.androidVersion,
    required this.modulesExecutedJson,
    required this.roomCoveragePercent,
    required this.summaryNotes,
  });

  final String id;
  final DateTime startedAt;
  final DateTime? completedAt;
  final int durationSeconds;
  final String? profileId;
  final String phoneModel;
  final String androidVersion;
  final String modulesExecutedJson;
  final double roomCoveragePercent;
  final String summaryNotes;
}

class OpticalObservationRecord {
  const OpticalObservationRecord({
    required this.id,
    required this.sessionId,
    required this.capturedAt,
    required this.angleLabel,
    required this.torchUsed,
    required this.qualityScore,
    required this.brightnessDiff,
    required this.glintArea,
    required this.glintCircularity,
    required this.glintAspectRatio,
    required this.glintIntensity,
    required this.persistence,
    required this.angleConsistency,
    required this.motionMagnitude,
    this.predictedClass,
    this.topScore,
    required this.classScoresJson,
    required this.imputedFeaturesJson,
    this.cropImagePath,
    required this.cameraOrientation,
  });

  final String id;
  final String sessionId;
  final DateTime capturedAt;
  final String angleLabel;
  final bool torchUsed;
  final double qualityScore;
  final double brightnessDiff;
  final double glintArea;
  final double glintCircularity;
  final double glintAspectRatio;
  final double glintIntensity;
  final double persistence;
  final double angleConsistency;
  final double motionMagnitude;
  final String? predictedClass;
  final double? topScore;
  final String classScoresJson;
  final String imputedFeaturesJson;
  final String? cropImagePath;
  final String cameraOrientation;
}

class DeviceObservationRecord {
  const DeviceObservationRecord({
    required this.id,
    required this.sessionId,
    required this.sourceType,
    required this.identifier,
    required this.displayName,
    this.rssi,
    this.frequencyMhz,
    required this.securityOrCategory,
    required this.rawMetadataJson,
    required this.isKnown,
    required this.observedAt,
  });

  final String id;
  final String sessionId;
  final String sourceType; // 'wifi' | 'mdns' | 'ssdp' | 'ble'
  final String identifier; // BSSID / BLE ID / Service host
  final String displayName;
  final int? rssi;
  final int? frequencyMhz;
  final String securityOrCategory;
  final String rawMetadataJson;
  final bool isKnown;
  final DateTime observedAt;
}

class DetectionCandidateRecord {
  const DetectionCandidateRecord({
    required this.id,
    required this.sessionId,
    required this.candidateType,
    required this.attentionLevel,
    required this.title,
    required this.explanation,
    required this.supportingEvidenceJson,
    required this.uncertaintyNotes,
    required this.isCalibrated,
    required this.createdAt,
  });

  final String id;
  final String sessionId;
  final String candidateType;
  final String attentionLevel; // 'low' | 'medium' | 'high'
  final String title;
  final String explanation;
  final String supportingEvidenceJson;
  final String uncertaintyNotes;
  final bool isCalibrated;
  final DateTime createdAt;
}

class LocationProfileRecord {
  const LocationProfileRecord({
    required this.id,
    required this.name,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String notes;
  final DateTime createdAt;
}

class KnownDeviceRecord {
  const KnownDeviceRecord({
    required this.id,
    required this.profileId,
    required this.sourceType,
    required this.identifier,
    required this.displayName,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final String profileId;
  final String sourceType;
  final String identifier;
  final String displayName;
  final String notes;
  final DateTime createdAt;
}

class ExperimentLabelRecord {
  const ExperimentLabelRecord({
    required this.id,
    required this.experimentId,
    required this.objectLabel,
    required this.groundTruth,
    required this.room,
    required this.distanceMeters,
    required this.angleDegrees,
    required this.lighting,
    required this.phoneModel,
    required this.androidVersion,
    required this.appVersion,
    required this.capturedAt,
    required this.featuresJson,
    required this.modelPredictionJson,
  });

  final String id;
  final String experimentId;
  final String objectLabel;
  final String groundTruth;
  final String room;
  final double distanceMeters;
  final double angleDegrees;
  final String lighting;
  final String phoneModel;
  final String androidVersion;
  final String appVersion;
  final DateTime capturedAt;
  final String featuresJson;
  final String modelPredictionJson;
}

class CalibrationRecordEntry {
  const CalibrationRecordEntry({
    required this.id,
    required this.modelName,
    required this.status,
    required this.sampleCount,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final String modelName;
  final String status;
  final int sampleCount;
  final String notes;
  final DateTime createdAt;
}

/// Local SQLite database managed through Drift with schema migrations and
/// strict on-device storage (no cloud sync).
class SpySenseDatabase extends GeneratedDatabase {
  SpySenseDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'spy_sense_db'));

  final StreamController<void> _changes = StreamController<void>.broadcast();

  Stream<void> get changes => _changes.stream;

  void _notifyChanged() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await _createAllTables();
        },
        onUpgrade: (m, from, to) async {
          if (from < 1) {
            await _createAllTables();
          }
        },
      );

  Future<void> _createAllTables() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS location_profiles (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        notes TEXT NOT NULL,
        created_at INTEGER NOT NULL
      );
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS known_devices (
        id TEXT PRIMARY KEY,
        profile_id TEXT NOT NULL,
        source_type TEXT NOT NULL,
        identifier TEXT NOT NULL,
        display_name TEXT NOT NULL,
        notes TEXT NOT NULL,
        created_at INTEGER NOT NULL
      );
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS scan_sessions (
        id TEXT PRIMARY KEY,
        started_at INTEGER NOT NULL,
        completed_at INTEGER,
        duration_seconds INTEGER NOT NULL,
        profile_id TEXT,
        phone_model TEXT NOT NULL,
        android_version TEXT NOT NULL,
        modules_executed_json TEXT NOT NULL,
        room_coverage_percent REAL NOT NULL,
        summary_notes TEXT NOT NULL
      );
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS optical_observations (
        id TEXT PRIMARY KEY,
        session_id TEXT NOT NULL,
        captured_at INTEGER NOT NULL,
        angle_label TEXT NOT NULL,
        torch_used INTEGER NOT NULL,
        quality_score REAL NOT NULL,
        brightness_diff REAL NOT NULL,
        glint_area REAL NOT NULL,
        glint_circularity REAL NOT NULL,
        glint_aspect_ratio REAL NOT NULL,
        glint_intensity REAL NOT NULL,
        persistence REAL NOT NULL,
        angle_consistency REAL NOT NULL,
        motion_magnitude REAL NOT NULL,
        predicted_class TEXT,
        top_score REAL,
        class_scores_json TEXT NOT NULL,
        imputed_features_json TEXT NOT NULL,
        crop_image_path TEXT,
        camera_orientation TEXT NOT NULL
      );
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS device_observations (
        id TEXT PRIMARY KEY,
        session_id TEXT NOT NULL,
        source_type TEXT NOT NULL,
        identifier TEXT NOT NULL,
        display_name TEXT NOT NULL,
        rssi INTEGER,
        frequency_mhz INTEGER,
        security_or_category TEXT NOT NULL,
        raw_metadata_json TEXT NOT NULL,
        is_known INTEGER NOT NULL,
        observed_at INTEGER NOT NULL
      );
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS detection_candidates (
        id TEXT PRIMARY KEY,
        session_id TEXT NOT NULL,
        candidate_type TEXT NOT NULL,
        attention_level TEXT NOT NULL,
        title TEXT NOT NULL,
        explanation TEXT NOT NULL,
        supporting_evidence_json TEXT NOT NULL,
        uncertainty_notes TEXT NOT NULL,
        is_calibrated INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      );
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS experiment_labels (
        id TEXT PRIMARY KEY,
        experiment_id TEXT NOT NULL,
        object_label TEXT NOT NULL,
        ground_truth TEXT NOT NULL,
        room TEXT NOT NULL,
        distance_meters REAL NOT NULL,
        angle_degrees REAL NOT NULL,
        lighting TEXT NOT NULL,
        phone_model TEXT NOT NULL,
        android_version TEXT NOT NULL,
        app_version TEXT NOT NULL,
        captured_at INTEGER NOT NULL,
        features_json TEXT NOT NULL,
        model_prediction_json TEXT NOT NULL
      );
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS calibration_records (
        id TEXT PRIMARY KEY,
        model_name TEXT NOT NULL,
        status TEXT NOT NULL,
        sample_count INTEGER NOT NULL,
        notes TEXT NOT NULL,
        created_at INTEGER NOT NULL
      );
    ''');
  }

  // --- Settings ---
  Future<String?> getSetting(String key) async {
    final rows = await customSelect(
      'SELECT value FROM app_settings WHERE key = ?',
      variables: [Variable.withString(key)],
    ).get();
    if (rows.isEmpty) return null;
    return rows.first.read<String>('value');
  }

  Future<void> setSetting(String key, String value) async {
    await customStatement(
      'INSERT OR REPLACE INTO app_settings (key, value) VALUES (?, ?)',
      [key, value],
    );
    _notifyChanged();
  }

  // --- Scan Sessions ---
  Future<void> upsertScanSession(ScanSessionRecord record) async {
    await customStatement(
      '''
      INSERT OR REPLACE INTO scan_sessions (
        id, started_at, completed_at, duration_seconds, profile_id,
        phone_model, android_version, modules_executed_json,
        room_coverage_percent, summary_notes
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        record.id,
        record.startedAt.millisecondsSinceEpoch,
        record.completedAt?.millisecondsSinceEpoch,
        record.durationSeconds,
        record.profileId,
        record.phoneModel,
        record.androidVersion,
        record.modulesExecutedJson,
        record.roomCoveragePercent,
        record.summaryNotes,
      ],
    );
    _notifyChanged();
  }

  Future<List<ScanSessionRecord>> getScanSessions() async {
    final rows = await customSelect(
      'SELECT * FROM scan_sessions ORDER BY started_at DESC',
    ).get();
    return rows.map((row) {
      final completedMs = row.readNullable<int>('completed_at');
      return ScanSessionRecord(
        id: row.read<String>('id'),
        startedAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('started_at')),
        completedAt: completedMs == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(completedMs),
        durationSeconds: row.read<int>('duration_seconds'),
        profileId: row.readNullable<String>('profile_id'),
        phoneModel: row.read<String>('phone_model'),
        androidVersion: row.read<String>('android_version'),
        modulesExecutedJson: row.read<String>('modules_executed_json'),
        roomCoveragePercent: row.read<double>('room_coverage_percent'),
        summaryNotes: row.read<String>('summary_notes'),
      );
    }).toList();
  }

  Future<void> deleteScanSession(String sessionId) async {
    await transaction(() async {
      await customStatement(
        'DELETE FROM optical_observations WHERE session_id = ?',
        [sessionId],
      );
      await customStatement(
        'DELETE FROM device_observations WHERE session_id = ?',
        [sessionId],
      );
      await customStatement(
        'DELETE FROM detection_candidates WHERE session_id = ?',
        [sessionId],
      );
      await customStatement(
        'DELETE FROM scan_sessions WHERE id = ?',
        [sessionId],
      );
    });
    _notifyChanged();
  }

  // --- Optical Observations ---
  Future<void> insertOpticalObservation(OpticalObservationRecord record) async {
    await customStatement(
      '''
      INSERT OR REPLACE INTO optical_observations (
        id, session_id, captured_at, angle_label, torch_used, quality_score,
        brightness_diff, glint_area, glint_circularity, glint_aspect_ratio,
        glint_intensity, persistence, angle_consistency, motion_magnitude,
        predicted_class, top_score, class_scores_json, imputed_features_json,
        crop_image_path, camera_orientation
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        record.id,
        record.sessionId,
        record.capturedAt.millisecondsSinceEpoch,
        record.angleLabel,
        record.torchUsed ? 1 : 0,
        record.qualityScore,
        record.brightnessDiff,
        record.glintArea,
        record.glintCircularity,
        record.glintAspectRatio,
        record.glintIntensity,
        record.persistence,
        record.angleConsistency,
        record.motionMagnitude,
        record.predictedClass,
        record.topScore,
        record.classScoresJson,
        record.imputedFeaturesJson,
        record.cropImagePath,
        record.cameraOrientation,
      ],
    );
    _notifyChanged();
  }

  Future<List<OpticalObservationRecord>> getOpticalObservations(
    String sessionId,
  ) async {
    final rows = await customSelect(
      'SELECT * FROM optical_observations WHERE session_id = ? ORDER BY captured_at DESC',
      variables: [Variable.withString(sessionId)],
    ).get();
    return rows.map((row) {
      return OpticalObservationRecord(
        id: row.read<String>('id'),
        sessionId: row.read<String>('session_id'),
        capturedAt:
            DateTime.fromMillisecondsSinceEpoch(row.read<int>('captured_at')),
        angleLabel: row.read<String>('angle_label'),
        torchUsed: row.read<int>('torch_used') == 1,
        qualityScore: row.read<double>('quality_score'),
        brightnessDiff: row.read<double>('brightness_diff'),
        glintArea: row.read<double>('glint_area'),
        glintCircularity: row.read<double>('glint_circularity'),
        glintAspectRatio: row.read<double>('glint_aspect_ratio'),
        glintIntensity: row.read<double>('glint_intensity'),
        persistence: row.read<double>('persistence'),
        angleConsistency: row.read<double>('angle_consistency'),
        motionMagnitude: row.read<double>('motion_magnitude'),
        predictedClass: row.readNullable<String>('predicted_class'),
        topScore: row.readNullable<double>('top_score'),
        classScoresJson: row.read<String>('class_scores_json'),
        imputedFeaturesJson: row.read<String>('imputed_features_json'),
        cropImagePath: row.readNullable<String>('crop_image_path'),
        cameraOrientation: row.read<String>('camera_orientation'),
      );
    }).toList();
  }

  // --- Device Observations ---
  Future<void> insertDeviceObservation(DeviceObservationRecord record) async {
    await customStatement(
      '''
      INSERT OR REPLACE INTO device_observations (
        id, session_id, source_type, identifier, display_name, rssi,
        frequency_mhz, security_or_category, raw_metadata_json, is_known, observed_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        record.id,
        record.sessionId,
        record.sourceType,
        record.identifier,
        record.displayName,
        record.rssi,
        record.frequencyMhz,
        record.securityOrCategory,
        record.rawMetadataJson,
        record.isKnown ? 1 : 0,
        record.observedAt.millisecondsSinceEpoch,
      ],
    );
    _notifyChanged();
  }

  Future<List<DeviceObservationRecord>> getDeviceObservations(
    String sessionId,
  ) async {
    final rows = await customSelect(
      'SELECT * FROM device_observations WHERE session_id = ? ORDER BY observed_at DESC',
      variables: [Variable.withString(sessionId)],
    ).get();
    return rows.map((row) {
      return DeviceObservationRecord(
        id: row.read<String>('id'),
        sessionId: row.read<String>('session_id'),
        sourceType: row.read<String>('source_type'),
        identifier: row.read<String>('identifier'),
        displayName: row.read<String>('display_name'),
        rssi: row.readNullable<int>('rssi'),
        frequencyMhz: row.readNullable<int>('frequency_mhz'),
        securityOrCategory: row.read<String>('security_or_category'),
        rawMetadataJson: row.read<String>('raw_metadata_json'),
        isKnown: row.read<int>('is_known') == 1,
        observedAt:
            DateTime.fromMillisecondsSinceEpoch(row.read<int>('observed_at')),
      );
    }).toList();
  }

  // --- Detection Candidates ---
  Future<void> replaceDetectionCandidates(
    String sessionId,
    List<DetectionCandidateRecord> records,
  ) async {
    await transaction(() async {
      await customStatement(
        'DELETE FROM detection_candidates WHERE session_id = ?',
        [sessionId],
      );
      for (final record in records) {
        await customStatement(
          '''
          INSERT INTO detection_candidates (
            id, session_id, candidate_type, attention_level, title,
            explanation, supporting_evidence_json, uncertainty_notes,
            is_calibrated, created_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [
            record.id,
            record.sessionId,
            record.candidateType,
            record.attentionLevel,
            record.title,
            record.explanation,
            record.supportingEvidenceJson,
            record.uncertaintyNotes,
            record.isCalibrated ? 1 : 0,
            record.createdAt.millisecondsSinceEpoch,
          ],
        );
      }
    });
    _notifyChanged();
  }

  Future<List<DetectionCandidateRecord>> getDetectionCandidates(
    String sessionId,
  ) async {
    final rows = await customSelect(
      'SELECT * FROM detection_candidates WHERE session_id = ? ORDER BY created_at DESC',
      variables: [Variable.withString(sessionId)],
    ).get();
    return rows.map((row) {
      return DetectionCandidateRecord(
        id: row.read<String>('id'),
        sessionId: row.read<String>('session_id'),
        candidateType: row.read<String>('candidate_type'),
        attentionLevel: row.read<String>('attention_level'),
        title: row.read<String>('title'),
        explanation: row.read<String>('explanation'),
        supportingEvidenceJson: row.read<String>('supporting_evidence_json'),
        uncertaintyNotes: row.read<String>('uncertainty_notes'),
        isCalibrated: row.read<int>('is_calibrated') == 1,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(row.read<int>('created_at')),
      );
    }).toList();
  }

  // --- Location Profiles & Known Devices ---
  Future<void> upsertLocationProfile(LocationProfileRecord record) async {
    await customStatement(
      '''
      INSERT OR REPLACE INTO location_profiles (id, name, notes, created_at)
      VALUES (?, ?, ?, ?)
      ''',
      [
        record.id,
        record.name,
        record.notes,
        record.createdAt.millisecondsSinceEpoch,
      ],
    );
    _notifyChanged();
  }

  Future<List<LocationProfileRecord>> getLocationProfiles() async {
    final rows = await customSelect(
      'SELECT * FROM location_profiles ORDER BY created_at DESC',
    ).get();
    return rows.map((row) {
      return LocationProfileRecord(
        id: row.read<String>('id'),
        name: row.read<String>('name'),
        notes: row.read<String>('notes'),
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(row.read<int>('created_at')),
      );
    }).toList();
  }

  Future<void> deleteLocationProfile(String profileId) async {
    await transaction(() async {
      await customStatement(
        'DELETE FROM known_devices WHERE profile_id = ?',
        [profileId],
      );
      await customStatement(
        'DELETE FROM location_profiles WHERE id = ?',
        [profileId],
      );
    });
    _notifyChanged();
  }

  Future<void> upsertKnownDevice(KnownDeviceRecord record) async {
    await customStatement(
      '''
      INSERT OR REPLACE INTO known_devices (
        id, profile_id, source_type, identifier, display_name, notes, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        record.id,
        record.profileId,
        record.sourceType,
        record.identifier,
        record.displayName,
        record.notes,
        record.createdAt.millisecondsSinceEpoch,
      ],
    );
    _notifyChanged();
  }

  Future<List<KnownDeviceRecord>> getKnownDevices(String profileId) async {
    final rows = await customSelect(
      'SELECT * FROM known_devices WHERE profile_id = ? ORDER BY created_at DESC',
      variables: [Variable.withString(profileId)],
    ).get();
    return rows.map((row) {
      return KnownDeviceRecord(
        id: row.read<String>('id'),
        profileId: row.read<String>('profile_id'),
        sourceType: row.read<String>('source_type'),
        identifier: row.read<String>('identifier'),
        displayName: row.read<String>('display_name'),
        notes: row.read<String>('notes'),
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(row.read<int>('created_at')),
      );
    }).toList();
  }

  Future<void> deleteKnownDevice(String id) async {
    await customStatement('DELETE FROM known_devices WHERE id = ?', [id]);
    _notifyChanged();
  }

  // --- Research Experiment Labels ---
  Future<void> insertExperimentLabel(ExperimentLabelRecord record) async {
    await customStatement(
      '''
      INSERT OR REPLACE INTO experiment_labels (
        id, experiment_id, object_label, ground_truth, room, distance_meters,
        angle_degrees, lighting, phone_model, android_version, app_version,
        captured_at, features_json, model_prediction_json
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        record.id,
        record.experimentId,
        record.objectLabel,
        record.groundTruth,
        record.room,
        record.distanceMeters,
        record.angleDegrees,
        record.lighting,
        record.phoneModel,
        record.androidVersion,
        record.appVersion,
        record.capturedAt.millisecondsSinceEpoch,
        record.featuresJson,
        record.modelPredictionJson,
      ],
    );
    _notifyChanged();
  }

  Future<List<ExperimentLabelRecord>> getExperimentLabels() async {
    final rows = await customSelect(
      'SELECT * FROM experiment_labels ORDER BY captured_at DESC',
    ).get();
    return rows.map((row) {
      return ExperimentLabelRecord(
        id: row.read<String>('id'),
        experimentId: row.read<String>('experiment_id'),
        objectLabel: row.read<String>('object_label'),
        groundTruth: row.read<String>('ground_truth'),
        room: row.read<String>('room'),
        distanceMeters: row.read<double>('distance_meters'),
        angleDegrees: row.read<double>('angle_degrees'),
        lighting: row.read<String>('lighting'),
        phoneModel: row.read<String>('phone_model'),
        androidVersion: row.read<String>('android_version'),
        appVersion: row.read<String>('app_version'),
        capturedAt:
            DateTime.fromMillisecondsSinceEpoch(row.read<int>('captured_at')),
        featuresJson: row.read<String>('features_json'),
        modelPredictionJson: row.read<String>('model_prediction_json'),
      );
    }).toList();
  }

  Future<void> deleteExperimentLabel(String id) async {
    await customStatement('DELETE FROM experiment_labels WHERE id = ?', [id]);
    _notifyChanged();
  }

  // --- Calibration Records ---
  Future<void> insertCalibrationRecord(CalibrationRecordEntry record) async {
    await customStatement(
      '''
      INSERT OR REPLACE INTO calibration_records (
        id, model_name, status, sample_count, notes, created_at
      ) VALUES (?, ?, ?, ?, ?, ?)
      ''',
      [
        record.id,
        record.modelName,
        record.status,
        record.sampleCount,
        record.notes,
        record.createdAt.millisecondsSinceEpoch,
      ],
    );
    _notifyChanged();
  }

  Future<List<CalibrationRecordEntry>> getCalibrationRecords() async {
    final rows = await customSelect(
      'SELECT * FROM calibration_records ORDER BY created_at DESC',
    ).get();
    return rows.map((row) {
      return CalibrationRecordEntry(
        id: row.read<String>('id'),
        modelName: row.read<String>('model_name'),
        status: row.read<String>('status'),
        sampleCount: row.read<int>('sample_count'),
        notes: row.read<String>('notes'),
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(row.read<int>('created_at')),
      );
    }).toList();
  }

  /// Irreversibly removes all locally persisted SpySense tables.
  Future<void> deleteAllData() async {
    await transaction(() async {
      await customStatement('DELETE FROM optical_observations');
      await customStatement('DELETE FROM device_observations');
      await customStatement('DELETE FROM detection_candidates');
      await customStatement('DELETE FROM scan_sessions');
      await customStatement('DELETE FROM known_devices');
      await customStatement('DELETE FROM location_profiles');
      await customStatement('DELETE FROM experiment_labels');
      await customStatement('DELETE FROM calibration_records');
      await customStatement('DELETE FROM app_settings');
    });
    _notifyChanged();
  }

  @override
  Future<void> close() async {
    await _changes.close();
    await super.close();
  }
}
