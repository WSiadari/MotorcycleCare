import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/widgets.dart' show Matrix4;

import '../../../theme/motion.dart';

/// Virtual camera over the layered figure: the figure point shown at the stage focal point, and a zoom.
/// One camera matrix is applied to the whole stage; every screen position (anchors, labels, the component
/// that comes out) is derived from the same matrix.
@immutable
class FigureCamera {
  const FigureCamera(this.center, this.zoom);

  /// Point of the render frame (0..1 on both axes) that sits at the stage focal point.
  final Offset center;
  final double zoom;

  /// Inspection zooms out a little so every part stays on screen; focus shots zoom in.
  static const double minZoom = 0.85;
  static const double maxZoom = 2.6;

  @override
  bool operator ==(Object other) => other is FigureCamera && other.center == center && other.zoom == zoom;

  @override
  int get hashCode => Object.hash(center, zoom);

  @override
  String toString() => 'FigureCamera(${center.dx.toStringAsFixed(3)}, ${center.dy.toStringAsFixed(3)}, '
      'x${zoom.toStringAsFixed(2)})';
}

/// Where a component is presented when the camera focuses on it. Positions are fractions of the stage
/// room (the hero below the wordmark).
@immutable
class FocusSpec {
  const FocusSpec({
    required this.zoom,
    required this.place,
    required this.label,
    required this.labelOnLeft,
    this.present,
    this.popTravel = 0,
    this.popScale = 1,
    this.panels = const {},
    this.labelInBand = false,
  });

  /// Camera zoom on the component (2.0-2.4).
  final double zoom;

  /// Screen position of the component at rest under the focused camera.
  final Offset place;

  /// Outer end of the leader; the label's first line is centred on it.
  final Offset label;

  /// The label sits left of its leader end (text right-aligned) instead of right of it.
  final bool labelOnLeft;

  /// Screen position the component's centre comes to (null: it does not come out).
  final Offset? present;

  /// How far the path first follows the mounting axis, in dp (the control point of its curve).
  final double popTravel;

  /// Size of the component that came out, relative to its size under the camera (1.5-1.8).
  final double popScale;

  /// Body panels that slide open (share of their explode offset) so the component can come out.
  final Map<String, double> panels;

  /// The label sits in the wordmark row, right-aligned, where the stage always fades to the studio colour
  /// ([label] and [labelOnLeft] are not used): for parts high on the bike, whose surroundings the zoomed
  /// bike fills.
  final bool labelInBand;
}

/// Shots of the focus loop on the demo bike.
const focusSpecs = <String, FocusSpec>{
  // the caliper comes off the fork and floats over the floor, like a product shot
  'brake_pads': FocusSpec(
    zoom: 2.2,
    place: Offset(0.42, 0.36),
    present: Offset(0.66, 0.42),
    popTravel: 30,
    popScale: 1.7,
    label: Offset(0.36, 0.88),
    labelOnLeft: true,
  ),
  // the filler cap (with its dipstick) rises out of the engine, light against the dark side cover
  'engine_oil': FocusSpec(
    zoom: 2.4,
    place: Offset(0.56, 0.62),
    present: Offset(0.50, 0.30),
    popTravel: 30,
    popScale: 1.8,
    label: Offset(0.70, 0.0),
    labelOnLeft: false,
    labelInBand: true,
  ),
  // the tank lifts away, the air box comes up
  'air_filter': FocusSpec(
    zoom: 2.2,
    place: Offset(0.42, 0.74),
    present: Offset(0.40, 0.40),
    popTravel: 30,
    popScale: 1.5,
    label: Offset(0.70, 0.0),
    labelOnLeft: false,
    labelInBand: true,
    panels: {'tank': 1.0, 'fairing': 0.5},
  ),
  // the spark plug sits inside the cylinder head: the head is lit, nothing comes out
  'spark_plug': FocusSpec(
    zoom: 2.2,
    place: Offset(0.44, 0.66),
    label: Offset(0.70, 0.0),
    labelOnLeft: false,
    labelInBand: true,
    panels: {'tank': 1.0},
  ),
};

/// Geometry of the stage: the hero it is drawn in, the render frame at the wide shot, and the focal point.
@immutable
class StageGeometry {
  const StageGeometry(
      {required this.hero, required this.box, required this.focal, required this.bike, required this.room});

  /// Size of the hero (the stage clips to it).
  final Size hero;

  /// Render frame at the wide shot, in hero coordinates (may extend past the hero edges).
  final Rect box;

  /// Stage focal point: the wide camera's centre maps here and stays here at every zoom.
  final Offset focal;

  /// Assembled bike (with its floor shadow) in frame coordinates; the camera keeps its centre on it.
  final Rect bike;

  /// Part of the hero below the wordmark where the stage is composed; focus places, presentation places
  /// and labels are fractions of it.
  final Rect room;

  /// Point of [room] for fractions [f].
  Offset inRoom(Offset f) => Offset(room.left + f.dx * room.width, room.top + f.dy * room.height);

  /// Assembled bike width over the screen width at the wide shot.
  static const double wideBikeWidth = 0.9;

