import 'package:flutter/animation.dart';

/// Motion tokens: durations, curves and springs shared by animated screens.
class Motion {
  Motion._();

  static const micro = Duration(milliseconds: 120);
  static const short = Duration(milliseconds: 200);
  static const medium = Duration(milliseconds: 320);
  static const long = Duration(milliseconds: 480);
  static const xlong = Duration(milliseconds: 700);

  /// Entering and settling.
  static const decelerate = Cubic(0.05, 0.7, 0.1, 1.0);

  /// Moving between two states on screen.
  static const standard = Cubic(0.2, 0.0, 0.0, 1.0);

  /// Leaving the screen.
  static const accelerate = Cubic(0.3, 0.0, 0.8, 0.15);

  /// Odometer: fast start, long settle, like a real needle.
  static const odometer = Cubic(0.16, 1.0, 0.3, 1.0);

  /// Heavy parts (motorcycle components); damping ratio about 0.97, no bounce.
  static const componentSpring = SpringDescription(mass: 1, stiffness: 140, damping: 23);

  /// Light UI elements; critically damped.
  static const uiSpring = SpringDescription(mass: 1, stiffness: 400, damping: 40);

  /// Welcome camera: pan and zoom between shots (gentle start, long decelerating end).
  static const camera = Cubic(0.33, 0.0, 0.25, 1.0);
  static const cameraMoveMin = Duration(milliseconds: 900);
  static const cameraMoveMax = Duration(milliseconds: 1100);

  /// Back to the wide shot after the last component.
  static const cameraZoomOut = Duration(milliseconds: 1000);

  /// Component coming out of the bike (component spring); starts when the camera is 70 % there.
  static const popOut = Duration(milliseconds: 600);
  static const double popStartAt = 0.7;

  /// Component going back to its seat.
  static const popReturn = Duration(milliseconds: 500);

  /// Wide shot with every status, and the hold on each component: long enough to read the guide's
  /// balloon (one loop cycle is about 32 s).
  static const overviewHold = Duration(milliseconds: 3000);
  static const focusHold = Duration(milliseconds: 4000);

  /// Inspection act: panels come off (stagger 80 ms, 700 ms each, component spring), the bike holds fully
  /// apart, then goes back together in reverse (stagger 50 ms); a tap or a scrub closes it in 300 ms.
  static const inspectOpen = Duration(milliseconds: 2000);
  static const inspectHold = Duration(milliseconds: 1500);
  static const inspectClose = Duration(milliseconds: 1000);
  static const inspectQuickClose = Duration(milliseconds: 300);
  static const inspectPanel = Duration(milliseconds: 700);
  static const inspectStagger = Duration(milliseconds: 80);
  static const inspectCloseStagger = Duration(milliseconds: 50);

  /// Slow float of the component that came out (2 dp up and down).
  static const floatPeriod = Duration(milliseconds: 3000);

  /// Label and strip texts changing with the focus (crossfade with a 6 dp slide), and their count-up.
  static const textSwap = Duration(milliseconds: 320);
  static const countUp = Duration(milliseconds: 320);

  /// Reduced motion: shots change with a crossfade instead of moving.
  static const shotCrossfade = Duration(milliseconds: 200);

  /// Sharp close-up images: fade in once the camera rests, give way before it moves again.
  static const sharpIn = Duration(milliseconds: 200);
  static const sharpOut = Duration(milliseconds: 100);

  /// Guide mascot: it hops in once after the reveal (12 dp up, 0.9 to 1, a spring with a little
  /// overshoot, damping ratio 0.75: a character may be livelier than the bike) and on a tap.
  static const guideHop = SpringDescription(mass: 1, stiffness: 400, damping: 30);

  /// It walks to its next corner with the camera, on a curved path.
  static const guideMove = Duration(milliseconds: 700);

  /// Balloon: gone before the guide moves, back once the camera has stopped (scale 0.92 to 1 from the
  /// tail, with a fade).
  static const balloonOut = Duration(milliseconds: 120);
  static const balloonDelay = Duration(milliseconds: 150);
  static const balloonIn = Duration(milliseconds: 180);

  /// Expression change, talking while a balloon appears (mouth about 6 Hz), blinking now and then,
  /// and the bob while it waits (2 dp).
  static const moodCrossfade = Duration(milliseconds: 150);
  static const talk = Duration(milliseconds: 1200);
  static const double talkHz = 6;
  static const blink = Duration(milliseconds: 120);
  static const blinkGapMin = Duration(milliseconds: 3000);
  static const blinkGapMax = Duration(milliseconds: 5000);
  static const bobPeriod = Duration(milliseconds: 3000);

  /// While the ruler is dragged the balloon follows the scrubbed km at most this often.
  static const guideScrubDebounce = Duration(milliseconds: 150);

  /// A screen reader has to stay on this long before the automatic loop stops (brief accessibility state
  /// flips, e.g. from test tooling, are ignored).
  static const loopBlockDebounce = Duration(milliseconds: 400);

  /// Idle time after a user interaction before the loop continues.
  static const loopResumeIdle = Duration(seconds: 6);

  /// Auth pages: the hero band folds to a slim strip while the keyboard is up, and opens again (curve
  /// [standard]).
  static const heroFold = Duration(milliseconds: 220);

  /// Auth pages, once per opening: the disc grows in ([medium]), the bike comes in from the right (24 dp,
  /// with a fade, curve [decelerate]) starting a little later, and the title and the form blocks follow
  /// 40 ms apart.
  static const heroArtIn = Duration(milliseconds: 420);
  static const heroArtDelay = Duration(milliseconds: 80);
  static const authStagger = Duration(milliseconds: 40);

  /// Auth step changes (Create account, Reset password): the hero crossfades, the form slides 16 dp.
  static const authStep = Duration(milliseconds: 220);

  /// Auth pages with reduced motion: a plain crossfade.
  static const authReduced = Duration(milliseconds: 150);

  /// Owner dashboard: the odometer counts up from the previous number (curve [odometer]), once when the
  /// dashboard opens and again after a new reading.
  static const odometerCount = Duration(milliseconds: 400);

  /// Owner dashboard, once per opening: the cards under the hero come in 40 ms apart (a fade and a 12 dp
  /// rise, curve [decelerate]). Reduced motion: no count-up, no stagger.
  static const cardIn = Duration(milliseconds: 320);
  static const cardStagger = Duration(milliseconds: 40);
}
