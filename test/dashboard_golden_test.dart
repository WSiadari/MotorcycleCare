import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'dashboard_support.dart';

/// The owner dashboard at 360 x 780 with the demo data: the demo owner's Honda Vario 160 (matic, no render
/// yet: the disc alone) and the Yamaha R15 (sport, with the render). The statuses depend on today's date
/// (intervals in months), so these images are regenerated with --update-goldens when the demo data moves on.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final (account, tag) in [(demoOwner, 'matic'), (sportOwner, 'sport')]) {
    testWidgets('dashboard_360x780_$tag', (tester) async {
      await pumpDashboard(tester, account: account);
      await settle(tester, rounds: 2);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/dashboard_360x780_$tag.png'));
    });
  }
}
