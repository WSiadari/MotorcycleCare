import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/motion.dart';
import 'figure_labels.dart';
import 'welcome_demo.dart';

/// Four equal columns under the figure, one per component: status glyph and name. The column in focus is
/// in ink with a 2 dp underline; the others are muted. Tapping a column focuses that component. It also
/// tells viewers where the loop is.
class ComponentBar extends StatelessWidget {
  const ComponentBar({super.key, required this.active, required this.km, required this.onTap});

  final String? active;
  final int km;
  final ValueChanged<String> onTap;

  /// Height for a text scale: one line of 12/16 text, at least the 48 dp touch target; two lines when
  /// the names wrap at large text sizes.
  static double heightFor(TextScaler s, double width) {
    final col = (width - 16) / WelcomeDemo.components.length - 4 - 14;
    var lines = 1;
    for (final c in WelcomeDemo.components) {
      final tp = TextPainter(
        text: TextSpan(text: c.label, style: sans(12, FontWeight.w600, AppColors.text, 16 / 12)),
        textDirection: TextDirection.ltr,
        textScaler: s,
      )..layout();
      if (tp.width > col) lines = 2;
    }
    return (lines * s.scale(12) * 16 / 12 + 22).clamp(48.0, 96.0);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final c in WelcomeDemo.components)
          Expanded(child: _Item(component: c, km: km, active: active == c.anchor, onTap: () => onTap(c.anchor))),
      ]),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.component, required this.km, required this.active, required this.onTap});

  final DemoComponent component;
  final int km;
  final bool active;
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
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Expanded(
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  CustomPaint(size: const Size(10, 10), painter: _GlyphPainter(st)),
                  const SizedBox(width: 4),
                  Flexible(
                    child: AnimatedDefaultTextStyle(
                      duration: Motion.medium,
                      curve: Motion.standard,
                      style: sans(12, FontWeight.w600, active ? AppColors.text : AppColors.muted, 16 / 12),
                      child: Text(component.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ]),
              ),
              AnimatedContainer(
                duration: Motion.medium,
                curve: Motion.standard,
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: active ? AppColors.text : AppColors.text.withValues(alpha: 0),
              ),
            ]),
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
