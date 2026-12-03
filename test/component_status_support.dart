import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/screens/owner/component_status_screen.dart';
import 'package:motorcyclecare/screens/owner/dashboard_screen.dart';
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'auth_support.dart' show settle;
import 'dashboard_support.dart' show demoOwner;

export 'auth_support.dart' show settle;
export 'dashboard_support.dart' show RouteLog, demoOwner;

/// Logs in with the demo data and opens Components of the motorcycle of [account] (by default the demo owner's
/// Honda Vario 160: Gear Oil overdue, Engine Oil due soon, four parts on track), over My motorcycles and the
/// dashboard, on a phone of [size] (3x, 24 dp status bar), with the app theme. [prepare] runs after the login
/// (to log services, say). Returns the app state.
Future<AppState> pumpComponents(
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
  nav.push(ComponentStatusScreen.route());
  if (settled) await settle(tester);
  return app;
}

/// Logs today's service of every component that needs attention, at the current odometer: all on track.
Future<void> serviceEverything(AppState app) async {
  final m = app.selected!;
  final (_, err) = await app.saveRecord(
    motorcycle: m,
    serviceDate: DateTime.now(),
    odometerKm: m.currentOdometer,
    items: {for (final s in attentionRows(app.statusesFor(m))) s.rule.componentKey: 'Replaced'},
  );
  expect(err, isNull);
}

/// A row of Components ('attention-gear', 'on-track-air').
Finder componentRow(String key) => find.byKey(ValueKey(key));

/// [finder] inside the row [key].
Finder inRow(String key, Finder finder) => find.descendant(of: componentRow(key), matching: finder);
