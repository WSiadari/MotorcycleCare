import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/screens/owner/component_status_screen.dart';
import 'package:motorcyclecare/screens/owner/dashboard_screen.dart';
import 'package:motorcyclecare/screens/owner/history_screen.dart';
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'auth_support.dart' show settle;
import 'dashboard_support.dart' show demoOwner;

export 'auth_support.dart' show settle;
export 'dashboard_support.dart' show RouteLog, demoOwner;

/// Logs in with the demo data and opens the service history of the motorcycle of [account] (by default the demo
/// owner's Honda Vario 160: four records, the newest Engine Oil on 28 Sep 2026 at 6,700 km), over My motorcycles,
/// the dashboard and Components, on a phone of [size] (3x, 24 dp status bar), with the app theme. [filter] opens
/// it on one component; [prepare] runs after the login (to add a motorcycle, say). Returns the app state.
Future<AppState> pumpHistory(
  WidgetTester tester, {
  (String, String, String) account = demoOwner,
  Size size = const Size(360, 780),
  double textScale = 1,
  bool reducedMotion = false,
  bool settled = true,
  String? filter,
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
  nav.push(HistoryScreen.route(filter: filter));
  if (settled) await settle(tester);
  return app;
}

/// Registers a new Honda Vario 160 (1,200 km) for the owner and selects it: a motorcycle with no records.
Future<void> addBareMotorcycle(AppState app) async {
  final err = await app.addMotorcycle(catalogId: 'vario', plateNumber: 'B 1234 XYZ', odometerKm: 1200);
  expect(err, isNull);
}

/// A record's entry ('record-r4').
Finder recordEntry(String id) => find.byKey(ValueKey('record-$id'));

/// [finder] inside the entry of the record [id].
Finder inRecord(String id, Finder finder) => find.descendant(of: recordEntry(id), matching: finder);
