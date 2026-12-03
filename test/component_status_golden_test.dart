import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'component_status_support.dart';

/// Components of the demo owner's Honda Vario 160 (Gear Oil overdue, Engine Oil due soon, four parts on track)
/// at 360 x 780 and 320 x 640, the same with every part serviced today (all on track), and with text at 130 %.
/// The statuses depend on today's date (intervals in months), so these images are regenerated with
/// --update-goldens when the demo data moves on.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name = 'component_status_demo_${size.width.round()}x${size.height.round()}';
    testWidgets(name, (tester) async {
      await pumpComponents(tester, size: size);
      await settle(tester, rounds: 2);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    });
  }

  testWidgets('component_status_all_on_track_360x780', (tester) async {
    await pumpComponents(tester, prepare: serviceEverything);
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/component_status_all_on_track_360x780.png'));
  });

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name = 'component_status_demo_${size.width.round()}x${size.height.round()}_text130';
    testWidgets(name, (tester) async {
      await pumpComponents(tester, size: size, textScale: 1.3);
      await settle(tester, rounds: 2);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    });
  }
}
