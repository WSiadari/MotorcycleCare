import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show immutable;

import '../../../theme/motion.dart';
import 'figure_camera.dart';
import 'figure_manifest.dart';
import 'figure_timeline.dart';
import 'inspection.dart';
import 'welcome_demo.dart';

/// Cameras of the loop: the wide shot, the inspection framing and one target per component, on one stage
/// geometry; and the panels of the bike in the order the inspection takes them off.
class CameraRig {
  CameraRig({
    required this.geometry,
    required this.wide,
    required this.targets,
    FigureCamera? inspection,
    this.panels = const [],
  }) : inspection = inspection ?? wide;

  final StageGeometry geometry;
  final FigureCamera wide;
  final Map<String, FigureCamera> targets;

  /// Wide shot zoomed out just enough (not below 0.85) for the fully apart bike to stay on screen.
  final FigureCamera inspection;
  final List<String> panels;

  CameraMove move(FigureCamera a, FigureCamera b) => CameraMove.between(a, b, geometry);

  /// Smallest margin to the screen edges for parts of the bike during the inspection.
  static const inspectionMargin = 12.0;

  /// Cameras of the demo loop on [g]: each component (the layers that come out, or the cylinder head
  /// anchor for the spark plug) at the place and zoom of its focus shot, and the inspection framing.
  factory CameraRig.of(StageGeometry g, FigureManifest man, Map<String, FocusSpec> specs) {
    final wide = FigureTimeline.wide(man);
    return CameraRig(
      geometry: g,
      wide: g.wide,
      targets: {
        for (final c in WelcomeDemo.components)
          c.anchor: g.focusOn(partCentre(man, c.anchor, wide), specs[c.anchor]!.place, specs[c.anchor]!.zoom),
      },
      inspection: inspectionCamera(g, man),
      panels: Inspection.panels(man),
    );
  }

  /// Frames the fully apart bike in the room below the wordmark, 12 dp from the screen sides and the hero
  /// bottom: zoom 1.0 when it fits, less when it does not (not below 0.85).
  static FigureCamera inspectionCamera(StageGeometry g, FigureManifest man) {
    final b = Inspection.explodedBounds(man);
    final safe =
        Rect.fromLTRB(inspectionMargin, g.room.top, g.hero.width - inspectionMargin, g.hero.height - inspectionMargin);
    final w = b.width * g.box.width, h = b.height * g.box.height;
    final z = math.min(1.0, math.min(safe.width / w, safe.height / h)).clamp(FigureCamera.minZoom, 1.0);
    final d = safe.center - g.focal;
    final c = b.center - Offset(d.dx / (z * g.box.width), d.dy / (z * g.box.height));
    return FigureCamera(c, z);
  }

  /// Centre of a component at rest in frame coordinates.
  static Offset partCentre(FigureManifest man, String key, FigureState st) {
    final layers = popLayers[key]!;
    if (layers.isEmpty) return man.anchors[key]!.position;
    Rect? r;
    for (final id in layers) {
      final l = man.layer(id);
      final b = FigureGeometry.mapRect(l.isolated.box, l.exploded, st.liftOf(l));
      r = r == null ? b : r.expandToInclude(b);
    }
    return r!.center;
  }
}

enum Shot { overview, inspectOpen, inspectHold, inspectClose, focusIn, hold, focusOut, zoomOut }

/// What the stage shows at one moment.
@immutable
class DirectorFrame {
  const DirectorFrame({
    required this.shot,
    required this.camera,
    this.focus,
    this.popKey,
    this.pop = 0,
    this.labelKey,
    this.label = 0,
    this.dim = 0,
    this.float = 0,
    this.cut = 0,
    this.rest = 0,
    this.panels = const {},
    this.parts = 0,
    this.moving = false,
  });

  final Shot shot;
  final FigureCamera camera;

  /// Component the component bar and the strip are about (null at the wide shot and the inspection).
  final String? focus;

  /// Component drawn out of the bike, and how far it is out (0 seated, 1 at its presentation place).
  final String? popKey;
  final double pop;

  /// Component whose label is shown, and the label's opacity.
  final String? labelKey;
  final double label;

