import 'dart:convert';
import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';
import 'package:uuid/uuid.dart';

/// Experimental research logging and local CSV / JSON dataset export.
class ResearchScreen extends ConsumerStatefulWidget {
  const ResearchScreen({super.key});

  @override
  ConsumerState<ResearchScreen> createState() => _ResearchScreenState();
}

class _ResearchScreenState extends ConsumerState<ResearchScreen> {
  final _experimentIdCtrl = TextEditingController(text: 'EXP-001');
  final _roomCtrl = TextEditingController(text: 'Lab Bench');
  final _distanceCtrl = TextEditingController(text: '1.0');
  final _angleCtrl = TextEditingController(text: '0');

  String _objectLabel = 'mini_pinhole_camera';
  String _groundTruth = 'mini_pinhole_camera';
  String _lighting = 'Indoor Ambient';
  bool _saving = false;
  String? _lastExportPath;

  static const List<String> _labels = [
    'smoke_detector_camera',
    'wall_clock_camera',
    'usb_charger_camera',
    'light_bulb_camera',
    'mini_pinhole_camera',
    'air_freshener_camera',
    'mirror_frame_camera',
    'pen_camera',
    'decorative_figurine_camera',
    'other_concealed_device',
    'normal_objects',
    'laptop_hidden_camera',
    'laptop_normal_webcam',
    'uncertain',
    'other',
  ];

  static const List<String> _lightingOptions = [
    'Indoor Ambient',
    'Low Light / Dark',
    'Direct Overhead',
    'Daylight Window',
  ];

