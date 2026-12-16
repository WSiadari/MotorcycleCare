import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'demo_date.dart';
import 'odometer_support.dart';

/// Odometer history of the demo owner's Honda Vario 160 (six readings) at 360 x 780 and 320 x 640, with text at
/// 130 %, and of a motorcycle with only its starting reading (no chart). "Updated ... ago", the average and the
/// time tracked count from today, so these images are regenerated with --update-goldens as the days go by.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> shoot(WidgetTester tester, String name) async {
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name = 'odometer_demo_${size.width.round()}x${size.height.round()}';
    testWidgets(name, (tester) async {
      await pumpOdometer(tester, size: size);
      await shoot(tester, name);
    });
  }

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name = 'odometer_demo_${size.width.round()}x${size.height.round()}_text130';
    testWidgets(name, (tester) async {
      await pumpOdometer(tester, size: size, textScale: 1.3);
      await shoot(tester, name);
    });
  }

  // the motorcycle is added "today": on the fixed demo day, as in the image
  testWidgets('odometer_starting_only_360x780', (tester) => onDemoDay(() async {
    await pumpOdometer(tester, prepare: addBareMotorcycle);
    await shoot(tester, 'odometer_starting_only_360x780');
  }));
}
