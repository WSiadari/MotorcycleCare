import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/motion.dart';
import '../../../utils/format.dart';
import 'figure_labels.dart';
import 'welcome_demo.dart';

/// Odometer and km ruler under the component bar: the reading, a ruler from 0 to 20,000 km with the due
/// km of every component and the needle at today's km, and one line of service text. The whole strip is
/// the scrub area.
class OdometerStrip extends StatelessWidget {
  const OdometerStrip({
    super.key,
    required this.km,
    required this.focus,
    this.bar = 1,
    this.reveal = 1,
    this.onScrubStart,
    this.onScrubUpdate,
    this.onScrubEnd,
  });

  /// Displayed odometer (fractional while it rolls).
  final double km;

  /// Component in focus: its interval bar is drawn and the line below is about it.
  final String? focus;

  /// Fill of the focused interval bar, from the last service (0) to today's km (1).
  final double bar;

  /// Ruler drawn left to right during the intro (0..1).
  final double reveal;
  final VoidCallback? onScrubStart;

  /// Km added by a drag (the needle follows the finger).
  final ValueChanged<double>? onScrubUpdate;
  final VoidCallback? onScrubEnd;

  static const rangeKm = 20000.0;
  static const _side = 24.0;
  static const rulerHeight = 24.0;

  static double heightFor(TextScaler s) =>
      4 + s.scale(11) * 14 / 11 + s.scale(22) * 26 / 22 + 4 + rulerHeight + 2 + s.scale(12) * 16 / 12 + 4;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final whole = km.round();
    final digits = fmtNum(whole);
    return LayoutBuilder(builder: (context, c) {
      final rulerW = math.max(1.0, c.maxWidth - 2 * _side);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: onScrubStart == null ? null : (_) => onScrubStart!(),
        onHorizontalDragUpdate: onScrubUpdate == null ? null : (d) => onScrubUpdate!(d.delta.dx * rangeKm / rulerW),
        onHorizontalDragEnd: onScrubEnd == null ? null : (_) => onScrubEnd!(),
        onHorizontalDragCancel: onScrubEnd,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(_side, 4, _side, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(
                label: 'Odometer, ${fmtNum(whole)} kilometres, demo data',
                child: ExcludeSemantics(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Odometer', style: sans(11, FontWeight.w500, AppColors.muted, 14 / 11)),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: digits.substring(0, digits.length - 1)),
                        // the turning digit, like the last drum of a mechanical odometer
                        TextSpan(
                            text: digits.substring(digits.length - 1),
                            style: const TextStyle(color: AppColors.accentStrong)),
                        TextSpan(text: ' km', style: mono(13, FontWeight.w500, AppColors.muted)),
                      ]),
                      style: mono(22, FontWeight.w500, AppColors.text, 26 / 22),
                    ),
                  ]),
                ),
              ),
              const Spacer(),
              Text('Demo data', style: sans(11, FontWeight.w500, AppColors.muted, 14 / 11)),
            ]),
            const SizedBox(height: 4),
            ExcludeSemantics(
              child: CustomPaint(
                size: const Size(double.infinity, rulerHeight),
                painter: _RulerPainter(km: km, focus: focus, bar: bar, reveal: reveal, scaler: scaler),
              ),
            ),
            const SizedBox(height: 2),
            _ServiceLine(km: whole, focus: focus),
          ]),
        ),
      );
    });
  }
}

/// Ruler: 1 dp track, ticks every 1,000 km, numbers only at both ends and at the needle, a small status
/// triangle at each due km, the needle (2 dp, 6 dp head), and the focused interval bar.
class _RulerPainter extends CustomPainter {
  _RulerPainter({required this.km, required this.focus, required this.bar, required this.reveal, required this.scaler});

  final double km;
  final String? focus;
  final double bar;
  final double reveal;
  final TextScaler scaler;

  static const trackY = 8.0;

