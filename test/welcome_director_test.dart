import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_camera.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_manifest.dart';
import 'package:motorcyclecare/screens/auth/welcome/focus_director.dart';
import 'package:motorcyclecare/screens/auth/welcome/inspection.dart';
import 'package:motorcyclecare/theme/motion.dart';

final man = FigureManifest.parse(File('assets/welcome/manifest.json').readAsStringSync());

StageGeometry geometry(Size screen) => StageGeometry.of(
      Size(screen.width, 300),
      top: 72,
      frameAspect: man.aspect,
      bikeWidthFraction: man.bikeWidthFraction,
      bike: man.assembledBounds,
    );

FocusDirector director({bool reducedMotion = false, bool autoAdvance = true}) => FocusDirector(
      rig: CameraRig.of(geometry(const Size(360, 780)), man, focusSpecs),
      reducedMotion: reducedMotion,
      autoAdvance: autoAdvance,
    );

/// Values seen while sampling every [step] ms over [ms] (consecutive repeats collapsed).
List<T> sequence<T>(FocusDirector d, double from, double ms, T Function(DirectorFrame) of, {double step = 50}) {
  final seen = <T>[];
  for (var t = from; t <= from + ms; t += step) {
    final v = of(d.sample(t));
    if (seen.isEmpty || seen.last != v) seen.add(v);
  }
  return seen;
}

const order = ['brake_pads', 'engine_oil', 'air_filter', 'spark_plug'];

/// Loop time at which [key] first comes into focus after [from].
double firstFocus(FocusDirector d, String key, {double from = 0, double step = 10}) {
  for (var t = from; t < from + 60000; t += step) {
    if (d.sample(t).focus == key) return t;
  }
  throw StateError('$key never focused');
}

