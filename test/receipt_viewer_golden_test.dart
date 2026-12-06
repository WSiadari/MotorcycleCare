import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/models/models.dart';

import 'receipt_viewer_support.dart';

/// The receipt viewer: a record without a photo (the Vario's 14 Jun 2026 service) at 360 x 780 and 320 x 640,
/// and a receipt photo (test/fixtures/receipt_photo.png, as a file on this device) at 360 x 780 with its hint.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> shoot(WidgetTester tester, String name) async {
    await settle(tester, rounds: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  for (final size in const [Size(360, 780), Size(320, 640)]) {
    final name = 'receipt_viewer_unavailable_${size.width.round()}x${size.height.round()}';
    testWidgets(name, (tester) async {
      await pumpReceipt(tester, size: size, build: (app) => demoRecord(app, 'r2'));
      await shoot(tester, name);
    });
  }

  testWidgets('receipt_viewer_photo_360x780', (tester) async {
    await pumpReceipt(tester,
        build: (app) => demoRecord(app, 'r2',
            receipt: ServiceReceipt(recordId: 'r2', fileName: 'nota_ahass_140626.jpg', localPath: receiptPhoto)));
    await shoot(tester, 'receipt_viewer_photo_360x780');
  });
}
