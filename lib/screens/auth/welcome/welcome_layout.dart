import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';
import 'component_bar.dart';
import 'figure_camera.dart';
import 'figure_labels.dart';
import 'guide.dart';
import 'guide_layer.dart';
import 'mascot.dart';
import 'odometer_strip.dart';
import 'welcome_demo.dart';

/// Texts of the welcome page.
class WelcomeCopy {
  WelcomeCopy._();

  static const headline = 'Every kilometre, accounted for.';
  static const body =
      "MotorcycleCare tracks your odometer against your model's service rules, so you know which part is due next.";
  /// Attribution in two deliberate lines; non-breaking spaces keep "SZH2I2 Demo" and "CC BY 4.0" whole.
  static const creditLines = [
    '3D model "Motorcycle SZH2I2${Guide.nbsp}Demo" by ChamberSu',
    'CC${Guide.nbsp}BY${Guide.nbsp}4.0 · modified',
  ];
  static const credit = '3D model "Motorcycle SZH2I2 Demo" by ChamberSu, CC BY 4.0, modified';

  static TextStyle get headlineStyle =>
      sans(30, FontWeight.w700, AppColors.text, 34 / 30).copyWith(letterSpacing: -0.5);
  static TextStyle get bodyStyle => sans(15, FontWeight.w400, AppColors.muted, 22 / 15);
  static TextStyle get creditStyle => sans(10.5, FontWeight.w400, AppColors.muted, 14 / 10.5);
}

/// Vertical layout of the welcome page for one screen and text scale: the hero takes what the rest leaves,
/// between 300 dp and min(52 % of the height, 500 dp); every text stays whole. On screens of 700 dp and
/// more the hero may go down to 260 dp when that is what keeps the page from scrolling. It grows again,
/// up to what the guide's lane and the bike at 92 % of the content width need, as long as Get started and
/// Log in stay whole in the first view: on short phones the credit may then sit below the fold.
@immutable
class WelcomeLayout {
  const WelcomeLayout({
    required this.size,
    required this.topInset,
    required this.hero,
    required this.bar,
    required this.strip,
    required this.text,
    required this.cta,
    required this.lane,
    required this.scrolls,
  });

  final Size size;

  /// Status bar height: the hero runs under it, the wordmark sits below it.
  final double topInset;
  final double hero;
  final double bar;
  final double strip;

  /// Headline and body block.
  final double text;

  /// Get started, Log in row and credit, with the bottom inset.
  final double cta;

  /// Height kept under the header for the guide and its balloon at the wide shot.
  final double lane;
  final bool scrolls;

  static const side = 24.0;

  /// Smallest hero, on screens of 700 dp and more, that still keeps the page from scrolling.
  static const minHero = 260.0;
  static const wordmarkHeight = 48.0;

  /// The bike's height (to the end of its visible floor shadow) over its width; checked against the
  /// manifest by the tests.
  static const bikeAspect = 0.6459;

  /// The guide's lane at the wide shot: the mascot (with its bob) or the greeting's balloon, whichever is
  /// taller, with the insets.
  static double guideLane(double width, TextScaler s) {
    final line = Guide.line(GuideTopic.wide, WelcomeDemo.odometerKm)!;
    final balloon = GuideBalloon.measure(line, s).height;
    final mascot = GuideMetrics.mascotWidth(width) * mascotAspect + 2;
    return GuideMetrics.inset + math.max(mascot, balloon) + GuideMetrics.clearance + 6;
  }

  double get total => hero + bar + strip + text + cta;

  static double _h(String t, TextStyle s, double width, TextScaler scaler) =>
      (TextPainter(text: TextSpan(text: t, style: s), textDirection: TextDirection.ltr, textScaler: scaler)
            ..layout(maxWidth: math.max(0.0, width)))
          .height;

  /// Layout before the viewport is known: Android's warm-up frame can come with MediaQuery.size still
  /// Size.zero. Nothing is measured; the page scrolls rather than overflow a zero-height box.
  factory WelcomeLayout.empty(MediaQueryData mq) => WelcomeLayout(
        size: mq.size,
        topInset: mq.padding.top,
        hero: 0,
        bar: 0,
        strip: 0,
        text: 0,
        cta: 0,
        lane: 0,
        scrolls: true,
      );

  factory WelcomeLayout.of(MediaQueryData mq) {
    if (mq.size.isEmpty) return WelcomeLayout.empty(mq);
    final w = mq.size.width, h = mq.size.height, s = mq.textScaler;
    final textW = math.max(0.0, w - 2 * side);
    final text = 12 +
        _h(WelcomeCopy.headline, WelcomeCopy.headlineStyle, textW, s) +
        6 +
        _h(WelcomeCopy.body, WelcomeCopy.bodyStyle, textW, s) +
        12;
    final loginRow = math.max(48.0, s.scale(14) * 20 / 14);
    final credit = math.max(
        48.0, WelcomeCopy.creditLines.fold(0.0, (a, l) => a + _h(l, WelcomeCopy.creditStyle, textW, s)) + 8);
    final cta = 52 + loginRow + credit + 4 + mq.padding.bottom;
    final bar = ComponentBar.heightFor(s, w);
    final strip = OdometerStrip.heightFor(s);
    final rest = bar + strip + text + cta;
    var hero = math.min(h * 0.52, h - rest).clamp(300.0, 500.0);
    if (h >= 700 && hero + rest > h && h - rest >= minHero) hero = h - rest;
    final lane = guideLane(w, s);
    final ideal = mq.padding.top +
        wordmarkHeight +
        lane +
        textW * StageGeometry.wideBikeWidth * bikeAspect +
        StageGeometry.floorGap;
    final firstView = h - mq.padding.bottom - (bar + strip + text + 52 + loginRow);
    if (hero < ideal) hero = math.min(500.0, math.max(hero, math.min(ideal, firstView)));
    return WelcomeLayout(
      size: mq.size,
      topInset: mq.padding.top,
      hero: hero,
      bar: bar,
      strip: strip,
      text: text,
      cta: cta,
      lane: lane,
      scrolls: hero + rest > h + 0.5,
    );
  }
}
