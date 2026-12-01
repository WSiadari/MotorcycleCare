import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/motion.dart';
import 'figure_labels.dart';
import 'guide.dart';
import 'guide_hero.dart';
import 'mascot.dart';

/// The guide's speech balloon: white, 1 dp hairline border, radius 14, padding 10 x 12, a tail toward the
/// mascot; Plus Jakarta Sans 13/18 semibold in ink, figures tabular, the status word in its colour.
class GuideBalloon {
  GuideBalloon._();

  static const _textMax = GuideMetrics.balloonMaxWidth - 2 * GuideMetrics.padH;

  static TextStyle get _base => sans(13, FontWeight.w600, AppColors.text, 18 / 13);

  static TextSpan span(GuideLine line, {double alpha = 1}) {
    Color fade(Color c) => c.withValues(alpha: c.a * alpha);
    final base = _base.copyWith(color: fade(AppColors.text));
    return TextSpan(style: base, children: [
      for (final r in line.runs)
        switch (r.kind) {
          GuideRunKind.word => TextSpan(text: r.text),
          GuideRunKind.number =>
            TextSpan(text: r.text, style: const TextStyle(fontFeatures: [ui.FontFeature.tabularFigures()])),
          GuideRunKind.status => TextSpan(text: r.text, style: TextStyle(color: fade(statusColor(r.status!)))),
        },
    ]);
  }

  static TextPainter _painter(GuideLine line, TextScaler scaler, double alpha) =>
      TextPainter(text: span(line, alpha: alpha), textDirection: TextDirection.ltr, textScaler: scaler);

  /// Width the text is laid out at: as narrow as it can be without adding a line, so the lines come out
  /// even ("Hi! 2 parts need / your attention." rather than a lone word on the second line); with
  /// [extraLine], one line more and narrower still (a slimmer balloon for tight spots).
  static double textWidth(GuideLine line, TextScaler scaler, {bool extraLine = false}) {
    final tp = _painter(line, scaler, 1)..layout(maxWidth: _textMax);
    final lines = tp.computeLineMetrics().length + (extraLine ? 1 : 0);
    if (lines <= 1) return tp.width.ceilToDouble();
    var lo = tp.width / lines / 2, hi = tp.width;
    for (var i = 0; i < 12; i++) {
      final mid = (lo + hi) / 2;
      tp.layout(maxWidth: mid);
      if (tp.computeLineMetrics().length > lines) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    tp.layout(maxWidth: hi.ceilToDouble());
    return tp.width.ceilToDouble();
  }

  /// Size of the balloon for [line] (without its tail); [extraLine]: the slimmer variant.
  static Size measure(GuideLine line, TextScaler scaler, {bool extraLine = false}) {
    final w = textWidth(line, scaler, extraLine: extraLine);
    final tp = _painter(line, scaler, 1)..layout(maxWidth: w + 0.5);
    return Size(w + 2 * GuideMetrics.padH, tp.height + 2 * GuideMetrics.padV);
  }

  /// The balloon sizes the guide may use for [line]: even lines first, then the slimmer one.
  static List<Size> sizes(GuideLine line, TextScaler scaler) {
    final a = measure(line, scaler);
    final b = measure(line, scaler, extraLine: true);
    return [a, if (b.width < a.width - 8) b];
  }

  /// The balloon [b] at [grow] (0..1): scaled from 92 % about the point of its edge level with the
  /// mascot's face ([faceY]), on the side of the mascot.
  static Rect grown(Rect b, double grow, {required bool balloonLeft, required double faceY}) {
    final k = 0.92 + 0.08 * grow.clamp(0.0, 1.0);
    final o = Offset(balloonLeft ? b.right : b.left, faceY.clamp(b.top, b.bottom));
    return Rect.fromPoints(o + (b.topLeft - o) * k, o + (b.bottomRight - o) * k);
  }

  /// Outline of the balloon [r] with its tail on the left or right edge, pointing at [tip].
  static Path outline(Rect r, {required bool tailRight, required Offset tip}) {
    const rad = GuideMetrics.radius;
    final base = (tip.dy).clamp(r.top + rad + 6, math.max(r.top + rad + 6, r.bottom - rad - 6));
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(rad));
    final tail = Path();
    if (tailRight) {
      tail
        ..moveTo(r.right - 1, base - 6)
        ..quadraticBezierTo(r.right + 2, base - 2, tip.dx, tip.dy)
        ..quadraticBezierTo(r.right + 1, base + 4, r.right - 1, base + 6)
        ..close();
    } else {
      tail
        ..moveTo(r.left + 1, base - 6)
        ..quadraticBezierTo(r.left - 2, base - 2, tip.dx, tip.dy)
        ..quadraticBezierTo(r.left - 1, base + 4, r.left + 1, base + 6)
        ..close();
    }
    return Path.combine(PathOperation.union, Path()..addRRect(rr), tail);
  }
}

