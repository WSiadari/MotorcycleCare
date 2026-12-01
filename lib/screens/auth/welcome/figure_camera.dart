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

/// How the camera frames a component, and where the guide stands meanwhile. The guide takes the lane
/// along the top or the bottom of the room ([guideAtTop]); positions are measured from that lane's inner
/// edge ([StageGeometry.fromLane]), so the shot leaves the same free lane on every screen height and the
/// part stays within reach of the guide's balloon.
@immutable
class FocusSpec {
  const FocusSpec({
    required this.zoom,
    required this.guideAtTop,
    required this.place,
    this.present,
    this.popTravel = 0,
    this.popScale = 1,
    this.panels = const {},
  });

  /// Camera zoom on the component (2.0-2.4).
  final double zoom;

  /// The guide stands in the lane under the header (air above the bike), or in the lane above the
  /// component bar (floor below it).
  final bool guideAtTop;

  /// Screen position of the component at rest under the focused camera: across, a share of the room's
  /// width; along, dp from the guide's lane edge into the room.
  final Offset place;

  /// Where the component's centre comes to (same measure as [place]; null: it does not come out).
  final Offset? present;

  /// How far the path first follows the mounting axis, in dp (the control point of its curve).
  final double popTravel;

  /// Size of the component that came out, relative to its size under the camera.
  final double popScale;

  /// Body panels that slide open (share of their explode offset; more than 1 lifts them out of the
  /// picture) so the component can come out.
  final Map<String, double> panels;
}

/// Shots of the focus loop on the demo bike. Each one leaves a lane of studio floor or air for the guide
/// and its balloon.
const focusSpecs = <String, FocusSpec>{
  // the caliper comes off the fork and floats over the floor, like a product shot; the guide stands on
  // the floor in front of the wheel
  'brake_pads': FocusSpec(
    zoom: 2.2,
    guideAtTop: false,
    place: Offset(0.50, 100),
    present: Offset(0.60, 45),
    popTravel: 30,
    popScale: 1.7,
  ),
  // the oil filter and the filler cap (with its dipstick) come out of the engine together and are laid
  // out on the floor below it; the guide stands beside them
  'engine_oil': FocusSpec(
    zoom: 2.2,
    guideAtTop: false,
    place: Offset(0.40, 120),
    present: Offset(0.40, 50),
    popTravel: 30,
    popScale: 1.5,
  ),
  // the tank lifts away out of the picture, the air box comes up; the guide stands in the air above
  'air_filter': FocusSpec(
    zoom: 2.2,
    guideAtTop: true,
    place: Offset(0.30, 80),
    present: Offset(0.50, 70),
    popTravel: 30,
    popScale: 1.5,
    panels: {'tank': 2.5, 'fairing': 1.2},
  ),
  // the spark plug sits inside the cylinder head: the head is lit, nothing comes out
  'spark_plug': FocusSpec(
    zoom: 2.4,
    guideAtTop: true,
    place: Offset(0.55, 95),
    panels: {'tank': 2.5},
  ),
};

/// Geometry of the stage: the hero it is drawn in, the render frame at the wide shot, and the focal point.
@immutable
class StageGeometry {
  const StageGeometry(
      {required this.hero,
      required this.box,
      required this.focal,
      required this.bike,
      required this.room,
      this.lane = 0});

  /// Size of the hero (the stage clips to it).
  final Size hero;

  /// Render frame at the wide shot, in hero coordinates (may extend past the hero edges).
  final Rect box;

  /// Stage focal point: the wide camera's centre maps here and stays here at every zoom.
  final Offset focal;

  /// The bike as it stands (with its visible floor shadow) in frame coordinates; the camera keeps its
  /// centre on it.
  final Rect bike;

  /// Part of the hero below the header where the stage is drawn (it clips to it) and composed; focus
  /// places and presentation places are fractions of it.
  final Rect room;

  /// Height kept free under the header for the guide at the wide shot (and the inspection).
  final double lane;

  /// Point [p] of a focus shot whose guide stands at the top ([guideAtTop]) or the bottom: across, a
  /// share of the room's width; along, dp from the guide's lane edge into the room.
  Offset fromLane(Offset p, {required bool guideAtTop}) => Offset(
        room.left + p.dx * room.width,
        guideAtTop ? room.top + lane + p.dy : room.bottom - lane - p.dy,
      );

  /// Bike width at the wide shot, as a share of the content width (between the side margins).
  static const double wideBikeWidth = 0.92;

  /// At the wide shot the visible floor shadow ends this far above the hero's bottom (the component bar).
  static const double floorGap = 14;

  /// Layout for a hero of [hero] size whose top [top] dp hold the header: the bike ([bike]: as it stands,
  /// in frame coordinates) at 92 % of the content width, centred, standing [floorGap] above the bar,
  /// and smaller only when that would reach into the [lane] kept under the header for the guide.
  factory StageGeometry.of(Size hero,
      {required double top, required double lane, required double side, required double frameAspect, required Rect bike}) {
    final room = Rect.fromLTRB(0, top, hero.width, hero.height);
    final byWidth = (hero.width - 2 * side) * wideBikeWidth / bike.width;
    final byHeight = (hero.height - floorGap - top - lane) / bike.height * frameAspect;
    final boxW = math.max(1.0, math.min(byWidth, byHeight));
    final boxH = boxW / frameAspect;
    final box = Rect.fromLTWH(
      hero.width / 2 - bike.center.dx * boxW,
      hero.height - floorGap - bike.bottom * boxH,
      boxW,
      boxH,
    );
    return StageGeometry(hero: hero, box: box, focal: room.center, bike: bike, room: room, lane: lane);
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

  /// Camera that shows the frame point [target] at the hero position [p] with [zoom].
  FigureCamera focusOn(Offset target, Offset p, double zoom) {
    final z = zoom.clamp(FigureCamera.minZoom, FigureCamera.maxZoom);
    final d = p - focal;
    return clamp(FigureCamera(target - Offset(d.dx / (z * box.width), d.dy / (z * box.height)), z));
  }

  /// Keeps the zoom in range and the camera centre on (or just past) the bike, so the bike never slides
  /// out of the hero.
  FigureCamera clamp(FigureCamera cam) {
    final z = cam.zoom.clamp(FigureCamera.minZoom, FigureCamera.maxZoom);
    // a little past the bike's edge is allowed: a shot may look at the floor just under a wheel
    final r = bike.inflate(0.06);
    final c = Offset(cam.center.dx.clamp(r.left, r.right), cam.center.dy.clamp(r.top, r.bottom));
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
