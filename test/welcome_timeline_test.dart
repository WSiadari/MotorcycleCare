import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_manifest.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_timeline.dart';
import 'package:motorcyclecare/screens/auth/welcome/welcome_demo.dart';

FigureManifest loadManifest() => FigureManifest.parse(File('assets/welcome/manifest.json').readAsStringSync());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  final man = loadManifest();

  group('km and lift', () {
    test('odometer rolls only during the kilometres act', () {
      expect(FigureTimeline.kmAt(0), 0);
      expect(FigureTimeline.kmAt(Acts.kmStart), 0);
      expect(FigureTimeline.kmAt(Acts.kmEnd), WelcomeDemo.odometerKm);
      expect(FigureTimeline.kmAt(Acts.total), WelcomeDemo.odometerKm);
      var prev = -1.0;
      for (var t = Acts.kmStart; t <= Acts.kmEnd; t += 20) {
        final km = FigureTimeline.kmAt(t);
        expect(km, greaterThanOrEqualTo(prev));
        prev = km;
      }
    });

    test('wear below 80 % does not lift, 80-100 % lifts a quarter, from 100 % fully', () {
      expect(FigureTimeline.liftForWear(0), 0);
      expect(FigureTimeline.liftForWear(79.9), 0);
      expect(FigureTimeline.liftForWear(80), 0.25);
      expect(FigureTimeline.liftForWear(99.9), 0.25);
      expect(FigureTimeline.liftForWear(100), 1);
      expect(FigureTimeline.liftForWear(180), 1);
    });

    test('target lifts at the demo odometer', () {
      final l = FigureTimeline.targetLifts(12750);
      expect(l['engine_oil'], 0.25);
      expect(l['brake_pads'], 1);
      expect(l['air_filter'], 0);
      expect(l['spark_plug'], 0);
    });

    test('below the last service there is no lift', () {
      final l = FigureTimeline.targetLifts(1000);
      expect(l.values.every((v) => v == 0), isTrue);
    });

    test('scrubbed lifts always agree with the computed status', () {
      for (var km = 0; km <= WelcomeDemo.maxKm; km += 125) {
        final lifts = FigureTimeline.targetLifts(km);
        for (final c in WelcomeDemo.components) {
          final st = WelcomeDemo.statusAt(c, km).status;
          final lift = lifts[c.anchor]!;
          switch (st) {
            case MaintenanceStatus.onTrack:
              expect(lift, 0, reason: '${c.ruleKey} at $km');
            case MaintenanceStatus.dueSoon:
              expect(lift, 0.25, reason: '${c.ruleKey} at $km');
            case MaintenanceStatus.overdue:
              expect(lift, 1, reason: '${c.ruleKey} at $km');
          }
        }
      }
    });

    test('the intro settles on the demo lifts after the kilometres act', () {
      final s = FigureTimeline.at(Acts.kmEnd + 600, man);
      expect(s.componentLift('engine_oil'), closeTo(0.25, 0.01));
      expect(s.componentLift('brake_pads'), closeTo(1, 0.01));
      expect(s.componentLift('air_filter'), closeTo(0, 0.01));
    });

    test('wide composition: panels closed, brakes out, oil a quarter out, nothing hidden', () {
      final s = FigureTimeline.wide(man);
      for (final p in man.panels) {
        expect(s.panel(p.id), 0);
      }
      expect(s.componentLift('brake_pads'), closeTo(1, 0.01));
      expect(s.componentLift('engine_oil'), closeTo(0.25, 0.01));
      expect(s.hidden, isEmpty);
      expect(s.veil, 0);
    });

    test('status glyphs light up as the odometer passes each last service', () {
      for (final c in WelcomeDemo.components) {
        final t = FigureTimeline.timeAtKm(c.lastServiceKm.toDouble())!;
        expect(FigureTimeline.at(t - 50, man).glyph(c.anchor), 0, reason: c.anchor);
        expect(FigureTimeline.at(t + 250, man).glyph(c.anchor), 1, reason: c.anchor);
      }
      // the intro holds the inspection after the kilometres act
      expect(Acts.inspectionStart, greaterThanOrEqualTo(Acts.kmEnd));
      expect(Acts.total, Acts.inspectionStart + 4500);
    });

    test('the loop opens panels, dims the bike and hides the part that came out', () {
      final s = FigureTimeline.at(Acts.total, man,
          panels: const {'tank': 0.5}, veil: 0.15, lit: 1, hidden: const {'air_filter'});
      expect(s.panel('tank'), 0.5);
      expect(s.panel('seat'), 0);
      expect(s.veil, 0.15);
      expect(s.lit, 1);
      expect(s.hidden, {'air_filter'});
    });
  });
}