  /// The rest of the bike dims while a component is in focus (0..1; 1 = 85 %).
  final double dim;

  /// Slow vertical float of the component that came out, in dp.
  final double float;

  /// Reduced motion: studio-coloured cover of the crossfade between two shots (0..1).
  final double cut;

  /// The camera rests on the focused component (0..1): sharp close-up images may show.
  final double rest;

  /// Inspection: opening of every body panel (0..1 of its full exploded offset).
  final Map<String, double> panels;

  /// Inspection: components toward their inspection lift, cylinder head light (0..1).
  final double parts;

  /// Something moves: the screen needs frames.
  final bool moving;

  /// The inspection act is on (panels or parts out).
  bool get inspecting => parts > 0 || panels.values.any((v) => v > 0);
}

class _Phase {
  _Phase(this.shot, this.start, this.duration,
      {this.key, required this.from, this.move, this.next, this.popStart = 0, this.until, this.quick = false});

  final Shot shot;
  final double start;

  /// May be infinite (no automatic advance).
  final double duration;

  /// Component of a focus phase; after a quick inspection close, the component tapped.
  final String? key;

  /// Stage at the start of the phase.
  final DirectorFrame from;
  final CameraMove? move;

  /// Wide shot after an interaction: component the loop continues with.
  final String? next;

  /// Focus-in: when the component starts to come out (ms into the phase).
  final double popStart;

  /// After an interaction: the hold (after a focus-in) or the wide shot (after a zoom-out or a quick close)
  /// lasts until this loop time, 6 s after the interaction.
  final double? until;

  /// Inspection closing at once (a tap or a scrub cut in).
  final bool quick;

  double get end => start + duration;
}

/// Automatic tour, repeating without end: wide shot; inspection (the bike comes apart and goes back
/// together); then for each component, by service priority, the camera moves to it, the component comes
/// out and grows, holds and goes back; after the last one the camera returns to the wide shot. Taps cut in
/// at any moment and move smoothly from wherever the stage is; the loop goes on 6 s after the last
/// interaction.
///
/// Pure: time is passed in (ms), so the widget drives it with its ticker and timers, and tests with a
/// fake clock.
class FocusDirector {
  FocusDirector({required this.rig, List<String>? order, this.reducedMotion = false, this.autoAdvance = true})
      : order = order ?? [for (final c in WelcomeDemo.byPriority(WelcomeDemo.odometerKm)) c.anchor];

  /// Cameras (replaced when the layout changes, e.g. once the fonts are measured).
  CameraRig rig;

  /// Components by service priority (most urgent first).
  final List<String> order;

  /// Shots change with a short crossfade; nothing flies.
  bool reducedMotion;

  /// Off with a screen reader: no automatic advance, taps still focus.
  bool autoAdvance;

  _Phase? _phase;
  double _shift = 0;
  double? _frozenAt;

  /// Last component the camera focused on (the loop continues after it).
  String? lastFocused;

  bool get started => _phase != null;
  bool get frozen => _frozenAt != null;

  static const _popOutMs = 600.0;

  double get _holdMs => Motion.focusHold.inMilliseconds.toDouble();
  double get _overviewMs => Motion.overviewHold.inMilliseconds.toDouble();
  double get _idleMs => Motion.loopResumeIdle.inMilliseconds.toDouble();

  /// Loop time for wall time [now]; a freeze may lie a little ahead (a quick close plays out first).
  double _tau(double now) => math.min(now, _frozenAt ?? double.infinity) - _shift;

  DirectorFrame get _wideFrame => DirectorFrame(shot: Shot.overview, camera: rig.wide);

  String _after(String key) => order[(order.indexOf(key) + 1) % order.length];

  Map<String, double> get _allOpen => {for (final id in rig.panels) id: 1.0};

  // ------------------------------------------------------------------ phases
  /// Wide shot. In the loop it leads to the inspection; after an interaction it lasts until [until] and
  /// leads to the component [next].
  _Phase _overview(double start, {String? next, double? until}) => _Phase(
        Shot.overview,
        start,
        !autoAdvance ? double.infinity : math.max(_overviewMs, (until ?? 0) - start),
        from: _wideFrame,
        next: next,
      );

