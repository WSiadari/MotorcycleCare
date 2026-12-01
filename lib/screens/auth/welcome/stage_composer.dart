import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show immutable;

import 'figure_camera.dart';
import 'figure_manifest.dart';
import 'figure_stage.dart';
import 'figure_timeline.dart';
import 'focus_director.dart';
import 'guide.dart';
import 'inspection.dart';
import 'mascot.dart';
import 'welcome_demo.dart';

/// What the guide has to keep clear of on one settled shot, and where the part's glyph is.
@immutable
class GuideScene {
  const GuideScene({required this.silhouette, required this.glyphs, this.glyph, this.part});

  /// The bike's coarse silhouette on screen, without the part that came out.
  final List<Rect> silhouette;

  /// Status glyphs shown on the shot (screen positions).
  final List<Offset> glyphs;

  /// Glyph of the part the shot is about (the leader starts here).
  final Offset? glyph;

  /// The part that came out (screen rectangle).
  final Rect? part;

  /// Everything the guide must not cover (the part that came out by its whole box).
  List<Rect> get obstacles =>
      [...silhouette, if (part != null) part!, for (final g in glyphs) Rect.fromCircle(center: g, radius: 8)];
}

/// Composes the stage for a loop frame: the figure state (panels, lifts, veil, the part that came out)
/// and the curved pop-out of the part; and the guide's spot on a settled shot. Pure, shared by the
/// widget and the tests.
class StageComposer {
  StageComposer({required this.manifest, required this.geometry, required this.specs});

  final FigureManifest manifest;
  final StageGeometry geometry;
  final Map<String, FocusSpec> specs;

  /// Stage state for the loop frame [f]: with today's lifts, or [liftOverrides] / the [scrubKm] lifts at
  /// the wide shot; during a focus the stage keeps today's lifts.
  FigureState stage(DirectorFrame f, {double? scrubKm, Map<String, double>? liftOverrides}) {
    final key = f.popKey;
    final spec = key == null ? null : specs[key];
    final panelOpen = (f.pop * 1.6).clamp(0.0, 1.0);
    final inFocus = f.focus != null;
    // panels: the inspection's, or the ones a focus shot opens for its component
    final panels = <String, double>{...f.panels};
    for (final e in (spec?.panels ?? const <String, double>{}).entries) {
      panels[e.key] = math.max(panels[e.key] ?? 0, e.value * panelOpen);
    }
    // lifts: today's (or the scrubbed ones at the wide shot), carried toward the inspection lifts
    var lifts = inFocus ? null : liftOverrides;
    if (f.parts > 0) {
      final base = lifts ?? FigureTimeline.targetLifts(WelcomeDemo.odometerKm);
      lifts = {
        for (final c in WelcomeDemo.components)
          c.anchor: (base[c.anchor] ?? 0) +
              ((Inspection.parts[c.anchor] ?? base[c.anchor] ?? 0) - (base[c.anchor] ?? 0)) * f.parts,
      };
    }
    return FigureTimeline.at(
      Acts.total,
      manifest,
      scrubKm: inFocus ? null : scrubKm,
      liftOverrides: lifts,
      panels: panels,
      glow: f.parts,
      veil: 0.15 * f.dim,
      lit: key == 'spark_plug' ? f.pop : 0,
      hidden: key != null && f.pop > 0 ? popLayers[key]!.toSet() : const {},
    );
  }

  /// The part of [f] out of the bike: it leaves along its mounting axis (of the popped layer that travels
  /// furthest when the bike comes apart), then bends to its presentation place, growing.
  PopOut? popOut(FigureState st, DirectorFrame f) {
    final key = f.popKey;
    if (key == null || f.pop <= 0) return null;
    final layers = popLayers[key]!;
    final spec = specs[key]!;
    final present = spec.present;
    if (layers.isEmpty || present == null) return null;
    final g = geometry;
    Rect? r;
    for (final id in layers) {
      final l = manifest.layer(id);
      final b = st.layerDestRect(l, l.isolated, g.box);
      r = r == null ? b : r.expandToInclude(b);
    }
    final centre = r!.center;
    final e = [for (final id in layers) manifest.layer(id).exploded.offset]
        .reduce((a, b) => a.distance >= b.distance ? a : b);
    final dir = Offset(e.dx * g.box.width, e.dy * g.box.height);
    final axis = dir.distance == 0 ? const Offset(0, -1) : dir / dir.distance;
    final cam = f.camera;
    final rest = g.wideToScreen(centre, cam);
    final ctrl = rest + axis * spec.popTravel;
    final target = g.fromLane(present, guideAtTop: spec.guideAtTop);
    final t = f.pop;
    final onPath = rest * ((1 - t) * (1 - t)) + ctrl * (2 * (1 - t) * t) + target * (t * t);
    final screenOffset = onPath - rest + Offset(0, -f.float);
    return PopOut(centre: centre, offset: screenOffset / cam.zoom, scale: spec.popScale, amount: t);
  }

  /// Screen position of a component's glyph on frame [f] (layer transform, pop-out, camera).
  Offset anchorOnScreen(String key, FigureState st, DirectorFrame f, PopOut? pop) {
    var p = st.anchorWide(manifest.anchors[key]!, geometry.box);
    if (pop != null && f.popKey == key) p = pop.map(p);
    return geometry.wideToScreen(p, f.camera);
  }

  /// What the guide must keep clear of on the settled frame [f] about [topic].
  GuideScene scene(GuideTopic topic, DirectorFrame f) {
    final g = geometry;
    final st = stage(f);
    final pop = popOut(st, f);
    final popped = pop == null ? const <String>[] : popLayers[f.popKey]!;
    final silhouette = stageSilhouette(manifest, st, g, f.camera, skip: popped.toSet(), clip: g.room);
    final glyphs = <Offset>[];
    Offset? glyph;
    for (final c in WelcomeDemo.components) {
      final at = anchorOnScreen(c.anchor, st, f, pop);
      // at the wide shot and the inspection every status shows; in focus only the focused one
      if (f.focus == null || c.anchor == f.focus) glyphs.add(at);
      if (c.anchor == topic.part) glyph = at;
    }
    Rect? part;
    if (pop != null) {
      for (final id in popped) {
        final l = manifest.layer(id);
        final r = g.wideRectToScreen(pop.mapRect(st.layerDestRect(l, l.isolated, g.box)), f.camera);
        part = part == null ? r : part.expandToInclude(r);
      }
    }
    return GuideScene(silhouette: silhouette, glyphs: glyphs, glyph: glyph, part: part);
  }

  /// The guide's spot for [topic] (settled frame from [director]) with a balloon of one of [balloons]
  /// sizes: off the bike as the shot shows it, off the part and the glyphs, its balloon within reach of
  /// the part's glyph; [keep] is preferred while it still works.
  GuidePlacement guideSpot(GuideTopic topic, FocusDirector director,
      {List<Size> balloons = const [], double side = 24, GuidePlacement? keep}) {
    final f = director.settledFrame(topic.part ?? (topic.inspection ? 'inspection' : null));
    final sc = scene(topic, f);
    final w = GuideMetrics.mascotWidth(geometry.hero.width);
    final spec = topic.part == null ? null : specs[topic.part];
    return placeGuide(
      room: geometry.room,
      mascot: Size(w, w * mascotAspect),
      balloons: balloons,
      obstacles: sc.obstacles,
      glyph: sc.glyph,
      part: sc.part?.center ?? sc.glyph,
      top: spec?.guideAtTop,
      side: side,
      keep: keep,
    );
  }
}
