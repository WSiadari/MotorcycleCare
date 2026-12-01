import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

const mascotAssetDir = 'assets/welcome/mascot';

/// Height over width of the mascot images (mascot.json 'aspect'; the layout needs it before they load).
const mascotAspect = 0.95987;

/// Expressions of the guide mascot.
enum MascotMood {
  /// The original face (wide shot).
  greet,

  /// Smaller eyes, brows slanting in, small wavy mouth (overdue).
  worried,

  /// Eyes glancing toward the part, small mouth to one side (due soon).
  thinking,

  /// ^ ^ eyes, open smile (on track).
  happy,

  /// Bigger eyes, small round mouth (the bike fully apart).
  wow,
}

/// A closed outline in face coordinates (0..1 of the mascot image).
class FaceShape {
  const FaceShape(this.centre, this.points);

  final Offset centre;
  final List<Offset> points;

  static FaceShape parse(Map<String, dynamic> j, {String key = 'outline', String centreKey = 'centre'}) => FaceShape(
        _pt(j[centreKey] as List),
        [for (final p in (j[key] as List)) _pt(p as List)],
      );

  static Offset _pt(List p) => Offset((p[0] as num).toDouble(), (p[1] as num).toDouble());

  /// Smooth closed path through the outline points (Catmull-Rom), mapped by [map].
  Path path(Offset Function(Offset) map) {
    final pts = [for (final p in points) map(p)];
    final n = pts.length;
    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    for (var i = 0; i < n; i++) {
      final p0 = pts[(i - 1 + n) % n], p1 = pts[i], p2 = pts[(i + 1) % n], p3 = pts[(i + 2) % n];
      final c1 = p1 + (p2 - p0) / 6, c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    return path..close();
  }

  /// Extent of the outline around its centre (half width, half height).
  Size get radii {
    var w = 0.0, h = 0.0;
    for (final p in points) {
      w = math.max(w, (p.dx - centre.dx).abs());
      h = math.max(h, (p.dy - centre.dy).abs());
    }
    return Size(w, h);
  }

  double get top => points.map((p) => p.dy).reduce(math.min);
}

/// Face of the mascot, measured from its source image by tools/welcome_render/mascot_prepare.py.
class MascotFace {
  const MascotFace({
    required this.aspect,
    required this.eyes,
    required this.eyeColors,
    required this.lights,
    required this.lightColor,
    required this.mouth,
    required this.mouthColor,
    required this.tongue,
    required this.tongueColor,
    required this.cheeks,
    required this.cheekColor,
    this.opening,
    this.visorColor = const Color(0xFFAAACC1),
    this.visorRimColor = const Color(0xFFDFDCEB),
    this.visorEdge,
  });

  /// Height over width of the mascot image.
  final double aspect;
  final List<FaceShape> eyes;
  final List<Color> eyeColors;

  /// Highlight of each eye: centre and radius (fraction of the image width).
  final List<(Offset, double)> lights;
  final Color lightColor;
  final FaceShape mouth;
  final Color mouthColor;
  final FaceShape tongue;
  final Color tongueColor;
  final List<FaceShape> cheeks;
  final Color cheekColor;

  /// The helmet's face opening (the skin area under the raised visor).
  final FaceShape? opening;

  /// Visor glass and its light rim.
  final Color visorColor;
  final Color visorRimColor;

  /// The visor's lower edge as it sits raised: a line over the opening, left end and right end.
  final (Offset, Offset)? visorEdge;

  static Color _c(List c) => Color.fromARGB(255, c[0] as int, c[1] as int, c[2] as int);

  factory MascotFace.parse(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    final f = j['face'] as Map<String, dynamic>;
    final eyes = (f['eyes'] as List).cast<Map<String, dynamic>>();
    final mouth = f['mouth'] as Map<String, dynamic>;
    final cheeks = (f['cheeks'] as List).cast<Map<String, dynamic>>();
    final opening = f['opening'] as Map<String, dynamic>?;
    final visor = f['visor'] as Map<String, dynamic>?;
    final edge = (visor?['edge'] as List?)?.cast<List>();
    return MascotFace(
      aspect: (j['aspect'] as num).toDouble(),
      eyes: [for (final e in eyes) FaceShape.parse(e)],
      eyeColors: [for (final e in eyes) _c(e['color'] as List)],
      lights: [
        for (final e in eyes)
          for (final l in (e['lights'] as List).cast<Map<String, dynamic>>().take(1))
            (FaceShape._pt(l['centre'] as List), (l['radius'] as num).toDouble()),
      ],
      lightColor: _c(eyes.first['lightColor'] as List),
      mouth: FaceShape.parse(mouth),
      mouthColor: _c(mouth['color'] as List),
      tongue: FaceShape.parse(mouth, key: 'tongue', centreKey: 'tongueCentre'),
      tongueColor: _c(mouth['tongueColor'] as List),
      cheeks: [for (final c in cheeks) FaceShape.parse(c)],
      cheekColor: _c(cheeks.first['color'] as List),
      opening: opening == null ? null : FaceShape.parse(opening),
      visorColor: visor == null ? const Color(0xFFAAACC1) : _c(visor['color'] as List),
      visorRimColor: visor == null ? const Color(0xFFDFDCEB) : _c(visor['rimColor'] as List),
      visorEdge: edge == null ? null : (FaceShape._pt(edge[0]), FaceShape._pt(edge[1])),
    );
  }
}

/// Mascot images (blank-face body, original face for the fallback) and the face description.
class MascotAssets {
  MascotAssets(this.face, this.body, this.original);

