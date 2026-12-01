import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:spy_sense/features/bluetooth/presentation/ble_screen.dart';
import 'package:spy_sense/features/capabilities/presentation/capability_screen.dart';
import 'package:spy_sense/features/dashboard/data/dashboard_modules.dart';
import 'package:spy_sense/features/dashboard/presentation/dashboard_screen.dart';
import 'package:spy_sense/features/fusion/presentation/inspection_session_screen.dart';
import 'package:spy_sense/features/known_devices/presentation/known_devices_screen.dart';
import 'package:spy_sense/features/onboarding/presentation/onboarding_screen.dart';
import 'package:spy_sense/features/onboarding/presentation/splash_screen.dart';
import 'package:spy_sense/features/optical/presentation/optical_screen.dart';
import 'package:spy_sense/features/reports/presentation/reports_screen.dart';
import 'package:spy_sense/features/research/presentation/research_screen.dart';
import 'package:spy_sense/features/room_sweep/presentation/room_sweep_screen.dart';
import 'package:spy_sense/features/settings/presentation/settings_screen.dart';
import 'package:spy_sense/features/wifi/presentation/wifi_screen.dart';

/// Provides the application's GoRouter instance connecting all live modules.
final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: SpySenseRoutes.splash,
    routes: [
      GoRoute(
        path: SpySenseRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.dashboard,
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.capabilities,
        builder: (context, state) => const CapabilityScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.newInspection,
        builder: (context, state) => const InspectionSessionScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.optical,
        builder: (context, state) => const OpticalScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.wifi,
        builder: (context, state) => const WifiScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.bluetooth,
        builder: (context, state) => const BleScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.roomSweep,
        builder: (context, state) => const RoomSweepScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.knownDevices,
        builder: (context, state) => const KnownDevicesScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.reports,
        builder: (context, state) => const ReportsScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.history,
        builder: (context, state) => const ReportsScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.research,
        builder: (context, state) => const ResearchScreen(),
      ),
      GoRoute(
        path: SpySenseRoutes.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
    ],
  );
});
