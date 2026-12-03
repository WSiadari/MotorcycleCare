import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show immutable;

import '../../../models/models.dart';
import '../../../utils/format.dart';
import 'figure_camera.dart';
import 'figure_manifest.dart';
import 'figure_stage.dart';
import 'figure_timeline.dart';
import 'mascot.dart';
import 'welcome_demo.dart';

/// What the guide mascot is about: the wide shot, the bike apart (inspection), or one component.
@immutable
class GuideTopic {
  const GuideTopic._(this.part, this.inspection);

  const GuideTopic.part(String key) : this._(key, false);

  static const wide = GuideTopic._(null, false);
  static const apart = GuideTopic._(null, true);

  /// Component in focus (null at the wide shot and the inspection).
  final String? part;

  /// The bike fully apart: the guide only watches, without a balloon.
  final bool inspection;

  @override
  bool operator ==(Object other) => other is GuideTopic && other.part == part && other.inspection == inspection;

  @override
  int get hashCode => Object.hash(part, inspection);

  @override
  String toString() => part ?? (inspection ? 'inspection' : 'wide');
}

/// Where the guide is: at the spot of [from], or [t] of the way (eased) along its curved path from the
/// spot of [from] to the spot of [to] (a walk cut short by a tap).
@immutable
class GuideSpot {
  const GuideSpot(this.from, [GuideTopic? to, this.t = 1]) : to = to ?? from;

  final GuideTopic from;
  final GuideTopic to;
  final double t;

  bool get settled => t >= 1 || from == to;

  /// The topic whose spot is nearer.
  GuideTopic get nearest => t < 0.5 ? from : to;

  @override
  bool operator ==(Object other) => other is GuideSpot && other.from == from && other.to == to && other.t == t;

  @override
  int get hashCode => Object.hash(from, to, t);
}

/// Point [t] (eased, 0..1) along the guide's walk from [a] to [b]: a shallow arc above the straight line,
/// like a small hop.
Offset guidePath(Offset a, Offset b, double t) {
  if (t <= 0) return a;
  if (t >= 1) return b;
  final d = (b - a).distance;
  final mid = Offset.lerp(a, b, 0.5)! + Offset(0, -math.min(40.0, d * 0.22));
  final u = 1 - t;
  return a * (u * u) + mid * (2 * u * t) + b * (t * t);
}

enum GuideRunKind {
  word,

  /// Figures (tabular, in the balloon's own typeface).
  number,

  /// The word that carries the status ("overdue", "due", "good"), in the status colour.
  status,
}

/// One run of a balloon sentence.
@immutable
class GuideRun {
  const GuideRun(this.text, [this.kind = GuideRunKind.word, this.status]);

  final String text;
  final GuideRunKind kind;
  final MaintenanceStatus? status;

  @override
  bool operator ==(Object other) =>
      other is GuideRun && other.text == text && other.kind == kind && other.status == status;

  @override
  int get hashCode => Object.hash(text, kind, status);
}

/// A sentence of the guide (at most ten words). Every figure comes from the demo data through
/// [ComponentStatus.calculate]; the guide speaks only of the km schedule, never of the part's condition.
@immutable
class GuideLine {
  const GuideLine(this.runs);

  final List<GuideRun> runs;

  String get text => runs.map((r) => r.text).join();

  @override
  bool operator ==(Object other) =>
      other is GuideLine && other.runs.length == runs.length && Iterable.generate(runs.length).every((i) => other.runs[i] == runs[i]);

  @override
  int get hashCode => Object.hashAll(runs);
}

/// Sentences and expressions of the guide.
class Guide {
  Guide._();

  /// Non-breaking space: a number stays with its unit, "CC BY 4.0" stays whole.
  static const nbsp = ' ';

  static List<GuideRun> _km(int km) => [GuideRun(fmtNum(km), GuideRunKind.number), const GuideRun('${nbsp}km')];

