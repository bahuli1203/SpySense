import 'package:flutter/material.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';
import 'package:spy_sense/core/models/inspection_module.dart';

/// Route paths used throughout SpySense navigation.
class SpySenseRoutes {
  SpySenseRoutes._();

  static const String splash = '/';
  static const String dashboard = '/dashboard';
  static const String onboarding = '/onboarding';
  static const String capabilities = '/capabilities';
  static const String newInspection = '/inspection/new';
  static const String optical = '/optical';
  static const String wifi = '/wifi';
  static const String bluetooth = '/bluetooth';
  static const String roomSweep = '/room-sweep';
  static const String fusion = '/fusion';
  static const String knownDevices = '/known-devices';
  static const String reports = '/reports';
  static const String history = '/history';
  static const String research = '/research';
  static const String settings = '/settings';
}

/// Central catalog of SpySense modules displayed on the dashboard.
class DashboardModules {
  DashboardModules._();

  static const List<InspectionModule> scanModules = [
    InspectionModule(
      id: 'optical',
      title: 'Optical Scan',
      subtitle: 'Camera, torch & ML reflection classifier',
      route: SpySenseRoutes.optical,
      icon: Icons.camera_alt_outlined,
      accentColor: SpySenseColors.cyanHighlight,
      phaseLabel: 'CV + ML',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Live camera preview with flashlight toggle',
        'Multi-frame capture & image quality check',
        'Dart-based 8-feature extraction & best_model.joblib classification',
        'Guided multi-angle inspection prompts',
      ],
      honestLimitations:
          'Not every bright reflection is a camera lens (mirrors, screws, LEDs, '
          'and polished metal also reflect light). Manual exposure and torch '
          'timing depend on Flutter camera plugin and device support.',
    ),
    InspectionModule(
      id: 'wifi',
      title: 'Wi-Fi Scanner',
      subtitle: 'Access points, network info & authorised discovery',
      route: SpySenseRoutes.wifi,
      icon: Icons.wifi_tethering_rounded,
      accentColor: SpySenseColors.electricBlue,
      phaseLabel: 'AP + LAN',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Nearby access-point listing (SSID, BSSID, RSSI, frequency, security)',
        'Connected network overview & baseline comparison',
        'Authorised local discovery (mDNS / DNS-SD / SSDP) with consent',
      ],
      honestLimitations:
          'Android OS throttles Wi-Fi scans and restricts access-point details '
          'without location/nearby Wi-Fi permissions. Packet sniffing, monitor '
          'mode, and unauthorised scanning are intentionally not supported.',
    ),
    InspectionModule(
      id: 'bluetooth',
      title: 'Bluetooth Scanner',
      subtitle: 'BLE advertising devices & evidence-based cues',
      route: SpySenseRoutes.bluetooth,
      icon: Icons.bluetooth_searching_rounded,
      accentColor: SpySenseColors.violetSoft,
      phaseLabel: 'BLE',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'BLE scan for advertising names, RSSI, service UUIDs, and manufacturer data',
        'Evidence-backed tags (Audio candidate, Wearable, Tracker-like, Unknown)',
        'Baseline comparison with unknown-device preservation',
      ],
      honestLimitations:
          'Only actively advertising BLE devices can be observed. Exact physical '
          'distance cannot be inferred from RSSI alone.',
    ),
    InspectionModule(
      id: 'room_sweep',
      title: 'Room Sweep',
      subtitle: 'Motion-guided directional coverage tracking',
      route: SpySenseRoutes.roomSweep,
      icon: Icons.threesixty_rounded,
      accentColor: SpySenseColors.statusSuccess,
      phaseLabel: '12 Sectors',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Accelerometer, gyroscope, and magnetometer tracking via sensors_plus',
        'Viewing sphere divided into directional inspection sectors',
        'Live coverage progress and manual candidate direction markers',
      ],
      honestLimitations:
          'Device orientation sensors drift over time and cannot determine '
          'exact room coordinates or distances on their own.',
    ),
  ];

  static const List<InspectionModule> managementModules = [
    InspectionModule(
      id: 'known_devices',
      title: 'Known Devices',
      subtitle: 'Location profiles & scan baselines',
      route: SpySenseRoutes.knownDevices,
      icon: Icons.devices_other_rounded,
      accentColor: SpySenseColors.statusNeutral,
      phaseLabel: 'Baselines',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Create and delete location profiles',
        'Save baselines and mark trusted devices with notes',
        'Highlight newly observed devices without assuming threats',
      ],
      honestLimitations:
          'Randomized MAC addresses in modern phones and IoT devices can make '
          'an already-known device appear as a new observation.',
    ),
    InspectionModule(
      id: 'reports',
      title: 'Previous Reports',
      subtitle: 'Local PDF reports & inspection history',
      route: SpySenseRoutes.reports,
      icon: Icons.description_outlined,
      accentColor: SpySenseColors.statusWarning,
      phaseLabel: 'PDF + DB',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'On-device SQLite/Drift inspection history',
        'PDF generation with attention levels, uncertainty, and coverage',
        'Local preview, share, and deletion',
      ],
      honestLimitations:
          'Reports document observed signals and manual checks only and never '
          'certify a room as completely safe.',
    ),
    InspectionModule(
      id: 'research',
      title: 'Research Mode',
      subtitle: 'Labelled datasets & CSV / JSON export',
      route: SpySenseRoutes.research,
      icon: Icons.science_outlined,
      accentColor: SpySenseColors.violetAccent,
      phaseLabel: 'CSV/JSON',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Structured capture metadata (angle, lighting, distance, object label)',
        'Local CSV and JSON dataset export for experimental validation',
        'Device & Android version metadata logging',
      ],
      honestLimitations:
          'Confidence remains uncalibrated until controlled experimental '
          'validation datasets are collected and analyzed.',
    ),
    InspectionModule(
      id: 'settings',
      title: 'Settings',
      subtitle: 'Consent, capabilities & local data wipe',
      route: SpySenseRoutes.settings,
      icon: Icons.tune_rounded,
      accentColor: SpySenseColors.textSecondary,
      phaseLabel: 'Privacy',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Device capability & permission diagnostics',
        'Authorised local-network discovery consent controls',
        'One-tap delete-all-local-data control',
      ],
      honestLimitations:
          'No cloud sync or remote backup exists; deleting local data is '
          'permanent.',
    ),
  ];

  static const InspectionModule newInspectionModule = InspectionModule(
    id: 'new_inspection',
    title: 'Start New Inspection',
    subtitle: 'Guided multi-module privacy inspection workflow',
    route: SpySenseRoutes.newInspection,
    icon: Icons.radar_rounded,
    accentColor: SpySenseColors.cyanHighlight,
    phaseLabel: 'Phase 1–6',
    readiness: ModuleReadiness.pendingImplementation,
    plannedCapabilities: [
      'Pre-flight hardware & permission check',
      'Guided Room Sweep, Optical, Wi-Fi, and BLE checks',
      'Evidence Fusion summary with uncalibrated attention levels',
    ],
    honestLimitations:
        'Individual scanning engines are scheduled for Phases 2–6. In Phase 0, '
        'this screen serves as a preview of the guided inspection pipeline.',
  );

  static const InspectionModule capabilitiesModule = InspectionModule(
    id: 'capabilities',
    title: 'Device Capabilities',
    subtitle: 'Real-time hardware, sensor & permission verification',
    route: SpySenseRoutes.capabilities,
    icon: Icons.verified_user_outlined,
    accentColor: SpySenseColors.electricBlue,
    phaseLabel: 'Phase 1',
    readiness: ModuleReadiness.requiresCapabilityCheck,
    plannedCapabilities: [
      'Check camera and flashlight availability via Flutter packages',
      'Verify Wi-Fi scan, BLE adapter, and motion sensor availability',
      'Inspect runtime permission states without assuming availability',
    ],
    honestLimitations:
        'Hardware capability checks will be wired to live Flutter plugins in '
        'Phase 1 once permission_handler, camera, wifi_scan, flutter_blue_plus, '
        'and sensors_plus are added.',
  );

  static const InspectionModule onboardingModule = InspectionModule(
    id: 'onboarding',
    title: 'How SpySense Works',
    subtitle: 'Methodology, privacy guarantees & technical limits',
    route: SpySenseRoutes.onboarding,
    icon: Icons.info_outline_rounded,
    accentColor: SpySenseColors.cyanHighlight,
    phaseLabel: 'Phase 1',
    readiness: ModuleReadiness.pendingImplementation,
    plannedCapabilities: [
      'Overview of Optical, Wi-Fi, BLE, and Room Sweep modules',
      'Clear explanation of privacy guarantees (100% local)',
      'Honest summary of offline and passive-device limitations',
    ],
    honestLimitations:
        'Full multi-step interactive onboarding flow will be implemented in '
        'Phase 1.',
  );
}