/// Paints a balloon with [line] at the painter's size, its tail toward [tip] (also used on the auth pages).
class GuideBalloonPainter extends CustomPainter {
  GuideBalloonPainter({required this.line, required this.scaler, required this.tailRight, required this.tip, required this.alpha});

  final GuideLine line;
  final TextScaler scaler;
  final bool tailRight;

  /// Tail tip in the painter's coordinates (beside the balloon, at the mascot).
  final Offset tip;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    if (alpha <= 0.01) return;
    final r = Offset.zero & size;
    final path = GuideBalloon.outline(r, tailRight: tailRight, tip: tip);
    // a hairline of shade under the balloon, nothing heavier
    canvas.drawPath(path.shift(const Offset(0, 1.5)), Paint()..color = AppColors.text.withValues(alpha: 0.035 * alpha));
    canvas.drawPath(path, Paint()..color = AppColors.surface.withValues(alpha: alpha));
    canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.border.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    final w = size.width - 2 * GuideMetrics.padH;
    final tp = GuideBalloon._painter(line, scaler, alpha)..layout(maxWidth: w + 0.5);
    tp.paint(canvas, const Offset(GuideMetrics.padH, GuideMetrics.padV));
  }

  @override
  bool shouldRepaint(GuideBalloonPainter old) =>
      old.line != line || old.scaler != scaler || old.tailRight != tailRight || old.tip != tip || old.alpha != alpha;
}

/// Soft contact shadow under the mascot: the studio's key light is overhead, so it lies just below and a
/// little behind; it shrinks and fades as the mascot rises.
class _MascotShadowPainter extends CustomPainter {
  _MascotShadowPainter({required this.rect, required this.lift, required this.alpha});

  final Rect rect;

  /// How far the mascot is above its rest position (dp).
  final double lift;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final k = (1 - lift / 24).clamp(0.4, 1.0) * alpha;
    if (k <= 0.01) return;
    final w = rect.width * (0.62 - 0.12 * (1 - k));
    final c = Offset(rect.center.dx + rect.width * 0.03, rect.bottom + rect.width * 0.03);
    final r = Rect.fromCenter(center: c, width: w, height: rect.width * 0.13);
    canvas.drawOval(
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          w / 2,
          [Color.fromRGBO(30, 26, 23, 0.20 * k), const Color.fromRGBO(30, 26, 23, 0)],
          null,
          TileMode.clamp,
          Matrix4.diagonal3Values(1, r.height / r.width, 1).storage,
          c,
        ),
    );
  }

  @override
  bool shouldRepaint(_MascotShadowPainter old) => old.rect != rect || old.lift != lift || old.alpha != alpha;
}

/// The guide on the stage: the mascot at [mascot] (where the director puts it), its contact shadow, and
/// the balloon at [balloonRect]. The layer itself animates the character: the hop when it first appears
/// and when tapped, the bob while it waits, blinking, talking when a balloon appears, and the crossfade
/// between expressions. Nothing here is read by a screen reader: the balloon's sentence is the figure's
/// label.
class GuideLayer extends StatefulWidget {
  const GuideLayer({
    super.key,
    required this.assets,
    required this.mascot,
    required this.mood,
    this.opacity = 1,
    this.look = 0,
    this.line,
    this.balloonRect,
    this.balloonLeft = true,
    this.balloon = 0,
    this.balloonGrow = 1,
    this.settled = true,
    this.reducedMotion = false,
    this.onTap,
  });

