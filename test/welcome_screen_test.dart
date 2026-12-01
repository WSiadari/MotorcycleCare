import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/screens/auth/auth_kit.dart';
import 'package:motorcyclecare/screens/auth/login_screen.dart';
import 'package:motorcyclecare/screens/auth/register_screen.dart';
import 'package:motorcyclecare/screens/auth/welcome/component_bar.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_camera.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_labels.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_stage.dart';
import 'package:motorcyclecare/screens/auth/welcome/focus_director.dart';
import 'package:motorcyclecare/screens/auth/welcome/guide.dart';
import 'package:motorcyclecare/screens/auth/welcome/guide_layer.dart';
import 'package:motorcyclecare/screens/auth/welcome/guide_hero.dart';
import 'package:motorcyclecare/screens/auth/welcome/mascot.dart';
import 'package:motorcyclecare/screens/auth/welcome/odometer_strip.dart';
import 'package:motorcyclecare/screens/auth/welcome/stage_composer.dart';
import 'package:motorcyclecare/screens/auth/welcome/welcome_layout.dart';
import 'package:motorcyclecare/screens/auth/welcome_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'welcome_support.dart';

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

/// Haptic calls seen on the platform channel.
final haptics = <String>[];

Future<void> pumpWelcome(
  WidgetTester tester, {
  Size size = const Size(393, 852),
  bool reducedMotion = false,
  AssetBundle? bundle,
  bool autoplayed = false,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 24 * 3);
  addTearDown(tester.view.reset);
  WelcomeScreen.autoplayedThisSession = autoplayed;
  await tester.pumpWidget(AppScope(
    state: AppState.seeded(),
    child: MaterialApp(
      theme: buildAppTheme(),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reducedMotion, textScaler: TextScaler.linear(textScale)),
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

Future<void> advance(WidgetTester tester, Duration d, {int step = 100}) async {
  for (var i = 0; i < (d.inMilliseconds / step).ceil(); i++) {
    await tester.pump(Duration(milliseconds: step));
  }
}

String stripLine(WidgetTester tester) => find
    .descendant(of: find.byType(OdometerStrip), matching: find.byType(RichText))
    .evaluate()
    .map((e) => (e.widget as RichText).text.toPlainText())
    .join(' | ');

GuideLayer guide(WidgetTester tester) => tester.widget<GuideLayer>(find.byType(GuideLayer));

/// The guide's sentence on screen (null when no balloon shows).
String? balloon(WidgetTester tester) {
  final g = guide(tester);
  return g.balloon > 0.5 ? g.line?.text.replaceAll(Guide.nbsp, ' ') : null;
}

FigureMarksPainter marks(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((c) => c.painter)
    .whereType<FigureMarksPainter>()
    .single;

Finder get balloonPaint => find.descendant(
      of: find.byType(GuideLayer),
      matching: find.byWidgetPredicate((w) => w is CustomPaint && w.painter is GuideBalloonPainter),
    );

/// The page's own stage composition for the screen under test.
StageComposer composerFor(WidgetTester tester) {
  final mq = MediaQuery.of(tester.element(find.byType(WelcomeScreen)));
  final l = WelcomeLayout.of(mq);
  final g = StageGeometry.of(
    Size(mq.size.width, l.hero),
    top: l.topInset + WelcomeLayout.wordmarkHeight,
    lane: l.lane,
    side: WelcomeLayout.side,
    frameAspect: man.aspect,
    bike: man.standing,
  );
  return composerOn(g);
}

double toEdge(Offset p, Rect r) {
  final inside = r.inflate(0.01).contains(p);
  final dx = p.dx < r.left ? r.left - p.dx : (p.dx > r.right ? p.dx - r.right : 0.0);
  final dy = p.dy < r.top ? r.top - p.dy : (p.dy > r.bottom ? p.dy - r.bottom : 0.0);
  if (!inside) return Offset(dx, dy).distance;
  return [p.dx - r.left, r.right - p.dx, p.dy - r.top, r.bottom - p.dy].reduce((a, b) => a < b ? a : b);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    haptics.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform,
        (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add('${call.arguments}');
      return null;
    });
  });

  testWidgets('Get started is usable during the intro and opens Register; back returns', (tester) async {
    await pumpWelcome(tester);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    await tester.pageBack();
    // the guide keeps bobbing on the welcome screen: no settling, a fixed time
    await advance(tester, const Duration(milliseconds: 600));
    expect(find.byType(RegisterScreen), findsNothing);
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('Log in opens the login screen', (tester) async {
    await pumpWelcome(tester);
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('the guide flies to Log in as a Hero (its face crossfading) and back', (tester) async {
    await pumpWelcome(tester);
    await advance(tester, const Duration(milliseconds: 800)); // hopped in
    Finder figureIn(Type t) => find.descendant(of: find.byType(t), matching: find.byType(GuideFigure));
    final start = tester.getRect(figureIn(GuideLayer));
    expect(tester.widget<Hero>(find.descendant(of: find.byType(GuideLayer), matching: find.byType(Hero))).tag,
        GuideHero.tag);
    final welcomeMood = guide(tester).mood;

    // the figure drawn in the overlay while it flies (neither on the welcome stage nor on the page)
    GuideFigure? flying() => find
        .byType(GuideFigure)
        .evaluate()
        .where((e) => e.findAncestorWidgetOfExactType<GuideLayer>() == null && e.findAncestorWidgetOfExactType<AuthGuide>() == null)
        .map((e) => e.widget as GuideFigure)
        .firstOrNull;
    Rect flyingRect() => tester.getRect(find.byWidget(flying()!));

    await tester.tap(find.text('Log in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final mid = flying();
    expect(mid, isNotNull, reason: 'in flight');
    expect(mid!.from, welcomeMood);
    expect(mid.mood, MascotMood.greet);
    expect(mid.moodT, inExclusiveRange(0, 1));
    // the page's balloon waits for the guide to land
    expect(tester.state<AuthGuideState>(find.byType(AuthGuide)).balloonValue, 0, reason: 'balloon during the flight');
    // it lands at the page's guide size (the demo panel's 64 dp here), never bigger or smaller on the way
    final landing = tester.widget<AuthGuide>(find.byType(AuthGuide)).size;
    final r = flyingRect();
    expect(r.width, inInclusiveRange(math.min(landing, start.width) - 0.5, math.max(landing, start.width) + 0.5));
    await tester.pumpAndSettle();
    expect(flying(), isNull);
    final end = tester.getRect(figureIn(AuthGuide));
    expect(end.width, closeTo(landing, 0.01));
    expect(tester.widget<Hero>(find.descendant(of: find.byType(AuthGuide), matching: find.byType(Hero))).tag,
        GuideHero.tag);

    await advance(tester, const Duration(milliseconds: 500)); // 150 ms after landing, it grows in
    expect(tester.state<AuthGuideState>(find.byType(AuthGuide)).balloonValue, 1, reason: 'balloon once landed');
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 130));
    // the balloon goes first, then the guide flies back
    expect(tester.state<AuthGuideState>(find.byType(AuthGuide)).balloonValue, 0, reason: 'balloon on the way back');
    await tester.pump(const Duration(milliseconds: 70));
    expect(flying(), isNotNull, reason: 'flies back');
    await advance(tester, const Duration(milliseconds: 600));
    expect(flying(), isNull);
    expect(find.byType(LoginScreen), findsNothing);
    expect((tester.getRect(figureIn(GuideLayer)).center - start.center).distance, lessThan(4.5)); // home again (bob ±2 dp)
  });

  testWidgets('reduced motion: the guide does not fly', (tester) async {
    await pumpWelcome(tester, reducedMotion: true);
    await advance(tester, const Duration(milliseconds: 800));
    expect(
        tester.widget<HeroMode>(find.descendant(of: find.byType(GuideLayer), matching: find.byType(HeroMode))).enabled,
        isFalse);
  });

  testWidgets('cold start: kilometres, the guide greets, the inspection, then the parts, by itself', (tester) async {
    await pumpWelcome(tester);
    // no clip in tests: the intro starts at the kilometres act; the guide hops in at once
    expect(find.byType(GuideLayer), findsOneWidget);
    expect(guide(tester).mood, MascotMood.greet);
    expect(balloon(tester), isNull, reason: 'no balloon while the odometer counts');
    await advance(tester, const Duration(milliseconds: 2900));
    expect(stripLine(tester), contains('12,750 km'));
    expect(WelcomeScreen.debugFrame!.shot, Shot.overview);
    expect(balloon(tester), 'Hi! 2 parts need your attention.');
    await advance(tester, const Duration(milliseconds: 2700));
    expect(WelcomeScreen.debugFrame!.shot, Shot.inspectOpen);
    await advance(tester, const Duration(milliseconds: 2000));
    expect(WelcomeScreen.debugFrame!.shot, Shot.inspectHold);
    expect(WelcomeScreen.debugFrame!.panels.values.every((v) => v == 1), isTrue);
    expect(guide(tester).mood, MascotMood.wow);
    expect(balloon(tester), isNull, reason: 'the bike apart belongs to the bike');
    await advance(tester, const Duration(milliseconds: 4000));
    expect(stripLine(tester), contains(brakeLine));
    expect(guide(tester).mood, MascotMood.worried);
    expect(balloon(tester), 'Brake pads are 250 km overdue. Service now.');
    expect(find.text('Replay'), findsNothing);
  });

  testWidgets('the balloon replaces the labels: no name or status text in the hero', (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await tester.tap(find.descendant(of: find.byType(ComponentBar), matching: find.text('Air filter')));
    await advance(tester, const Duration(milliseconds: 1800));
    expect(stripLine(tester), contains(airLine));
    expect(balloon(tester), "Air filter's good for 2,250 km.");
    expect(guide(tester).mood, MascotMood.happy);
    for (final word in ['On track', 'Overdue', 'Due soon']) {
      expect(find.text(word), findsNothing);
    }
    // the figure reads out what the guide says
    expect(find.bySemanticsLabel("Air filter's good for 2,250${Guide.nbsp}km."), findsOneWidget);
  });

  testWidgets('a tap during the inspection puts the bike back together, then focuses the part', (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await advance(tester, const Duration(milliseconds: 4500));
    expect(WelcomeScreen.debugFrame!.inspecting, isTrue);
    await tester.tap(find.descendant(of: find.byType(ComponentBar), matching: find.text('Engine oil')));
    await advance(tester, const Duration(milliseconds: 300));
    expect(WelcomeScreen.debugFrame!.panels.values.every((v) => v < 0.05), isTrue);
    await advance(tester, const Duration(milliseconds: 1800));
    expect(stripLine(tester), contains(oilLine));
    expect(balloon(tester), 'Engine oil change due in 250 km.');
    expect(guide(tester).mood, MascotMood.thinking);
  });

  testWidgets('engine oil: the filter assembly and the filler cap come out together, at least 56 dp', (tester) async {
    for (final size in const [Size(360, 732), Size(360, 780), Size(393, 852)]) {
      await pumpWelcome(tester, size: size, autoplayed: true);
      await tester.tap(find.descendant(of: find.byType(ComponentBar), matching: find.text('Engine oil')));
      await advance(tester, const Duration(milliseconds: 2000));
      final figure = tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<FigurePainter>().single;
      expect(figure.state.hidden, {'engine_oil', 'oil_cap'});
      final pop = tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<PopPainter>().single;
      expect(pop.layers.map((l) => l.id).toSet(), {'engine_oil', 'oil_cap'});
      final f = WelcomeScreen.debugFrame!;
      final comp = composerFor(tester);
      final part = comp.scene(const GuideTopic.part('engine_oil'), f).part!;
      expect(part.longestSide, greaterThanOrEqualTo(56), reason: '$size');
      expect(part.width, greaterThanOrEqualTo(56), reason: '$size');
    }
  });

  testWidgets('scrubbing in focus: the sentence and the face follow the status (150 ms), and come back', (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await tester.tap(find.descendant(of: find.byType(ComponentBar), matching: find.text('Engine oil')));
    await advance(tester, const Duration(milliseconds: 2000));
    expect(balloon(tester), 'Engine oil change due in 250 km.');
    final strip = tester.getRect(find.byType(OdometerStrip));
    final g = await tester.startGesture(strip.center);
    // past the touch slop, then about +800 km
    for (var i = 0; i < 8; i++) {
      await g.moveBy(const Offset(5, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 200));
    final scrubbed = balloon(tester)!;
    expect(scrubbed, matches(RegExp(r'^Engine oil is [\d,]+ km overdue\. Service now\.$')));
    expect(guide(tester).mood, MascotMood.worried);
    await g.up();
    await advance(tester, const Duration(milliseconds: 1500));
    expect(balloon(tester), 'Engine oil change due in 250 km.');
    expect(guide(tester).mood, MascotMood.thinking);
  });

  testWidgets('scrubbing at the wide shot: the greeting counts the parts at that km', (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await advance(tester, const Duration(milliseconds: 600));
    expect(balloon(tester), 'Hi! 2 parts need your attention.');
    final strip = tester.getRect(find.byType(OdometerStrip));
    final g = await tester.startGesture(strip.center);
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(-10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 200));
    expect(balloon(tester), isNot('Hi! 2 parts need your attention.'));
    expect(balloon(tester), anyOf('Hi! 1 part needs your attention.', 'Hi! All parts are on track.'));
    await g.up();
    await advance(tester, const Duration(milliseconds: 1500));
    expect(balloon(tester), 'Hi! 2 parts need your attention.');
  });

  testWidgets('tapping the guide: it says its sentence again, jumps a little, with a light haptic; the loop goes on',
      (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await advance(tester, const Duration(milliseconds: 1000));
    final before = WelcomeScreen.debugFrame!;
    expect(before.shot, Shot.overview);
    final rect = guide(tester).mascot;
    await tester.tapAt(rect.center);
    await tester.pump(const Duration(milliseconds: 60));
    final state = tester.state<GuideLayerState>(find.byType(GuideLayer));
    expect(state.offset, lessThan(-1), reason: 'jumps up');
    expect(state.talking, isTrue);
    expect(haptics, ['HapticFeedbackType.lightImpact']);
    expect(WelcomeScreen.debugFrame!.focus, isNull, reason: 'not a tap on the stage');
    // the loop keeps its time: the inspection still starts 3 s after the wide shot began
    await advance(tester, const Duration(milliseconds: 2200));
    expect(WelcomeScreen.debugFrame!.shot, Shot.inspectOpen);
  });

  testWidgets('the leader runs from the glyph to the balloon edge, within 1.5 dp, through every transition',
      (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    final comp = composerFor(tester);
    // overview 3 s and the inspection 4.5 s, then the parts
    await advance(tester, const Duration(milliseconds: 7300));
    final samples = <String, int>{};
    var transition = '';
    var step = 8;
    for (var t = 0; t < 26000; t += step) {
      await tester.pump(Duration(milliseconds: step));
      final f = WelcomeScreen.debugFrame!;
      // finer steps while the balloon comes and goes
      step = f.shot == Shot.focusIn || f.shot == Shot.focusOut ? 4 : 8;
      final m = marks(tester);
      if (m.leader.isEmpty || m.leaderOpacity <= 0.01) continue;
      final part = f.balloonTopic!.part!;
      transition = '${f.shot.name}:$part';
      // from the glyph, recomputed from the frame
      final st = comp.stage(f);
      final glyph = comp.anchorOnScreen(part, st, f, comp.popOut(st, f));
      expect((m.leader.first - glyph).distance, lessThanOrEqualTo(1.5), reason: 'start at $t ($transition)');
      // to the edge of the balloon as it is drawn (growth included)
      final b = tester.getRect(balloonPaint);
      expect(toEdge(m.leader.last, b), lessThanOrEqualTo(1.5), reason: 'end at $t ($transition)');
      for (var i = 1; i < m.leader.length; i++) {
        final a = m.leader[i - 1], c = m.leader[i];
        expect(a.dx == c.dx || a.dy == c.dy, isTrue, reason: 'orthogonal');
      }
      if (f.shot != Shot.hold) samples[transition] = (samples[transition] ?? 0) + 1;
    }
    for (final k in ['brake_pads', 'engine_oil', 'air_filter', 'spark_plug']) {
      expect(samples['focusIn:$k'] ?? 0, greaterThanOrEqualTo(30), reason: 'balloon coming in on $k');
      expect(samples['focusOut:$k'] ?? 0, greaterThanOrEqualTo(28), reason: 'balloon going on $k (120 ms)');
    }
  });

  testWidgets('back in the same session: no intro; wide shot with the greeting, inspection, then the parts',
      (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await advance(tester, const Duration(milliseconds: 400));
    expect(stripLine(tester), contains(wideLine));
    expect(balloon(tester), 'Hi! 2 parts need your attention.');
    await advance(tester, const Duration(milliseconds: 2800));
    expect(WelcomeScreen.debugFrame!.shot, Shot.inspectOpen);
    await advance(tester, const Duration(milliseconds: 5800));
    expect(stripLine(tester), contains(brakeLine));
  });

  testWidgets('reduced motion: no intro, no hop, bob or walk; shots, the guide and its balloon crossfade',
      (tester) async {
    await pumpWelcome(tester, reducedMotion: true);
    await advance(tester, const Duration(milliseconds: 400));
    expect(stripLine(tester), contains(wideLine));
    expect(guide(tester).reducedMotion, isTrue);
    expect(balloon(tester), 'Hi! 2 parts need your attention.');
    final state = tester.state<GuideLayerState>(find.byType(GuideLayer));
    for (var t = 0; t < 12000; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(WelcomeScreen.debugFrame!.guideSettled, isTrue);
      expect(state.offset, 0);
    }
    expect(stripLine(tester), contains(brakeLine));
    expect(balloon(tester), 'Brake pads are 250 km overdue. Service now.');
  });

  testWidgets('app in the background stops the loop; back, it goes on with the next part', (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await advance(tester, const Duration(milliseconds: 10000));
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

  testWidgets('a missing mascot leaves the figure and the loop working', (tester) async {
    await pumpWelcome(tester, autoplayed: true, bundle: _FailingBundle((k) => k.contains('/mascot/')));
    await advance(tester, const Duration(milliseconds: 9000));
    expect(tester.takeException(), isNull);
    expect(find.byType(GuideLayer), findsNothing);
    expect(stripLine(tester), contains(brakeLine));
  });

  testWidgets('a missing manifest leaves the page usable without the figure', (tester) async {
    await pumpWelcome(tester, bundle: _FailingBundle((k) => k.endsWith('manifest.json')));
    expect(tester.takeException(), isNull);
    expect(find.byType(FallbackFigure), findsNothing);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
  });

  testWidgets('the credit: two deliberate lines, "CC BY 4.0" whole; it opens the licence page', (tester) async {
    await pumpWelcome(tester, size: const Size(360, 732), autoplayed: true);
    for (final line in WelcomeCopy.creditLines) {
      final finder = find.text(line);
      expect(finder, findsOneWidget);
      final p = tester.renderObject<RenderParagraph>(finder);
      expect(p.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: line.length)).map((b) => b.top).toSet().length,
          1,
          reason: 'one line: $line');
    }
    expect(WelcomeCopy.creditLines[1], 'CC${Guide.nbsp}BY${Guide.nbsp}4.0 · modified');
    expect(WelcomeCopy.creditLines[0], contains('SZH2I2${Guide.nbsp}Demo'));
    await tester.ensureVisible(find.text(WelcomeCopy.creditLines[0]));
    await tester.tap(find.text(WelcomeCopy.creditLines[0]));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LicensePage), findsOneWidget);
  });

  testWidgets('on the owner\'s phone (360 x 732) Get started and Log in are whole in the first view', (tester) async {
    await pumpWelcome(tester, size: const Size(360, 732), autoplayed: true);
    expect(tester.getRect(find.text('Get started')).bottom, lessThanOrEqualTo(732));
    expect(tester.getRect(find.text('Log in')).bottom, lessThanOrEqualTo(732));
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('component bar: 24 dp margins, items spread evenly, 48 dp targets, at 360 dp x$scale', (tester) async {
      await pumpWelcome(tester, size: const Size(360, 780), autoplayed: true, textScale: scale);
      final bar = tester.getRect(find.byType(ComponentBar));
      final labels = ['Brake pads', 'Engine oil', 'Air filter', 'Spark plug'];
      final rects = [for (final l in labels) tester.getRect(find.descendant(of: find.byType(ComponentBar), matching: find.text(l)))];
      for (var i = 0; i < rects.length; i++) {
        for (var j = i + 1; j < rects.length; j++) {
          expect(rects[i].overlaps(rects[j]), isFalse, reason: '${labels[i]} / ${labels[j]}');
        }
      }
      final rows = rects.map((r) => r.center.dy.round()).toSet();
      if (scale == 1.0) {
        expect(rows.length, 1, reason: 'one line at 360 dp');
        expect(rects.first.left - bar.left, closeTo(24 + 9 + 4, 1), reason: 'glyph and gap after the 24 dp margin');
        expect(bar.right - rects.last.right, closeTo(24, 1));
        final gaps = [for (var i = 1; i < rects.length; i++) rects[i].left - rects[i - 1].right];
        for (final g in gaps) {
          expect(g, closeTo(gaps.first, 1), reason: 'evenly spread');
        }
      } else {
        expect(rows.length, 2, reason: 'two centred lines');
        for (final row in rows) {
          final line = rects.where((r) => r.center.dy.round() == row).toList();
          final centre = (line.first.left - 13 + line.last.right) / 2;
          expect(centre, closeTo(bar.center.dx, 1.5), reason: 'centred');
        }
      }
      final slots = tester
          .widgetList<GestureDetector>(find.descendant(of: find.byType(ComponentBar), matching: find.byType(GestureDetector)))
          .toList();
      expect(slots, hasLength(4));
      for (final e in find.descendant(of: find.byType(ComponentBar), matching: find.byType(GestureDetector)).evaluate()) {
        final s = (e.renderObject! as RenderBox).size;
        expect(s.height, greaterThanOrEqualTo(48));
        expect(s.width, greaterThanOrEqualTo(48));
      }
    });
  }

  testWidgets('a column of the component bar focuses that part', (tester) async {
    await pumpWelcome(tester, autoplayed: true);
    await tester.tap(find.descendant(of: find.byType(ComponentBar), matching: find.text('Spark plug')));
    await advance(tester, const Duration(milliseconds: 1800));
    expect(WelcomeScreen.debugFrame!.focus, 'spark_plug');
    expect(balloon(tester), 'Spark plugs are fine, 3,250 km to go.');
  });
}
