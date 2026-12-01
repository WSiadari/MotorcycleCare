import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/screens/auth/welcome/mascot.dart';

Future<MascotAssets> load(WidgetTester tester, double dpr) async {
  late MascotAssets a;
  await tester.runAsync(() async {
    a = await MascotAssets.load(rootBundle, ImageConfiguration(devicePixelRatio: dpr));
  });
  addTearDown(a.dispose);
  return a;
}

/// The mascot at 64 dp on the studio colour, drawn at [dpr] (1x and 3x), with a [mood] or (null) the
/// original face image.
Future<void> pumpFace(WidgetTester tester, MascotAssets a, MascotMood? mood, double dpr) async {
  tester.view.physicalSize = const Size(400, 400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(Directionality(
    textDirection: TextDirection.ltr,
    child: Align(
      alignment: Alignment.topLeft,
      child: RepaintBoundary(
        child: ColoredBox(
          color: const Color(0xFFF3EEE8),
          child: CustomPaint(
            size: Size(64 * dpr, 64 * dpr * mascotAspect),
            painter: MascotPainter(assets: a, mood: mood ?? MascotMood.greet, originalFace: mood == null),
          ),
        ),
      ),
    ),
  ));
}

void main() {
  test('blank-face body and original face, 2.0x and 3.0x, each at most 60 KB', () {
    for (final dir in ['assets/welcome/mascot', 'assets/welcome/mascot/3.0x']) {
      for (final f in ['mascot_body.webp', 'mascot_default.webp']) {
        final file = File('$dir/$f');
        expect(file.existsSync(), isTrue, reason: file.path);
        expect(file.lengthSync(), lessThanOrEqualTo(60 * 1024), reason: file.path);
      }
    }
  });

  test('the face is described: two eyes with a highlight, a mouth with its tongue, two cheeks', () {
    final face = MascotFace.parse(File('assets/welcome/mascot/mascot.json').readAsStringSync());
    expect(face.eyes, hasLength(2));
    expect(face.lights, hasLength(2));
    expect(face.cheeks, hasLength(2));
    expect(face.mouth.points, isNotEmpty);
    expect(face.tongue.points, isNotEmpty);
    expect(face.aspect, closeTo(mascotAspect, 1e-5));
    // eyes left and right of the mouth, cheeks outside the eyes
    expect(face.eyes[0].centre.dx, lessThan(face.mouth.centre.dx));
    expect(face.eyes[1].centre.dx, greaterThan(face.mouth.centre.dx));
    expect(face.cheeks[0].centre.dx, lessThan(face.eyes[0].centre.dx));
    expect(face.cheeks[1].centre.dx, greaterThan(face.eyes[1].centre.dx));
  });

  // the faces the app draws, at 1x and 3x; tools/welcome_render/mascot_compare.py lays the greeting next
  // to the original face (.review/mascot_face_compare.png)
  for (final dpr in const [1.0, 3.0]) {
    for (final mood in [null, ...MascotMood.values]) {
      final name = 'face_${mood?.name ?? 'original'}_x${dpr.toInt()}';
      testWidgets(name, (tester) async {
        final a = await load(tester, dpr);
        await pumpFace(tester, a, mood, dpr);
        await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('goldens/mascot/$name.png'));
      });
    }
  }

  testWidgets('blinking closes the eyes; talking moves the mouth; moods crossfade', (tester) async {
    final a = await load(tester, 3);
    MascotPainter p({double blink = 0, double talk = 0, MascotMood? from, double t = 1}) =>
        MascotPainter(assets: a, mood: MascotMood.happy, from: from, moodT: t, blink: blink, talk: talk);
    expect(p().shouldRepaint(p(blink: 1)), isTrue);
    expect(p().shouldRepaint(p(talk: 0.5)), isTrue);
    expect(p().shouldRepaint(p(from: MascotMood.worried, t: 0.5)), isTrue);
    expect(p().shouldRepaint(p()), isFalse);
  });
}
