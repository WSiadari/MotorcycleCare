import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/screens/auth/login_screen.dart';
import 'package:motorcyclecare/screens/auth/register_screen.dart';
import 'package:motorcyclecare/screens/auth/welcome/component_bar.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_labels.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_stage.dart';
import 'package:motorcyclecare/screens/auth/welcome/focus_director.dart';
import 'package:motorcyclecare/screens/auth/welcome/odometer_strip.dart';
import 'package:motorcyclecare/screens/auth/welcome_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

/// Bundle that fails for selected asset paths.
class _FailingBundle extends CachingAssetBundle {
  _FailingBundle(this.fails);

  final bool Function(String key) fails;

  @override
  Future<ByteData> load(String key) {
    if (fails(key)) return Future.error(FlutterError('asset unavailable: $key'));
    return rootBundle.load(key);
  }
}

const wideLine = '2 need attention · next: Engine oil in 250 km';
const brakeLine = 'Due at 12,500 km · 250 km over';
const oilLine = 'Due at 13,000 km · 250 km left';
const airLine = 'Due at 15,000 km · 2,250 km left';

Future<void> pumpWelcome(
  WidgetTester tester, {
  Size size = const Size(393, 852),
  bool reducedMotion = false,
  AssetBundle? bundle,
  bool autoplayed = false,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  WelcomeScreen.autoplayedThisSession = autoplayed;
  await tester.pumpWidget(AppScope(
    state: AppState.seeded(),
    child: MaterialApp(
      theme: buildAppTheme(),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
          child: WelcomeScreen(bundle: bundle, enableReveal: false),
        ),
      ),
    ),
  ));
  // manifest and image decoding are real I/O
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    FigureText.prewarm();
    await GoogleFonts.pendingFonts();
  });
  await tester.pump();
}

Future<void> advance(WidgetTester tester, Duration d) async {
  for (var i = 0; i < (d.inMilliseconds / 100).ceil(); i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

String stripLine(WidgetTester tester) => find
    .descendant(of: find.byType(OdometerStrip), matching: find.byType(RichText))
    .evaluate()
    .map((e) => (e.widget as RichText).text.toPlainText())
    .join(' | ');

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('Get started is usable during the intro and opens Register; back returns', (tester) async {
    await pumpWelcome(tester);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('Log in opens the login screen', (tester) async {
    await pumpWelcome(tester);
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('cold start: reveal, kilometres, the inspection, then the parts, by itself', (tester) async {
    await pumpWelcome(tester);
    // no clip in tests: the intro starts at the kilometres act (2.4 s to the inspection)
    await advance(tester, const Duration(milliseconds: 2300));
    expect(stripLine(tester), contains('12,750 km'));
    await advance(tester, const Duration(milliseconds: 400));
    expect(WelcomeScreen.debugFrame!.shot, Shot.inspectOpen);
    expect(stripLine(tester), contains(wideLine));
    await advance(tester, const Duration(milliseconds: 2000));
    expect(WelcomeScreen.debugFrame!.shot, Shot.inspectHold);
    expect(WelcomeScreen.debugFrame!.panels.values.every((v) => v == 1), isTrue);
    await advance(tester, const Duration(milliseconds: 3800));
    expect(stripLine(tester), contains(brakeLine));
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('Replay'), findsNothing);
  });

  testWidgets('a column of the component bar focuses that part', (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await tester.tap(find.descendant(of: find.byType(ComponentBar), matching: find.text('Air filter')));
    await advance(tester, const Duration(milliseconds: 1600));
    expect(stripLine(tester), contains(airLine));
    expect(find.text('On track'), findsOneWidget);
  });

  testWidgets('a tap during the inspection puts the bike back together, then focuses the part', (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await advance(tester, const Duration(milliseconds: 4000));
    expect(WelcomeScreen.debugFrame!.inspecting, isTrue);
    await tester.tap(find.descendant(of: find.byType(ComponentBar), matching: find.text('Engine oil')));
    await advance(tester, const Duration(milliseconds: 300));
    expect(WelcomeScreen.debugFrame!.panels.values.every((v) => v < 0.05), isTrue);
    await advance(tester, const Duration(milliseconds: 1500));
    expect(stripLine(tester), contains(oilLine));
  });

  testWidgets('back in the same session: no intro; wide shot, inspection, then the parts', (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await advance(tester, const Duration(milliseconds: 400));
    expect(stripLine(tester), contains(wideLine));
    await advance(tester, const Duration(milliseconds: 2000));
    expect(WelcomeScreen.debugFrame!.shot, Shot.inspectOpen);
    await advance(tester, const Duration(milliseconds: 4500));
    expect(stripLine(tester), contains(brakeLine));
  });

  testWidgets('reduced motion: no intro; shots change with crossfades, the inspection too', (tester) async {
    await pumpWelcome(tester, reducedMotion: true);
    await advance(tester, const Duration(milliseconds: 400));
    expect(stripLine(tester), contains(wideLine));
    await advance(tester, const Duration(milliseconds: 2200));
    expect(WelcomeScreen.debugFrame!.panels.values.every((v) => v == 1), isTrue);
    await advance(tester, const Duration(milliseconds: 4300));
    expect(stripLine(tester), contains(brakeLine));
  });

  testWidgets('app in the background stops the loop; back, it goes on with the next part', (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await advance(tester, const Duration(milliseconds: 8000));
    expect(stripLine(tester), contains(brakeLine));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await advance(tester, const Duration(seconds: 20));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await advance(tester, const Duration(milliseconds: 500));
    expect(stripLine(tester), contains(oilLine));
  });

  testWidgets('layer images failing to load fall back to the static figure', (tester) async {
    await pumpWelcome(tester, bundle: _FailingBundle((k) => k.endsWith('_ctx.webp')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(find.byType(FallbackFigure), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('a missing manifest leaves the page usable without the figure', (tester) async {
    await pumpWelcome(tester, bundle: _FailingBundle((k) => k.endsWith('manifest.json')));
    expect(tester.takeException(), isNull);
    expect(find.byType(FallbackFigure), findsNothing);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
  });

  testWidgets('the credit line opens the licence page', (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await tester.tap(find.textContaining('ChamberSu'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
