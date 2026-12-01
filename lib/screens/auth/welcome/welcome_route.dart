import 'package:flutter/material.dart';

import '../../../theme/motion.dart';

/// Route from the welcome screen to Register or Log in, and between the auth pages: the next page rises
/// 24 dp and fades in, while the welcome figure fades and moves up 16 dp (see [WelcomeExitTransition]).
/// Back reverses it. With reduced motion the page only crossfades.
class WelcomeRoute<T> extends PageRouteBuilder<T> {
  WelcomeRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: const Duration(milliseconds: 420),
          reverseTransitionDuration: const Duration(milliseconds: 420),
          pageBuilder: (context, _, __) => builder(context),
          transitionsBuilder: (context, animation, _, child) {
            final t = CurvedAnimation(parent: animation, curve: Motion.decelerate, reverseCurve: Motion.accelerate);
            if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return FadeTransition(opacity: t, child: child);
            return AnimatedBuilder(
              animation: t,
              child: child,
              builder: (context, child) => FadeTransition(
                opacity: t,
                child: Transform.translate(offset: Offset(0, 24 * (1 - t.value)), child: child),
              ),
            );
          },
        );
}

/// Applied to the welcome figure: follows the route's secondary animation when a page is pushed on top.
class WelcomeExitTransition extends StatelessWidget {
  const WelcomeExitTransition({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final secondary = ModalRoute.of(context)?.secondaryAnimation;
    if (secondary == null) return child;
    final t = CurvedAnimation(parent: secondary, curve: Motion.standard);
    return AnimatedBuilder(
      animation: t,
      child: child,
      builder: (context, child) => Opacity(
        opacity: 1 - t.value,
        child: Transform.translate(offset: Offset(0, -16 * t.value), child: child),
      ),
    );
  }
}