  _Phase _inspectOpen(double start) => _Phase(Shot.inspectOpen, start, Inspection.openMs, from: _wideFrame);

  _Phase _inspectHold(double start) => _Phase(Shot.inspectHold, start, Inspection.holdMs, from: _apartFrame);

  _Phase _inspectClose(double start, DirectorFrame from,
          {bool quick = false, String? key, String? next, double? until}) =>
      _Phase(Shot.inspectClose, start, quick ? Inspection.quickMs : Inspection.closeMs,
          from: from, quick: quick, key: key, next: next, until: until);

  _Phase _focusIn(String key, double start, DirectorFrame from, {double? until}) {
    final target = rig.targets[key]!;
    final move = rig.move(from.camera, target);
    final samePart = from.popKey == key && from.pop > 0;
    final oldReturn =
        from.popKey != null && !samePart && from.pop > 0 ? Motion.popReturn.inMilliseconds * from.pop : 0.0;
    final popStart = samePart ? 0.0 : math.max(Motion.popStartAt * move.ms, oldReturn);
    return _Phase(Shot.focusIn, start, popStart + _popOutMs,
        key: key, from: from, move: move, popStart: popStart, until: until);
  }

  _Phase _hold(String key, double start, {double? until}) => _Phase(
        Shot.hold,
        start,
        !autoAdvance ? double.infinity : math.max(_holdMs, (until ?? 0) - start),
        key: key,
        from: _settled(key),
      );

  _Phase _focusOut(String key, double start, DirectorFrame from) =>
      _Phase(Shot.focusOut, start, Motion.popReturn.inMilliseconds.toDouble(), key: key, from: from);

  _Phase _zoomOut(double start, DirectorFrame from, {String? next, double? until}) {
    final move = CameraMove(from.camera, rig.wide, duration: Motion.cameraZoomOut);
    return _Phase(Shot.zoomOut, start, move.ms, from: from, move: move, next: next, until: until);
  }

  /// Settled shot: focus on [key], the wide shot for null, or the bike fully apart for 'inspection'
  /// (pinned frames for goldens).
  DirectorFrame settledFrame(String? key) => switch (key) {
        null => _wideFrame,
        'inspection' => _apartFrame,
        _ => _settled(key),
      };

  /// Settled focus on [key].
  DirectorFrame _settled(String key) => DirectorFrame(
        shot: Shot.hold,
        camera: rig.targets[key]!,
        focus: key,
        popKey: key,
        pop: 1,
        labelKey: key,
        label: 1,
        dim: 1,
        rest: 1,
      );

  /// The bike fully apart.
  DirectorFrame get _apartFrame =>
      DirectorFrame(shot: Shot.inspectHold, camera: rig.inspection, panels: _allOpen, parts: 1);

  /// Phase that follows [p] in the loop.
  _Phase _nextOf(_Phase p) {
    final endFrame = _frameIn(p, p.duration);
    switch (p.shot) {
      case Shot.overview:
        final n = p.next;
        return n == null ? _inspectOpen(p.end) : _focusIn(n, p.end, endFrame);
      case Shot.inspectOpen:
        return _inspectHold(p.end);
      case Shot.inspectHold:
        return _inspectClose(p.end, endFrame);
      case Shot.inspectClose:
        if (p.next != null) return _overview(p.end, next: p.next, until: p.until);
        return _focusIn(p.key ?? order.first, p.end, endFrame, until: p.until);
      case Shot.focusIn:
        return _hold(p.key!, p.end, until: p.until);
      case Shot.hold:
        return _focusOut(p.key!, p.end, endFrame);
      case Shot.focusOut:
        final k = p.key!;
        if (k == order.last) return _zoomOut(p.end, endFrame);
        return _focusIn(_after(k), p.end, endFrame);
      case Shot.zoomOut:
        return _overview(p.end, next: p.next, until: p.until);
    }
  }

  void _advanceTo(double tau) {
    var p = _phase;
    if (p == null) return;
    while (tau >= p!.end) {
      p = _nextOf(p);
      if (p.shot == Shot.focusIn) lastFocused = p.key;
    }
    _phase = p;
  }

