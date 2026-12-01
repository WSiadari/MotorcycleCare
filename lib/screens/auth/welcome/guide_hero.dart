import 'package:flutter/material.dart';

import 'mascot.dart';

/// The guide mascot as drawn on a page: the body image and the face for [mood] (see [MascotPainter]).
/// It is the child of [GuideHero], which reads it to draw the mascot while it flies between pages.
class GuideFigure extends StatelessWidget {
  const GuideFigure({
    super.key,
    required this.assets,
    required this.mood,
    this.from,
    this.moodT = 1,
    this.blink = 0,
    this.talk = 0,
    this.look = 0,
    this.opacity = 1,
    this.visor = 0,
    this.visorFade = false,
  });

  /// Null while the images load: the figure keeps its place, empty.
  final MascotAssets? assets;
  final MascotMood mood;
  final MascotMood? from;
  final double moodT;
  final double blink;
  final double talk;
  final double look;
  final double opacity;
  final double visor;
  final bool visorFade;

  @override
  Widget build(BuildContext context) {
    final a = assets;
    if (a == null) return const SizedBox.expand();
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: MascotPainter(
          assets: a,
          mood: mood,
          from: from,
          moodT: moodT,
          blink: blink,
          talk: talk,
          look: look,
          opacity: opacity,
          visor: visor,
          visorFade: visorFade,
        ),
      ),
    );
  }
}

/// The guide mascot flies from the welcome stage to its place under the header of Log in, Create account
/// and Reset password (and back), and between those pages. In flight its expression crossfades from the
/// page it leaves to the page it lands on. With reduced motion it does not fly: [enabled] is false and the
/// pages crossfade.
class GuideHero extends StatelessWidget {
  const GuideHero({super.key, required this.figure, this.enabled = true});

  static const tag = 'motorcyclecare-guide';

  final GuideFigure figure;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return HeroMode(
      enabled: enabled,
      child: Hero(tag: tag, flightShuttleBuilder: shuttle, child: figure),
    );
  }

  /// The mascot in flight: the figure of the page being opened (a push) or closed (a pop), its expression
  /// crossfading with the other page's as the route animation runs (0: the page below .. 1: the page on top).
  static Widget shuttle(BuildContext flightContext, Animation<double> animation, HeroFlightDirection direction,
      BuildContext fromContext, BuildContext toContext) {
    final from = (fromContext.widget as Hero).child as GuideFigure;
    final to = (toContext.widget as Hero).child as GuideFigure;
    final top = direction == HeroFlightDirection.push ? to : from;
    final below = direction == HeroFlightDirection.push ? from : to;
    final assets = top.assets ?? below.assets;
    if (assets == null) return const SizedBox.expand();
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value.clamp(0.0, 1.0);
        return GuideFigure(
          assets: assets,
          mood: top.mood,
          from: below.mood,
          moodT: t,
          visor: below.visor + (top.visor - below.visor) * t,
        );
      },
    );
  }
}