void main() {
  final inspection = Inspection.openMs + Inspection.holdMs + Inspection.closeMs;

  group('loop', () {
    test('runs by service priority and repeats without end (3 cycles)', () {
      final d = director()..start(0);
      expect(d.order, order);
      final seq = sequence(d, 0, 90000, (f) => f.focus);
      final cycle = [null, ...order];
      expect(seq.take(15).toList(), [...cycle, ...cycle, ...cycle]);
    });

    test('every cycle holds the inspection: wide 2 s, inspection, the four parts, zoom-out (3 cycles)', () {
      final d = director()..start(0);
      final shots = sequence(d, 0, 90000, (f) => f.shot);
      final cycle = [
        Shot.overview,
        Shot.inspectOpen,
        Shot.inspectHold,
        Shot.inspectClose,
        for (var i = 0; i < 4; i++) ...[Shot.focusIn, Shot.hold, Shot.focusOut],
        Shot.zoomOut,
      ];
      expect(shots.take(3 * cycle.length).toList(), [...cycle, ...cycle, ...cycle]);
    });

    test('one cycle lasts about 28 s; the first part comes after the wide shot and the inspection', () {
      final d = director()..start(0);
      final first = firstFocus(d, 'brake_pads');
      final second = firstFocus(d, 'brake_pads', from: first + 25000);
      expect(first, closeTo(Motion.overviewHold.inMilliseconds + inspection, 20));
      expect(second - first, inInclusiveRange(25000, 30000));
    });

    test('the wide shot and the hold of the bike apart stand still (no frames needed)', () {
      final d = director()..start(0);
      expect(d.sample(1000).moving, isFalse);
      expect(d.nextChange(1000), 2000);
      final apart = d.sample(2000 + Inspection.openMs + 700);
      expect(apart.shot, Shot.inspectHold);
      expect(apart.moving, isFalse);
    });

    test('hold: the part is out, the label is shown, the part floats about 2 dp', () {
      final d = director()..start(0);
      var maxFloat = 0.0;
      DirectorFrame? hold;
      for (var t = 6500.0; t < 12000; t += 20) {
        final f = d.sample(t);
        if (f.shot == Shot.hold) {
          hold ??= f;
          maxFloat = maxFloat < f.float.abs() ? f.float.abs() : maxFloat;
        }
      }
      expect(hold!.pop, 1);
      expect(hold.label, 1);
      expect(hold.focus, 'brake_pads');
      expect(maxFloat, closeTo(2, 0.05));
    });

    test('the camera moves without jumps over two cycles (zoom within 0.85-2.6)', () {
      final d = director()..start(0);
      var prev = d.sample(0).camera;
      for (var t = 16.0; t < 60000; t += 16) {
        final c = d.sample(t).camera;
        expect((c.center - prev.center).distance, lessThan(0.02), reason: 'at $t');
        expect((c.zoom - prev.zoom).abs(), lessThan(0.06), reason: 'at $t');
        expect(c.zoom, inInclusiveRange(FigureCamera.minZoom, FigureCamera.maxZoom));
        prev = c;
      }
    });

    test('the part starts to come out when the camera is 70 % there', () {
      final d = director()..start(0);
      final start = firstFocus(d, 'brake_pads', step: 1);
      double? popStart;
      for (var t = start; t < start + 2000; t += 5) {
        if (d.sample(t).pop > 0.001) {
          popStart = t;
          break;
        }
      }
      final move = d.rig.move(d.rig.wide, d.rig.targets['brake_pads']!);
      expect(popStart! - start, closeTo(Motion.popStartAt * move.ms, 10));
    });
  });

  group('inspection', () {
    test('the intro goes from the kilometres act straight into it, then to the parts', () {
      final d = director()..start(0, atInspection: true);
      expect(d.sample(0).shot, Shot.inspectOpen);
      expect(firstFocus(d, 'brake_pads'), closeTo(inspection, 20));
    });

    test('panels come off in order, 80 ms apart, and reach their full offset for the hold', () {
      final d = director()..start(0, atInspection: true);
      final ids = d.rig.panels;
      expect(ids, Inspection.panelOrder);
      for (var i = 0; i < ids.length; i++) {
        final t = i * 80.0;
        expect(d.sample(t + 1).panels[ids[i]], lessThan(0.05), reason: '${ids[i]} starts at $t');
        expect(d.sample(t + 120).panels[ids[i]], greaterThan(0.1), reason: '${ids[i]} moving after $t');
        if (i + 1 < ids.length) expect(d.sample(t + 40).panels[ids[i + 1]], 0);
      }
      final hold = d.sample(Inspection.openMs + 100);
      expect(hold.shot, Shot.inspectHold);
      expect(hold.panels.values.every((v) => v == 1), isTrue);
      expect(hold.parts, 1);
      expect(hold.camera.zoom, inInclusiveRange(0.85, 1));
    });

    test('going back together in reverse order; healthy parts seat, the rest returns to today', () {
      final d = director()..start(0, atInspection: true);
      final ids = d.rig.panels;
      final close = Inspection.openMs + Inspection.holdMs;
      // the tail (last off) closes first
      final early = d.sample(close + 120);
      expect(early.panels[ids.last]!, lessThan(early.panels[ids.first]!));
      final done = d.sample(close + Inspection.closeMs - 1);
      expect(done.panels.values.every((v) => v < 0.01), isTrue);
      expect(done.parts, lessThan(0.01));
      expect(d.sample(close + Inspection.closeMs + 1).camera.zoom, greaterThanOrEqualTo(1));
    });

    test('a tap during it: the bike goes back together in 300 ms, then the camera moves to the part', () {
      final d = director()..start(0);
      final t = 2000 + Inspection.openMs + 500;
      final before = d.sample(t);
      expect(before.inspecting, isTrue);
      d.tap('air_filter', t);
      final now = d.sample(t);
      expect(now.camera, before.camera);
      expect(now.focus, 'air_filter');
      final together = d.sample(t + Inspection.quickMs - 1);
      expect(together.panels.values.every((v) => v < 0.02), isTrue);
      expect(d.sample(t + Inspection.quickMs + 1).shot, Shot.focusIn);
      expect(firstFocus(d, 'spark_plug', from: t), greaterThan(t + Motion.loopResumeIdle.inMilliseconds));
    });

    test('a scrub during it closes the bike in 300 ms, then the loop stands still', () {
      final d = director()..start(0);
      final t = 2000 + Inspection.openMs + 200;
      d.freeze(t, animate: true);
      expect(d.sample(t + 100).moving, isTrue);
      final still = d.sample(t + 400);
      expect(still.moving, isFalse);
      expect(still.panels.values.every((v) => v < 0.02), isTrue);
      expect(d.sample(t + 9000).panels.values.every((v) => v < 0.02), isTrue);
      d.thaw(t + 9000);
      expect(firstFocus(d, 'brake_pads', from: t + 9000), lessThan(t + 9000 + 50));
    });
  });

  group('taps', () {
    test('a tap cuts in at any step, from where the camera is, without a jump', () {
      final d = director()..start(0);
      final t = firstFocus(d, 'brake_pads') + 1000;
      final before = d.sample(t);
      expect(before.pop, greaterThan(0));
      d.tap('air_filter', t);
      final after = d.sample(t);
      expect(after.focus, 'air_filter');
      expect((after.camera.center - before.camera.center).distance, lessThan(1e-9));
      expect(after.camera.zoom, closeTo(before.camera.zoom, 1e-9));
      // the brake caliper that was coming out goes back before the air box comes out
      expect(after.popKey, before.popKey);
    });

    test('the tapped part stays until 6 s after the tap, then the loop goes on with the next part', () {
      final d = director()..start(0);
      d.tap('air_filter', 1000);
      expect(d.sample(6900).focus, 'air_filter');
      expect(d.sample(6900).shot, Shot.hold);
      final seq = sequence(d, 6900, 9000, (f) => f.focus);
      expect(seq.first, 'air_filter');
      expect(seq[1], 'spark_plug');
    });

    test('tapping the part in focus again extends its hold', () {
      final d = director()..start(0);
      d.tap('engine_oil', 1000);
      d.tap('engine_oil', 5000);
      expect(d.sample(10900).focus, 'engine_oil');
    });

    test('a tap on empty space goes back to the wide shot, which stays 6 s', () {
      final d = director()..start(0);
      d.tap('engine_oil', 1000);
      d.tapEmpty(4000);
      final wide = d.sample(5100);
      expect(wide.focus, isNull);
      expect(wide.camera, d.rig.wide);
      expect(d.sample(9900).focus, isNull);
      final seq = sequence(d, 9900, 6000, (f) => f.focus);
      expect(seq.where((f) => f != null).first, 'air_filter', reason: 'continues after the last part in focus');
    });
  });

  group('freeze and lifecycle', () {
    test('frozen (scrub, background): the stage stands still and needs no frames', () {
      final d = director()..start(0);
      final t = firstFocus(d, 'brake_pads') + 1200;
      final f = d.sample(t);
      d.freeze(t);
      final g = d.sample(t + 5000);
      expect(g.camera, f.camera);
      expect(g.pop, f.pop);
      expect(g.moving, isFalse);
      expect(d.nextChange(t + 5000), isNull);
    });

    test('thaw continues exactly where it stopped', () {
      final d = director()..start(0);
      final t = firstFocus(d, 'brake_pads') + 500;
      final f = d.sample(t);
      d.freeze(t);
      d.thaw(t + 20000);
      expect(d.sample(t + 20000).camera, f.camera);
      expect(d.sample(t + 20100).camera, isNot(f.camera));
    });

    test('back on screen the loop goes on with the next step, not where it stopped', () {
      final d = director()..start(0);
      final t = firstFocus(d, 'brake_pads') + 2000;
      expect(d.sample(t).focus, 'brake_pads');
      d.freeze(t);
      d.advance(t + 30000);
      expect(d.sample(t + 30000).focus, 'engine_oil');
    });

    test('with a screen reader nothing advances by itself; taps still focus', () {
      final d = director(autoAdvance: false)..start(0);
      expect(d.sample(60000).focus, isNull);
      expect(d.sample(60000).inspecting, isFalse);
      d.tap('spark_plug', 60000);
      expect(d.sample(200000).focus, 'spark_plug');
    });
  });

  group('reduced motion', () {
    test('no camera move and nothing flies: every frame is a settled shot; changes are 200 ms crossfades', () {
      final d = director(reducedMotion: true)..start(0);
      final settled = {d.rig.wide, d.rig.inspection, ...d.rig.targets.values};
      var cutMs = 0.0;
      // one cycle: wide 2 s, inspection, four parts, zoom-out (about 26.7 s)
      for (var t = 1000.0; t < 27000; t += 10) {
        final f = d.sample(t);
        expect(settled, contains(f.camera), reason: 'at $t');
        expect(f.pop == 0 || f.pop == 1, isTrue);
        expect(f.panels.values.every((v) => v == 0 || v == 1), isTrue);
        expect(f.float, 0);
        if (f.cut > 0) cutMs += 10;
      }
      // per cycle: wide -> 4 parts -> wide, then apart and together again: 7 changes of 200 ms
      expect(cutMs, inInclusiveRange(7 * 180, 7 * 220));
    });
  });
}
