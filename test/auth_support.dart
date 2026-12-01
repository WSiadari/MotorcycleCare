import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/data/mock_backend.dart';
import 'package:motorcyclecare/screens/auth/auth_kit.dart';
import 'package:motorcyclecare/screens/auth/welcome/guide_hero.dart';
import 'package:motorcyclecare/screens/auth/welcome/welcome_route.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

/// Phone sizes the auth pages are checked on (dp).
const authScreens = [Size(360, 640), Size(360, 780), Size(393, 852), Size(412, 915)];

/// The demo backend as if it were Supabase (no demo chips, no demo code).
class RemoteLikeBackend extends MockBackend {
  @override
  bool get isDemo => false;
}

/// Lets real I/O finish (mascot images, the logo, fonts) and the page's own animations run.
Future<void> settle(WidgetTester tester, {int rounds = 4}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await GoogleFonts.pendingFonts();
    });
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// Pumps [page] on a phone of [size] (3x, 24 dp status bar), opened over a first page as from the welcome
/// screen (so it has a back arrow), with the app theme. Returns the app state.
Future<AppState> pumpAuth(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(360, 780),
  double textScale = 1,
  bool reducedMotion = false,
  AppState? app,
  bool settled = true,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 24 * 3);
  addTearDown(tester.view.reset);
  final state = app ?? AppState.seeded();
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
      home: const Scaffold(body: SizedBox.expand()),
    ),
  ));
  tester.state<NavigatorState>(find.byType(Navigator)).push(WelcomeRoute(builder: (_) => page));
  if (settled) await settle(tester);
  return state;
}

/// The hero's bike image (also while it is carried between two pages as a Hero).
final bike = find.byWidgetPredicate(
    (w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == AuthHero.bike);

Finder field(String label) => find.byWidgetPredicate((w) => w is AuthField && w.label == label);

Finder input(String label) => find.descendant(of: field(label), matching: find.byType(TextField));

String? fieldError(WidgetTester tester, String label) => tester.widget<AuthField>(field(label)).error;

AuthGuideState guideState(WidgetTester tester) => tester.state<AuthGuideState>(find.byType(AuthGuide));

GuideFigure guideFigure(WidgetTester tester) =>
    tester.widget<GuideFigure>(find.descendant(of: find.byType(AuthGuide), matching: find.byType(GuideFigure)));

/// Pumps short frames until no scroll view is moving (a focused field scrolls itself into view, and a
/// scroll view ignores taps while it moves).
Future<void> scrollsDone(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    final moving = tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .any((s) => s.position.isScrollingNotifier.value);
    if (!moving) return;
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Taps the main button of the page (the one in the form, or the one kept above the keyboard).
Future<void> tapPrimary(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label).last);
  await tester.pump();
  await tester.tap(find.text(label).last);
  await tester.pump();
  await settle(tester, rounds: 2);
}
