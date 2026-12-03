import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/screens/auth/welcome/component_bar.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_labels.dart';
import 'package:motorcyclecare/screens/auth/welcome/odometer_strip.dart';
import 'package:motorcyclecare/screens/auth/welcome/welcome_layout.dart';
import 'package:motorcyclecare/screens/auth/welcome_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'welcome_support.dart';

/// On Android the warm-up frame can come before the viewport metrics: MediaQuery.size is then Size.zero.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('a zero-size MediaQuery gives a safe layout without measuring anything', () {
    for (final size in [Size.zero, const Size(0, 852), const Size(393, 0)]) {
      final l = WelcomeLayout.of(MediaQueryData(size: size, padding: const EdgeInsets.only(top: 24)));
      expect(l.size, size);
      for (final v in [l.hero, l.bar, l.strip, l.text, l.cta, l.lane, l.topInset]) {
        expect(v.isFinite && v >= 0, isTrue, reason: '$size: $v');
      }
      // nothing to fit yet: the page scrolls rather than overflow a zero-height box
      expect(l.scrolls, isTrue);
    }
  });

  test('narrow widths: measuring never fails and never comes out negative', () {
    for (final w in [0.0, 1.0, 30.0, 47.9]) {
      final l = pageLayout(Size(w, 640));
      expect(l.text >= 0 && l.cta >= 0 && l.hero >= 0, isTrue, reason: 'width $w');
      expect(ComponentBar.heightFor(TextScaler.noScaling, w), greaterThan(0));
    }
    expect(OdometerStrip.heightFor(TextScaler.noScaling), greaterThan(0));
  });

  testWidgets('the odometer strip and the component bar paint at zero width', (tester) async {
    for (final child in [
      const OdometerStrip(km: 12000, focus: 'engine_oil'),
      ComponentBar(km: 12000, active: null, onTap: (_) {}),
    ]) {
      await tester.pumpWidget(MaterialApp(
        home: Align(alignment: Alignment.topLeft, child: SizedBox(width: 0, height: 100, child: child)),
      ));
      expect(tester.takeException(), isNull, reason: '${child.runtimeType}');
    }
  });

  Future<void> pumpZero(WidgetTester tester, List<Size> sizes) async {
    tester.view.physicalSize = Size.zero;
    tester.view.devicePixelRatio = 3;
    tester.view.padding = FakeViewPadding.zero;
    addTearDown(tester.view.reset);
    WelcomeScreen.autoplayedThisSession = false;
    await tester.pumpWidget(AppScope(
      state: AppState.seeded(),
      child: MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) {
            sizes.add(MediaQuery.sizeOf(context));
            return const WelcomeScreen(enableReveal: false);
          },
        ),
      ),
    ));
  }

  Future<void> loadAssets(WidgetTester tester) => tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        FigureText.prewarm();
        await GoogleFonts.pendingFonts();
      });

  testWidgets('assets that finish loading while still at 0 x 0, then a normal size: no exception', (tester) async {
    final sizes = <Size>[];
    await pumpZero(tester, sizes);
    expect(sizes.first, Size.zero);
    await loadAssets(tester);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }
    tester.view.physicalSize = const Size(360, 732) * 3;
    tester.view.padding = const FakeViewPadding(top: 24 * 3);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }
    expect(MediaQuery.sizeOf(tester.element(find.byType(WelcomeScreen))), const Size(360, 732));
    expect(find.text('Get started'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('WelcomeScreen at 0 x 0, then at a normal size: no exception', (tester) async {
    final sizes = <Size>[];
    await pumpZero(tester, sizes);
    expect(tester.takeException(), isNull);
    expect(sizes.first, Size.zero);
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);

    // the viewport metrics arrive
    tester.view.physicalSize = const Size(393, 852) * 3;
    tester.view.padding = const FakeViewPadding(top: 24 * 3);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await loadAssets(tester);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }
    expect(MediaQuery.sizeOf(tester.element(find.byType(WelcomeScreen))), const Size(393, 852));
    expect(find.text('Get started'), findsOneWidget);

    // leave the page so its timers stop
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