  // ------------------------------------------------------------------ sampling
  static double _clamp(double x) => x.clamp(0.0, 1.0);
  static double _std(double x) => Motion.standard.transform(_clamp(x));

  FigureCamera _blend(FigureCamera a, FigureCamera b, double t) => FigureCamera(
        Offset.lerp(a.center, b.center, t)!,
        math.exp(math.log(a.zoom) + (math.log(b.zoom) - math.log(a.zoom)) * t),
      );

  DirectorFrame _frameIn(_Phase p, double t) {
    if (reducedMotion) return _reducedFrame(p, t);
    final f = p.from;
    switch (p.shot) {
      case Shot.overview:
        return _wideFrame;
      case Shot.inspectOpen:
        return DirectorFrame(
          shot: Shot.inspectOpen,
          camera: _blend(rig.wide, rig.inspection, Inspection.cameraOpening(t)),
          panels: Inspection.opening(rig.panels, t),
          parts: Inspection.partsOpening(t),
          moving: true,
        );
      case Shot.inspectHold:
        return _apartFrame;
      case Shot.inspectClose:
        if (p.quick) {
          final k = Inspection.quick(t);
          return DirectorFrame(
            shot: Shot.inspectClose,
            camera: _blend(rig.wide, f.camera, k),
            // a tapped part is already the one the bar and the strip are about
            focus: p.key,
            panels: {for (final e in f.panels.entries) e.key: e.value * k},
            parts: f.parts * k,
            moving: true,
          );
        }
        return DirectorFrame(
          shot: Shot.inspectClose,
          camera: _blend(rig.wide, rig.inspection, Inspection.cameraClosing(t)),
          panels: Inspection.closing(rig.panels, t),
          parts: Inspection.partsClosing(t),
          moving: true,
        );
      case Shot.focusIn:
        final key = p.key!;
        final move = p.move!;
        final cam = move.at(move.ms <= 0 ? 1 : t / move.ms);
        final samePart = f.popKey == key && f.pop > 0;
        // the part leaving makes room first
        String? popKey = key;
        double pop;
        if (!samePart && f.popKey != null && f.pop > 0 && t < p.popStart) {
          popKey = f.popKey;
          final ret = Motion.popReturn.inMilliseconds * f.pop;
          pop = f.pop * (1 - _std(t / ret));
        } else {
          final p0 = samePart ? f.pop : 0.0;
          final s = FigureTimeline.spring((t - p.popStart) / 1000);
          pop = t >= p.duration ? 1 : p0 + (1 - p0) * s;
        }
        // the previous label fades out, the new one comes in with the part
        String? labelKey = key;
        double label;
        final oldLabel = f.labelKey != null && f.labelKey != key && f.label > 0;
        if (oldLabel && t < Motion.short.inMilliseconds) {
          labelKey = f.labelKey;
          label = f.label * (1 - t / Motion.short.inMilliseconds);
        } else {
          final from = f.labelKey == key ? f.label : 0.0;
          label = from + (1 - from) * Motion.decelerate.transform(_clamp((t - p.popStart - 150) / 300));
        }
        final dim = f.dim + (1 - f.dim) * _std(t / math.max(move.ms, 300));
        final rest = _clamp((t - move.ms) / Motion.sharpIn.inMilliseconds);
        return DirectorFrame(
          shot: Shot.focusIn,
          camera: cam,
          focus: key,
          popKey: popKey,
          pop: pop,
          labelKey: labelKey,
          label: label,
          dim: dim,
          float: f.popKey == key ? f.float * (1 - _clamp(t / 300)) : 0,
          rest: rest,
          moving: true,
        );
      case Shot.hold:
        final key = p.key!;
        final float = 2 * math.sin(2 * math.pi * t / Motion.floatPeriod.inMilliseconds);
        return DirectorFrame(
          shot: Shot.hold,
          camera: rig.targets[key]!,
          focus: key,
          popKey: key,
          pop: 1,
          labelKey: key,
          label: 1,
          dim: 1,
          float: float,
          rest: 1,
          moving: true,
        );
      case Shot.focusOut:
        final key = p.key!;
        final x = t / p.duration;
        final pop = f.pop * (1 - _std(x));
        // close-up images give way 100 ms before the camera moves again
        final rest = _clamp((p.duration - t) / Motion.sharpOut.inMilliseconds) * f.rest;
        return DirectorFrame(
          shot: Shot.focusOut,
          camera: f.camera,
          focus: key,
          popKey: key,
          pop: pop,
          labelKey: key,
          label: f.label * (1 - _clamp(t / Motion.short.inMilliseconds)),
          dim: f.dim,
          float: f.float * (1 - _clamp(x)),
          rest: rest,
          moving: true,
        );
      case Shot.zoomOut:
        final move = p.move!;
        final x = t / move.ms;
        final ret = Motion.popReturn.inMilliseconds * f.pop;
        return DirectorFrame(
          shot: Shot.zoomOut,
          camera: move.at(x),
          popKey: f.pop > 0 && t < ret ? f.popKey : null,
          pop: f.pop > 0 && t < ret ? f.pop * (1 - _std(t / ret)) : 0,
          labelKey: f.labelKey,
          label: f.label * (1 - _clamp(t / Motion.short.inMilliseconds)),
          dim: f.dim * (1 - _std(x)),
          moving: true,
        );
    }
  }