  /// Layout for a hero of [hero] size whose top [top] dp hold the wordmark: the bike at 90 % of the
  /// width, centred in the room below the wordmark.
  factory StageGeometry.of(Size hero,
      {required double top, required double frameAspect, required double bikeWidthFraction, required Rect bike}) {
    final room = Rect.fromLTRB(0, top, hero.width, hero.height - 8);
    // 90 % of the width, or less when the room is too low for the bike (panels included)
    final byWidth = hero.width * wideBikeWidth / bikeWidthFraction;
    // bike.height is a share of the frame height: the frame may be at most this high
    final byHeight = room.height * 0.96 / bike.height * frameAspect;
    final boxW = math.min(byWidth, byHeight);
    final boxH = boxW / frameAspect;
    final bikeCentre = bike.center;
    final box = Rect.fromLTWH(
      room.center.dx - bikeCentre.dx * boxW,
      room.center.dy - bikeCentre.dy * boxH,
      boxW,
      boxH,
    );
    return StageGeometry(hero: hero, box: box, focal: room.center, bike: bike, room: room);
  }

  Size get frameSize => box.size;

  /// Point of the render frame in wide-shot hero coordinates.
  Offset frameToWide(Offset u) => Offset(box.left + u.dx * box.width, box.top + u.dy * box.height);

  /// A wide-shot point seen through [cam].
  Offset wideToScreen(Offset p, FigureCamera cam) => focal + (p - frameToWide(cam.center)) * cam.zoom;

  Offset frameToScreen(Offset u, FigureCamera cam) => wideToScreen(frameToWide(u), cam);

  Rect wideRectToScreen(Rect r, FigureCamera cam) =>
      Rect.fromPoints(wideToScreen(r.topLeft, cam), wideToScreen(r.bottomRight, cam));

  /// Matrix that maps wide-shot hero coordinates to the screen for [cam] (applied once to the stage).
  Matrix4 matrix(FigureCamera cam) {
    final c = frameToWide(cam.center);
    return Matrix4.identity()
      ..translateByDouble(focal.dx, focal.dy, 0, 1)
      ..scaleByDouble(cam.zoom, cam.zoom, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }

  FigureCamera get wide => FigureCamera(
        Offset((focal.dx - box.left) / box.width, (focal.dy - box.top) / box.height),
        1,
      );

  /// Camera that shows the frame point [target] at hero position [place] (fractions) with [zoom].
  FigureCamera focusOn(Offset target, Offset place, double zoom) {
    final z = zoom.clamp(FigureCamera.minZoom, FigureCamera.maxZoom);
    final p = inRoom(place);
    final d = p - focal;
    return clamp(FigureCamera(target - Offset(d.dx / (z * box.width), d.dy / (z * box.height)), z));
  }

  /// Keeps the zoom in range and the camera centre on the bike, so the bike never slides out of the hero.
  FigureCamera clamp(FigureCamera cam) {
    final z = cam.zoom.clamp(FigureCamera.minZoom, FigureCamera.maxZoom);
    final c = Offset(cam.center.dx.clamp(bike.left, bike.right), cam.center.dy.clamp(bike.top, bike.bottom));
    return FigureCamera(c, z);
  }

  /// Distance between two cameras as a fraction of the hero width, measured at the lower zoom.
  double distance(FigureCamera a, FigureCamera b) {
    final d = b.center - a.center;
    final px = Offset(d.dx * box.width, d.dy * box.height).distance * math.min(a.zoom, b.zoom);
    return px / hero.width;
  }
}

/// A camera move between two shots: eased centre, zoom interpolated in log space (constant perceived
/// speed), and a shallow zoom-out in the middle of long moves so the viewer keeps the overview.
@immutable
class CameraMove {
  const CameraMove(this.from, this.to, {required this.duration, this.dip = 0});

  /// Move between [a] and [b] on [g]: 900-1,100 ms by distance; moves longer than 35 % of the hero
  /// width dip their zoom, up to 15 % from 80 %.
  factory CameraMove.between(FigureCamera a, FigureCamera b, StageGeometry g) {
    final d = g.distance(a, b);
    final dip = 0.15 * _smooth((d - 0.35) / 0.45);
    final ms = Motion.cameraMoveMin.inMilliseconds +
        (Motion.cameraMoveMax - Motion.cameraMoveMin).inMilliseconds * d.clamp(0.0, 1.0);
    return CameraMove(a, b, duration: Duration(milliseconds: ms.round()), dip: dip);
  }

  final FigureCamera from;
  final FigureCamera to;
  final Duration duration;

  /// Share the zoom drops at the middle of the move (0 for short moves).
  final double dip;

  double get ms => duration.inMilliseconds.toDouble();

  static double _smooth(double x) {
    final t = x.clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// Camera at [t] (0..1 of the move).
  FigureCamera at(double t) {
    final x = t.clamp(0.0, 1.0);
    if (x >= 1) return to;
    final e = Motion.camera.transform(x);
    final centre = Offset.lerp(from.center, to.center, e)!;
    final logZ = math.log(from.zoom) + (math.log(to.zoom) - math.log(from.zoom)) * e;
    final z = math.exp(logZ) * (1 - dip * math.sin(math.pi * x));
    return FigureCamera(centre, z.clamp(FigureCamera.minZoom, FigureCamera.maxZoom));
  }
}