  final MascotAssets assets;

  /// Mascot rectangle on the hero, without the hop and the bob.
  final Rect mascot;
  final MascotMood mood;

  /// Fades the whole guide (its first appearance with reduced motion, a crossfade between spots).
  final double opacity;

  /// Glance of the thinking face toward the part (-1 left .. 1 right).
  final double look;
  final GuideLine? line;
  final Rect? balloonRect;
  final bool balloonLeft;

  /// Balloon opacity and growth (0: 92 % from its tail, 1: full size).
  final double balloon;
  final double balloonGrow;

  /// The mascot stands still at its spot (it bobs and blinks); false while it walks.
  final bool settled;
  final bool reducedMotion;
  final VoidCallback? onTap;

  @override
  State<GuideLayer> createState() => GuideLayerState();
}

class GuideLayerState extends State<GuideLayer> with TickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _now = Duration.zero;

  // hop: first appearance (rises 12 dp, 0.9 to 1) and taps (a small jump)
  late final AnimationController _enter = AnimationController.unbounded(vsync: this, value: 0);
  late final AnimationController _jump = AnimationController.unbounded(vsync: this, value: 0);
  late final AnimationController _mood = AnimationController(vsync: this, duration: Motion.moodCrossfade, value: 1);
  MascotMood? _fromMood;

  final math.Random _random = math.Random(7);
  Duration _nextBlink = Duration.zero;
  Duration? _blinkAt;
  Duration? _talkAt;
  Duration? _settledAt;
  bool _entered = false;

  @override
  void initState() {
    super.initState();
    _scheduleBlink();
    _enterNow();
    if (widget.balloon > 0.01) _talkAt = Duration.zero;
    // with reduced motion nothing bobs, blinks or talks: no frames are needed
    if (!widget.reducedMotion) _ticker.start();
  }

  void _enterNow() {
    if (_entered || widget.opacity <= 0) return;
    _entered = true;
    if (widget.reducedMotion) {
      _enter.animateTo(1, duration: Motion.shotCrossfade);
    } else {
      _enter.animateWith(SpringSimulation(Motion.guideHop, 0, 1, 0));
    }
  }

  void _scheduleBlink() {
    final gap = Motion.blinkGapMin.inMilliseconds +
        _random.nextInt(Motion.blinkGapMax.inMilliseconds - Motion.blinkGapMin.inMilliseconds);
    _nextBlink = _now + Duration(milliseconds: gap);
  }

  /// Says its line again: talks and jumps a little (the loop goes on).
  void repeat() {
    if (!widget.reducedMotion) {
      _jump.animateWith(SpringSimulation(Motion.guideHop, 0, 0, -160));
      _talkAt = _now;
    }
  }

  @override
  void didUpdateWidget(GuideLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    _enterNow();
    if (old.mood != widget.mood) {
      _fromMood = old.mood;
      if (widget.reducedMotion) {
        _mood.value = 0;
        _mood.forward();
      } else {
        _mood.forward(from: 0);
      }
    }
    // a balloon appears (or its sentence changes): the mouth moves while it is read out
    if ((old.balloon <= 0.01 && widget.balloon > 0.01) || (widget.balloon > 0.01 && old.line != widget.line)) {
      _talkAt = _now;
    }
    if (widget.settled && !old.settled) _settledAt = _now;
    if (!widget.settled) _settledAt = null;
    if (widget.reducedMotion && _ticker.isActive) _ticker.stop();
    if (!widget.reducedMotion && !_ticker.isActive) _ticker.start();
  }

  void _tick(Duration elapsed) {
    _now = elapsed;
    if (!widget.reducedMotion) {
      if (_blinkAt == null && _now >= _nextBlink) _blinkAt = _now;
      if (_blinkAt != null && _now - _blinkAt! > Motion.blink) {
        _blinkAt = null;
        _scheduleBlink();
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    _enter.dispose();
    _jump.dispose();
    _mood.dispose();
    super.dispose();
  }

  double get _blink {
    final at = _blinkAt;
    if (at == null || widget.reducedMotion) return 0;
    final x = (_now - at).inMicroseconds / Motion.blink.inMicroseconds;
    return math.sin(math.pi * x.clamp(0.0, 1.0));
  }

  /// Mouth movement (0 shut .. 1 open as drawn) while talking: about 6 Hz, easing in and out.
  double get _talk {
    final at = _talkAt;
    if (at == null || widget.reducedMotion) return 0;
    final t = (_now - at).inMicroseconds / 1e6;
    final total = Motion.talk.inMicroseconds / 1e6;
    if (t >= total) return 0;
    final envelope = math.sin(math.pi * t / total);
    return envelope * (0.5 - 0.5 * math.cos(2 * math.pi * Motion.talkHz * t));
  }

  /// Vertical offset of the mascot from its spot now (hop, jump and bob; tests).
  @visibleForTesting
  double get offset => (widget.reducedMotion ? 0.0 : 12 * (1 - _enter.value)) + _jump.value + _bob;

  /// The mouth is moving (tests).
  @visibleForTesting
  bool get talking => _talk > 0 || (_talkAt != null && _now - _talkAt! < Motion.talk);

  double get _bob {
    final at = _settledAt;
    if (!widget.settled || widget.reducedMotion) return 0;
    final since = at == null ? 1.0 : ((_now - at).inMilliseconds / 400).clamp(0.0, 1.0);
    final t = _now.inMicroseconds / Motion.bobPeriod.inMicroseconds;
    return -2 * math.sin(2 * math.pi * t) * since;
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final enter = _enter.value;
    final rise = w.reducedMotion ? 0.0 : 12 * (1 - enter);
    final scale = w.reducedMotion ? 1.0 : 0.9 + 0.1 * enter;
    final dy = rise + _jump.value + _bob;
    final opacity = (w.opacity * (enter / 0.6).clamp(0.0, 1.0)).clamp(0.0, 1.0);
    final m = w.mascot;
    final body = m.shift(Offset(0, dy));
    final b = w.balloonRect;
    final line = w.line;
    final faceY = m.top + m.height * 0.58;
    final tip = Offset(w.balloonLeft ? m.left + m.width * 0.08 : m.right - m.width * 0.08, faceY + dy);
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(painter: _MascotShadowPainter(rect: m, lift: math.max(0, -dy), alpha: opacity)),
        ),
      ),
      Positioned.fromRect(
        rect: body,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: w.onTap == null
              ? null
              : () {
                  repeat();
                  w.onTap!();
                },
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.bottomCenter,
            // it flies to Log in and Create account (not while it is still fading in)
            child: GuideHero(
              enabled: !w.reducedMotion && opacity > 0.5,
              figure: GuideFigure(
                assets: w.assets,
                mood: w.mood,
                from: _fromMood,
                moodT: _mood.value,
                blink: _blink,
                talk: _talk,
                look: w.look,
                opacity: opacity,
              ),
            ),
          ),
        ),
      ),
      if (b != null && line != null && w.balloon > 0.01)
        Positioned.fromRect(
          rect: b,
          child: IgnorePointer(
            child: Transform.scale(
              // grows out of its tail (the text keeps its layout); see GuideBalloon.grown
              scale: w.reducedMotion ? 1 : 0.92 + 0.08 * w.balloonGrow.clamp(0.0, 1.0),
              alignment: Alignment(w.balloonLeft ? 1 : -1, ((faceY - b.top) / b.height * 2 - 1).clamp(-1.0, 1.0)),
              child: CustomPaint(
                painter: GuideBalloonPainter(
                  line: line,
                  scaler: MediaQuery.textScalerOf(context),
                  tailRight: w.balloonLeft,
                  tip: tip - b.topLeft,
                  alpha: (w.balloon * opacity).clamp(0.0, 1.0),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}