  /// Reduced motion: every phase shows its settled shot; a change of shot is a 200 ms crossfade through
  /// the studio colour (100 ms out, 100 ms in); nothing moves, flies or comes apart in motion.
  DirectorFrame _reducedFrame(_Phase p, double t) {
    final half = Motion.shotCrossfade.inMilliseconds / 2;
    final DirectorFrame target = switch (p.shot) {
      Shot.overview || Shot.zoomOut || Shot.inspectClose => _wideFrame,
      Shot.inspectOpen || Shot.inspectHold => _apartFrame,
      _ => _settled(p.key!),
    };
    final before = p.from;
    final changes = switch (p.shot) {
      Shot.focusIn => before.focus != p.key,
      Shot.zoomOut => before.focus != null,
      Shot.inspectOpen => true,
      Shot.inspectClose => before.inspecting,
      _ => false,
    };
    DirectorFrame still(DirectorFrame s, {double cut = 0, bool moving = false}) => DirectorFrame(
          shot: p.shot,
          camera: s.camera,
          focus: s.focus,
          popKey: s.popKey,
          pop: s.popKey == null ? 0 : 1,
          labelKey: s.labelKey,
          label: s.labelKey == null ? 0 : 1,
          dim: s.focus == null ? 0 : 1,
          rest: s.rest,
          panels: s.inspecting ? _allOpen : const {},
          parts: s.inspecting ? 1 : 0,
          cut: cut,
          moving: moving,
        );
    if (!changes || t >= 2 * half) return still(target);
    return still(t < half ? before : target, cut: 1 - (t - half).abs() / half, moving: true);
  }

  /// Stage at wall time [now].
  DirectorFrame sample(double now) {
    if (_phase == null) return _wideFrame;
    final tau = _tau(now);
    _advanceTo(tau);
    final p = _phase!;
    final f = _frameIn(p, (tau - p.start).clamp(0.0, p.duration));
    final fz = _frozenAt;
    if (fz == null || now < fz) return f;
    // frozen: the stage stands still where it is
    return DirectorFrame(
      shot: f.shot,
      camera: f.camera,
      focus: f.focus,
      popKey: f.popKey,
      pop: f.pop,
      labelKey: f.labelKey,
      label: f.label,
      dim: f.dim,
      float: f.float,
      cut: f.cut,
      rest: f.rest,
      panels: f.panels,
      parts: f.parts,
    );
  }

  /// Wall time at which a still stage starts to change again (null while frozen or for good).
  double? nextChange(double now) {
    final p = _phase;
    if (p == null) return null;
    final fz = _frozenAt;
    if (fz != null) return now < fz ? fz : null;
    _advanceTo(_tau(now));
    final q = _phase!;
    return q.end.isFinite ? q.end + _shift : null;
  }

  // ------------------------------------------------------------------ control
  /// Starts the loop: at the wide shot (returning in the session), or right at the inspection (after the
  /// intro's kilometres act, so the intro reads reveal, kilometres, inspection, then the components).
  void start(double now, {bool atInspection = false}) {
    _shift = now;
    _frozenAt = null;
    lastFocused = null;
    _phase = atInspection ? _inspectOpen(0) : _overview(0);
  }

