import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/screens/owner/dashboard_hero.dart';
import 'package:motorcyclecare/screens/owner/dashboard_screen.dart';
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'auth_support.dart' show settle;

export 'auth_support.dart' show settle;

/// Phone sizes the dashboard is checked on (dp).
const dashboardScreens = [Size(360, 640), Size(360, 780), Size(393, 852), Size(412, 915)];

/// The demo owner (Honda Vario 160, matic, B 4521 KXR), the demo sport bike (Yamaha R15, B 3745 FRT, owned
/// by Dodi Kurniawan) and an underbone, a type with no image (Honda Supra X 125, B 5532 XYA, Hendra).
const demoOwner = ('rizky@mail.com', 'rizky123', 'm1');
const sportOwner = ('dodi@mail.com', 'dodi123', 'm7');
const hendraOwner = ('hendra@mail.com', 'hendra123', 'm6');

/// Logs in with the demo data, selects the motorcycle and opens its dashboard over the list of motorcycles,
/// on a phone of [size] ([pixelRatio], 24 dp status bar), with the app theme. Returns the app state.
Future<AppState> pumpDashboard(
  WidgetTester tester, {
  (String, String, String) account = demoOwner,
  Size size = const Size(360, 780),
  double textScale = 1,
  bool reducedMotion = false,
  AppState? app,
  bool settled = true,
  List<NavigatorObserver> observers = const [],
  double pixelRatio = 3,
}) async {
  tester.view.physicalSize = size * pixelRatio;
  tester.view.devicePixelRatio = pixelRatio;
  tester.view.padding = FakeViewPadding(top: 24 * pixelRatio);
  addTearDown(tester.view.reset);
  final state = app ?? AppState.seeded();
  if (state.currentUser == null) {
    final (email, password, _) = account;
    await tester.runAsync(() => state.login(email, password));
  }
  state.selectMotorcycle(account.$3);
  await tester.pumpWidget(AppScope(
    state: state,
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
  tester.state<NavigatorState>(find.byType(Navigator)).push(DashboardScreen.route());
  if (settled) await settle(tester);
  return state;
}

/// The hero's state (the odometer on screen).
DashboardHeroState heroState(WidgetTester tester) => tester.state<DashboardHeroState>(find.byType(DashboardHero));

/// Names of the routes pushed, in order (bottom sheets have none).
class RouteLog extends NavigatorObserver {
  final pushed = <String?>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => pushed.add(route.settings.name);
}

/// A row of the service schedule ('attention-gear', 'on-track-air').
Finder scheduleRow(String key) => find.byKey(ValueKey(key));

/// Every row of one group of the schedule.
Finder scheduleRows(String group) => find
    .byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('$group-'));

/// The dashboard's bike image (any type).
final bikeImage = find.byWidgetPredicate(
    (w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName.startsWith('assets/bikes/'));
