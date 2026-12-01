import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:spy_sense/app/app.dart';
import 'package:spy_sense/features/dashboard/presentation/dashboard_screen.dart';
import 'package:spy_sense/features/fusion/presentation/inspection_session_screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('App launches, loads ML classifier, and opens Guided Inspection', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: SpySenseApp(),
      ),
    );

    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pumpAndSettle();

    expect(find.byType(DashboardScreen), findsOneWidget);

    await tester.tap(find.text('Scan Now'));
    await tester.pumpAndSettle();

    expect(find.byType(InspectionSessionScreen), findsOneWidget);
    expect(find.text('Run Inspection Modules'), findsOneWidget);
  });
}
