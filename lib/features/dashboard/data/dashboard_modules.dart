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
      id: 'room_sweep',
      title: 'Room Sweep',
      subtitle: 'Auto-scan every corner with probability scores',
      route: SpySenseRoutes.roomSweep,
      icon: Icons.threesixty_rounded,
      accentColor: SpySenseColors.statusSuccess,
      phaseLabel: 'Auto Scan',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Automatic camera + flashlight detection as you pan around',
        'Scores all 12 room areas by hidden-camera likelihood',
        'Smart glare filtering for TVs, mirrors, and glass',
      ],
      honestLimitations:
          'Phone motion sensors help map room areas, though they do not measure exact distance.',
    ),
    InspectionModule(
      id: 'optical',
      title: 'Lens Finder',
      subtitle: 'Check a specific spot closely with your flashlight',
      route: SpySenseRoutes.optical,
      icon: Icons.camera_alt_outlined,
      accentColor: SpySenseColors.cyanHighlight,
      phaseLabel: 'Camera',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Live camera preview with flashlight toggle',
        'Smart brightness & glare normalization',
        'Shows probability scores for lenses, glass, lights, and metal',
      ],
      honestLimitations:
          'Mirrors, screws, indicator lights, and glossy metal can also reflect light. Always look closely at any flagged spot.',
    ),
    InspectionModule(
      id: 'wifi',
      title: 'Wi-Fi Check',
      subtitle: 'See nearby networks and connected devices',
      route: SpySenseRoutes.wifi,
      icon: Icons.wifi_tethering_rounded,
      accentColor: SpySenseColors.electricBlue,
      phaseLabel: 'Network',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'List nearby Wi-Fi networks and signal strength',
        'Save your trusted networks for quick comparison',
        'Check smart devices on your current Wi-Fi with permission',
      ],
      honestLimitations:
          'Android requires Location to be turned on to scan nearby Wi-Fi networks.',
    ),
    InspectionModule(
      id: 'bluetooth',
      title: 'Bluetooth Check',
      subtitle: 'Find nearby trackers and wireless gadgets',
      route: SpySenseRoutes.bluetooth,
      icon: Icons.bluetooth_searching_rounded,
      accentColor: SpySenseColors.violetSoft,
      phaseLabel: 'Nearby',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Find nearby active Bluetooth trackers, audio, and wearables',
        'Simple distance hints (Very Close, Nearby, Far Away)',
        'Save your own gadgets as Trusted',
      ],
      honestLimitations:
          'Only gadgets actively broadcasting Bluetooth signals can be seen.',
    ),
  ];

  static const List<InspectionModule> managementModules = [
    InspectionModule(
      id: 'known_devices',
      title: 'Trusted Devices',
      subtitle: 'Save your own phones, routers & gadgets',
      route: SpySenseRoutes.knownDevices,
      icon: Icons.devices_other_rounded,
      accentColor: SpySenseColors.statusNeutral,
      phaseLabel: 'Saved',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Create room or travel profiles',
        'Save trusted Wi-Fi and Bluetooth devices',
        'Spot unfamiliar devices faster',
      ],
      honestLimitations:
          'Some modern devices change their privacy ID periodically.',
    ),
    InspectionModule(
      id: 'reports',
      title: 'Past Checks',
      subtitle: 'Saved summaries & printable reports',
      route: SpySenseRoutes.reports,
      icon: Icons.description_outlined,
      accentColor: SpySenseColors.statusWarning,
      phaseLabel: 'History',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'View past room check history',
        'Create and share a PDF summary',
        'Delete saved reports anytime',
      ],
      honestLimitations:
          'Reports record what was checked during the scan and do not guarantee a room is 100% clear.',
    ),
    InspectionModule(
      id: 'research',
      title: 'Test Lab',
      subtitle: 'Save labeled samples & export data',
      route: SpySenseRoutes.research,
      icon: Icons.science_outlined,
      accentColor: SpySenseColors.violetAccent,
      phaseLabel: 'Optional',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Record test samples for accuracy checks',
        'Export local data if needed',
      ],
      honestLimitations:
          'Intended for testing and validation.',
    ),
    InspectionModule(
      id: 'settings',
      title: 'Settings',
      subtitle: 'Permissions & clear saved data',
      route: SpySenseRoutes.settings,
      icon: Icons.tune_rounded,
      accentColor: SpySenseColors.textSecondary,
      phaseLabel: 'Privacy',
      readiness: ModuleReadiness.ready,
      plannedCapabilities: [
        'Check phone sensor & permission status',
        'Delete all saved data in one tap',
      ],
      honestLimitations:
          'Everything is stored only on your phone — deleting data is permanent.',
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
