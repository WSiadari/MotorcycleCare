import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/data/backend.dart';
import 'package:motorcyclecare/data/mock_backend.dart';
import 'package:motorcyclecare/screens/owner/add_motorcycle_screen.dart';
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'auth_support.dart' show settle;
import 'dashboard_support.dart' show demoOwner;

export 'auth_support.dart' show settle;
export 'dashboard_support.dart' show RouteLog, demoOwner;

/// Logs in as the demo owner (with the demo data, or [backend]) and opens Add motorcycle over My motorcycles, on a
/// phone of [size] (3x, 24 dp status bar), with the app theme. Returns the app state.
Future<AppState> pumpAdd(
  WidgetTester tester, {
  Size size = const Size(360, 780),
  double textScale = 1,
  Backend? backend,
  List<NavigatorObserver> observers = const [],
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 24 * 3);
  addTearDown(tester.view.reset);
  final app = AppState(backend ?? MockBackend());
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
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      navigatorObservers: observers,
      home: const MotorcyclesScreen(),
    ),
  ));
  tester.state<NavigatorState>(find.byType(Navigator)).push(AddMotorcycleScreen.route());
  await settle(tester);
  return app;
}

Finder byKey(String key) => find.byKey(ValueKey(key));

/// The text field inside the field with [key] ('plate', 'odometer').
Finder input(String key) => find.descendant(of: byKey(key), matching: find.byType(TextField));

/// The text of the line under a field ('model-note', 'plate-note', 'odometer-note').
String note(WidgetTester tester, String key) =>
    tester.widget<Text>(find.descendant(of: byKey(key), matching: find.byType(Text))).data!;

/// Taps the widget with [key], scrolled into view first.
Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(byKey(key));
  await settle(tester, rounds: 2);
}

/// Opens the catalog sheet and chooses [catalogId].
Future<void> choose(WidgetTester tester, String catalogId) async {
  await tapKey(tester, find.byKey(const ValueKey('choose-model')).evaluate().isEmpty ? 'chosen-model' : 'choose-model');
  await tester.ensureVisible(byKey('catalog-$catalogId'));
  await tester.pumpAndSettle();
  await tester.tap(byKey('catalog-$catalogId'));
  await settle(tester, rounds: 2);
}

/// Fills the plate and the odometer.
Future<void> fill(WidgetTester tester, {String? plate, String? odometer}) async {
  if (plate != null) await tester.enterText(input('plate'), plate);
  if (odometer != null) await tester.enterText(input('odometer'), odometer);
  await tester.pump();
}

/// Taps Save motorcycle and waits for the result.
Future<void> save(WidgetTester tester) async {
  await tester.tap(byKey('save'));
  await settle(tester, rounds: 2);
}
