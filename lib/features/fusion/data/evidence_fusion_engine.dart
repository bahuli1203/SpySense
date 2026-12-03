import 'dart:convert';

import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/ml/reflection_model_types.dart';
import 'package:uuid/uuid.dart';

/// Uncalibrated attention tier assigned to grouped observations.
enum AttentionLevel {
  low('low', 'Low attention'),
  medium('medium', 'Medium attention'),
  high('high', 'High attention');

  const AttentionLevel(this.wireValue, this.displayLabel);

  final String wireValue;
  final String displayLabel;
}

/// Canonical normalized observation across optical, Wi-Fi, mDNS/SSDP, and BLE.
class NormalizedObservation {
  const NormalizedObservation({
    required this.sourceType,
    required this.dedupeKey,
    required this.title,
    required this.summary,
    required this.isKnown,
    required this.signalStrengthHint,
    required this.rawCategories,
    this.predictedOpticalClass,
    this.uncalibratedModelScore,
  });

  final String sourceType; // 'optical' | 'wifi' | 'mdns' | 'ssdp' | 'ble'
  final String dedupeKey;
  final String title;
  final String summary;
  final bool isKnown;
  final double signalStrengthHint; // 0..1 normalized cue strength, not accuracy
  final List<String> rawCategories;
  final ReflectionClass? predictedOpticalClass;
  final double? uncalibratedModelScore;
}

/// Group of correlated observations collapsed to prevent double-counting.
class AssociatedEvidenceGroup {
  const AssociatedEvidenceGroup({
    required this.groupKey,
    required this.primarySource,
    required this.observations,
  });

  final String groupKey;
  final String primarySource;
  final List<NormalizedObservation> observations;
}

/// Final evaluated candidate presented to the user and saved to Drift.
class EvaluatedCandidate {
  const EvaluatedCandidate({
    required this.id,
    required this.candidateType,
    required this.attentionLevel,
    required this.title,
    required this.explanation,
    required this.supportingEvidence,
    required this.uncertaintyNotes,
    this.isCalibrated = false,
  });

  final String id;
  final String candidateType;
  final AttentionLevel attentionLevel;
  final String title;
  final String explanation;
  final List<String> supportingEvidence;
  final String uncertaintyNotes;
  final bool isCalibrated;
}

/// Converts heterogeneous database/module observations into normalized records.
class ObservationNormalizer {
  const ObservationNormalizer();

  List<NormalizedObservation> normalize({
    required List<OpticalObservationRecord> optical,
    required List<DeviceObservationRecord> devices,
  }) {
    final out = <NormalizedObservation>[];

    for (final opt in optical) {
      ReflectionClass? predicted;
      if (opt.predictedClass != null && opt.predictedClass!.isNotEmpty) {
        try {
          predicted = ReflectionClass.fromRawLabel(opt.predictedClass!);
        } catch (_) {
          predicted = null;
        }
      }

      final classText = predicted?.shortLabel ?? 'Unclassified Reflection';
      final scoreVal = (opt.topScore ?? 0.0).clamp(0.0, 1.0);
      out.add(
        NormalizedObservation(
          sourceType: 'optical',
          dedupeKey: 'opt:${opt.angleLabel}:${predicted?.rawLabel ?? "unclassified"}',
          title: '$classText (${opt.angleLabel})',
          summary:
              'Glint area=${opt.glintArea.toStringAsFixed(1)}, '
              'circ=${opt.glintCircularity.toStringAsFixed(2)}, '
              'persistence=${opt.persistence.toStringAsFixed(2)}',
          isKnown: false,
          signalStrengthHint: scoreVal,
          rawCategories: [predicted?.rawLabel ?? 'unclassified'],
          predictedOpticalClass: predicted,
          uncalibratedModelScore: opt.topScore,
        ),
      );
    }

    for (final dev in devices) {
      final normId = dev.identifier.trim().toLowerCase();
      final rssiNorm = dev.rssi == null
          ? 0.25
          : ((dev.rssi! + 100).clamp(0, 70) / 70.0);
      out.add(
        NormalizedObservation(
          sourceType: dev.sourceType,
          dedupeKey: 'dev:${dev.sourceType}:$normId',
          title: dev.displayName.isEmpty ? 'Unknown Device' : dev.displayName,
          summary:
              'ID=${dev.identifier}'
              '${dev.rssi != null ? ", RSSI=${dev.rssi} dBm" : ""}'
              ', Tag=${dev.securityOrCategory}',
          isKnown: dev.isKnown,
          signalStrengthHint: rssiNorm,
          rawCategories: [dev.securityOrCategory],
        ),
      );
    }

    return out;
  }
}

/// Deduplicates and associates correlated observations so repeated captures
/// of the same entity or angle do not inflate attention levels.
class EvidenceAssociator {
  const EvidenceAssociator();

  List<AssociatedEvidenceGroup> associate(
    List<NormalizedObservation> normalized,
  ) {
    final grouped = <String, List<NormalizedObservation>>{};
    for (final obs in normalized) {
      grouped.putIfAbsent(obs.dedupeKey, () => []).add(obs);
    }

    return grouped.entries.map((entry) {
      return AssociatedEvidenceGroup(
        groupKey: entry.key,
        primarySource: entry.value.first.sourceType,
        observations: entry.value,
      );
    }).toList(growable: false);
  }
}

/// Evaluates grouped evidence into Low / Medium / High attention without
/// double-counting or fabricating calibrated probabilities.
class EvidenceEvaluator {
  const EvidenceEvaluator();