  /// Balloon for [topic] at [km] (null during the inspection: that moment belongs to the bike).
  static GuideLine? line(GuideTopic topic, int km) {
    if (topic.inspection) return null;
    final key = topic.part;
    if (key == null) return _wideLine(km);
    final c = WelcomeDemo.byAnchor(key);
    final st = WelcomeDemo.statusAt(c, km);
    final left = st.kmLeft(km);
    final be = c.plural ? 'are' : 'is';
    final s = st.status;
    switch (s) {
      case MaintenanceStatus.overdue:
        if (left >= 0) {
          // overdue by months, not yet by km: say only what the schedule says
          return GuideLine([
            GuideRun('${c.noun} $be '),
            GuideRun('past the service date', GuideRunKind.status, s),
            const GuideRun('. Service now.'),
          ]);
        }
        return GuideLine([
          GuideRun('${c.noun} $be '),
          ..._km(-left),
          const GuideRun(' '),
          GuideRun('overdue', GuideRunKind.status, s),
          const GuideRun('. Service now.'),
        ]);
      case MaintenanceStatus.dueSoon:
        return GuideLine([
          GuideRun('${c.service} '),
          GuideRun('due', GuideRunKind.status, s),
          const GuideRun(' in '),
          ..._km(left),
          const GuideRun('.'),
        ]);
      case MaintenanceStatus.onTrack:
        return switch (c.onTrack) {
          OnTrackPhrase.goodFor => GuideLine([
              GuideRun(c.plural ? '${c.noun} are ' : "${c.noun}'s "),
              GuideRun('good', GuideRunKind.status, s),
              const GuideRun(' for '),
              ..._km(left),
              const GuideRun('.'),
            ]),
          OnTrackPhrase.fineToGo => GuideLine([
              GuideRun('${c.noun} $be '),
              GuideRun('fine', GuideRunKind.status, s),
              const GuideRun(', '),
              ..._km(left),
              const GuideRun(' to go.'),
            ]),
        };
    }
  }

  static GuideLine _wideLine(int km) {
    final n = WelcomeDemo.components.where((c) => WelcomeDemo.statusAt(c, km).status != MaintenanceStatus.onTrack).length;
    if (n == 0) {
      return const GuideLine([
        GuideRun('Hi! All parts are '),
        GuideRun('on track', GuideRunKind.status, MaintenanceStatus.onTrack),
        GuideRun('.'),
      ]);
    }
    return GuideLine([
      const GuideRun('Hi! '),
      GuideRun('$n', GuideRunKind.number),
      GuideRun(n == 1 ? ' part needs your attention.' : ' parts need your attention.'),
    ]);
  }

  /// Expression for [topic] at [km]: greeting at the wide shot, wonder at the bike apart, and for a part
  /// its status (overdue worried, due soon thinking, on track happy).
  static MascotMood mood(GuideTopic topic, int km) {
    if (topic.inspection) return MascotMood.wow;
    final key = topic.part;
    if (key == null) return MascotMood.greet;
    return switch (WelcomeDemo.statusAt(WelcomeDemo.byAnchor(key), km).status) {
      MaintenanceStatus.overdue => MascotMood.worried,
      MaintenanceStatus.dueSoon => MascotMood.thinking,
      MaintenanceStatus.onTrack => MascotMood.happy,
    };
  }
}

// ---------------------------------------------------------------------------------------------- placement
/// Sizes and spacing of the guide on screen.
class GuideMetrics {
  GuideMetrics._();

  /// Mascot width: 64 dp, 56 dp on screens narrower than 360 dp.
  static double mascotWidth(double screenWidth) => screenWidth < 360 ? 56 : 64;

  static const balloonMaxWidth = 200.0;

  /// Length of the balloon's tail, which is also the gap between the balloon and the mascot.
  static const tail = 8.0;
  static const radius = 14.0;
  static const padH = 12.0;
  static const padV = 10.0;

  /// From the room's top (under the header) and bottom.
  static const inset = 8.0;

  /// Kept free around the guide (from the bike, the part out of it and the glyphs).
  static const clearance = 4.0;

  /// Longest leader from the glyph to the balloon.
  static const maxLeader = 120.0;

  /// Room the guide needs above the bike at the wide shot (mascot, its bob and the insets).
  static double lane(double screenWidth, double mascotAspect) =>
      inset + mascotWidth(screenWidth) * mascotAspect + 2 + clearance + 6;
}

/// Where the guide stands for one topic: the mascot, its balloon beside it (the tail toward the mascot)
/// and the leader from the part's glyph to the balloon's edge.
@immutable
class GuidePlacement {
  const GuidePlacement({
    required this.mascot,
    this.balloon,
    this.balloonLeft = true,
    this.clear = true,
    this.rank = 0,
  });

  final Rect mascot;
  final Rect? balloon;

  /// The balloon is left of the mascot (its tail on its right edge).
  final bool balloonLeft;

