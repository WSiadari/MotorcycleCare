import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'auth_support.dart' show settle;

export 'auth_support.dart' show settle;

/// What the owner has in the garage: the demo owner's Honda Vario 160 (matic, overdue), the same plus a Honda
/// Supra X 125 (underbone, no photo, just registered so on track; test data only, as in the reference), or
/// nothing (a newly registered owner).
enum Garage { demo, withUnderbone, empty }

/// The underbone added for [Garage.withUnderbone] (the reference's example plate and odometer).
const underbonePlate = 'B 6610 TKA';
const underboneKm = 21300;

/// Logs in with the demo data and shows My motorcycles on a phone of [size] (3x, 24 dp status bar), with the
/// app theme. Returns the app state.
Future<AppState> pumpMotorcycles(
  WidgetTester tester, {
  Garage garage = Garage.demo,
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
    if (garage == Garage.empty) {
      await app.register(fullName: 'Nadia Putri', email: 'nadia@mail.com', password: 'nadia123');
      if (app.currentUser == null) await app.login('nadia@mail.com', 'nadia123');
    } else {
      await app.login('rizky@mail.com', 'rizky123');
      if (garage == Garage.withUnderbone) {
        final err = await app.addMotorcycle(catalogId: 'supra', plateNumber: underbonePlate, odometerKm: underboneKm);
        expect(err, isNull);
      }
    }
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
  if (settled) await settle(tester);
  return app;
}

/// The card of the motorcycle with [id].
Finder motorcycleCard(String id) => find.byKey(ValueKey('motorcycle-$id'));

/// [finder] inside the card of [id].
Finder inCard(String id, Finder finder) => find.descendant(of: motorcycleCard(id), matching: finder);
