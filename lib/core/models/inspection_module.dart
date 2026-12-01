import 'package:flutter/material.dart';

/// Availability status for an inspection or utility module.
enum ModuleReadiness {
  ready,
  pendingImplementation,
  requiresCapabilityCheck,
}

/// Metadata describing a SpySense dashboard module and its navigation target.
class InspectionModule {
  const InspectionModule({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.route,
    required this.icon,
    required this.accentColor,
    required this.phaseLabel,
    required this.readiness,
    required this.plannedCapabilities,
    required this.honestLimitations,
  });

  final String id;
  final String title;
  final String subtitle;
  final String route;
  final IconData icon;
  final Color accentColor;
  final String phaseLabel;
  final ModuleReadiness readiness;
  final List<String> plannedCapabilities;
  final String honestLimitations;
}
