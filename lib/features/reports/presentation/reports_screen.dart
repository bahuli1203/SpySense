import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/reports/data/pdf_report_service.dart';
import 'package:spy_sense/shared/widgets/cyber_card.dart';

/// Inspection history, PDF report generation, preview, share, and deletion.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  final PdfReportService _pdfService = const PdfReportService();
  List<File> _savedPdfs = const [];
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    _refreshSavedPdfs();
  }

  Future<void> _refreshSavedPdfs() async {
    try {
      final files = await _pdfService.listSavedReports();
      if (mounted) setState(() => _savedPdfs = files);
    } catch (_) {}
  }

  Future<void> _generateAndPreview(ScanSessionRecord session) async {
    setState(() => _generating = true);
    try {
      final db = ref.read(databaseProvider);
      final optical = await db.getOpticalObservations(session.id);
      final devices = await db.getDeviceObservations(session.id);
      final candidates = await db.getDetectionCandidates(session.id);

      final bytes = await _pdfService.buildReportBytes(
        session: session,
        optical: optical,
        devices: devices,
        candidates: candidates,
      );
      await _pdfService.saveReportToLocalStorage(session: session, bytes: bytes);
      await _refreshSavedPdfs();

      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (ctx) => Scaffold(
            appBar: AppBar(title: const Text('Report Preview')),
            body: PdfPreview(
              build: (_) async => bytes,
              pdfFileName: 'spysense_report_${session.id.substring(0, 8)}.pdf',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _sharePdf(File file) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'SpySense Inspection Report',
      ),
    );
  }

  Future<void> _deletePdf(File file) async {
    if (file.existsSync()) {
      await file.delete();
    }
    await _refreshSavedPdfs();
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(scanSessionsProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Reports & Inspection History')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CyberCard(
              borderColor: SpySenseColors.statusWarning.withValues(alpha: 0.35),
              child: Text(
                AppConstants.privacyDisclaimer,
                style: textTheme.bodySmall?.copyWith(
                  color: SpySenseColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Saved PDF Files (${_savedPdfs.length})',
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (_savedPdfs.isEmpty)
              const CyberCard(
                child: Text(
                  'No PDF reports exported yet. Generate one from any inspection session below.',
                ),
              )
            else
              for (final file in _savedPdfs) ...[
                CyberCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.picture_as_pdf_outlined,
                        color: SpySenseColors.statusWarning,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          p.basename(file.path),
                          style: textTheme.titleMedium?.copyWith(fontSize: 14),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Share PDF',
                        onPressed: () => _sharePdf(file),
                        icon: const Icon(Icons.share_outlined),
                      ),
                      IconButton(
                        tooltip: 'Delete PDF',
                        onPressed: () => _deletePdf(file),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            const SizedBox(height: 16),
            Text('Inspection History', style: textTheme.titleMedium),
            const SizedBox(height: 8),
            sessionsAsync.when(
              data: (sessions) {
                if (sessions.isEmpty) {
                  return const CyberCard(
                    child: Text(
                      'No local inspection sessions recorded yet.',
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final s in sessions) ...[
                      CyberCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Session ${s.startedAt.toLocal().toString().substring(0, 16)}',
                                    style: textTheme.titleMedium,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Delete Session',
                                  onPressed: () => ref
                                      .read(databaseProvider)
                                      .deleteScanSession(s.id),
                                  icon: const Icon(Icons.delete_outline_rounded),
                                ),
                              ],
                            ),
                            Text(
                              '${s.phoneModel} • ${s.androidVersion} • Coverage ${s.roomCoveragePercent.toStringAsFixed(0)}%',
                              style: textTheme.bodySmall,
                            ),
                            const SizedBox(height: 4),
                            Text(s.summaryNotes, style: textTheme.bodySmall),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              onPressed: _generating
                                  ? null
                                  : () => _generateAndPreview(s),
                              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                              label: Text(
                                _generating ? 'Generating...' : 'Generate & Preview PDF',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('Failed to load history: $e'),
            ),
          ],
        ),
      ),
    );
  }
}
