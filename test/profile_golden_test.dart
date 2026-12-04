import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'profile_support.dart';

/// Profile & Settings with the demo owner and no photo, at 360 x 780 and 320 x 640, the same with text at 130 %,
/// and the photo sheet open. The role line depends on today's date only through the demo data, so these images
/// are regenerated with --update-goldens when the demo data moves on.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name = 'profile_no_photo_${size.width.round()}x${size.height.round()}';
    testWidgets(name, (tester) async {
      await pumpProfile(tester, size: size);
      await settle(tester, rounds: 2);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    });
  }

  testWidgets('profile_no_photo_360x780_text130', (tester) async {
    await pumpProfile(tester, textScale: 1.3);
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/profile_no_photo_360x780_text130.png'));
  });

  testWidgets('profile_photo_sheet_360x780', (tester) async {
    await pumpProfile(tester);
    await tester.tap(find.byKey(const ValueKey('profile-avatar')));
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/profile_photo_sheet_360x780.png'));
  });
}