  TextPainter _num(String t) => TextPainter(
        text: TextSpan(text: t, style: mono(11, FontWeight.w400, AppColors.muted, 14 / 11)),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    double x(num k) => (k / OdometerStrip.rangeKm).clamp(0.0, 1.0) * w;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(-8, -2, (w + 16) * reveal, size.height + 2));
    final track = Paint()
      ..color = AppColors.text.withValues(alpha: 0.28)
      ..strokeWidth = 1;
    canvas.drawLine(const Offset(0, trackY), Offset(w, trackY), track);
    for (var k = 0; k <= OdometerStrip.rangeKm; k += 1000) {
      canvas.drawLine(Offset(x(k), trackY), Offset(x(k), trackY + (k % 5000 == 0 ? 5 : 3)), track);
    }
    final now = km.round();
    // interval of the component in focus: last service to due km, filled up to today
    final f = focus;
    if (f != null) {
      final c = WelcomeDemo.byAnchor(f);
      final st = WelcomeDemo.statusAt(c, now);
      final color = statusColor(st.status);
      final x0 = x(c.lastServiceKm), xDue = x(st.nextKm);
      final xNow = x(c.lastServiceKm + (km - c.lastServiceKm) * bar.clamp(0.0, 1.0));
      final thick = Paint()..strokeWidth = 3;
      canvas.drawLine(Offset(x0, trackY), Offset(xDue, trackY), thick..color = color.withValues(alpha: 0.22));
      canvas.drawLine(Offset(x0, trackY), Offset(math.min(xNow, xDue), trackY), thick..color = color);
      if (xNow > xDue) {
        canvas.drawLine(
            Offset(xDue, trackY), Offset(xNow, trackY), thick..color = statusColor(MaintenanceStatus.overdue));
      }
      canvas.drawLine(
          Offset(x0, trackY - 4),
          Offset(x0, trackY + 4),
          Paint()
            ..color = color
            ..strokeWidth = 1);
    }
    // due markers: small triangles above the track, shaped like the status glyphs
    for (final c in WelcomeDemo.components) {
      final st = WelcomeDemo.statusAt(c, now);
      final px = x(st.nextKm);
      final color = statusColor(st.status);
      final active = f == null || f == c.anchor;
      final a = active ? 1.0 : 0.45;
      final tri = Path()
        ..moveTo(px - 3.5, trackY - 7)
        ..lineTo(px + 3.5, trackY - 7)
        ..lineTo(px, trackY - 1.5)
        ..close();
      final fill = Paint()..color = color.withValues(alpha: a);
      final outline = Paint()
        ..color = color.withValues(alpha: a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1;
      switch (st.status) {
        case MaintenanceStatus.onTrack:
          canvas.drawPath(tri, Paint()..color = studioColor);
          canvas.drawPath(tri, outline);
        case MaintenanceStatus.dueSoon:
          canvas.drawPath(tri, Paint()..color = studioColor);
          canvas.save();
          canvas.clipRect(Rect.fromLTRB(px - 4, trackY - 8, px, trackY));
          canvas.drawPath(tri, fill);
          canvas.restore();
          canvas.drawPath(tri, outline);
        case MaintenanceStatus.overdue:
          canvas.drawPath(tri, fill);
      }
    }
    // numbers: the ends and the needle (ends hide when the needle's number would touch them)
    final nx = x(km);
    final nowTp = _num(fmtNum(now));
    // a ruler narrower than its number (no width yet) must not give clamp an upper bound below 0
    final double nowMax = math.max(0.0, w - nowTp.width);
    final nowLeft = (nx - nowTp.width / 2).clamp(0.0, nowMax);
    const numY = trackY + 2;
    final start = _num('0'), end = _num(fmtNum(OdometerStrip.rangeKm.round()));
    if (nowLeft > start.width + 8) start.paint(canvas, const Offset(0, numY));
    if (nowLeft + nowTp.width < w - end.width - 8) end.paint(canvas, Offset(w - end.width, numY));
    nowTp.paint(canvas, Offset(nowLeft, numY));
    // needle
    final needle = Paint()
      ..color = AppColors.text
      ..strokeWidth = 2;
    canvas.drawLine(Offset(nx, 1), Offset(nx, trackY + 3), needle);
    canvas.drawCircle(Offset(nx, 2), 3, Paint()..color = AppColors.text);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.km != km || old.focus != focus || old.bar != bar || old.reveal != reveal || old.scaler != scaler;
}

/// Line under the ruler: the focused component's due km and distance ("Due at 13,000 km · 250 km left"), or
/// the summary at the wide shot ("2 need attention · next: Engine oil in 250 km"). Numbers in mono, words in
/// sans, same size and baseline. It changes with a crossfade and a 6 dp slide; numbers count up.
class _ServiceLine extends StatelessWidget {
  const _ServiceLine({required this.km, required this.focus});

