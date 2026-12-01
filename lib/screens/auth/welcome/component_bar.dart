import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/motion.dart';
import 'figure_labels.dart';
import 'welcome_demo.dart';

/// One item per component under the figure: status glyph and name, between the 24 dp content margins.
/// The four items sit on one line with equal gaps (first and last on the margins); when they do not fit
/// (large text) they go on two centred lines of two. The item in focus is in ink with a 2 dp underline,
/// the others are muted. Tapping an item (its whole slot, at least 48 dp high) focuses that component; the
/// bar also tells viewers where the loop is.
class ComponentBar extends StatelessWidget {
  const ComponentBar({super.key, required this.active, required this.km, required this.onTap});

  final String? active;
  final int km;
  final ValueChanged<String> onTap;

  static const side = 24.0;

  /// Smallest gap between two items on one line.
  static const minGap = 8.0;
  static const _glyph = 9.0;
  static const _glyphGap = 4.0;

  static TextStyle _style(Color c) => sans(12, FontWeight.w600, c, 16 / 12);

  /// Width of each item (glyph, gap, name) for a text scale.
  static List<double> itemWidths(TextScaler s) => [
        for (final c in WelcomeDemo.components)
          _glyph +
              _glyphGap +
              (TextPainter(
                text: TextSpan(text: c.label, style: _style(AppColors.text)),
                textDirection: TextDirection.ltr,
                textScaler: s,
                maxLines: 1,
              )..layout())
                  .width
                  .ceilToDouble(),
      ];

  /// The items fit on one line between the margins.
  static bool oneLine(TextScaler s, double width) {
    final w = itemWidths(s);
    return w.fold(0.0, (a, b) => a + b) + (w.length - 1) * minGap <= width - 2 * side;
  }

  static double _row(TextScaler s) => math.max(48.0, s.scale(12) * 16 / 12 + 22);

  /// Height for a text scale and screen width: one row (at least the 48 dp touch target), or two.
  static double heightFor(TextScaler s, double width) => _row(s) * (oneLine(s, width) ? 1 : 2);

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth;
      final widths = itemWidths(scaler);
      _Item item(int i, Alignment alignment, EdgeInsets pad) => _Item(
            component: WelcomeDemo.components[i],
            km: km,
            active: active == WelcomeDemo.components[i].anchor,
            width: widths[i],
            alignment: alignment,
            padding: pad,
            onTap: () => onTap(WelcomeDemo.components[i].anchor),
          );
      final row = _row(scaler);
      final n = widths.length;
      if (oneLine(scaler, width)) {
        // equal gaps; each slot (the touch target) reaches halfway into the gaps around it
        final content = width - 2 * side;
        final gap = (content - widths.fold(0.0, (a, b) => a + b)) / (n - 1);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: side),
          child: Row(children: [
            for (var i = 0; i < n; i++)
              SizedBox(
                width: widths[i] + (i == 0 || i == n - 1 ? gap / 2 : gap),
                height: row,
                child: item(
                  i,
                  i == 0
                      ? Alignment.centerLeft
                      : i == n - 1
                          ? Alignment.centerRight
                          : Alignment.center,
                  EdgeInsets.zero,
                ),
              ),
          ]),
        );
      }
      // two centred lines of two
      Widget line(int a) => SizedBox(
            height: row,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              item(a, Alignment.center, EdgeInsets.zero),
              const SizedBox(width: 2 * minGap),
              item(a + 1, Alignment.center, EdgeInsets.zero),
            ]),
          );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: side),
        child: Column(mainAxisSize: MainAxisSize.min, children: [line(0), line(2)]),
      );
    });
  }
}

/// One component of the bar; its whole slot is the touch target.
class _Item extends StatelessWidget {
  const _Item({
    required this.component,
    required this.km,
    required this.active,
    required this.width,
    required this.alignment,
    required this.padding,
    required this.onTap,
  });

  final DemoComponent component;
  final int km;
  final bool active;
  final double width;
  final Alignment alignment;
  final EdgeInsets padding;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final st = WelcomeDemo.statusAt(component, km).status;
    return Semantics(
      button: true,
      selected: active,
      label: '${component.label}, ${statusWord(st)}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ExcludeSemantics(
          child: Align(
            alignment: alignment,
            child: Padding(
              padding: padding,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(height: 6),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  CustomPaint(size: const Size(ComponentBar._glyph, ComponentBar._glyph), painter: _GlyphPainter(st)),
                  const SizedBox(width: ComponentBar._glyphGap),
                  AnimatedDefaultTextStyle(
                    duration: Motion.medium,
                    curve: Motion.standard,
                    style: ComponentBar._style(active ? AppColors.text : AppColors.muted),
                    child: Text(component.label, maxLines: 1, softWrap: false),
                  ),
                ]),
                const SizedBox(height: 4),
                AnimatedContainer(
                  duration: Motion.medium,
                  curve: Motion.standard,
                  height: 2,
                  width: width,
                  color: active ? AppColors.text : AppColors.text.withValues(alpha: 0),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.status);

  final MaintenanceStatus status;

  @override
  void paint(Canvas canvas, Size size) => paintStatusGlyph(canvas, size.center(Offset.zero), status, 1);

  @override
  bool shouldRepaint(_GlyphPainter old) => old.status != status;
}
