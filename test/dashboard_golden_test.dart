import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'dashboard_support.dart';

/// The owner dashboard with the demo data: the demo owner's Honda Vario 160 (matic, the owner's photo), the
/// Yamaha R15 (sport, the dark render) and Hendra's Honda Supra X 125 (underbone, no image: the glow alone), at
/// 360 x 780 and 320 x 640, and the matic with text at 130 %. The statuses depend on today's date (intervals
/// in months), so these images are regenerated with --update-goldens when the demo data moves on.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final (account, tag) in [(demoOwner, 'matic'), (sportOwner, 'sport'), (hendraOwner, 'underbone')]) {
    for (final size in const [Size(360, 780), Size(320, 640)]) {
      final name = 'dashboard_${tag}_${size.width.round()}x${size.height.round()}';
      testWidgets(name, (tester) async {
        await pumpDashboard(tester, account: account, size: size);
        await settle(tester, rounds: 2);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
      });
    }
  }

  testWidgets('dashboard_matic_360x780_text130', (tester) async {
    await pumpDashboard(tester, size: const Size(360, 780), textScale: 1.3);
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/dashboard_matic_360x780_text130.png'));
  });
}