  final int km;
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final key = ValueKey(focus ?? 'wide');
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(12) * 16 / 12,
      child: AnimatedSwitcher(
        duration: Motion.textSwap,
        switchInCurve: Motion.decelerate,
        switchOutCurve: Motion.accelerate,
        layoutBuilder: (current, previous) =>
            Stack(alignment: Alignment.centerLeft, children: [...previous, if (current != null) current]),
        transitionBuilder: (child, animation) => AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, 6 * (1 - animation.value)),
            child: _LineAlpha(alpha: animation.value, child: child!),
          ),
        ),
        child: _CountedLine(key: key, km: km, focus: focus),
      ),
    );
  }
}

/// Number count-up of a service line (runs once when the line appears).
class _CountedLine extends StatelessWidget {
  const _CountedLine({super.key, required this.km, required this.focus});

  final int km;
  final String? focus;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.countUp,
      curve: Motion.decelerate,
      builder: (context, t, _) {
        final a = _LineAlpha.of(context);
        final (span, semantics) = serviceLine(km, focus, count: t, alpha: a);
        return Semantics(
          label: semantics,
          child: ExcludeSemantics(child: Text.rich(span, maxLines: 1, overflow: TextOverflow.ellipsis)),
        );
      },
    );
  }
}

/// Text of the service line and its spoken form. [count] counts the numbers up (0..1), [alpha] fades the
/// colours.
(InlineSpan, String) serviceLine(int km, String? focus, {double count = 1, double alpha = 1}) {
  Color fade(Color c) => c.withValues(alpha: c.a * alpha);
  TextStyle word([Color c = AppColors.muted, FontWeight w = FontWeight.w500]) => sans(12, w, fade(c), 16 / 12);
  TextStyle num([Color c = AppColors.text]) => mono(12, FontWeight.w500, fade(c), 16 / 12);
  String n(int v) => fmtNum((v * count).round());
  if (focus != null) {
    final c = WelcomeDemo.byAnchor(focus);
    final st = WelcomeDemo.statusAt(c, km);
    final left = st.kmLeft(km);
    final color = statusColor(st.status);
    return (
      TextSpan(children: [
        TextSpan(text: 'Due at ', style: word()),
        TextSpan(text: '${fmtNum(st.nextKm)} km', style: num()),
        TextSpan(text: ' · ', style: word()),
        TextSpan(text: '${n(left.abs())} km', style: num(color)),
        TextSpan(text: left < 0 ? ' over' : ' left', style: word(color, FontWeight.w600)),
      ]),
      '${c.label}: due at ${fmtNum(st.nextKm)} kilometres, ${fmtNum(left.abs())} kilometres ${left < 0 ? 'over' : 'left'}',
    );
  }
  final attention = [
    for (final c in WelcomeDemo.components)
      if (WelcomeDemo.statusAt(c, km).status != MaintenanceStatus.onTrack) c,
  ];
  final next = WelcomeDemo.nextService(km);
  final nextSt = WelcomeDemo.statusAt(next.component, km);
  return (
    TextSpan(children: [
      if (attention.isEmpty)
        TextSpan(text: 'All on track', style: word(AppColors.text, FontWeight.w600))
      else ...[
        TextSpan(text: '${attention.length}', style: num()),
        TextSpan(text: ' need attention', style: word(AppColors.text, FontWeight.w600)),
      ],
      TextSpan(text: ' · next: ', style: word()),
      TextSpan(text: next.component.label, style: word(AppColors.text, FontWeight.w600)),
      TextSpan(text: ' in ', style: word()),
      TextSpan(text: '${n(next.kmLeft)} km', style: num(statusColor(nextSt.status))),
    ]),
    '${attention.isEmpty ? 'All on track' : '${attention.length} need attention'}. '
        'Next: ${next.component.label} in ${fmtNum(next.kmLeft)} kilometres',
  );
}

/// Opacity handed to a service line while it crossfades (applied to its colours, no opacity layer).
class _LineAlpha extends InheritedWidget {
  const _LineAlpha({required this.alpha, required super.child});

  final double alpha;

  static double of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_LineAlpha>()?.alpha ?? 1;

  @override
  bool updateShouldNotify(_LineAlpha old) => old.alpha != alpha;
}

/// Status of every component at [km], for the figure's semantics label.
String figureSummary(int km) {
  final parts = <String>['Demo motorcycle at ${fmtNum(km)} km.'];
  for (final c in WelcomeDemo.components) {
    final st = WelcomeDemo.statusAt(c, km);
    parts.add('${c.label} ${statusWord(st.status).toLowerCase()}.');
  }
  return parts.join(' ');
}