  @override
  void dispose() {
    _experimentIdCtrl.dispose();
    _roomCtrl.dispose();
    _distanceCtrl.dispose();
    _angleCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveExperimentSample() async {
    setState(() => _saving = true);
    try {
      final db = ref.read(databaseProvider);
      final meta = await ref.read(deviceMetadataProvider.future);
      await db.insertExperimentLabel(
        ExperimentLabelRecord(
          id: const Uuid().v4(),
          experimentId: _experimentIdCtrl.text.trim().isEmpty
              ? 'EXP-001'
              : _experimentIdCtrl.text.trim(),
          objectLabel: _objectLabel,
          groundTruth: _groundTruth,
          room: _roomCtrl.text.trim().isEmpty
              ? 'Unspecified'
              : _roomCtrl.text.trim(),
          distanceMeters: double.tryParse(_distanceCtrl.text.trim()) ?? 1.0,
          angleDegrees: double.tryParse(_angleCtrl.text.trim()) ?? 0.0,
          lighting: _lighting,
          phoneModel: meta.phoneModel,
          androidVersion: meta.androidVersion,
          appVersion: meta.appVersion,
          capturedAt: DateTime.now(),
          featuresJson: jsonEncode(const <String, dynamic>{}),
          modelPredictionJson: jsonEncode(const <String, dynamic>{}),
        ),
      );
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Logged experimental sample locally.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _exportDataset({required bool asCsv}) async {
    final labels = await ref.read(databaseProvider).getExperimentLabels();
    if (labels.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No experiment records to export.')),
        );
      }
      return;
    }

    final appDir = await getApplicationDocumentsDirectory();
    final exportDir = Directory(p.join(appDir.path, 'research_exports'));
    if (!exportDir.existsSync()) exportDir.createSync(recursive: true);

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final ext = asCsv ? 'csv' : 'json';
    final file = File(p.join(exportDir.path, 'spysense_dataset_$stamp.$ext'));

    if (asCsv) {
      final buffer = StringBuffer()
        ..writeln(
          'id,experiment_id,object_label,ground_truth,room,distance_m,'
          'angle_deg,lighting,phone_model,android_version,app_version,captured_at',
        );
      for (final row in labels) {
        buffer.writeln(
          [
            row.id,
            row.experimentId,
            row.objectLabel,
            row.groundTruth,
            row.room,
            row.distanceMeters,
            row.angleDegrees,
            row.lighting,
            row.phoneModel,
            row.androidVersion,
            row.appVersion,
            row.capturedAt.toIso8601String(),
          ].map((v) => '"${v.toString().replaceAll('"', '""')}"').join(','),
        );
      }
      await file.writeAsString(buffer.toString());
    } else {
      final payload = labels
          .map(
            (r) => {
              'id': r.id,
              'experiment_id': r.experimentId,
              'object_label': r.objectLabel,
              'ground_truth': r.groundTruth,
              'room': r.room,
              'distance_meters': r.distanceMeters,
              'angle_degrees': r.angleDegrees,
              'lighting': r.lighting,
              'phone_model': r.phoneModel,
              'android_version': r.androidVersion,
              'app_version': r.appVersion,
              'captured_at': r.capturedAt.toIso8601String(),
              'features': jsonDecode(r.featuresJson),
              'model_prediction': jsonDecode(r.modelPredictionJson),
            },
          )
          .toList(growable: false);
      await file.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
    }

    setState(() => _lastExportPath = file.path);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'SpySense Research Dataset ($ext)',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Research Mode')),
      body: SafeArea(
        child: FutureBuilder<List<ExperimentLabelRecord>>(
          future: ref.read(databaseProvider).getExperimentLabels(),
          builder: (context, snap) {
            final records = snap.data ?? const [];
            final counts = <String, int>{};
            for (final r in records) {
              counts[r.groundTruth] = (counts[r.groundTruth] ?? 0) + 1;
            }

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                CyberCard(
                  gradient: SpySenseColors.heroGradient,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Log Controlled Sample', style: textTheme.titleLarge),
                      const SizedBox(height: 6),
                      Text(
                        'Record real experimental trials for calibration and '
                        'benchmarking. SpySense never invents experimental results.',
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _experimentIdCtrl,
                        decoration: const InputDecoration(labelText: 'Experiment ID'),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: _objectLabel,
                        decoration: const InputDecoration(labelText: 'Object Label'),
                        items: _labels
                            .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _objectLabel = v);
                        },
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: _groundTruth,
                        decoration: const InputDecoration(labelText: 'Ground Truth'),
                        items: _labels
                            .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _groundTruth = v);
                        },
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _roomCtrl,
                        decoration: const InputDecoration(labelText: 'Room / Test Bench'),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _distanceCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Distance (m)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _angleCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Angle (°)',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: _lighting,
                        decoration: const InputDecoration(labelText: 'Lighting'),
                        items: _lightingOptions
                            .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _lighting = v);
                        },
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _saving ? null : _saveExperimentSample,
                          icon: const Icon(Icons.add_chart_rounded),
                          label: const Text('Record Trial Sample'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (counts.isNotEmpty) ...[
                  CyberCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Recorded Ground-Truth Counts (${records.length})',
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 160,
                          child: BarChart(
                            BarChartData(
                              gridData: const FlGridData(show: false),
                              borderData: FlBorderData(show: false),
                              titlesData: FlTitlesData(
                                topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (val, _) {
                                      final keys = counts.keys.toList();
                                      final idx = val.toInt();
                                      if (idx < 0 || idx >= keys.length) {
                                        return const SizedBox.shrink();
                                      }
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          keys[idx].split('_').first,
                                          style: const TextStyle(fontSize: 10),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              barGroups: [
                                for (var i = 0; i < counts.length; i++)
                                  BarChartGroupData(
                                    x: i,
                                    barRods: [
                                      BarChartRodData(
                                        toY: counts.values
                                            .elementAt(i)
                                            .toDouble(),
                                        color: SpySenseColors.cyanHighlight,
                                        width: 18,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _exportDataset(asCsv: true),
                      icon: const Icon(Icons.table_chart_outlined, size: 18),
                      label: const Text('Export CSV'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _exportDataset(asCsv: false),
                      icon: const Icon(Icons.data_object_rounded, size: 18),
                      label: const Text('Export JSON'),
                    ),
                  ],
                ),
                if (_lastExportPath != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Last local export: $_lastExportPath',
                    style: textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  'Logged Samples (${records.length})',
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final r in records) ...[
                  CyberCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${r.experimentId} • ${r.groundTruth}',
                                style: textTheme.titleMedium,
                              ),
                              Text(
                                '${r.room} • ${r.distanceMeters}m @ ${r.angleDegrees}° • ${r.lighting}',
                                style: textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () async {
                            await ref
                                .read(databaseProvider)
                                .deleteExperimentLabel(r.id);
                            setState(() {});
                          },
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