  final MascotFace face;
  final ui.Image body;
  final ui.Image original;

  int get decodedBytes => (body.width * body.height + original.width * original.height) * 4;

  void dispose() {
    body.dispose();
    original.dispose();
  }

  static Future<ui.Image> _image(AssetBundle bundle, String file, ImageConfiguration config) {
    final stream = AssetImage('$mascotAssetDir/$file', bundle: bundle).resolve(config);
    final completer = Completer<ui.Image>();
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      stream.removeListener(listener);
      completer.complete(info.image);
    }, onError: (e, st) {
      stream.removeListener(listener);
      completer.completeError(e, st);
    });
    stream.addListener(listener);
    return completer.future;
  }

  static Future<MascotAssets> load(AssetBundle bundle, ImageConfiguration config) async {
    final face = MascotFace.parse(await bundle.loadString('$mascotAssetDir/mascot.json', cache: false));
    final images = await Future.wait([
      _image(bundle, 'mascot_body.webp', config),
      _image(bundle, 'mascot_default.webp', config),
    ]);
    return MascotAssets(face, images[0], images[1]);
  }
}

/// Paints the mascot: its body image and the face features for a mood (crossfading from [from] while
/// [moodT] < 1), with blinking ([blink] 0..1 closes the eyes), talking ([talk] 0..1 opens the mouth) and
/// the visor coming down over the closed eyes ([visor] 0 raised .. 1 down). Opacities go through paint
/// colours; nothing is composited offscreen.
class MascotPainter extends CustomPainter {
  MascotPainter({
    required this.assets,
    required this.mood,
    this.from,
    this.moodT = 1,
    this.blink = 0,
    this.talk = 0,
    this.look = 0,
    this.opacity = 1,
    this.originalFace = false,
    this.visor = 0,
    this.visorFade = false,
  });

  final MascotAssets assets;
  final MascotMood mood;
  final MascotMood? from;
  final double moodT;
  final double blink;

  /// Mouth movement while talking (0 closed .. 1 as drawn).
  final double talk;

  /// Glance direction of the eyes (-1 left .. 1 right), for the thinking face.
  final double look;
  final double opacity;

  /// Draws the original face image (fallback when features cannot be drawn).
  final bool originalFace;

  /// How far the visor is down (0 raised, as drawn .. 1 down over the eyes).
  final double visor;

  /// Reduced motion: the visor does not slide, it fades in at its lowered place ([visor] is its opacity)
  /// and the eyes are closed once it is mostly there.
  final bool visorFade;

  /// How far the visor's lower edge comes down at full [visor], as a fraction of the mascot's height:
  /// past the closed eyes, above the smile.
  static const visorDrop = 0.165;

