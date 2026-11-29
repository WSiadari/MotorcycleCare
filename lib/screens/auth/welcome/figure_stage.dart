import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../../models/models.dart';
import 'figure_labels.dart';
import 'figure_manifest.dart';
import 'figure_timeline.dart';

const welcomeAssetDir = 'assets/welcome';

/// Decoded images of the figure.
class FigureAssets {
  FigureAssets(this.manifest, this.images);

  final FigureManifest manifest;
  final Map<String, ui.Image> images;

  /// Decoded bytes held by the figure (width x height x 4 per image).
  int get decodedBytes => images.values.fold(0, (a, i) => a + i.width * i.height * 4);

  void dispose() {
    for (final i in images.values) {
      i.dispose();
    }
  }
}

/// Loads manifest.json and every pass image at the resolution of the asset variant for the device (the
/// camera zooms in, so the layers are not reduced to the wide-shot size).
class FigureAssetLoader {
  FigureAssetLoader._();

  static Future<FigureManifest> manifest(AssetBundle bundle) async =>
      FigureManifest.parse(await bundle.loadString('$welcomeAssetDir/manifest.json', cache: false));

  static Future<ui.Image> image(AssetBundle bundle, String file, ImageConfiguration config) {
    final provider = AssetImage('$welcomeAssetDir/$file', bundle: bundle);
    final completer = Completer<ui.Image>();
    final stream = provider.resolve(config);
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

  static Future<FigureAssets> load(AssetBundle bundle, ImageConfiguration config) async {
    final man = await manifest(bundle);
    final files = {for (final i in man.images) i.file};
    final decoded = await Future.wait([for (final f in files) image(bundle, f, config)]);
    return FigureAssets(man, {for (var i = 0; i < files.length; i++) files.elementAt(i): decoded[i]});
  }
}

void _drawImage(Canvas canvas, ui.Image? image, Rect dst, double alpha, {ColorFilter? filter}) {
  if (image == null || alpha <= 0.002) return;
  final paint = Paint()
    ..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0))
    ..filterQuality = FilterQuality.medium
    ..isAntiAlias = true
    ..colorFilter = filter;
  canvas.drawImageRect(image, Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()), dst, paint);
}

