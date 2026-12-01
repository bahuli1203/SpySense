import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';

/// Generates, saves, lists, and deletes local SpySense PDF inspection reports.
class PdfReportService {
  const PdfReportService();

  Future<Uint8List> buildReportBytes({
    required ScanSessionRecord session,
    required List<OpticalObservationRecord> optical,
    required List<DeviceObservationRecord> devices,
    required List<DetectionCandidateRecord> candidates,
  }) async {
    final doc = pw.Document();
    final modules = _decodeStringList(session.modulesExecutedJson);
    final wifiObs = devices.where((d) => d.sourceType == 'wifi' || d.sourceType == 'mdns' || d.sourceType == 'ssdp').toList();
    final bleObs = devices.where((d) => d.sourceType == 'ble').toList();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'SpySense - Guided Privacy Inspection Report',
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue900,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  AppConstants.tagline,
                  style: const pw.TextStyle(
                    fontSize: 11,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColors.amber50,
              border: pw.Border.all(color: PdfColors.amber700),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Text(
              'DISCLAIMER: ${AppConstants.privacyDisclaimer}',
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.amber900,
              ),
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            '1. Inspection Metadata',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.Bullet(text: 'Session ID: ${session.id}'),
          pw.Bullet(text: 'Inspection Date: ${session.startedAt.toLocal().toIso8601String()}'),
          pw.Bullet(text: 'Duration: ${session.durationSeconds} seconds'),
          pw.Bullet(text: 'Phone Model: ${session.phoneModel}'),
          pw.Bullet(text: 'Android Version: ${session.androidVersion}'),
          pw.Bullet(
            text: 'Modules Executed: ${modules.isEmpty ? "None recorded" : modules.join(", ")}',
          ),
          pw.Bullet(
            text: 'Room Sweep Coverage: ${session.roomCoveragePercent.toStringAsFixed(0)}%',
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            '2. Fused Detection Candidates (${candidates.length})',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          if (candidates.isEmpty)
            pw.Text('No fused candidates were recorded in this session.')
          else
            for (final c in candidates)
              pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 8),
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey400),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      '[${c.attentionLevel.toUpperCase()} ATTENTION] ${c.title}',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                    ),
                    pw.Text(c.explanation, style: const pw.TextStyle(fontSize: 10)),
                    pw.Text(
                      'Supporting Evidence: ${_decodeStringList(c.supportingEvidenceJson).join(" | ")}',
                      style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800),
                    ),
                    pw.Text(
                      'Uncertainty: ${c.uncertaintyNotes}',
                      style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                    ),
                  ],
                ),
              ),
          pw.SizedBox(height: 12),
          pw.Text(
            '3. Optical Observations (${optical.length})',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          if (optical.isEmpty)
            pw.Text('No optical observations recorded.')
          else
            for (final o in optical)
              pw.Bullet(
                text: '${o.id} | ${o.angleLabel} | Class: ${o.predictedClass ?? "Unavailable"} '
                    '(Uncalibrated score: ${o.topScore != null ? (o.topScore! * 100).toStringAsFixed(1) : "N/A"}%) | '
                    'Area=${o.glintArea.toStringAsFixed(1)}, Circ=${o.glintCircularity.toStringAsFixed(2)}',
              ),
          pw.SizedBox(height: 10),
          pw.Text(
            '4. Wi-Fi & Local Network Observations (${wifiObs.length})',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          if (wifiObs.isEmpty)
            pw.Text('No Wi-Fi or local-network observations recorded.')
          else
            for (final w in wifiObs)
              pw.Bullet(
                text: '[${w.sourceType.toUpperCase()}] ${w.displayName} (${w.identifier}) | '
                    'RSSI: ${w.rssi ?? "N/A"} dBm | Known: ${w.isKnown ? "Yes" : "No"}',
              ),
          pw.SizedBox(height: 10),
          pw.Text(
            '5. Bluetooth LE Observations (${bleObs.length})',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          if (bleObs.isEmpty)
            pw.Text('No BLE observations recorded.')
          else
            for (final b in bleObs)
              pw.Bullet(
                text: '${b.displayName} (${b.identifier}) | RSSI: ${b.rssi ?? "N/A"} dBm | '
                    'Tag: ${b.securityOrCategory} | Known: ${b.isKnown ? "Yes" : "No"}',
              ),
          pw.SizedBox(height: 12),
          pw.Text(
            '6. Recommended Manual Checks & Limitations',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Bullet(
            text: 'Physically inspect any High/Medium optical Camera Lens candidates at close range with direct lighting.',
          ),
          pw.Bullet(
            text: 'Verify unknown Wi-Fi APs or BLE devices against legitimate household/venue equipment before drawing conclusions.',
          ),
          pw.Bullet(
            text: 'Inspect unpowered, wired, SD-card-only, or behind-glass surfaces manually because passive/offline hardware cannot be detected over RF.',
          ),
          pw.Bullet(
            text: 'No inspection outcome certifies a room as completely free of surveillance hardware.',
          ),
        ],
      ),
    );

    return doc.save();
  }

  Future<File> saveReportToLocalStorage({
    required ScanSessionRecord session,
    required Uint8List bytes,
  }) async {
    final dir = await _reportsDirectory();
    final filename = 'spysense_report_${session.id.substring(0, 8)}.pdf';
    final file = File(p.join(dir.path, filename));
    return file.writeAsBytes(bytes, flush: true);
  }

  Future<List<File>> listSavedReports() async {
    final dir = await _reportsDirectory();
    if (!dir.existsSync()) return const [];
    return dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
  }

  Future<Directory> _reportsDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDir.path, 'reports'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  List<String> _decodeStringList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList(growable: false);
      }
    } catch (_) {}
    return const [];
  }
}
