import 'dart:ui';

import 'package:flutter/physics.dart';

import '../../../models/models.dart';
import '../../../theme/motion.dart';
import 'figure_manifest.dart';
import 'welcome_demo.dart';

/// Acts of the intro (ms from the start of the reveal clip): reveal, kilometres, then the inspection (the
/// bike comes apart and goes back together), which the focus loop plays (it is part of every cycle too);
/// the loop's components follow.
class Acts {
  Acts._();

  static const revealEnd = 2400;
  static const kmStart = 2400;
  static const kmEnd = 4600;

  /// End of the intro timeline: the loop takes over here with the inspection.
  static const inspectionStart = 4800;

  /// Intro including the inspection (open 2,000, hold 1,500, close 1,000 ms).
  static const total = inspectionStart + 4500;
}

/// Layers that move with each annotated component (the spark plug has none: its cylinder head is lit).
const componentLayers = <String, List<String>>{
  'engine_oil': ['oil_cap', 'engine_oil'],
  'brake_pads': ['brake_front'],
  'air_filter': ['air_filter'],
  'spark_plug': [],
};

/// Layers that come out of the bike, together, when the camera focuses on a component (for the engine
/// oil: the oil filter assembly and the filler cap with its dipstick).
const popLayers = <String, List<String>>{
  'engine_oil': ['engine_oil', 'oil_cap'],
  'brake_pads': ['brake_front'],
  'air_filter': ['air_filter'],
  'spark_plug': [],
};

/// Pure geometry shared by the painters and the labels.
class FigureGeometry {
  FigureGeometry._();

  static Offset toScreen(Offset uv, Rect box) => Offset(box.left + uv.dx * box.width, box.top + uv.dy * box.height);

  /// Exploded transform at [lift]: scale about the layer origin, then translate.
  static Offset mapPoint(Offset uv, ExplodeTransform e, double lift) {
    final s = 1 + (e.scale - 1) * lift;
    return e.origin + (uv - e.origin) * s + e.offset * lift;
  }

  static Rect mapRect(Rect r, ExplodeTransform e, double lift) =>
      Rect.fromPoints(mapPoint(r.topLeft, e, lift), mapPoint(r.bottomRight, e, lift));

  static Rect rectToScreen(Rect r, Rect box) => Rect.fromPoints(toScreen(r.topLeft, box), toScreen(r.bottomRight, box));
}

/// The figure at one moment, in wide-shot coordinates (the camera is applied on top).
class FigureState {
  FigureState({
    required this.tMs,
    required this.km,
    required this.manifest,
    required Map<String, double> panels,
    required Map<String, double> layerLifts,
    required Map<String, double> componentLifts,
    required this.glow,
    required Map<String, double> glyphs,
    this.veil = 0,
    this.lit = 0,
    this.hidden = const {},
    required this.rulerReveal,
  })  : _panels = panels,
        _layerLifts = layerLifts,
        _componentLifts = componentLifts,
        _glyphs = glyphs;

  final int tMs;
  final double km;
  final FigureManifest manifest;
  final Map<String, double> _panels;
  final Map<String, double> _layerLifts;
  final Map<String, double> _componentLifts;
  final Map<String, double> _glyphs;

  /// Cylinder head highlight under the veil (0..1).
  final double glow;

  /// Studio-coloured veil over the bike while a component is in focus (0..0.15).
  final double veil;

  /// Cylinder head highlight drawn above the veil (spark plug in focus, 0..1).
  final double lit;

  /// Layers drawn elsewhere (the component that came out of the bike).
  final Set<String> hidden;

  /// Km ruler drawn left to right during the reveal (0..1).
  final double rulerReveal;

  double panel(String id) => _panels[id] ?? 0;
  double layerLift(String id) => _layerLifts[id] ?? 0;
  double componentLift(String anchor) => _componentLifts[anchor] ?? 0;

  /// Status glyph of a component (0..1); they light up during the kilometres act.
  double glyph(String anchor) => _glyphs[anchor] ?? 0;

  /// Panels open on average (0..1); drives the base and floor shadow crossfades.
  double get openness {
    if (_panels.isEmpty) return 0;
    return _panels.values.reduce((a, b) => a + b) / _panels.length;
  }

  /// Lift used for drawing: panels use their open progress, components their lift.
  double liftOf(FigureLayer l) => l.isPanel ? panel(l.id) : layerLift(l.id);

  /// Position of an anchor in wide-shot coordinates, following the transform of its layer.
  Offset anchorWide(FigureAnchor a, Rect box) {
    if (a.layer == 'base') return FigureGeometry.toScreen(a.position, box);
    final l = manifest.layer(a.layer);
    return FigureGeometry.toScreen(FigureGeometry.mapPoint(a.position, l.exploded, liftOf(l)), box);
  }

  /// Rectangle a layer image is drawn into (wide-shot coordinates).
  Rect layerDestRect(FigureLayer l, FigureImage img, Rect box) =>
      FigureGeometry.rectToScreen(FigureGeometry.mapRect(img.box, l.exploded, liftOf(l)), box);

  /// Layers in drawing order: assembled z-order while seated, exploded z-order once moved.
  List<FigureLayer> drawOrder() {
    double key(FigureLayer l) => liftOf(l) > 0.12 ? 100.0 + l.zExploded : l.zAssembled.toDouble();
    return [...manifest.layers]..sort((a, b) => key(a).compareTo(key(b)));
  }
}