double _smooth(double e0, double e1, double x) {
  final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Grey ghost at a lifted component's home position (exploded-view convention).
const _phantomFilter = ColorFilter.matrix([
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// Draws the layered figure in wide-shot coordinates (the camera matrix is applied by the widget): floor
/// shadow, base, cylinder head highlight, panels and seated components, then the focus veil. The
/// component that came out of the bike is drawn by [PopPainter]. Only image rectangles and paint
/// opacity change between frames; nothing is composited offscreen.
class FigurePainter extends CustomPainter {
  FigurePainter({required this.assets, required this.state, required this.box, this.warmUp = false});

  final FigureAssets assets;
  final FigureState state;
  final Rect box;

  /// Painted under the opaque reveal poster: every primitive used later (images, glyph circles and arcs,
  /// lines, the shadow gradient, the veil) is drawn once so its GPU shader is compiled before it is needed.
  final bool warmUp;

  Rect _static(FigureImage img) => FigureGeometry.rectToScreen(img.box, box);

  void _layer(Canvas canvas, FigureLayer l) {
    final lift = state.liftOf(l);
    final iso = _smooth(0, 0.3, lift);
    if (!l.isPanel && lift > 0.05) {
      _drawImage(canvas, assets.images[l.context.file], _static(l.context), 0.2 * _smooth(0.05, 0.4, lift),
          filter: _phantomFilter);
    }
    if (state.hidden.contains(l.id)) return;
    _drawImage(canvas, assets.images[l.context.file], state.layerDestRect(l, l.context, box), 1 - iso);
    _drawImage(canvas, assets.images[l.isolated.file], state.layerDestRect(l, l.isolated, box), iso);
  }

  void _warmUp(Canvas canvas) {
    final c = box.center;
    const faint = Color(0x05000000);
    for (final s in MaintenanceStatus.values) {
      paintStatusGlyph(canvas, c, s, 0.02);
    }
    canvas.drawLine(c, c + const Offset(12, 0), Paint()..color = faint);
    canvas.drawLine(
        c,
        c + const Offset(0, 12),
        Paint()
          ..color = faint
          ..strokeWidth = 2);
    canvas.drawLine(
        c,
        c + const Offset(12, 12),
        Paint()
          ..color = faint
          ..strokeWidth = 3);
    canvas.drawCircle(c, 3, Paint()..color = faint);
    PopPainter.paintShadow(canvas, Rect.fromCenter(center: c, width: 20, height: 20), 0.01);
    canvas.drawRect(
        Rect.fromCenter(center: c, width: 4, height: 4), Paint()..color = studioColor.withValues(alpha: 0.02));
    final img = assets.images[assets.manifest.baseShadowed.file];
    _drawImage(canvas, img, Rect.fromCenter(center: c, width: 8, height: 8), 0.02, filter: _phantomFilter);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (warmUp) _warmUp(canvas);
    final m = assets.manifest;
    final open = state.openness;
    _drawImage(canvas, assets.images[m.floorShadow.file], _static(m.floorShadow), 1 - open);
    _drawImage(canvas, assets.images[m.floorShadowOpen.file], _static(m.floorShadowOpen), open);
    _drawImage(canvas, assets.images[m.baseShadowed.file], _static(m.baseShadowed), 1);
    _drawImage(canvas, assets.images[m.baseClean.file], _static(m.baseClean), open);
    _drawImage(canvas, assets.images[m.glow.file], _static(m.glow), state.glow * (1 - state.lit));
    for (final l in state.drawOrder()) {
      _layer(canvas, l);
    }
    if (state.veil > 0) {
      // covers the whole hero at any camera position (the hero clips it)
      canvas.drawRect(const Rect.fromLTRB(-4000, -4000, 4000, 4000),
          Paint()..color = studioColor.withValues(alpha: state.veil.clamp(0.0, 1.0)));
    }
    if (state.lit > 0) {
      _drawImage(canvas, assets.images[m.glow.file], _static(m.glow), state.lit);
    }
  }

  @override
  bool shouldRepaint(FigurePainter old) =>
      old.state != state || old.box != box || old.assets != assets || old.warmUp != warmUp;
}

/// Component coming out of the bike, in wide-shot coordinates: it grows about its centre and moves by
/// [offset] (the widget derives it from a curved screen path: first along the mounting axis, then to the
/// presentation place).
class PopOut {
  const PopOut({required this.centre, required this.offset, required this.scale, required this.amount});

  /// Centre of the component at rest.
  final Offset centre;

  /// Displacement of the centre, float included.
  final Offset offset;

  /// Size at full pop (1.5-1.8).
  final double scale;

  /// 0 seated, 1 at its presentation place.
  final double amount;

  double get currentScale => 1 + (scale - 1) * amount;

  Offset map(Offset p) => centre + (p - centre) * currentScale + offset;

  Rect mapRect(Rect r) => Rect.fromPoints(map(r.topLeft), map(r.bottomRight));
}

/// Draws the component that came out of the bike (isolated passes) with a soft contact shadow under it.
class PopPainter extends CustomPainter {
  PopPainter({required this.assets, required this.state, required this.box, required this.layers, required this.pop});

  final FigureAssets assets;
  final FigureState state;
  final Rect box;
  final List<FigureLayer> layers;
  final PopOut pop;

  /// Soft elliptic shadow under [r] (radial gradient, no blur pass).
  static void paintShadow(Canvas canvas, Rect r, double strength) {
    if (strength <= 0.01) return;
    final shadow = Rect.fromCenter(
        center: Offset(r.center.dx, r.bottom + r.height * 0.06), width: r.width * 1.05, height: r.height * 0.22);
    canvas.drawOval(
      shadow,
      Paint()
        ..shader = ui.Gradient.radial(
          shadow.center,
          shadow.width / 2,
          [Color.fromRGBO(30, 26, 23, 0.22 * strength), const Color.fromRGBO(30, 26, 23, 0)],
        ),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (layers.isEmpty || pop.amount <= 0) return;
    var union = Rect.zero;
    final rects = <(FigureLayer, Rect)>[];
    for (final l in layers) {
      final r = pop.mapRect(state.layerDestRect(l, l.isolated, box));
      rects.add((l, r));
      union = union == Rect.zero ? r : union.expandToInclude(r);
    }
    // the shadow stays on the floor plane below the part, growing softer as the part rises
    paintShadow(canvas, union, math.min(1, pop.amount * 1.5));
    for (final (l, r) in rects) {
      _drawImage(canvas, assets.images[l.isolated.file], r, 1);
    }
  }

  @override
  bool shouldRepaint(PopPainter old) => true;
}

/// Static wide composition, used when layers cannot be loaded.
class FallbackFigure extends StatelessWidget {
  const FallbackFigure({super.key, required this.image, required this.box});

  final ImageProvider image;
  final Rect box;

  @override
  Widget build(BuildContext context) => Positioned.fromRect(
        rect: box,
        child: Image(
            image: image, fit: BoxFit.fill, gaplessPlayback: true, errorBuilder: (_, __, ___) => const SizedBox()),
      );
}

/// Pre-rendered orbit clip shown during the first act; the poster (first frame) is visible from the
/// first build, so the figure is never empty.
class RevealVideo extends StatelessWidget {
  const RevealVideo(
      {super.key, required this.controller, required this.poster, required this.rect, required this.opacity});

  final VideoPlayerController? controller;
  final ImageProvider? poster;
  final Rect rect;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    if (opacity <= 0) return const SizedBox.shrink();
    final c = controller;
    final ready = c != null && c.value.isInitialized;
    return Positioned.fromRect(
      rect: rect,
      child: IgnorePointer(
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Stack(fit: StackFit.expand, children: [
            if (poster != null) Image(image: poster!, fit: BoxFit.fill, gaplessPlayback: true),
            if (ready) VideoPlayer(c),
          ]),
        ),
      ),
    );
  }
}

/// Plays one haptic click per call, safely.
void haptic(Future<void> Function() f) {
  unawaited(f().catchError((_) {}));
}

const hapticLight = HapticFeedback.lightImpact;
const hapticSelection = HapticFeedback.selectionClick;
