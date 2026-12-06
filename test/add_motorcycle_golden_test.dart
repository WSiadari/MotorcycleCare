import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'add_motorcycle_support.dart';

/// Add motorcycle for the demo owner: the empty form at 360 x 780 and 320 x 640, a matic chosen (also with text
/// at 130 %), the catalog sheet open, and the saved state.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> shoot(String name) =>
      expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/add_motorcycle_$name.png'));

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name = 'empty_${size.width.round()}x${size.height.round()}';
    testWidgets(name, (tester) async {
      await pumpAdd(tester, size: size);
      await shoot(name);
    });
  }

  testWidgets('matic_360x780', (tester) async {
    await pumpAdd(tester);
    await choose(tester, 'vario');
    await tester.runAsync(() => precacheImage(
        const AssetImage('assets/bikes/matic.webp'), tester.element(find.byKey(const ValueKey('chosen-model')))));
    await settle(tester, rounds: 2);
    await shoot('matic_360x780');
  });

  testWidgets('matic_360x780_text130', (tester) async {
    await pumpAdd(tester, textScale: 1.3);
    await choose(tester, 'vario');
    await tester.runAsync(() => precacheImage(
        const AssetImage('assets/bikes/matic.webp'), tester.element(find.byKey(const ValueKey('chosen-model')))));
    // back to the top (choosing scrolled the form)
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 1000));
    await settle(tester, rounds: 2);
    await shoot('matic_360x780_text130');
  });

  testWidgets('sheet_360x780', (tester) async {
    await pumpAdd(tester);
    await choose(tester, 'vario');
    await tapKey(tester, 'change-model');
    await shoot('sheet_360x780');
  });

  testWidgets('saved_360x780', (tester) async {
    await pumpAdd(tester);
    await choose(tester, 'vario');
    await fill(tester, plate: 'B 1234 ABC', odometer: '1500');
    await save(tester);
    await shoot('saved_360x780');
  });
}
