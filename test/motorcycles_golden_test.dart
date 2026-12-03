import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'motorcycles_support.dart';

/// My motorcycles: the demo owner's Honda Vario 160 (matic, with its photo), the same with a Honda Supra X 125
/// (underbone, no photo; test data only), and the empty garage, at 360 x 780 and 320 x 640, and the two
/// motorcycles with text at 130 %. The statuses depend on today's date (intervals in months), so these images are
/// regenerated with --update-goldens when the demo data moves on.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final (garage, tag) in [(Garage.demo, 'demo'), (Garage.withUnderbone, 'two'), (Garage.empty, 'empty')]) {
    for (final size in const [Size(360, 780), Size(320, 640)]) {
      final name = 'motorcycles_${tag}_${size.width.round()}x${size.height.round()}';
      testWidgets(name, (tester) async {
        await pumpMotorcycles(tester, garage: garage, size: size);
        await settle(tester, rounds: 2);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
      });
    }
  }

  testWidgets('motorcycles_two_360x780_text130', (tester) async {
    await pumpMotorcycles(tester, garage: Garage.withUnderbone, textScale: 1.3);
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/motorcycles_two_360x780_text130.png'));
  });
}
