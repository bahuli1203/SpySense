import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spy_sense/app/app.dart';
import 'package:spy_sense/core/constants/app_constants.dart';
import 'package:spy_sense/core/database/spy_sense_database.dart';
import 'package:spy_sense/core/providers/app_providers.dart';
import 'package:spy_sense/features/dashboard/presentation/dashboard_screen.dart';
import 'package:spy_sense/features/fusion/presentation/inspection_session_screen.dart';
import 'package:spy_sense/features/onboarding/presentation/splash_screen.dart';

void main() {
  Widget buildTestApp() {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWith((ref) {
          final db = SpySenseDatabase(NativeDatabase.memory());
          ref.onDispose(db.close);
          return db;
        }),
      ],
      child: const SpySenseApp(),
    );
  }

  testWidgets('SplashScreen displays SpySense branding and tagline', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SplashScreen(autoNavigateDelay: null),
      ),
    );

    expect(find.text(AppConstants.appName), findsOneWidget);
    expect(find.text(AppConstants.tagline), findsOneWidget);
    expect(find.text('100% On-Device'), findsOneWidget);
    expect(find.text('Enter Dashboard'), findsOneWidget);
  });

  testWidgets('SpySenseApp transitions to clean Dashboard and opens 4-Step Room Check', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(buildTestApp());

    expect(find.byType(SplashScreen), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pumpAndSettle();

    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.text('Check This Room'), findsOneWidget);
    expect(find.text('Start 4-Step Room Check'), findsOneWidget);
    expect(find.text('Room Sweep'), findsOneWidget);
    expect(find.text('Close-Up Lens Check'), findsOneWidget);
    expect(find.text('Wi-Fi Check'), findsOneWidget);
    expect(find.text('Bluetooth Check'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text(AppConstants.privacyDisclaimer),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Past Reports'), findsOneWidget);
    expect(find.text('Trusted Devices'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Start 4-Step Room Check'),
      -250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Start 4-Step Room Check'));
    await tester.pumpAndSettle();

    expect(find.byType(InspectionSessionScreen), findsOneWidget);
    expect(find.text('Session Probability'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Create Simple Report'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Create Simple Report'), findsOneWidget);
  });

  testWidgets('Dashboard renders cleanly on mobile phone viewport (390x844)', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildTestApp());

    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pumpAndSettle();

    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.text('Start 4-Step Room Check'), findsOneWidget);
  });
}