  /// Nothing of the bike, the part, the glyphs or the leader is covered.
  final bool clear;

  /// Preference of the chosen spot (0: the corner opposite the part).
  final int rank;

  Rect get bounds => balloon == null ? mascot : mascot.expandToInclude(balloon!);

  /// Point of the mascot the tail points at (its face).
  Offset get face => Offset(mascot.center.dx, mascot.top + mascot.height * 0.58);

  @override
  bool operator ==(Object other) =>
      other is GuidePlacement && other.mascot == mascot && other.balloon == balloon && other.balloonLeft == balloonLeft;

  @override
  int get hashCode => Object.hash(mascot, balloon, balloonLeft);
}

/// Leader from a glyph [g] to the nearest edge of the balloon [b]: straight down or up when the glyph is
/// under or over the balloon, straight across when it is beside it, otherwise across then up or down
/// into the balloon's edge. Orthogonal, never diagonal.
List<Offset> routeLeader(Offset g, Rect b) {
  const r = GuideMetrics.radius;
  if (b.contains(g)) return const [];
  final x = g.dx.clamp(b.left + r, math.max(b.left + r, b.right - r)).toDouble();
  final y = g.dy.clamp(b.top + r, math.max(b.top + r, b.bottom - r)).toDouble();
  if (x == g.dx) return [g, Offset(g.dx, g.dy < b.top ? b.top : b.bottom)];
  if (y == g.dy) return [g, Offset(g.dx < b.left ? b.left : b.right, g.dy)];
  return [g, Offset(x, g.dy), Offset(x, g.dy < b.top ? b.top : b.bottom)];
}

double leaderLength(List<Offset> pts) {
  var d = 0.0;
  for (var i = 1; i < pts.length; i++) {
    d += (pts[i] - pts[i - 1]).distance;
  }
  return d;
}

bool _segmentHits(Offset a, Offset b, Rect r) {
  // orthogonal segments only
  final s = Rect.fromPoints(a, b).inflate(0.5);
  return s.overlaps(r);
}

/// Picks the spot of the guide in [room]: the four corners first, the one opposite the part preferred
/// (top right at the wide shot; at the top or the bottom as [top] says, when given), then spots further along the top and bottom edges, the balloon beside
/// the mascot in one of the sizes of [balloons] (preferred first); the first spot that covers nothing in
/// [obstacles], keeps the glyph and its leader free and keeps the leader short wins. When nothing is free,
/// the spot covering the least is returned with [GuidePlacement.clear] false.
GuidePlacement placeGuide({
  required Rect room,
  required Size mascot,
  List<Size> balloons = const [],
  required List<Rect> obstacles,
  Offset? glyph,
  Offset? part,
  bool? top,
  double side = 24,
  GuidePlacement? keep,
}) {
  final candidates = <(int, GuidePlacement)>[];
  final preferRight = part == null || part.dx < room.center.dx;
  final preferTop = top ?? (part == null || part.dy > room.center.dy);
  final slides = math.max(0, ((room.width - 2 * side - mascot.width) / 16).floor());
  final sizes = balloons.isEmpty ? const <Size?>[null] : balloons;
  for (var slide = 0; slide <= slides; slide++) {
    for (final atTop in [preferTop, !preferTop]) {
      for (final right in [preferRight, !preferRight]) {
        final cornerRank = (atTop == preferTop ? 0 : 2) + (right == preferRight ? 0 : 1);
        final my = atTop ? room.top + GuideMetrics.inset : room.bottom - GuideMetrics.inset - mascot.height;
        final mx = right ? room.right - side - mascot.width - slide * 16 : room.left + side + slide * 16;
        final m = Rect.fromLTWH(mx, my, mascot.width, mascot.height);
        for (var i = 0; i < sizes.length; i++) {
          final balloon = sizes[i];
          // the balloon toward the middle first (from a corner it can only go that way)
          for (final inner in [true, false]) {
            if (balloon == null && !inner) continue;
            final left = inner == right;
            Rect? b;
            if (balloon != null) {
              final bx = left ? m.left - GuideMetrics.tail - balloon.width : m.right + GuideMetrics.tail;
              final lo = room.top + GuideMetrics.inset;
              final by = (m.top + m.height * 0.5 - balloon.height / 2)
                  .clamp(lo, math.max(lo, room.bottom - GuideMetrics.inset - balloon.height))
                  .toDouble();
              b = Rect.fromLTWH(bx, by, balloon.width, balloon.height);
              if (b.left < room.left + 12 || b.right > room.right - 12) continue;
            }
            final rank = slide * 32 + cornerRank * 8 + i * 2 + (inner ? 0 : 1);
            candidates.add((rank, GuidePlacement(mascot: m, balloon: b, balloonLeft: left, rank: rank)));
          }
        }
      }
    }
  }
  candidates.sort((a, b) => a.$1.compareTo(b.$1));
  // a spot that still works is kept, in any balloon size (no jumping around while the sentence changes)
  if (keep != null) {
    final same = [
      for (final c in candidates)
        if (c.$2.mascot == keep.mascot && c.$2.balloonLeft == keep.balloonLeft) c,
    ];
    candidates
      ..removeWhere(same.contains)
      ..insertAll(0, same);
  }
  GuidePlacement? best;
  var bestCost = double.infinity;
  for (final (rank, c) in candidates) {
    final cost = _cost(c, obstacles, glyph);
    if (cost == 0) {
      return GuidePlacement(mascot: c.mascot, balloon: c.balloon, balloonLeft: c.balloonLeft, rank: math.max(0, rank));
    }
    if (cost < bestCost) {
      bestCost = cost;
      best = c;
    }
  }
  final b = best;
  if (b == null) {
    // no balloon fits anywhere (a room with no width yet, before the viewport metrics arrive): the mascot
    // alone in the preferred top corner
    final mx = preferRight ? room.right - side - mascot.width : room.left + side;
    final m = Rect.fromLTWH(mx, room.top + GuideMetrics.inset, mascot.width, mascot.height);
    return GuidePlacement(mascot: m, balloonLeft: preferRight, clear: false);
  }
  return GuidePlacement(mascot: b.mascot, balloon: b.balloon, balloonLeft: b.balloonLeft, clear: false, rank: b.rank);
}

