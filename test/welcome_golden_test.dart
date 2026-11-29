import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_labels.dart';
import 'package:motorcyclecare/screens/auth/welcome_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

/// Settled shots (pin debug) on a phone with a 24 dp status bar.
Future<void> pumpShot(WidgetTester tester, Size size, String shot) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 24 * 3);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AppScope(
    state: AppState.seeded(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: WelcomeScreen(enableReveal: false, pinFocus: shot),
    ),
  ));
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    FigureText.prewarm();
    await GoogleFonts.pendingFonts();
  });
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  for (final size in const [Size(360, 780), Size(393, 852)]) {
    for (final shot in const ['wide', 'inspection', 'brake_pads', 'engine_oil', 'air_filter', 'spark_plug']) {
      final name = 'welcome_${size.width.toInt()}x${size.height.toInt()}_$shot';
      testWidgets(name, (tester) async {
        await pumpShot(tester, size, shot);
        await expectLater(find.byType(WelcomeScreen), matchesGoldenFile('goldens/$name.png'));
      });
    }
  }
}