/// The intro (reveal clip, then the odometer rolling to 12,750 while worn components lift) and the
/// status-driven lifts. Pure functions of time and scrubbed km, read by the painters and the tests.
class FigureTimeline {
  FigureTimeline._();

  /// Odometer reading during the intro.
  static double kmAt(int tMs) {
    if (tMs <= Acts.kmStart) return 0;
    if (tMs >= Acts.kmEnd) return WelcomeDemo.odometerKm.toDouble();
    final x = (tMs - Acts.kmStart) / (Acts.kmEnd - Acts.kmStart);
    return WelcomeDemo.odometerKm * Motion.odometer.transform(x);
  }

  /// Lift of a component for a given wear: < 80 % seated, 80-100 % a quarter out, >= 100 % out.
  static double liftForWear(double percent) => percent >= 100
      ? 1
      : percent >= MaintenanceStatus.dueSoonPercent
          ? 0.25
          : 0;

  static Map<String, double> targetLifts(num km) => {
        for (final c in WelcomeDemo.components) c.anchor: liftForWear(WelcomeDemo.wearPercent(c, km.round())),
      };

  /// Step response of the component spring (no overshoot), 0..1.
  static double spring(double seconds) {
    if (seconds <= 0) return 0;
    final x = SpringSimulation(Motion.componentSpring, 0, 1, 0).x(seconds);
    return x.clamp(0.0, 1.0);
  }

  static double _smooth(double e0, double e1, double x) {
    final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// Intro time at which the odometer reaches [km] (null if it never does).
  static int? timeAtKm(double km) {
    if (km > WelcomeDemo.odometerKm) return null;
    var lo = Acts.kmStart, hi = Acts.kmEnd;
    while (hi - lo > 1) {
      final mid = (lo + hi) ~/ 2;
      if (kmAt(mid) >= km) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    return hi;
  }

  /// Smallest km at which a component reaches [percent] wear.
  static int _kmAtWear(DemoComponent c, double percent) {
    var lo = 0, hi = WelcomeDemo.maxKm * 2;
    if (WelcomeDemo.wearPercent(c, lo) >= percent) return lo;
    while (hi - lo > 1) {
      final mid = (lo + hi) ~/ 2;
      if (WelcomeDemo.wearPercent(c, mid) >= percent) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    return hi;
  }

  static final Map<String, (int?, int?)> _thresholdTimes = {
    for (final c in WelcomeDemo.components)
      c.anchor: (
        timeAtKm(_kmAtWear(c, MaintenanceStatus.dueSoonPercent).toDouble()),
        timeAtKm(_kmAtWear(c, 100).toDouble()),
      ),
  };

  static double _autoLift(String anchor, int tMs) {
    final (t80, t100) = _thresholdTimes[anchor]!;
    var v = 0.0;
    if (t80 != null) v += 0.25 * spring((tMs - t80) / 1000);
    if (t100 != null) v += 0.75 * spring((tMs - t100) / 1000);
    return v;
  }

  /// Status glyph: lights up when the odometer passes the component's last service (its interval starts).
  static double _glyphAt(DemoComponent c, int tMs) {
    final t = timeAtKm(c.lastServiceKm.toDouble());
    if (t == null) return 0;
    return _smooth(0, 1, (tMs - t) / Motion.short.inMilliseconds);
  }

  /// State of the figure at [tMs] of the intro (>= [Acts.total]: the wide composition). With [scrubKm] the
  /// odometer and lifts follow the scrub; [liftOverrides] lets the widget smooth scrubbed lifts with
  /// springs; [panels], [veil], [lit] and [hidden] come from the focus loop.
  static FigureState at(
    int tMs,
    FigureManifest man, {
    double? scrubKm,
    Map<String, double>? liftOverrides,
    Map<String, double> panels = const {},
    double glow = 0,
    double veil = 0,
    double lit = 0,
    Set<String> hidden = const {},
  }) {
    final km = scrubKm ?? kmAt(tMs);
    final comp = <String, double>{};
    for (final c in WelcomeDemo.components) {
      comp[c.anchor] = liftOverrides?[c.anchor] ??
          (scrubKm != null ? liftForWear(WelcomeDemo.wearPercent(c, scrubKm.round())) : _autoLift(c.anchor, tMs));
    }
    final layerLifts = <String, double>{};
    for (final e in componentLayers.entries) {
      for (final l in e.value) {
        layerLifts[l] = comp[e.key]!;
      }
    }
    return FigureState(
      tMs: tMs,
      km: km,
      manifest: man,
      panels: {for (final p in man.panels) p.id: panels[p.id] ?? 0},
      layerLifts: layerLifts,
      componentLifts: comp,
      glow: glow,
      glyphs: {for (final c in WelcomeDemo.components) c.anchor: scrubKm != null ? 1 : _glyphAt(c, tMs)},
      veil: veil,
      lit: lit,
      hidden: hidden,
      rulerReveal: Motion.decelerate.transform(((tMs - 1600) / 600).clamp(0.0, 1.0)),
    );
  }

  /// Wide composition at today's odometer (reduced motion, return in the same session).
  static FigureState wide(FigureManifest man) => at(Acts.total, man);
}
