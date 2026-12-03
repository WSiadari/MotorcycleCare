import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'history_support.dart';

/// Service history of the demo owner's Honda Vario 160 (four records) at 360 x 780 and 320 x 640, filtered on
/// Engine Oil, with text at 130 %, and of a motorcycle with no records. The summary's "km since" and the dates
/// follow the demo data; "last service" leaves out the year only while it is this year, so these images are
/// regenerated with --update-goldens when the demo data moves on (or in a new year).
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> shoot(WidgetTester tester, String name) async {
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name = 'history_demo_${size.width.round()}x${size.height.round()}';
    testWidgets(name, (tester) async {
      await pumpHistory(tester, size: size);
      await shoot(tester, name);
    });
  }

  testWidgets('history_engine_oil_360x780', (tester) async {
    await pumpHistory(tester, filter: 'engine');
    await shoot(tester, 'history_engine_oil_360x780');
  });

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name = 'history_demo_${size.width.round()}x${size.height.round()}_text130';
    testWidgets(name, (tester) async {
      await pumpHistory(tester, size: size, textScale: 1.3);
      await shoot(tester, name);
    });
  }

  testWidgets('history_no_records_360x780', (tester) async {
    await pumpHistory(tester, prepare: addBareMotorcycle);
    await shoot(tester, 'history_no_records_360x780');
  });
}
