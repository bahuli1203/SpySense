import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/features/reports/data/pdf_report_service.dart';

void main() {
  test('SpySenseDatabase stores all tables, supports deleteAllData, and builds PDF', () async {
    final db = SpySenseDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final now = DateTime.now();
    await db.upsertLocationProfile(
      LocationProfileRecord(
        id: 'prof-1',
        name: 'Test Room',
        notes: 'Unit test profile',
        createdAt: now,
      ),
    );
    await db.upsertKnownDevice(
      KnownDeviceRecord(
        id: 'kd-1',
        profileId: 'prof-1',
        sourceType: 'wifi',
        identifier: '00:11:22:33:44:55',
        displayName: 'Lab Router',
        notes: 'Trusted AP',
        createdAt: now,
      ),
    );
    final session = ScanSessionRecord(
      id: 'sess-12345678',
      startedAt: now,
      completedAt: now.add(const Duration(seconds: 42)),
      durationSeconds: 42,
      profileId: 'prof-1',
      phoneModel: 'Realme Narzo 50 Pro 5G',
      androidVersion: 'Android 13',
      modulesExecutedJson: jsonEncode(['optical', 'wifi', 'ble', 'room_sweep']),
      roomCoveragePercent: 83.0,
      summaryNotes: 'Test inspection',
    );
    await db.upsertScanSession(session);

    await db.insertExperimentLabel(
      ExperimentLabelRecord(
        id: 'exp-row-1',
        experimentId: 'EXP-1',
        objectLabel: 'camera_lens',
        groundTruth: 'camera_lens',
        room: 'Bench A',
        distanceMeters: 1.0,
        angleDegrees: 0.0,
        lighting: 'Indoor Ambient',
        phoneModel: 'Realme Narzo 50 Pro 5G',
        androidVersion: 'Android 13',
        appVersion: AppConstants.appVersion,
        capturedAt: now,
        featuresJson: '{}',
        modelPredictionJson: '{}',
      ),
    );

    await db.insertCalibrationRecord(
      CalibrationRecordEntry(
        id: 'cal-1',
        modelName: 'best_model.joblib',
        status: 'uncalibrated',
        sampleCount: 1,
        notes: 'Initial log',
        createdAt: now,
      ),
    );

    expect((await db.getLocationProfiles()).length, 1);
    expect((await db.getKnownDevices('prof-1')).length, 1);
    expect((await db.getScanSessions()).length, 1);
    expect((await db.getExperimentLabels()).length, 1);
    expect((await db.getCalibrationRecords()).length, 1);

    // Verify PDF generation includes valid PDF header and completes cleanly
    final pdfBytes = await const PdfReportService().buildReportBytes(
      session: session,
      optical: const [],
      devices: const [],
      candidates: const [],
    );
    expect(pdfBytes.length, greaterThan(500));
    expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');

    await db.deleteAllData();
    expect(await db.getLocationProfiles(), isEmpty);
    expect(await db.getScanSessions(), isEmpty);
    expect(await db.getExperimentLabels(), isEmpty);
  });
}
