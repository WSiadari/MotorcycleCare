import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'demo_date.dart';
import 'record_maintenance_support.dart';

/// Record maintenance with the demo owner's Honda Vario 160: Gear Oil preselected at 360 x 780 and 320 x 640,
/// the same with text at 130 %, and the error state after Save with nothing selected. The statuses and the date
/// depend on today (intervals in months and the demo records relative to today), so these images are regenerated
/// with --update-goldens when the demo data moves on.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name =
        'record_maintenance_gear_${size.width.round()}x${size.height.round()}';
    // the service date starts at today: the fixed demo day, as in the images
    testWidgets(name, (tester) => onDemoDay(() async {
      await pumpRecord(tester, preselected: const {'gear'}, size: size);
      await settle(tester, rounds: 2);
      await expectLater(
          find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    }));
  }

  testWidgets('record_maintenance_gear_360x780_text130', (tester) => onDemoDay(() async {
    await pumpRecord(tester, preselected: const {'gear'}, textScale: 1.3);
    await settle(tester, rounds: 2);
    await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
            'goldens/record_maintenance_gear_360x780_text130.png'));
  }));

  testWidgets('record_maintenance_errors_360x780', (tester) async {
    await pumpRecord(tester);
    await tester.tap(find.byKey(const ValueKey('save')));
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/record_maintenance_errors_360x780.png'));
  });
}