  /// Draws the image fitted into [rect].
  static void _image(Canvas canvas, ui.Image img, Rect rect, double alpha) {
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      rect,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0))
        ..filterQuality = FilterQuality.medium,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final a = opacity.clamp(0.0, 1.0);
    if (a <= 0.01) return;
    final rect = Offset.zero & size;
    if (originalFace) {
      _image(canvas, assets.original, rect, a);
      return;
    }
    _image(canvas, assets.body, rect, a);
    final t = moodT.clamp(0.0, 1.0);
    final f = from;
    if (f != null && f != mood && t < 1) {
      _face(canvas, size, f, a * (1 - t));
      _face(canvas, size, mood, a * t);
    } else {
      _face(canvas, size, mood, a);
    }
    _visor(canvas, size, a);
  }

  /// A drop-down visor: glass in the visor's colour slides out from under the raised visor's lower edge,
  /// inside the face opening, turning a little about the hinge on the left as it comes down.
  void _visor(Canvas canvas, Size size, double a) {
    final shown = visor.clamp(0.0, 1.0);
    final v = visorFade ? 1.0 : Curves.easeOut.transform(shown);
    if (visorFade) a *= shown;
    final face = assets.face;
    final opening = face.opening, edge = face.visorEdge;
    if (shown <= 0.001 || a <= 0.001 || opening == null || edge == null) return;
    Offset map(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
    final w = size.width;
    final e0 = map(edge.$1), e1 = map(edge.$2);
    final along = e1 - e0;
    final u = along / along.distance;
    final n = Offset(-u.dy, u.dx).dy > 0 ? Offset(-u.dy, u.dx) : Offset(u.dy, -u.dx);
    final drop = v * visorDrop * size.height;
    // the far end comes down a little more than the hinge end
    final b0 = e0 + n * (drop * 0.94), b1 = e1 + n * (drop * 1.06);
    final top0 = e0 - n * (0.06 * size.height), top1 = e1 - n * (0.06 * size.height);
    final ext = u * (0.08 * w);
    final band = Path()
      ..moveTo((top0 - ext).dx, (top0 - ext).dy)
      ..lineTo((top1 + ext).dx, (top1 + ext).dy)
      ..lineTo((b1 + ext).dx, (b1 + ext).dy)
      ..lineTo((b0 - ext).dx, (b0 - ext).dy)
      ..close();
    canvas.save();
    canvas.clipPath(opening.path(map));
    Color c(Color x, double k) => x.withValues(alpha: x.a * k * a);
    final mid0 = (top0 + top1) / 2, mid1 = (b0 + b1) / 2;
    canvas.drawPath(
      band,
      Paint()
        ..shader = ui.Gradient.linear(mid0, mid1, [c(face.visorColor, 0.96), c(face.visorColor, 0.86)]),
    );
    // a slanted highlight, like the raised visor's
    final s0 = Offset.lerp(b0, b1, 0.58)!, s1 = Offset.lerp(b0, b1, 0.70)!;
    final streak = Path()
      ..moveTo(s0.dx, s0.dy)
      ..lineTo(s1.dx, s1.dy)
      ..lineTo(s1.dx + u.dx * 0.05 * w - n.dx * drop, s1.dy - n.dy * drop * 1.4)
      ..lineTo(s0.dx + u.dx * 0.05 * w - n.dx * drop, s0.dy - n.dy * drop * 1.4)
      ..close();
    canvas.save();
    canvas.clipPath(band);
    canvas.drawPath(streak, Paint()..color = c(const Color(0xFFFFFFFF), 0.28));
    canvas.restore();
    // its lower edge: a light rim over a hairline of shade on the face
    final edgePath = Path()
      ..moveTo((b0 - ext).dx, (b0 - ext).dy)
      ..lineTo((b1 + ext).dx, (b1 + ext).dy);
    canvas.drawPath(
        edgePath.shift(n * (0.014 * w)),
        Paint()
          ..color = c(const Color(0xFF1E1A17), 0.16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.012 * w);
    canvas.drawPath(
        edgePath,
        Paint()
          ..color = c(face.visorRimColor, 1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.024 * w);
    canvas.restore();
  }

  void _face(Canvas canvas, Size size, MascotMood m, double a) {
    if (a <= 0.01) return;
    final face = assets.face;
    final w = size.width;
    Offset map(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
    Color fade(Color c, [double k = 1]) => c.withValues(alpha: c.a * a * k);

    // cheeks
    for (final c in face.cheeks) {
      canvas.drawPath(c.path(map), Paint()..color = fade(face.cheekColor, m == MascotMood.worried ? 0.6 : 1));
    }

    // eyes
    final eyeScale = switch (m) {
      MascotMood.worried => 0.82,
      MascotMood.wow => 1.18,
      _ => 1.0,
    };
    final glance = m == MascotMood.thinking ? look.clamp(-1.0, 1.0) * 0.012 : 0.0;
    // eyes close as the visor comes down
    final shut = visorFade ? (visor >= 0.5 ? 1.0 : 0.0) : visor.clamp(0.0, 1.0);
    final open = 1 - math.max(blink.clamp(0.0, 1.0), shut) * 0.9;
    for (var i = 0; i < face.eyes.length; i++) {
      final e = face.eyes[i];
      final color = face.eyeColors[i];
      if (m == MascotMood.happy) {
        // ^ ^ : an arc over the eye
        final r = e.radii;
        final c = map(e.centre);
        final rw = r.width * size.width, rh = r.height * size.height;
        final arc = Path()
          ..moveTo(c.dx - rw * 0.95, c.dy + rh * 0.25)
          ..quadraticBezierTo(c.dx, c.dy - rh * 1.15, c.dx + rw * 0.95, c.dy + rh * 0.25);
        canvas.drawPath(
            arc,
            Paint()
              ..color = fade(color)
              ..style = PaintingStyle.stroke
              ..strokeWidth = w * 0.022
              ..strokeCap = StrokeCap.round);
        continue;
      }
      final centre = map(e.centre) + Offset(glance * w, 0);
      Offset mapEye(Offset p) {
        final q = map(p) - map(e.centre);
        return centre + Offset(q.dx * eyeScale, q.dy * eyeScale * open);
      }

      canvas.drawPath(e.path(mapEye), Paint()..color = fade(color));
      if (open > 0.5 && i < face.lights.length) {
        final (lc, lr) = face.lights[i];
        final p = mapEye(lc);
        canvas.drawCircle(p, lr * w * eyeScale, Paint()..color = fade(face.lightColor));
      }
      if (m == MascotMood.worried) {
        // brows slanting up toward the middle of the face
        final r = e.radii;
        final rw = r.width * size.width * eyeScale, rh = r.height * size.height * eyeScale;
        final inward = i == 0 ? 1.0 : -1.0;
        final y = centre.dy - rh * 1.45;
        canvas.drawLine(
          Offset(centre.dx - inward * rw * 0.9, y + rh * 0.12),
          Offset(centre.dx + inward * rw * 0.6, y - rh * 0.28),
          Paint()
            ..color = fade(color)
            ..strokeWidth = w * 0.016
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // mouth
    final mouth = face.mouth;
    final mc = map(mouth.centre);
    final mr = mouth.radii;
    final mw = mr.width * size.width, mh = mr.height * size.height;
    final talkOpen = 1 - talk.clamp(0.0, 1.0);
    switch (m) {
      case MascotMood.greet || MascotMood.happy:
        final grow = m == MascotMood.happy ? 1.1 : 1.0;
        // opens and closes about its upper edge while talking
        final topY = map(Offset(0, mouth.top)).dy;
        final k = 0.35 + 0.65 * talkOpen;
        Offset mapMouth(Offset p) {
          final q = map(p);
          return Offset(mc.dx + (q.dx - mc.dx) * grow, topY + (q.dy - topY) * k * grow);
        }

        final path = mouth.path(mapMouth);
        canvas.drawPath(path, Paint()..color = fade(face.mouthColor));
        canvas.save();
        canvas.clipPath(path);
        canvas.drawPath(face.tongue.path(mapMouth), Paint()..color = fade(face.tongueColor));
        canvas.restore();
      case MascotMood.worried:
        final y = mc.dy - mh * 0.1;
        final wave = Path()..moveTo(mc.dx - mw * 0.55, y);
        for (var i = 1; i <= 4; i++) {
          final x0 = mc.dx - mw * 0.55 + (i - 0.5) * mw * 0.275;
          final x1 = mc.dx - mw * 0.55 + i * mw * 0.275;
          wave.quadraticBezierTo(x0, y + (i.isOdd ? -1 : 1) * mh * 0.22, x1, y);
        }
        canvas.drawPath(
            wave,
            Paint()
              ..color = fade(face.mouthColor)
              ..style = PaintingStyle.stroke
              ..strokeWidth = w * 0.016
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round);
      case MascotMood.thinking:
        final dx = look.clamp(-1.0, 1.0) * mw * 0.35;
        final r = Rect.fromCenter(center: mc + Offset(dx, -mh * 0.1), width: mw * 0.55, height: mh * (0.28 + 0.3 * (1 - talkOpen)));
        canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)), Paint()..color = fade(face.mouthColor));
      case MascotMood.wow:
        final r = Rect.fromCenter(center: mc, width: mw * 0.62, height: mh * (0.75 + 0.15 * talkOpen));
        canvas.drawOval(r, Paint()..color = fade(face.mouthColor));
        canvas.drawOval(
            Rect.fromLTRB(r.left + r.width * 0.2, r.center.dy + r.height * 0.05, r.right - r.width * 0.2, r.bottom - r.height * 0.08),
            Paint()..color = fade(face.tongueColor));
    }
  }

  @override
  bool shouldRepaint(MascotPainter old) =>
      old.mood != mood ||
      old.from != from ||
      old.moodT != moodT ||
      old.blink != blink ||
      old.talk != talk ||
      old.look != look ||
      old.opacity != opacity ||
      old.originalFace != originalFace ||
      old.visor != visor ||
      old.visorFade != visorFade ||
      old.assets != assets;
}
