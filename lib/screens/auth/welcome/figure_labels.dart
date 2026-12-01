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

/// Font prewarming for the figure, the guide's balloon and the strip.
class FigureText {
  FigureText._();

  /// Starts loading the bundled fonts before the first frame.
  static List<TextStyle> prewarm() => [
        sans(13, FontWeight.w600, AppColors.text),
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

/// Status glyphs at the component anchors and the leader from the glyph in focus to the guide's balloon
/// (screen coordinates).
class FigureMarksPainter extends CustomPainter {
  FigureMarksPainter({required this.glyphs, required this.km, this.leader = const [], this.leaderOpacity = 0});

  /// Anchor positions and glyph opacities.
  final Map<String, (Offset, double)> glyphs;
  final int km;

  /// Leader: an orthogonal polyline from the glyph to the balloon's edge.
  final List<Offset> leader;
  final double leaderOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (leader.length >= 2 && leaderOpacity > 0.01) {
      final path = Path()..moveTo(leader.first.dx, leader.first.dy);
      for (final p in leader.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      // hairline in ink over a 3 dp studio-coloured line, so it reads over metal
      canvas.drawPath(
          path,
          Paint()
            ..color = studioColor.withValues(alpha: 0.85 * leaderOpacity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
      canvas.drawPath(
          path,
          Paint()
            ..color = AppColors.text.withValues(alpha: 0.7 * leaderOpacity)
            ..style = PaintingStyle.stroke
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
