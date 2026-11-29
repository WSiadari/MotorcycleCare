import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_camera.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_manifest.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_timeline.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_labels.dart';
import 'package:motorcyclecare/screens/auth/welcome/focus_director.dart';
import 'package:motorcyclecare/screens/auth/welcome/inspection.dart';
import 'package:motorcyclecare/screens/auth/welcome/welcome_layout.dart';

final man = FigureManifest.parse(File('assets/welcome/manifest.json').readAsStringSync());

StageGeometry geometry(Size hero, {double top = 72}) => StageGeometry.of(
      hero,
      top: top,
      frameAspect: man.aspect,
      bikeWidthFraction: man.bikeWidthFraction,
      bike: man.assembledBounds,
    );

const sizes = [Size(360, 640), Size(360, 732), Size(360, 780), Size(393, 852), Size(412, 915)];

/// Hero heights the page gives these screens (see WelcomeLayout): about 300 dp on short screens.
double heroFor(Size s) => (s.height * 0.52).clamp(300.0, 500.0) - (s.height < 800 ? 40 : 0);

/// Stage of the real page layout for a screen (status bar 24 dp) and text scale.
StageGeometry pageGeometry(Size s, {double textScale = 1}) {
  final l = WelcomeLayout.of(
      MediaQueryData(size: s, padding: const EdgeInsets.only(top: 24), textScaler: TextScaler.linear(textScale)));
  return geometry(Size(s.width, l.hero), top: 24 + WelcomeLayout.wordmarkHeight);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    FigureText.prewarm();
    await GoogleFonts.pendingFonts();
  });

  group('inspection framing', () {
    for (final scale in const [1.0, 1.3]) {
      for (final s in sizes) {
        test(
            'every part of the bike apart stays on screen, 12 dp in, at ${s.width.toInt()}x${s.height.toInt()} x$scale',
            () {
          final g = pageGeometry(s, textScale: scale);
          final cam = CameraRig.inspectionCamera(g, man);
          expect(cam.zoom, inInclusiveRange(0.85, 1.0));
          final apart = FigureTimeline.at(Acts.total, man,
              panels: {for (final p in man.panels) p.id: 1.0},
              liftOverrides: Inspection.parts.map((k, v) => MapEntry(k, v)));
          final rects = <String, Rect>{
            'base': g.wideRectToScreen(FigureGeometry.rectToScreen(man.baseShadowed.box, g.box), cam),
            for (final l in man.layers) l.id: g.wideRectToScreen(apart.layerDestRect(l, l.isolated, g.box), cam),
          };
          for (final e in rects.entries) {
            final r = e.value;
            expect(r.left, greaterThanOrEqualTo(12 - 0.5), reason: e.key);
            expect(r.right, lessThanOrEqualTo(s.width - 12 + 0.5), reason: e.key);
            expect(r.top, greaterThanOrEqualTo(24 + 12 - 0.5), reason: '${e.key} under the status bar');
            expect(r.bottom, lessThanOrEqualTo(g.hero.height - 12 + 0.5), reason: e.key);
          }
        });
      }
    }
  });

  group('wide shot', () {
    for (final s in sizes) {
      test('bike at most 90 % of the width, inside the room, at ${s.width.toInt()}x${s.height.toInt()}', () {
        final g = geometry(Size(s.width, heroFor(s)));
        final bike =
            Rect.fromPoints(g.frameToWide(man.assembledBounds.topLeft), g.frameToWide(man.assembledBounds.bottomRight));
        final bikeW = (man.baseShadowed.box.width) * g.box.width;
        expect(bikeW, lessThanOrEqualTo(s.width * 0.9 + 0.5));
        expect(bike.top, greaterThanOrEqualTo(g.room.top - 0.5));
        expect(bike.bottom, lessThanOrEqualTo(g.room.bottom + 0.5));
        expect(g.wide.zoom, 1);
        // the wide camera maps every point to itself
        final p = g.frameToWide(const Offset(0.3, 0.6));
        expect((g.wideToScreen(p, g.wide) - p).distance, lessThan(1e-9));
      });
    }
  });

  group('camera moves', () {
    final g = geometry(const Size(360, 300));
    const a = FigureCamera(Offset(0.3, 0.6), 2.2);
    const b = FigureCamera(Offset(0.55, 0.35), 2.2);

    test('start and end on the shots; eased in between', () {
      final m = CameraMove.between(a, b, g);
      expect(m.at(0), a);
      expect(m.at(1), b);
      final mid = m.at(0.5);
      expect(mid.center.dx, inExclusiveRange(a.center.dx, b.center.dx));
    });

    test('long moves dip the zoom (about 15 %) in the middle; short ones do not', () {
      final far = CameraMove.between(
          const FigureCamera(Offset(0.25, 0.67), 2.2), const FigureCamera(Offset(0.75, 0.35), 2.2), g);
      final near = CameraMove.between(a, const FigureCamera(Offset(0.32, 0.6), 2.2), g);
      expect(far.dip, closeTo(0.15, 0.02));
      expect(far.at(0.5).zoom, lessThan(2.2 * 0.9));
      expect(near.dip, 0);
      expect(near.at(0.5).zoom, closeTo(2.2, 1e-9));
    });

    test('900-1,100 ms by distance', () {
      expect(CameraMove.between(a, a, g).duration.inMilliseconds, 900);
      final far =
          CameraMove.between(const FigureCamera(Offset(0.1, 0.7), 2.4), const FigureCamera(Offset(0.9, 0.3), 2.4), g);
      expect(far.duration.inMilliseconds, 1100);
    });

    test('zoom stays within 1.0-2.6 and the centre on the bike', () {
      final c = g.clamp(const FigureCamera(Offset(-0.5, 2), 4));
      expect(c.zoom, FigureCamera.maxZoom);
      expect(g.bike.contains(c.center) || g.bike.inflate(1e-9).contains(c.center), isTrue);
      expect(g.clamp(const FigureCamera(Offset(0.5, 0.5), 0.3)).zoom, FigureCamera.minZoom);
      final m = CameraMove(g.wide, g.wide, duration: const Duration(seconds: 1), dip: 0.15);
      for (var t = 0.0; t <= 1; t += 0.05) {
        expect(m.at(t).zoom, greaterThanOrEqualTo(FigureCamera.minZoom));
      }
    });

    test('the stage matrix and the point mapping agree', () {
      final g2 = geometry(const Size(393, 400));
      const cam = FigureCamera(Offset(0.4, 0.55), 2.3);
      final p = g2.frameToWide(const Offset(0.62, 0.41));
      final viaMatrix = MatrixUtils.transformPoint(g2.matrix(cam), p);
      final viaMap = g2.wideToScreen(p, cam);
      expect((viaMatrix - viaMap).distance, lessThan(1e-6));
    });
  });

  group('focus targets', () {
    for (final s in sizes) {
      test('each part lands on its place, zoom 2.0-2.4, at ${s.width.toInt()}x${s.height.toInt()}', () {
        final g = geometry(Size(s.width, heroFor(s)));
        final rig = CameraRig.of(g, man, focusSpecs);
        final wide = FigureTimeline.wide(man);
        for (final e in rig.targets.entries) {
          final spec = focusSpecs[e.key]!;
          expect(e.value.zoom, inInclusiveRange(2.0, 2.4), reason: e.key);
          final part = CameraRig.partCentre(man, e.key, wide);
          final onScreen = g.frameToScreen(part, e.value);
          expect((onScreen - g.inRoom(spec.place)).distance, lessThan(1.5), reason: e.key);
        }
        // a part on the left of the bike moves the camera left, one on the right moves it right
        final brake = rig.targets['brake_pads']!.center.dx, spark = rig.targets['spark_plug']!.center.dx;
        expect(brake, lessThan(rig.wide.center.dx));
        expect(spark, greaterThan(brake));
      });
    }
  });
}
