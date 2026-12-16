import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'component_detail_support.dart';
import 'demo_date.dart';

/// Component detail of the demo owner's Honda Vario 160: Gear Oil overdue at 360 x 780, 320 x 640 and with text
/// at 130 %, Engine Oil due soon, CVT Belt never serviced and Air Filter on track. The time used and the reminder
/// dates count from today, so the Gear Oil and Engine Oil images run on the fixed [demoDay].
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> shoot(WidgetTester tester, String name) async {
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name = 'component_detail_gear_overdue_${size.width.round()}x${size.height.round()}';
    testWidgets(name, (tester) => onDemoDay(() async {
      await pumpDetail(tester, size: size);
      await shoot(tester, name);
    }));
  }

  testWidgets('component_detail_gear_overdue_360x780_text130', (tester) => onDemoDay(() async {
    await pumpDetail(tester, textScale: 1.3);
    await shoot(tester, 'component_detail_gear_overdue_360x780_text130');
  }));

  testWidgets('component_detail_engine_due_soon_360x780', (tester) => onDemoDay(() async {
    await pumpDetail(tester, component: 'engine');
    await shoot(tester, 'component_detail_engine_due_soon_360x780');
  }));

  for (final (key, name) in const [
    ('cvt', 'component_detail_cvt_never_serviced_360x780'),
    ('air', 'component_detail_air_on_track_360x780'),
  ]) {
    testWidgets(name, (tester) async {
      await pumpDetail(tester, component: key);
      await shoot(tester, name);
    });
  }
}
