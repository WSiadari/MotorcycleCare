import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/models.dart';
import '../../../theme/app_colors.dart';
import 'welcome_demo.dart';

/// Background of the whole welcome page and of the renders (the bike stands in the same room as the UI).
const studioColor = Color(0xFFF3EEE8);

/// Status colours with at least 4.5:1 contrast on the studio background.
Color statusColor(MaintenanceStatus s) => switch (s) {
      MaintenanceStatus.onTrack => AppColors.successText,
      MaintenanceStatus.dueSoon => AppColors.warnText,
      MaintenanceStatus.overdue => AppColors.danger,
    };

/// Status in one word, as the label and the component bar say it.
String statusWord(MaintenanceStatus s) => switch (s) {
      MaintenanceStatus.onTrack => 'On track',
      MaintenanceStatus.dueSoon => 'Due soon',
      MaintenanceStatus.overdue => 'Overdue',
    };

/// Plus Jakarta Sans: every text that is not a number.
TextStyle sans(double size, FontWeight weight, Color color, [double? height]) =>
    GoogleFonts.plusJakartaSans(fontSize: size, fontWeight: weight, color: color, height: height);

/// JetBrains Mono with tabular figures: numbers only (km, odometer).
TextStyle mono(double size, FontWeight weight, Color color, [double? height]) => GoogleFonts.jetBrainsMono(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      fontFeatures: const [ui.FontFeature.tabularFigures()],
    );

/// Text styles of the figure and the strip, and font prewarming.
class FigureText {
  FigureText._();

  static TextStyle get name => sans(17, FontWeight.w600, AppColors.text, 22 / 17);
  static TextStyle status(MaintenanceStatus s) => sans(13, FontWeight.w600, statusColor(s), 18 / 13);

  /// Starts loading the bundled fonts before the first frame.
  static List<TextStyle> prewarm() => [
        name,
        sans(12, FontWeight.w600, AppColors.text),
        sans(15, FontWeight.w400, AppColors.text),
        sans(30, FontWeight.w700, AppColors.text),
        mono(22, FontWeight.w500, AppColors.text),
        mono(12, FontWeight.w500, AppColors.text),
      ];
}

/// Status glyph: empty ring (on track), half filled (due soon), filled (overdue), on a studio-coloured
/// halo so it reads over metal.
void paintStatusGlyph(Canvas canvas, Offset c, MaintenanceStatus s, double opacity, {double diameter = 8}) {
  if (opacity <= 0.01) return;
  final r = diameter / 2;
  final color = statusColor(s).withValues(alpha: opacity);
  canvas.drawCircle(c, r + 1.6, Paint()..color = studioColor.withValues(alpha: 0.92 * opacity));
  final stroke = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;
  switch (s) {
    case MaintenanceStatus.onTrack:
      canvas.drawCircle(c, r - 0.7, stroke);
    case MaintenanceStatus.dueSoon:
      canvas.drawArc(Rect.fromCircle(center: c, radius: r - 0.7), math.pi / 2, math.pi, true, Paint()..color = color);
      canvas.drawCircle(c, r - 0.7, stroke);
    case MaintenanceStatus.overdue:
      canvas.drawCircle(c, r, Paint()..color = color);
  }
}

/// Status glyphs at the component anchors and the leader of the focused label (screen coordinates).
class FigureMarksPainter extends CustomPainter {
  FigureMarksPainter({required this.glyphs, required this.km, this.leader, this.leaderOpacity = 0});

  /// Anchor positions and glyph opacities.
  final Map<String, (Offset, double)> glyphs;
  final int km;

  /// Leader from the focused anchor to its label.
  final (Offset, Offset)? leader;
  final double leaderOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final l = leader;
    if (l != null && leaderOpacity > 0.01) {
      canvas.drawLine(
          l.$1,
          l.$2,
          Paint()
            ..color = AppColors.text.withValues(alpha: 0.55 * leaderOpacity)
            ..strokeWidth = 1);
    }
    for (final e in glyphs.entries) {
      final c = WelcomeDemo.byAnchor(e.key);
      paintStatusGlyph(canvas, e.value.$1, WelcomeDemo.statusAt(c, km).status, e.value.$2);
    }
  }

  @override
  bool shouldRepaint(FigureMarksPainter old) => true;
}

/// Label of the component in focus: name and status in one word. Its opacity goes through the text
/// colours (no opacity layer).
class FocusLabel extends StatelessWidget {
  const FocusLabel(
      {super.key, required this.component, required this.km, required this.opacity, this.alignRight = false});

  final DemoComponent component;
  final int km;
  final double opacity;
  final bool alignRight;

  static TextStyle _fade(TextStyle s, double a) => s.copyWith(color: s.color!.withValues(alpha: s.color!.a * a));

  /// Size of the label for [component] (used to place it and to test that it stays on screen).
  static Size measure(DemoComponent component, int km, TextScaler scaler) {
    final st = WelcomeDemo.statusAt(component, km).status;
    double w(String t, TextStyle s) =>
        (TextPainter(text: TextSpan(text: t, style: s), textDirection: TextDirection.ltr, textScaler: scaler)..layout())
            .width;
    return Size(
      math.max(w(component.label, FigureText.name), w(statusWord(st), FigureText.status(st))).ceilToDouble() + 2,
      scaler.scale(17) * 22 / 17 + scaler.scale(13) * 18 / 13,
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = WelcomeDemo.statusAt(component, km).status;
    final a = opacity.clamp(0.0, 1.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(component.label, style: _fade(FigureText.name, a), maxLines: 1, softWrap: false),
        Text(statusWord(st), style: _fade(FigureText.status(st), a), maxLines: 1, softWrap: false),
      ],
    );
  }
}