  /// Takes over a frozen loop at [now] without losing where it stood.
  void _unfreeze(double now) {
    final f = _frozenAt;
    if (f == null) return;
    if (now > f) _shift += now - f;
    _frozenAt = null;
  }

  /// Current phase and frame at loop time [tau].
  (_Phase, DirectorFrame) _at(double tau) {
    _advanceTo(tau);
    final p = _phase!;
    return (p, _frameIn(p, (tau - p.start).clamp(0.0, p.duration)));
  }

  bool _inspecting(_Phase p) => p.shot == Shot.inspectOpen || p.shot == Shot.inspectHold || p.shot == Shot.inspectClose;

  /// The user picked [key]: the camera moves there from wherever it is, the component comes out and
  /// stays until 6 s after this interaction, then the loop continues with the next component. During the
  /// inspection the bike first goes back together quickly (300 ms).
  void tap(String key, double now) {
    if (_phase == null) start(now);
    _unfreeze(now);
    final tau = _tau(now);
    final (p, f) = _at(tau);
    final until = tau + _idleMs;
    lastFocused = key;
    if (_inspecting(p) && f.inspecting) {
      _phase = _inspectClose(tau, f, quick: true, key: key, until: until);
      return;
    }
    if (p.key == key && p.shot == Shot.hold) {
      _phase = _hold(key, p.start, until: until);
      return;
    }
    if (p.key == key && p.shot == Shot.focusIn) {
      _phase =
          _Phase(p.shot, p.start, p.duration, key: key, from: p.from, move: p.move, popStart: p.popStart, until: until);
      return;
    }
    _phase = _focusIn(key, tau, f, until: until);
  }

  /// The user tapped empty space: back to the wide shot, which stays until 6 s after this interaction;
  /// then the loop continues with the component after the last one in focus.
  void tapEmpty(double now) {
    if (_phase == null) return;
    _unfreeze(now);
    final tau = _tau(now);
    final (p, f) = _at(tau);
    final last = lastFocused ?? p.key;
    final next = last == null ? order.first : _after(last);
    if (_inspecting(p) && f.inspecting) {
      _phase = _inspectClose(tau, f, quick: true, next: next, until: tau + _idleMs);
      return;
    }
    if (f.focus == null && f.popKey == null) return;
    _phase = _zoomOut(tau, f, next: next, until: tau + _idleMs);
  }

  /// Stops the loop where it stands (scrubbing, app in the background, a route on top). A scrub during the
  /// inspection ([animate]) first lets the bike go back together quickly (300 ms).
  void freeze(double now, {bool animate = false}) {
    if (_phase == null || frozen) return;
    final tau = _tau(now);
    final (p, f) = _at(tau);
    if (animate && _inspecting(p) && f.inspecting) {
      _phase = _inspectClose(tau, f, quick: true);
      // stop just inside the end of the quick close (the bike together, the next step not begun)
      _frozenAt = now + Inspection.quickMs - 0.01;
      return;
    }
    _frozenAt = now;
  }

  /// Continues a frozen loop exactly where it stopped (6 s after a scrub).
  void thaw(double now) => _unfreeze(now);

  /// Back on screen: the loop continues with its next step (not where it stopped).
  void advance(double now) {
    if (_phase == null) return;
    _unfreeze(now);
    final tau = _tau(now);
    final (p, f) = _at(tau);
    switch (p.shot) {
      case Shot.overview:
        _phase = p.next == null ? _inspectOpen(tau) : _focusIn(p.next!, tau, f);
      case Shot.inspectOpen || Shot.inspectHold || Shot.inspectClose:
        _phase = _inspectClose(tau, f, quick: true);
      case Shot.focusIn || Shot.hold || Shot.focusOut:
        final k = p.key!;
        _phase = k == order.last ? _zoomOut(tau, f) : _focusIn(_after(k), tau, f);
      case Shot.zoomOut:
        _phase = _overview(tau, next: p.next);
    }
    if (_phase!.shot == Shot.focusIn) lastFocused = _phase!.key;
  }
}
