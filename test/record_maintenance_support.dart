import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/screens/owner/record_maintenance_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'auth_support.dart' show settle;
import 'dashboard_support.dart' show demoOwner;

export 'auth_support.dart' show settle;
export 'dashboard_support.dart' show RouteLog, demoOwner;

/// Logs in with the demo data and opens Record maintenance for the demo owner's Honda Vario 160 (Gear Oil
/// overdue at 8,200 km, Engine Oil due soon) over My motorcycles, on a phone of [size] (3x, 24 dp status bar),
/// with the app theme. [preselected] is what the component screens pass in. Returns the app state.
Future<AppState> pumpRecord(
  WidgetTester tester, {
  Set<String> preselected = const {},
  Size size = const Size(360, 780),
  double textScale = 1,
  bool reducedMotion = false,
  bool settled = true,
  List<NavigatorObserver> observers = const [],
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 24 * 3);
  addTearDown(tester.view.reset);
  final app = AppState.seeded();
  await tester.runAsync(() async {
    await app.login(demoOwner.$1, demoOwner.$2);
    app.selectMotorcycle(demoOwner.$3);
  });
  // a fresh tree each pump, so a route pushed by an earlier call cannot stay on top of this one
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(AppScope(
    state: app,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: reducedMotion,
            textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      navigatorObservers: observers,
      home: const MotorcyclesScreen(),
    ),
  ));
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .push(RecordMaintenanceScreen.route(preselected));
  if (settled) await settle(tester);
  return app;
}

/// The row of the component with [key] in the first card.
Finder recordRow(String key) => find.byKey(ValueKey('component-row-$key'));

/// Scrolls the row of [key] into view and taps it.
Future<void> tapRow(WidgetTester tester, String key) async {
  await tester.ensureVisible(recordRow(key));
  await tester.pumpAndSettle();
  await tester.tap(recordRow(key));
  await tester.pump();
}

/// The text of the sticky bar's summary line.
String summaryLine(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('summary'))).data!;
