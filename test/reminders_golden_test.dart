import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'reminders_support.dart';

/// The reminders sheet: two unread reminders (Gear Oil overdue, Engine Oil due soon) and one read (Air Filter)
/// at 360 x 780 and 320 x 640, the same with text at 130 %, and the empty garage. The dates come from today, so
/// these images are regenerated with --update-goldens when the demo data moves on.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name = 'reminders_mixed_${size.width.round()}x${size.height.round()}';
    testWidgets(name, (tester) async {
      await pumpReminders(tester, size: size);
      await settle(tester, rounds: 2);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    });
  }

  testWidgets('reminders_mixed_360x780_text130', (tester) async {
    await pumpReminders(tester, textScale: 1.3);
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/reminders_mixed_360x780_text130.png'));
  });

  testWidgets('reminders_empty_360x780', (tester) async {
    await pumpReminders(tester, garage: RemindersGarage.empty);
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/reminders_empty_360x780.png'));
  });
}