/// Area of [obstacles] (and of the glyph) covered by the spot, plus penalties for a leader that is too
/// long or runs through the mascot; 0 when the spot is free.
double _cost(GuidePlacement c, List<Rect> obstacles, Offset? glyph) {
  const k = GuideMetrics.clearance;
  final rects = [c.mascot.inflate(k), if (c.balloon != null) c.balloon!.inflate(k)];
  var cost = 0.0;
  for (final r in rects) {
    for (final o in obstacles) {
      final i = r.intersect(o);
      if (i.width > 0 && i.height > 0) cost += i.width * i.height;
    }
    if (glyph != null && r.inflate(8).contains(glyph)) cost += 400;
  }
  final b = c.balloon;
  if (glyph != null && b != null) {
    final route = routeLeader(glyph, b);
    final len = leaderLength(route);
    if (len > GuideMetrics.maxLeader) cost += (len - GuideMetrics.maxLeader) * 10;
    for (var i = 1; i < route.length; i++) {
      if (_segmentHits(route[i - 1], route[i], c.mascot.deflate(2))) cost += 300;
    }
  }
  return cost;
}

// ---------------------------------------------------------------------------------------------- silhouette
/// The bike's coarse silhouette on screen (cells of [FigureImage.cells] through each layer's transform,
/// the component that came out and the camera), clipped to [clip]: what the guide must not cover. The
/// layers in [skip] are left out.
List<Rect> stageSilhouette(
  FigureManifest man,
  FigureState st,
  StageGeometry g,
  FigureCamera cam, {
  PopOut? pop,
  List<String> popped = const [],
  Set<String> skip = const {},
  Rect? clip,
}) {
  final out = <Rect>[];
  final box = g.box;
  void add(Rect wide) {
    final r = g.wideRectToScreen(wide, cam);
    if (clip != null && !r.overlaps(clip)) return;
    out.add(r);
  }

  for (final cell in man.baseShadowed.cells) {
    add(FigureGeometry.rectToScreen(cell, box));
  }
  for (final l in man.layers) {
    if (skip.contains(l.id)) continue;
    final lift = st.liftOf(l);
    final isPopped = pop != null && popped.contains(l.id);
    final img = isPopped || lift >= 0.15 ? l.isolated : l.context;
    for (final cell in img.cells) {
      var r = FigureGeometry.rectToScreen(FigureGeometry.mapRect(cell, l.exploded, lift), box);
      if (isPopped) r = pop.mapRect(r);
      add(r);
    }
  }
  return out;
}
