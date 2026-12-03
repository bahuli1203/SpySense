import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';

/// Generates, saves, lists, and deletes simple, layman-friendly SpySense PDF
/// room check reports (optionally including 1-2 reflection photos).
class PdfReportService {
  const PdfReportService();

  Future<Uint8List> buildReportBytes({
    required ScanSessionRecord session,
    required List<OpticalObservationRecord> optical,
    required List<DeviceObservationRecord> devices,
    required List<DetectionCandidateRecord> candidates,
    bool includePhotos = true,
  }) async {
    final doc = pw.Document();
    final modules = _decodeStringList(session.modulesExecutedJson);
    final wifiObs = devices.where((d) => d.sourceType == 'wifi').toList();
    final wifiDevices = devices
        .where(
          (d) =>
              d.sourceType == 'wifi_device' ||
              d.sourceType == 'mdns' ||
              d.sourceType == 'ssdp',
        )
        .toList();
    final bleObs = devices.where((d) => d.sourceType == 'ble').toList();

    final unfamiliarWifi = wifiObs.where((w) => !w.isKnown).toList();
    final videoWifiDevices = wifiDevices
        .where((d) => d.securityOrCategory.toLowerCase().contains('video'))
        .toList();
    final possibleTrackers = bleObs
        .where(
          (b) =>
              !b.isKnown &&
              (b.securityOrCategory.toLowerCase().contains('tracker') ||
                  b.securityOrCategory.toLowerCase().contains('camera')),
        )
        .toList();

    final probPct = (_computeSessionProbability(optical, devices) * 100).round();
    final verdict = probPct >= 50
        ? 'High Chance - Inspect the flagged spot closely in person.'
        : (probPct >= 25
            ? 'Worth Checking - A reflection or unfamiliar gadget stood out.'
            : 'Low Chance - Nothing strongly suspicious was found.');

    final photoEntries = <({String label, Uint8List bytes})>[];
    if (includePhotos) {
      final sortedOpt = List<OpticalObservationRecord>.from(optical)
        ..sort((a, b) => (b.topScore ?? 0.0).compareTo(a.topScore ?? 0.0));
      for (final o in sortedOpt) {
        if (photoEntries.length >= 2) break;
        final path = o.cropImagePath;
        if (path != null && path.isNotEmpty) {
          final f = File(path);
          if (f.existsSync()) {
            photoEntries.add((
              label: '${o.angleLabel} (${_friendlyClass(o.predictedClass)})',
              bytes: f.readAsBytesSync(),
            ));
          }
        }
      }
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Text(
            'SpySense - Room Safety Summary',
            style: pw.TextStyle(
              fontSize: 20,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.grey900,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Checked on ${session.startedAt.toLocal().toString().substring(0, 16)}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              border: pw.Border.all(color: PdfColors.grey400),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Overall Chance: $probPct%',
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: probPct >= 50
                        ? PdfColors.red800
                        : (probPct >= 25 ? PdfColors.amber800 : PdfColors.green800),
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(verdict, style: const pw.TextStyle(fontSize: 11)),
              ],
            ),
          ),
          if (photoEntries.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              'Reflection Photos (${photoEntries.length})',
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                for (final entry in photoEntries)
                  pw.Container(
                    margin: const pw.EdgeInsets.only(right: 12),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Image(
                          pw.MemoryImage(entry.bytes),
                          width: 110,
                          height: 110,
                          fit: pw.BoxFit.cover,
                        ),
                        pw.SizedBox(height: 4),
                        pw.SizedBox(
                          width: 110,
                          child: pw.Text(
                            entry.label,
                            style: const pw.TextStyle(
                              fontSize: 9,
                              color: PdfColors.grey800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          pw.SizedBox(height: 16),
          pw.Text(
            'What Was Checked',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.Bullet(
            text:
                'Steps completed: ${modules.isEmpty ? "Basic check" : modules.map(_friendlyModule).join(", ")}',
          ),
          pw.Bullet(
            text:
                'Room area covered: ${session.roomCoveragePercent.toStringAsFixed(0)}%',
          ),
          pw.Bullet(
            text:
                'Reflections checked: ${optical.length} spot(s)',
          ),
          pw.Bullet(
            text:
                'Wi-Fi networks nearby: ${wifiObs.length} total (${unfamiliarWifi.length} unfamiliar)',
          ),
          pw.Bullet(
            text:
                'Devices connected on your Wi-Fi: ${wifiDevices.length} found (${videoWifiDevices.length} with video/camera streaming cues)',
          ),
          pw.Bullet(
            text:
                'Bluetooth gadgets nearby: ${bleObs.length} total (${possibleTrackers.length} tracker or camera-like)',
          ),
          if (wifiDevices.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              'Devices Connected to Your Wi-Fi',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            for (final wd in wifiDevices.take(8))
              pw.Bullet(text: '${wd.displayName} - ${wd.securityOrCategory}'),
          ],
          if (unfamiliarWifi.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              'Unfamiliar Wi-Fi Networks Nearby',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            for (final w in unfamiliarWifi.take(6))
              pw.Bullet(text: w.displayName),
          ],
          if (bleObs.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              'Nearby Bluetooth Gadgets',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            for (final b in bleObs.take(8))
              pw.Bullet(
                text: '${b.displayName} - ${b.securityOrCategory}${b.isKnown ? " (Trusted)" : ""}',
              ),
          ],
          pw.SizedBox(height: 12),
          pw.Text(
            'About Recording & Video Data',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'SpySense checks whether devices on your Wi-Fi advertise video-streaming services or camera ports, and whether nearby Bluetooth gadgets advertise audio, camera, or tracker features. Because Android cannot read or decrypt another device\'s private wireless traffic, SpySense cannot confirm whether a device is actively recording.',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800),
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Text(
              'Note: ${AppConstants.privacyDisclaimer}',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }

  double _computeSessionProbability(
    List<OpticalObservationRecord> optical,
    List<DeviceObservationRecord> devices,
  ) {
    var peak = 0.0;
    for (final o in optical) {
      double cam = 0.0;
      try {
        final decoded = jsonDecode(o.classScoresJson) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          if (ReflectionClass.fromRawLabel(entry.key).isCameraLike) {
            cam += (entry.value as num?)?.toDouble() ?? 0.0;
          }
        }
        cam = cam.clamp(0.0, 1.0);
      } catch (_) {}
      if (o.predictedClass != null &&
          ReflectionClass.fromRawLabel(o.predictedClass!).isCameraLike &&
          o.topScore != null) {
        cam = math.max(cam, o.topScore!);
      }
      if (cam > peak) peak = cam;
    }
    final hasTracker = devices.any(
      (d) =>
          !d.isKnown &&
          d.sourceType == 'ble' &&
          d.securityOrCategory.toLowerCase().contains('tracker'),
    );
    if (hasTracker) {
      peak = math.max(peak, 0.35);
    }
    return peak.clamp(0.0, 1.0);
  }

  String _friendlyModule(String raw) {
    switch (raw) {
      case 'room_sweep':
        return 'Room Sweep';
      case 'optical':
        return 'Close-Up Lens Check';
      case 'wifi':
        return 'Wi-Fi Check';
      case 'ble':
        return 'Bluetooth Check';
      default:
        return raw;
    }
  }

  String _friendlyClass(String? raw) {
    if (raw == null || raw.isEmpty) return 'Reflection';
    final cls = ReflectionClass.fromRawLabel(raw);
    return cls == ReflectionClass.uncertain && raw != 'uncertain' && raw != 'UNCERTAIN'
        ? raw
        : cls.shortLabel;
  }

  Future<File> saveReportToLocalStorage({
    required ScanSessionRecord session,
    required Uint8List bytes,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final reportsDir = Directory(p.join(dir.path, 'reports'));
    if (!reportsDir.existsSync()) {
      reportsDir.createSync(recursive: true);
    }
    final file = File(
      p.join(reportsDir.path, 'spysense_report_${session.id.substring(0, 8)}.pdf'),
    );
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<List<File>> listSavedReports() async {
    final dir = await getApplicationDocumentsDirectory();
    final reportsDir = Directory(p.join(dir.path, 'reports'));
    if (!reportsDir.existsSync()) {
      return const [];
    }
    final files = reportsDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }

  List<String> _decodeStringList(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is List<dynamic>) {
        return decoded.map((e) => e.toString()).toList(growable: false);
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }
}
