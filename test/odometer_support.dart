import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/screens/owner/dashboard_screen.dart';
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/screens/owner/odometer_history_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'auth_support.dart' show settle;
import 'dashboard_support.dart' show demoOwner;

export 'auth_support.dart' show settle;
export 'dashboard_support.dart' show RouteLog, demoOwner;
export 'history_support.dart' show addBareMotorcycle;

/// Logs in with the demo data and opens the odometer history of the motorcycle of [account] (by default the demo
/// owner's Honda Vario 160: six readings from 0 km on 2 Feb 2026 to 8,450 km on 21 Nov 2026), over My motorcycles
/// and the dashboard, on a phone of [size] (3x, 24 dp status bar), with the app theme. [prepare] runs after the
/// login (to add a motorcycle, say). Returns the app state.
Future<AppState> pumpOdometer(
  WidgetTester tester, {
  (String, String, String) account = demoOwner,
  Size size = const Size(360, 780),
  double textScale = 1,
  bool reducedMotion = false,
  bool settled = true,
  Future<void> Function(AppState app)? prepare,
  List<NavigatorObserver> observers = const [],
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 24 * 3);
  addTearDown(tester.view.reset);
  final app = AppState.seeded();
  await tester.runAsync(() async {
    final (email, password, _) = account;
    await app.login(email, password);
    app.selectMotorcycle(account.$3);
    if (prepare != null) await prepare(app);
  });
  await tester.pumpWidget(AppScope(
    state: app,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data:
            MediaQuery.of(context).copyWith(disableAnimations: reducedMotion, textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      navigatorObservers: observers,
      home: const MotorcyclesScreen(),
    ),
  ));
  final nav = tester.state<NavigatorState>(find.byType(Navigator));
  nav.push(DashboardScreen.route());
  nav.push(OdometerHistoryScreen.route());
  if (settled) await settle(tester);
  return app;
}

/// A reading's row ('reading-o6').
Finder readingEntry(String id) => find.byKey(ValueKey('reading-$id'));

/// [finder] inside the row of the reading [id].
Finder inReading(String id, Finder finder) => find.descendant(of: readingEntry(id), matching: finder);