  AttentionLevel evaluateGroup(AssociatedEvidenceGroup group) {
    final representative = group.observations.first;

    if (group.primarySource == 'optical') {
      final cls = representative.predictedOpticalClass;
      // Pick strongest single observation rather than summing correlated frames.
      final maxScore = group.observations
          .map((o) => o.uncalibratedModelScore ?? 0.0)
          .fold<double>(0.0, (a, b) => a > b ? a : b);

      if (cls != null && cls.isCameraLike) {
        return maxScore >= 0.65 ? AttentionLevel.high : AttentionLevel.medium;
      }
      if (cls == ReflectionClass.uncertain) {
        return AttentionLevel.medium;
      }
      return AttentionLevel.low;
    }

    if (representative.isKnown) {
      return AttentionLevel.low;
    }

    final catLower = representative.rawCategories.join(' ').toLowerCase();
    if (group.primarySource == 'ble' && catLower.contains('tracker-like')) {
      return AttentionLevel.medium;
    }

    if ((group.primarySource == 'mdns' || group.primarySource == 'ssdp') &&
        (representative.title.toLowerCase().contains('rtsp') ||
            representative.title.toLowerCase().contains('camera'))) {
      return AttentionLevel.medium;
    }

    return AttentionLevel.low;
  }
}

/// Estimates explicit uncertainty notes reflecting sensor & model limits.
class UncertaintyEstimator {
  const UncertaintyEstimator();

  String estimate({
    required AssociatedEvidenceGroup group,
    required double roomCoveragePercent,
  }) {
    final parts = <String>[
      'Uncalibrated assessment (no controlled accuracy calibration applied yet).',
    ];

    if (group.observations.length > 1) {
      parts.add(
        '${group.observations.length} correlated repeats collapsed into 1 unique candidate to avoid double-counting.',
      );
    }

    if (group.primarySource == 'optical') {
      parts.add(
        'Optical reflections from screws, mirrors, glass beads, and LEDs can resemble lens glints.',
      );
    } else if (group.primarySource == 'ble' || group.primarySource == 'wifi') {
      parts.add(
        'MAC address randomization can make known devices appear new; RSSI cannot determine exact physical distance.',
      );
    }

    if (roomCoveragePercent < 75.0) {
      parts.add(
        'Room sweep coverage is ${roomCoveragePercent.toStringAsFixed(0)}%; unvisited sectors may contain unobserved items.',
      );
    }

    return parts.join(' ');
  }
}

/// Orchestrates normalization, association, evaluation, and uncertainty output.
class DetectionCandidateManager {
  const DetectionCandidateManager({
    this.normalizer = const ObservationNormalizer(),
    this.associator = const EvidenceAssociator(),
    this.evaluator = const EvidenceEvaluator(),
    this.uncertaintyEstimator = const UncertaintyEstimator(),
  });

  final ObservationNormalizer normalizer;
  final EvidenceAssociator associator;
  final EvidenceEvaluator evaluator;
  final UncertaintyEstimator uncertaintyEstimator;

  List<EvaluatedCandidate> fuse({
    required List<OpticalObservationRecord> optical,
    required List<DeviceObservationRecord> devices,
    required double roomCoveragePercent,
  }) {
    final normalized = normalizer.normalize(optical: optical, devices: devices);
    final groups = associator.associate(normalized);

    final candidates = <EvaluatedCandidate>[];
    for (final group in groups) {
      final rep = group.observations.first;
      final level = evaluator.evaluateGroup(group);
      final uncertainty = uncertaintyEstimator.estimate(
        group: group,
        roomCoveragePercent: roomCoveragePercent,
      );

      final evidence = group.observations
          .take(3)
          .map((o) => '[${o.sourceType.toUpperCase()}] ${o.summary}')
          .toList(growable: false);

      final explanation = _buildExplanation(group, level);

      candidates.add(
        EvaluatedCandidate(
          id: const Uuid().v4(),
          candidateType: group.primarySource,
          attentionLevel: level,
          title: rep.title,
          explanation: explanation,
          supportingEvidence: evidence,
          uncertaintyNotes: uncertainty,
          isCalibrated: false,
        ),
      );
    }

    candidates.sort(
      (a, b) => b.attentionLevel.index.compareTo(a.attentionLevel.index),
    );
    return candidates;
  }

  String _buildExplanation(
    AssociatedEvidenceGroup group,
    AttentionLevel level,
  ) {
    final rep = group.observations.first;
    if (group.primarySource == 'optical') {
      final cls = rep.predictedOpticalClass;
      if (cls != null && cls.isCameraLike) {
        return 'Optical classifier predicted ${cls.shortLabel} (requires further manual visual inspection).';
      }
      if (cls != null) {
        return 'Optical classifier predicted ${cls.guidanceLabel}.';
      }
      return 'Extracted optical reflection without ML classification.';
    }

    if (rep.isKnown) {
      return 'Matched saved Known Device baseline (${group.primarySource.toUpperCase()}).';
    }

    if (level == AttentionLevel.medium) {
      return 'Unmatched ${group.primarySource.toUpperCase()} observation with notable service/advertisement cue (${rep.rawCategories.join(", ")}).';
    }

    return 'Unmatched ${group.primarySource.toUpperCase()} observation; unknown devices are kept labeled Unknown and are not assumed to be threats.';
  }

  List<DetectionCandidateRecord> toDatabaseRecords({
    required String sessionId,
    required List<EvaluatedCandidate> candidates,
  }) {
    final now = DateTime.now();
    return candidates
        .map(
          (c) => DetectionCandidateRecord(
            id: c.id,
            sessionId: sessionId,
            candidateType: c.candidateType,
            attentionLevel: c.attentionLevel.wireValue,
            title: c.title,
            explanation: c.explanation,
            supportingEvidenceJson: jsonEncode(c.supportingEvidence),
            uncertaintyNotes: c.uncertaintyNotes,
            isCalibrated: c.isCalibrated,
            createdAt: now,
          ),
        )
        .toList(growable: false);
  }
}
