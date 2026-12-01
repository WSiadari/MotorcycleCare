import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_camera.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_labels.dart';
import 'package:motorcyclecare/screens/auth/welcome/guide.dart';
import 'package:motorcyclecare/screens/auth/welcome/guide_layer.dart';
import 'package:motorcyclecare/screens/auth/welcome/mascot.dart';
import 'package:motorcyclecare/screens/auth/welcome/welcome_demo.dart';
import 'package:motorcyclecare/screens/auth/welcome/welcome_layout.dart';
import 'package:motorcyclecare/utils/format.dart';

import 'welcome_support.dart';

/// The sentence as read (non-breaking spaces as spaces).
String said(GuideTopic t, int km) => Guide.line(t, km)!.text.replaceAll(Guide.nbsp, ' ');

const parts = ['brake_pads', 'engine_oil', 'air_filter', 'spark_plug'];
final topics = [GuideTopic.wide, GuideTopic.apart, for (final p in parts) GuideTopic.part(p)];

bool hits(Rect a, Rect b) => a.deflate(0.5).overlaps(b);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    FigureText.prewarm();
    GuideBalloon.span(Guide.line(GuideTopic.wide, 0)!);
    await GoogleFonts.pendingFonts();
  });

  group('balloon sentences', () {
    const km = WelcomeDemo.odometerKm;

    test('read as the scenario table at 12,750 km', () {
      expect(said(GuideTopic.wide, km), 'Hi! 2 parts need your attention.');
      expect(said(const GuideTopic.part('brake_pads'), km), 'Brake pads are 250 km overdue. Service now.');
      expect(said(const GuideTopic.part('engine_oil'), km), 'Engine oil change due in 250 km.');
      expect(said(const GuideTopic.part('air_filter'), km), "Air filter's good for 2,250 km.");
      expect(said(const GuideTopic.part('spark_plug'), km), 'Spark plugs are fine, 3,250 km to go.');
      expect(Guide.line(GuideTopic.apart, km), isNull, reason: 'the bike apart has no balloon');
    });

    test('every figure comes from ComponentStatus.calculate, with a thousands separator, kept with its unit', () {
      for (final kmAt in [0, 3000, 9000, 11200, 12750, 13600, 15800, 17500, 20000]) {
        for (final c in WelcomeDemo.components) {
          final line = Guide.line(GuideTopic.part(c.anchor), kmAt)!;
          final st = WelcomeDemo.statusAt(c, kmAt);
          final numbers = [for (final r in line.runs) if (r.kind == GuideRunKind.number) r.text];
          if (numbers.isEmpty) continue; // overdue by date only
          expect(numbers, [fmtNum(st.kmLeft(kmAt).abs())], reason: '${c.anchor} at $kmAt');
          expect(line.text, contains('${numbers.single}${Guide.nbsp}km'));
        }
      }
    });

    test('at most ten words; is or are as the part needs', () {
      for (final kmAt in [0, 6000, 9000, 12750, 13600, 15800, 20000]) {
        for (final t in topics) {
          final l = Guide.line(t, kmAt);
          if (l == null) continue;
          expect(l.text.replaceAll(Guide.nbsp, ' ').split(' ').length, lessThanOrEqualTo(10), reason: l.text);
        }
      }
      // scrubbed statuses: singular and plural forms
      expect(said(const GuideTopic.part('engine_oil'), 13500), 'Engine oil is 500 km overdue. Service now.');
      expect(said(const GuideTopic.part('brake_pads'), 11000), 'Brake pad change due in 1,500 km.');
      expect(said(const GuideTopic.part('brake_pads'), 6000), 'Brake pads are fine, 6,500 km to go.');
      expect(said(const GuideTopic.part('engine_oil'), 10500), "Engine oil's good for 2,500 km.");
      expect(said(const GuideTopic.part('spark_plug'), 16500), 'Spark plugs are 500 km overdue. Service now.');
      expect(said(const GuideTopic.part('air_filter'), 13500), 'Air filter change due in 1,500 km.');
    });

    test('the wide shot counts the parts that need attention', () {
      expect(said(GuideTopic.wide, 6000), 'Hi! All parts are on track.');
      expect(said(GuideTopic.wide, 11000), 'Hi! 1 part needs your attention.');
      expect(said(GuideTopic.wide, 13500), 'Hi! 3 parts need your attention.');
      expect(said(GuideTopic.wide, 16500), 'Hi! 4 parts need your attention.');
    });

    test('the status word is in its status colour', () {
      for (final c in WelcomeDemo.components) {
        final line = Guide.line(GuideTopic.part(c.anchor), WelcomeDemo.odometerKm)!;
        final st = WelcomeDemo.statusAt(c, WelcomeDemo.odometerKm).status;
        final status = line.runs.where((r) => r.kind == GuideRunKind.status).single;
        expect(status.status, st);
        expect(status.text, switch (st) {
          MaintenanceStatus.overdue => 'overdue',
          MaintenanceStatus.dueSoon => 'due',
          MaintenanceStatus.onTrack => anyOf('good', 'fine'),
        });
      }
    });
  });

  group('expressions', () {
    test('overview greets, the bike apart wows, a part shows its status', () {
      const km = WelcomeDemo.odometerKm;
      expect(Guide.mood(GuideTopic.wide, km), MascotMood.greet);
      expect(Guide.mood(GuideTopic.apart, km), MascotMood.wow);
      expect(Guide.mood(const GuideTopic.part('brake_pads'), km), MascotMood.worried);
      expect(Guide.mood(const GuideTopic.part('engine_oil'), km), MascotMood.thinking);
      expect(Guide.mood(const GuideTopic.part('air_filter'), km), MascotMood.happy);
      expect(Guide.mood(const GuideTopic.part('spark_plug'), km), MascotMood.happy);
    });

    test('they follow the status of a scrubbed km', () {
      for (final kmAt in [0, 9000, 11000, 13500, 16500, 20000]) {
        for (final c in WelcomeDemo.components) {
          final st = WelcomeDemo.statusAt(c, kmAt).status;
          expect(Guide.mood(GuideTopic.part(c.anchor), kmAt), switch (st) {
            MaintenanceStatus.overdue => MascotMood.worried,
            MaintenanceStatus.dueSoon => MascotMood.thinking,
            MaintenanceStatus.onTrack => MascotMood.happy,
          });
        }
      }
    });
  });

  group('balloon', () {
    test('at most 200 dp wide, its lines even, padding 10 x 12', () {
      for (final scale in [1.0, 1.3]) {
        for (final t in topics) {
          final line = Guide.line(t, WelcomeDemo.odometerKm);
          if (line == null) continue;
          final s = GuideBalloon.measure(line, TextScaler.linear(scale));
          expect(s.width, lessThanOrEqualTo(GuideMetrics.balloonMaxWidth + 0.5), reason: line.text);
          final lines = (s.height - 2 * GuideMetrics.padV) / (18 * scale);
          expect(lines, inInclusiveRange(0.95, 4.05), reason: line.text);
        }
      }
    });
  });

  group('placement', () {
    for (final screen in screens) {
      for (final scale in [1.0, 1.3]) {
        final name = '${screen.width.toInt()}x${screen.height.toInt()} at x$scale';
        test('off the bike, the part, the glyphs, the leader and the header, on screen: $name', () {
          final g = pageGeometry(screen, textScale: scale);
          final d = directorOn(g);
          final comp = composerOn(g);
          final scaler = TextScaler.linear(scale);
          final mw = GuideMetrics.mascotWidth(screen.width);
          for (final t in topics) {
            final line = Guide.line(t, WelcomeDemo.odometerKm);
            final balloon = line == null ? const <Size>[] : GuideBalloon.sizes(line, scaler);
            final spot = comp.guideSpot(t, d, balloons: balloon, side: WelcomeLayout.side);
            final f = d.settledFrame(t.part ?? (t.inspection ? 'inspection' : null));
            final sc = comp.scene(t, f);
            final why = '$t on $name';
            expect(spot.clear, isTrue, reason: why);
            expect(spot.mascot.width, mw);
            expect(spot.mascot.height, closeTo(mw * mascotAspect, 0.01));
            final header = Rect.fromLTWH(0, 0, screen.width, 24 + WelcomeLayout.wordmarkHeight);
            for (final r in [spot.mascot, if (spot.balloon != null) spot.balloon!]) {
              expect(r.top, greaterThanOrEqualTo(g.room.top), reason: '$why: below the header');
              expect(hits(r, header), isFalse, reason: why);
              expect(r.left, greaterThanOrEqualTo(0), reason: why);
              expect(r.right, lessThanOrEqualTo(screen.width), reason: why);
              expect(r.bottom, lessThanOrEqualTo(g.hero.height), reason: '$why: inside the hero');
              for (final o in sc.silhouette) {
                expect(hits(r, o), isFalse, reason: '$why: covers the bike at $o');
              }
              for (final gl in sc.glyphs) {
                expect(r.inflate(4).contains(gl), isFalse, reason: '$why: covers a glyph');
              }
              if (sc.part != null) expect(hits(r, sc.part!), isFalse, reason: '$why: covers the part');
            }
            // at the wide shot the guide keeps off the bike's bounding box too
            if (t == GuideTopic.wide) {
              final bike = g.wideRectToScreen(
                  Rect.fromPoints(g.frameToWide(man.silhouette.topLeft), g.frameToWide(man.silhouette.bottomRight)),
                  g.wide);
              expect(hits(spot.bounds, bike), isFalse, reason: why);
              expect(spot.mascot.right, closeTo(screen.width - WelcomeLayout.side, 0.5), reason: 'top right');
              expect(spot.mascot.top, closeTo(g.room.top + GuideMetrics.inset, 0.5), reason: 'top right');
            }
            // the leader: orthogonal, short, from the glyph to the balloon's edge, not through the mascot
            if (t.part != null) {
              final b = spot.balloon!;
              final route = routeLeader(sc.glyph!, b);
              expect(route.first, sc.glyph);
              expect(leaderLength(route), lessThanOrEqualTo(GuideMetrics.maxLeader), reason: why);
              for (var i = 1; i < route.length; i++) {
                final a = route[i - 1], c = route[i];
                expect(a.dx == c.dx || a.dy == c.dy, isTrue, reason: '$why: orthogonal');
                expect(Rect.fromPoints(a, c).overlaps(spot.mascot.deflate(2)), isFalse, reason: why);
              }
              final end = route.last;
              final onEdge = ((end.dy - b.top).abs() < 0.01 || (end.dy - b.bottom).abs() < 0.01) &&
                      end.dx >= b.left &&
                      end.dx <= b.right ||
                  ((end.dx - b.left).abs() < 0.01 || (end.dx - b.right).abs() < 0.01) &&
                      end.dy >= b.top &&
                      end.dy <= b.bottom;
              expect(onEdge, isTrue, reason: '$why: ends on the balloon edge');
            }
          }
        });
      }
    }

    test('the corner opposite the part comes first', () {
      final g = pageGeometry(const Size(393, 852));
      final d = directorOn(g);
      final comp = composerOn(g);
      for (final p in parts) {
        final t = GuideTopic.part(p);
        final line = Guide.line(t, WelcomeDemo.odometerKm)!;
        final spot = comp.guideSpot(t, d, balloons: GuideBalloon.sizes(line, TextScaler.noScaling));
        final part = comp.scene(t, d.settledFrame(p)).part?.center ?? comp.scene(t, d.settledFrame(p)).glyph!;
        final oppositeX = (spot.mascot.center.dx - g.room.center.dx).sign != (part.dx - g.room.center.dx).sign;
        final oppositeY = (spot.mascot.center.dy - g.room.center.dy).sign != (part.dy - g.room.center.dy).sign;
        expect(oppositeX || oppositeY, isTrue, reason: '$p: the guide stands away from the part');
      }
    });

    test('a spot that still works is kept when the sentence changes', () {
      final g = pageGeometry(const Size(360, 732));
      final d = directorOn(g);
      final comp = composerOn(g);
      const t = GuideTopic.part('engine_oil');
      final a = comp.guideSpot(t, d, balloons: GuideBalloon.sizes(Guide.line(t, 12750)!, TextScaler.noScaling));
      final b = comp.guideSpot(t, d, balloons: GuideBalloon.sizes(Guide.line(t, 13600)!, TextScaler.noScaling), keep: a);
      expect(b.mascot, a.mascot);
      expect(b.balloonLeft, a.balloonLeft);
    });

    test('56 dp on screens narrower than 360 dp, 64 dp otherwise', () {
      expect(GuideMetrics.mascotWidth(359), 56);
      expect(GuideMetrics.mascotWidth(360), 64);
      expect(GuideMetrics.mascotWidth(412), 64);
    });
  });

  group('walk', () {
    test('a shallow arc above the straight line, ending on the spots', () {
      const a = Offset(40, 200), b = Offset(300, 90);
      expect(guidePath(a, b, 0), a);
      expect(guidePath(a, b, 1), b);
      final mid = guidePath(a, b, 0.5);
      expect(mid.dy, lessThan((a.dy + b.dy) / 2), reason: 'arcs upward');
      var last = a;
      for (var t = 0.05; t <= 1.0001; t += 0.05) {
        final p = guidePath(a, b, t);
        expect((p - last).distance, lessThan(40), reason: 'no jump');
        last = p;
      }
    });
  });

  test('the mascot aspect constant matches mascot.json', () {
    final g = pageGeometry(const Size(360, 780));
    expect(g.room.top, 72);
    // mascot.json: "aspect"
    expect(mascotAspect, closeTo(0.95987, 1e-5));
  });

  test('the bike aspect of the page layout matches the manifest', () {
    final s = man.standing;
    final aspect = s.height * man.frameSize.height / (s.width * man.frameSize.width);
    expect(WelcomeLayout.bikeAspect, closeTo(aspect, 0.002));
  });

  test('wide shot: the bike at 92 % of the content width (less only on short screens), 14 dp above the bar', () {
    for (final screen in screens) {
      final g = pageGeometry(screen);
      final bike = g.wideRectToScreen(
          Rect.fromPoints(g.frameToWide(man.standing.topLeft), g.frameToWide(man.standing.bottomRight)), g.wide);
      final content = screen.width - 2 * WelcomeLayout.side;
      expect(bike.width, lessThanOrEqualTo(content * StageGeometry.wideBikeWidth + 0.5));
      expect(bike.bottom, closeTo(g.hero.height - StageGeometry.floorGap, 0.5), reason: '$screen');
      if (screen.height >= 780) {
        expect(bike.width / content, greaterThan(0.84), reason: '$screen');
      }
      if (screen.height >= 852) expect(bike.width, closeTo(content * StageGeometry.wideBikeWidth, 0.5));
    }
  });
}
