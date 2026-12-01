import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/app_colors.dart';
import '../../theme/motion.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/common.dart';
import 'welcome/figure_labels.dart';
import 'welcome/guide.dart';
import 'welcome/guide_hero.dart';
import 'welcome/guide_layer.dart';
import 'welcome/mascot.dart';

// Log in, Create account and Reset password share one frame: the welcome screen's logo and wordmark on the
// studio background, a hero band with a big title on the left and a render of the welcome bike on the right
// (over a flat peach disc, cut by the screen edge and the band's hairline), then the form on 24 dp margins.
// No cards, no decorative gradients.

/// Text styles of the auth pages.
class AuthText {
  AuthText._();

  static TextStyle get heroTitle => sans(34, FontWeight.w800, AppColors.text, 38 / 34).copyWith(letterSpacing: -0.8);
  static TextStyle get heroTitleFolded =>
      sans(24, FontWeight.w800, AppColors.text, 28 / 24).copyWith(letterSpacing: -0.5);
  static TextStyle get heroSubtitle => sans(16, FontWeight.w400, AppColors.muted, 22 / 16);
  static TextStyle get eyebrow => sans(13, FontWeight.w600, AppColors.accentStrong, 18 / 13);
  static TextStyle get label => sans(15, FontWeight.w600, AppColors.text, 20 / 15);
  static TextStyle get input => sans(17, FontWeight.w500, AppColors.text, 22 / 17);
  static TextStyle get hint => sans(17, FontWeight.w400, AppColors.muted, 22 / 17);
  static TextStyle get helper => sans(13, FontWeight.w500, AppColors.muted, 18 / 13);
  static TextStyle get error => sans(13, FontWeight.w600, AppColors.danger, 18 / 13);
  static TextStyle get body => sans(15, FontWeight.w400, AppColors.muted, 20 / 15);
  static TextStyle get link => sans(15, FontWeight.w600, AppColors.accentStrong, 20 / 15);
  static TextStyle get guide => sans(16, FontWeight.w600, AppColors.text, 22 / 16);
  static TextStyle get panelTitle => sans(17, FontWeight.w700, AppColors.text, 22 / 17);
  static TextStyle get panelStatus => sans(15, FontWeight.w400, AppColors.muted, 20 / 15);
}

/// Side margin of the auth pages.
const authSide = 24.0;

/// Space between two form fields.
const authFieldGap = 20.0;

/// Logo (28 dp) and wordmark, as on the welcome screen, with a back arrow (48 dp) when there is somewhere to
/// go back. The brand is left out for screen readers: the hero title names the page.
class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, this.onBack});

  final VoidCallback? onBack;

  static const height = 56.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Row(children: [
        if (onBack != null) ...[
          const SizedBox(width: 12),
          Tooltip(
            message: 'Back',
            excludeFromSemantics: true,
            child: Semantics(
              button: true,
              label: 'Back',
              excludeSemantics: true,
              child: InkResponse(
                onTap: onBack,
                radius: 24,
                child: const SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(child: AppIcon('arrowL', color: AppColors.text, size: 24)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
        ] else
          const SizedBox(width: authSide),
        Expanded(
          child: ExcludeSemantics(
            child: Row(children: [
              SvgPicture.asset('assets/brand/logo_mark.svg', width: 28, height: 28),
              const SizedBox(width: 8),
              Flexible(
                child: Text('MotorcycleCare',
                    style: sans(17, FontWeight.w700, AppColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ routes and entrance
/// Route between two auth pages (Log in, Create account, Reset password): a plain crossfade (220 ms,
/// 150 ms with reduced motion). The hero's bike and disc are the same Hero on every auth page and sit in
/// the same place, so they stay still; only the words and the form change. From the welcome screen the
/// first auth page opens with [WelcomeRoute] instead, and plays its entrance ([AuthEntrance]).
class AuthRoute<T> extends PageRouteBuilder<T> {
  AuthRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: Motion.authStep,
          reverseTransitionDuration: Motion.authStep,
          pageBuilder: (context, _, __) => builder(context),
          transitionsBuilder: (context, animation, _, child) => FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: Motion.standard),
            child: child,
          ),
        );

  @override
  Duration get transitionDuration => _reduced ? Motion.authReduced : Motion.authStep;

  @override
  Duration get reverseTransitionDuration => transitionDuration;

  bool get _reduced {
    final context = navigator?.context;
    return context != null && (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
  }

  /// Whether the page in [context] was opened from another auth page.
  static bool between(BuildContext context) => ModalRoute.of(context) is AuthRoute;
}

/// Plays the page's entrance once, when the auth pages are entered from the welcome screen: the hero disc
/// grows in, the bike comes in from the right, and the title and the blocks of the form follow 40 ms apart
/// ([AuthReveal]). With reduced motion everything only fades in (150 ms). A page opened from another auth
/// page has no entrance: its [AuthRoute] crossfades it in, and the bike and disc are already there.
class AuthEntrance extends StatefulWidget {
  const AuthEntrance({super.key, required this.child});

  final Widget child;

  /// Length of the whole entrance; the parts are intervals of it.
  static const total = Duration(milliseconds: 900);

  /// The entrance of the page in [context]; null when it does not play one.
  static Animation<double>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_EntranceScope>()?.animation;

  /// The part of the entrance from [start] for [length].
  static Animation<double> part(Animation<double> entrance, Duration start, Duration length, Curve curve) {
    final t = total.inMicroseconds;
    final a = (start.inMicroseconds / t).clamp(0.0, 1.0);
    final b = ((start + length).inMicroseconds / t).clamp(a, 1.0);
    return CurvedAnimation(parent: entrance, curve: Interval(a, b, curve: curve));
  }

  @override
  State<AuthEntrance> createState() => _AuthEntranceState();
}

class _AuthEntranceState extends State<AuthEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: AuthEntrance.total);
  bool? _plays;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_plays == null) {
      _plays = !AuthRoute.between(context);
      if (_plays!) {
        _c.forward();
      } else {
        _c.value = 1;
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _plays == true ? _EntranceScope(animation: _c, child: widget.child) : widget.child;
}

class _EntranceScope extends InheritedWidget {
  const _EntranceScope({required this.animation, required super.child});

  final Animation<double> animation;

  @override
  bool updateShouldNotify(_EntranceScope old) => old.animation != animation;
}

/// One block of the page in the entrance: it fades in and rises 8 dp, 40 ms after the block before it.
class AuthReveal extends StatelessWidget {
  const AuthReveal({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final entrance = AuthEntrance.of(context);
    if (entrance == null) return child;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final t = reduced
        ? AuthEntrance.part(entrance, Duration.zero, Motion.authReduced, Curves.linear)
        : AuthEntrance.part(entrance, Motion.authStagger * index, Motion.medium, Motion.decelerate);
    return AnimatedBuilder(
      animation: t,
      child: child,
      builder: (context, child) {
        if (t.value >= 1) return child!;
        return Opacity(
          opacity: t.value,
          child: reduced ? child : Transform.translate(offset: Offset(0, 8 * (1 - t.value)), child: child),
        );
      },
    );
  }
}

// ------------------------------------------------------------------ hero
/// The words of one auth page's hero band. [all] lists every one: the band is laid out for all of them at
/// once, so it has the same height and the bike the same place on every auth page.
class AuthHeroText {
  const AuthHeroText(this.title, {this.eyebrow, this.subtitle});

  final String title;
  final String? eyebrow;
  final String? subtitle;

  static const login = AuthHeroText('Welcome back.', subtitle: 'Track service for every bike you ride.');
  static const loginRegistered =
      AuthHeroText('Log in to continue', subtitle: 'Use the email and password you just created.');
  static const loginReset = AuthHeroText('Log in to continue', subtitle: 'Track service for every bike you ride.');
  static const registerRole =
      AuthHeroText('Choose your role', eyebrow: 'Step 1 of 2', subtitle: 'How will you use MotorcycleCare?');
  static const registerAccount = AuthHeroText('Create your account', eyebrow: 'Step 2 of 2');
  static const forgotEmail = AuthHeroText('Reset your password', eyebrow: 'Step 1 of 3');
  static const forgotCode = AuthHeroText('Enter the code', eyebrow: 'Step 2 of 3');
  static const forgotPassword = AuthHeroText('Set a new password', eyebrow: 'Step 3 of 3');

  static const all = [
    login,
    loginRegistered,
    loginReset,
    registerRole,
    registerAccount,
    forgotEmail,
    forgotCode,
    forgotPassword,
  ];

  @override
  bool operator ==(Object other) =>
      other is AuthHeroText && other.title == title && other.eyebrow == eyebrow && other.subtitle == subtitle;

  @override
  int get hashCode => Object.hash(title, eyebrow, subtitle);
}

/// Geometry of the hero band for a page width, the same on every auth page.
class _HeroLayout {
  _HeroLayout({
    required this.col,
    required this.full,
    required this.folded,
    required this.showArt,
    required this.artW,
    required this.artH,
    required this.artLeft,
    required this.disc,
    required this.discDx,
    required this.subtitleLines,
  });

  /// Width of the text column, and the band's open and folded heights.
  final double col, full, folded;
  final bool showArt;

  /// The bike image (its left edge on the page) and the disc (diameter, centre relative to the image left).
  final double artW, artH, artLeft, disc, discDx;
  final int subtitleLines;

  static TextPainter _painter(String text, TextStyle style, TextScaler scaler, {int? maxLines}) => TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: maxLines,
        ellipsis: maxLines == null ? null : '…',
      );

  static double _height(String? text, TextStyle style, double width, TextScaler scaler, {int? maxLines}) {
    if (text == null) return 0;
    return (_painter(text, style, scaler, maxLines: maxLines)..layout(maxWidth: width)).height;
  }

  static double _longestWord(String text, TextStyle style, TextScaler scaler) =>
      text.split(' ').map((w) => (_painter(w, style, scaler)..layout()).width).fold(0.0, math.max);

  /// Text block height of [t] in a column [width] wide.
  static double textHeight(AuthHeroText t, double width, TextScaler scaler, int subtitleLines) =>
      (t.eyebrow == null ? 0.0 : _height(t.eyebrow, AuthText.eyebrow, width, scaler) + 6) +
      _height(t.title, AuthText.heroTitle, width, scaler) +
      (t.subtitle == null ? 0 : 8 + _height(t.subtitle, AuthText.heroSubtitle, width, scaler, maxLines: subtitleLines));

  static double foldedTextHeight(AuthHeroText t, double width, TextScaler scaler) =>
      (t.eyebrow == null ? 0.0 : _height(t.eyebrow, AuthText.eyebrow, width, scaler) + 4) +
      _height(t.title, AuthText.heroTitleFolded, width, scaler);

  factory _HeroLayout.of(double width, bool short, TextScaler scaler, AuthHeroText current) {
    final texts = {...AuthHeroText.all, current};
    final subtitleLines = short ? 1 : 2;
    final fullText = width - 2 * authSide;
    // text column: 55 %, wider when a word of a title would not fit (the bike gets smaller instead)
    final longest = texts.map((t) => _longestWord(t.title, AuthText.heroTitle, scaler)).fold(0.0, math.max);
    final col = math.min(fullText, math.max(width * AuthHero.textShare - authSide, longest + 1));
    final textH = texts.map((t) => textHeight(t, col, scaler, subtitleLines)).fold(0.0, math.max);
    final full = math.max(short ? AuthHero.shortHeight : AuthHero.fullHeight, 20 + textH + 24);
    final foldedH = texts.map((t) => foldedTextHeight(t, fullText, scaler)).fold(0.0, math.max);
    final folded = math.max(AuthHero.foldedHeight, 16 + foldedH + 16);
    // the bike: its visible part as high as the band, smaller when the text column leaves less room
    final room = width - (authSide + col) - 8;
    final artH0 = full / (1 - AuthHero.belowHairline);
    final artW0 = artH0 * AuthHero.artAspect;
    final k = math.min(1.0, room / (artW0 * AuthHero.visibleShare));
    final artW = artW0 * k, artH = artH0 * k;
    final artLeft = width - artW * AuthHero.visibleShare;
    final disc = AuthHero.discDiameter * artH / 232;
    // the disc keeps 12 dp clear of the text column
    final cx = math.max(artLeft + artW * AuthHero.discCentre.dx, authSide + col + 12 + disc / 2);
    return _HeroLayout(
      col: col,
      full: full,
      folded: folded,
      showArt: room >= AuthHero.minArtWidth,
      artW: artW,
      artH: artH,
      artLeft: artLeft,
      disc: disc,
      discDx: cx - artLeft,
      subtitleLines: subtitleLines,
    );
  }
}

/// The band under the header: an optional step line, the title (34/38 extra bold) and a line below it on
/// the left (55 % of the width); on the right the welcome bike over a flat peach disc, cut by the screen
/// edge and by the hairline that closes the band. The band is laid out for every auth page's words at once
/// ([AuthHeroText.all]), and the bike and the disc are one Hero ([heroTag]): from page to page they stay
/// exactly where they are while the words crossfade. A long title makes the bike smaller, never the other
/// way round; when there is no room left it goes. While the keyboard is up the band folds to 96 dp: the
/// title shrinks to 24/28, the line below goes, the bike and the disc slide 24 dp right and fade.
class AuthHero extends StatefulWidget {
  const AuthHero(this.text, {super.key});

  final AuthHeroText text;

  /// The welcome bike with its studio look, the same image on every auth page (rendered by
  /// tools/auth_render/render_heroes.py).
  static const bike = 'assets/auth/auth_login.webp';

  /// Hero tag of the bike and the disc.
  static const heroTag = 'auth-hero-bike';

  static const fullHeight = 216.0;
  static const shortHeight = 170.0;
  static const foldedHeight = 96.0;

  /// Screens shorter than this (dp) get the short band.
  static const shortScreen = 700.0;

  /// Share of the width for the text column.
  static const textShare = 0.55;

  /// How the bike image sits (as in tools/auth_render/render_heroes.py): this share of its width is in view, the
  /// rest runs off the screen; this share of its height reaches under the hairline.
  static const visibleShare = 0.67;
  static const belowHairline = 0.07;
  static const artAspect = 240 / 230;

  /// The disc behind the top of the bike, for an image 232 dp high; its centre in the image.
  static const discDiameter = 190.0;
  static const discCentre = Offset(90 / 240, 100 / 230);

  /// The narrowest piece of the bike worth showing.
  static const minArtWidth = 96.0;

  @override
  State<AuthHero> createState() => AuthHeroState();
}

class AuthHeroState extends State<AuthHero> with SingleTickerProviderStateMixin {
  late final AnimationController _fold = AnimationController(vsync: this, duration: Motion.heroFold);
  bool _folded = false;

  /// 0: open, 1: folded for the keyboard (tests).
  @visibleForTesting
  double get foldValue => _fold.value;

  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    // the layout measures the words; measure again once the fonts have loaded
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final keyboard = AuthScaffold.keyboardOpen(context);
    if (keyboard != _folded) {
      _folded = keyboard;
      _fold.animateTo(keyboard ? 1 : 0,
          duration: _reduced ? Motion.authReduced : Motion.heroFold, curve: Motion.standard);
    }
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _fold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final scaler = MediaQuery.textScalerOf(context);
    final short = MediaQuery.sizeOf(context).height < AuthHero.shortScreen;
    final reduced = _reduced;
    final entrance = AuthEntrance.of(context);
    return LayoutBuilder(builder: (context, c) {
      final width = c.maxWidth;
      final g = _HeroLayout.of(width, short, scaler, w.text);
      final fullText = width - 2 * authSide;
      return AnimatedBuilder(
        animation: Listenable.merge([_fold, if (entrance != null) entrance]),
        builder: (context, _) {
          // with reduced motion the band snaps to its size; the bike still fades
          final f = reduced ? (_folded ? 1.0 : 0.0) : _fold.value;
          final fade = _fold.value;
          final h = lerpDouble(g.full, g.folded, f)!;
          final artTop = h - g.artH * (1 - AuthHero.belowHairline);
          final discIn = entrance == null
              ? 1.0
              : AuthEntrance.part(
                      entrance, Duration.zero, reduced ? Motion.authReduced : Motion.medium, Motion.decelerate)
                  .value;
          // the bike comes in from the right (a plain fade with reduced motion)
          final artIn = entrance == null
              ? 1.0
              : (reduced
                      ? AuthEntrance.part(entrance, Duration.zero, Motion.authReduced, Curves.linear)
                      : AuthEntrance.part(entrance, Motion.heroArtDelay, Motion.heroArtIn, Motion.decelerate))
                  .value;
          final slide = reduced ? 0.0 : 24 * fade;
          final arrive = reduced ? 0.0 : 24 * (1 - artIn);
          final cy = artTop + g.artH * AuthHero.discCentre.dy;
          final textW = f >= 0.5 ? fullText : g.col;
          return SizedBox(
            height: h,
            child: Stack(clipBehavior: Clip.none, children: [
              if (g.showArt)
                Positioned.fill(
                  child: Hero(
                    tag: AuthHero.heroTag,
                    child: ExcludeSemantics(
                      child: ClipRect(
                        child: Stack(clipBehavior: Clip.hardEdge, children: [
                          if (fade < 1)
                            Positioned(
                              left: g.artLeft + g.discDx - g.disc / 2 + slide,
                              top: cy - g.disc / 2,
                              width: g.disc,
                              height: g.disc,
                              child: Opacity(
                                opacity: (1 - fade) * discIn,
                                child: Transform.scale(
                                  scale: reduced ? 1 : 0.9 + 0.1 * discIn,
                                  child: const DecoratedBox(
                                    decoration: BoxDecoration(color: AppColors.heroDisc, shape: BoxShape.circle),
                                  ),
                                ),
                              ),
                            ),
                          if (fade < 1)
                            Positioned(
                              left: g.artLeft + slide + arrive,
                              top: artTop,
                              width: g.artW,
                              height: g.artH,
                              child: Opacity(
                                opacity: (1 - fade) * artIn,
                                child: Image.asset(
                                  AuthHero.bike,
                                  width: g.artW,
                                  height: g.artH,
                                  fit: BoxFit.fill,
                                  filterQuality: FilterQuality.medium,
                                  gaplessPlayback: true,
                                  excludeFromSemantics: true,
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: authSide,
                top: lerpDouble(20, 16, f),
                width: textW,
                child: AuthReveal(
                  index: 0,
                  child: AnimatedSwitcher(
                    duration: reduced ? Motion.authReduced : Motion.authStep,
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topLeft,
                      children: [...previous, if (current != null) current],
                    ),
                    child: KeyedSubtree(
                      key: ValueKey(w.text),
                      child: _HeroText(text: w.text, fold: f, subtitleLines: g.subtitleLines),
                    ),
                  ),
                ),
              ),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 1,
                child: ColoredBox(color: AppColors.border),
              ),
            ]),
          );
        },
      );
    });
  }
}

class _HeroText extends StatelessWidget {
  const _HeroText({required this.text, required this.fold, required this.subtitleLines});

  final AuthHeroText text;
  final double fold;
  final int subtitleLines;

  @override
  Widget build(BuildContext context) {
    final subtitle = text.subtitle;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (text.eyebrow != null) ...[
        Text(text.eyebrow!, style: AuthText.eyebrow),
        SizedBox(height: lerpDouble(6, 4, fold)),
      ],
      Semantics(
        header: true,
        child: Text(text.title, style: TextStyle.lerp(AuthText.heroTitle, AuthText.heroTitleFolded, fold)),
      ),
      if (subtitle != null && fold < 1)
        ExcludeSemantics(
          excluding: fold >= 0.5,
          child: ClipRect(
            child: Align(
              alignment: Alignment.topLeft,
              heightFactor: 1 - fold,
              child: Opacity(
                opacity: 1 - fold,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(subtitle,
                      style: AuthText.heroSubtitle, maxLines: subtitleLines, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

// ------------------------------------------------------------------ page frame
/// Page frame of the auth screens: the header and the hero band, which stay put, then (scrolling under the
/// band's hairline) the form blocks, the main button and what follows it. While the keyboard is up the hero
/// folds and the main button stays just above the keyboard (the form scrolls underneath), so it is always
/// in view; the focused field scrolls into view by itself.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.hero,
    required this.content,
    required this.primary,
    this.footer = const [],
    this.onBack,
  });

  final Widget hero;

  /// The blocks under the hairline, in reading order (the entrance plays them in this order too).
  final List<Widget> content;
  final Widget primary;
  final List<Widget> footer;

  /// The back arrow; null: it pops the page when there is one below.
  final VoidCallback? onBack;

  /// Whether the keyboard is up. Inside the page the [Scaffold] has already taken the keyboard out of the
  /// media query (it resizes the body), so the page frame passes the answer down.
  static bool keyboardOpen(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_KeyboardScope>()?.open ?? MediaQuery.viewInsetsOf(context).bottom > 0;

  /// The main button, announced as a button.
  Widget get _button => Semantics(container: true, button: true, child: primary);

  /// The bar that keeps the main button above the keyboard: hairline, 8 dp, the 56 dp button, 8 dp.
  static const _barHeight = 1 + 8 + 56 + 8.0;

  @override
  Widget build(BuildContext context) {
    final keyboard = keyboardOpen(context);
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final back = onBack ?? (canPop ? () => Navigator.of(context).maybePop() : null);
    var i = 1;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0x00000000),
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: studioColor,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: studioColor,
        body: SafeArea(
          bottom: false,
          child: AuthEntrance(
            child: _KeyboardScope(
              open: keyboard,
              child: LayoutBuilder(
                builder: (context, frame) => Column(children: [
                  AuthHeader(onBack: back),
                  // the band stays put (only the form scrolls under its hairline), so the bike never moves with
                  // the scroll and is in the same place when the next auth page crossfades in. While it folds for
                  // the keyboard it may not yet fit beside the button bar: it is cut for those few frames.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxHeight: math.max(0.0, frame.maxHeight - AuthHeader.height - (keyboard ? _barHeight : 0))),
                    child: ClipRect(child: hero),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                          authSide, 20, authSide, (keyboard ? 16 : 24) + MediaQuery.paddingOf(context).bottom),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (final c in content) AuthReveal(index: i++, child: c),
                        if (!keyboard) ...[const SizedBox(height: 24), AuthReveal(index: i++, child: _button)],
                        for (final c in footer) AuthReveal(index: i++, child: c),
                      ]),
                    ),
                  ),
                  if (keyboard)
                    DecoratedBox(
                      decoration: const BoxDecoration(
                        color: studioColor,
                        border: Border(top: BorderSide(color: AppColors.border)),
                      ),
                      child: Padding(padding: const EdgeInsets.fromLTRB(authSide, 8, authSide, 8), child: _button),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyboardScope extends InheritedWidget {
  const _KeyboardScope({required this.open, required super.child});

  final bool open;

  @override
  bool updateShouldNotify(_KeyboardScope old) => old.open != open;
}

/// The steps of a page (Create account, Reset password): the next step's form crossfades in (220 ms, 150 ms
/// with reduced motion), like the words of the hero.
class AuthSteps extends StatelessWidget {
  const AuthSteps({super.key, required this.step, required this.child});

  final int step;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedSwitcher(
      duration: reduced ? Motion.authReduced : Motion.authStep,
      switchInCurve: Motion.standard,
      switchOutCurve: Motion.standard,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, if (current != null) current],
      ),
      child: KeyedSubtree(key: ValueKey(step), child: child),
    );
  }
}

// ------------------------------------------------------------------ fields
/// Error line under a field: an icon and the words (never colour alone).
class AuthError extends StatelessWidget {
  const AuthError(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: ExcludeSemantics(child: AppIcon('alert', color: AppColors.danger, size: 14)),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: AuthText.error)),
      ]),
    );
  }
}

/// A link at the end of a field's label row ("Forgot password?"): its words sit on the label line and on
/// the right margin; its target is 48 dp high, reaching up into the gap above the field.
class AuthFieldAction {
  const AuthFieldAction(this.text, {required this.onTap});

  final String text;
  final VoidCallback onTap;
}

/// A form field of the auth pages: the label above (15/20 semibold, with an optional [action] at its end), a
/// 56 dp white input with a clear 1 dp border (2 dp accent while focused, red with an error), a muted 22 dp
/// icon on the left, and the error or a helper below. [onBlur] runs when the focus leaves it. [gapAbove] is
/// the space above the field, part of the field so that the action's target can use it.
class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.label,
    required this.controller,
    required this.icon,
    this.focusNode,
    this.hint,
    this.error,
    this.helper,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.obscure = false,
    this.trailing,
    this.action,
    this.gapAbove = 0,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.onBlur,
  }) : assert(action == null || gapAbove >= 20, 'the action target needs 20 dp above the label');

  final String label;
  final TextEditingController controller;
  final String icon;
  final FocusNode? focusNode;
  final String? hint;
  final String? error;

  /// Below the field when there is no error (a text or, for passwords, the length meter).
  final Widget? helper;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscure;
  final Widget? trailing;
  final AuthFieldAction? action;
  final double gapAbove;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onBlur;

  static const height = 56.0;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  FocusNode? _own;
  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());
  bool _had = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  @override
  void didUpdateWidget(AuthField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _own)?.removeListener(_focusChanged);
      _focus.addListener(_focusChanged);
    }
  }

  void _focusChanged() {
    final has = _focus.hasFocus;
    if (_had && !has) widget.onBlur?.call();
    _had = has;
  }

  @override
  void dispose() {
    _focus.removeListener(_focusChanged);
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final hasError = w.error != null;
    OutlineInputBorder border(Color c, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: width),
        );
    Widget head = Padding(
      padding: EdgeInsets.only(top: w.gapAbove, bottom: 8),
      child: ExcludeSemantics(child: Text(w.label, style: AuthText.label)),
    );
    final action = w.action;
    if (action != null) {
      head = Stack(children: [
        head,
        Positioned(top: 0, bottom: 0, right: 0, child: _LabelLink(action)),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      head,
      Semantics(
        label: w.label,
        child: TextField(
          controller: w.controller,
          focusNode: _focus,
          autofocus: w.autofocus,
          obscureText: w.obscure,
          enableSuggestions: !w.obscure,
          autocorrect: false,
          keyboardType: w.keyboardType,
          textInputAction: w.textInputAction,
          autofillHints: w.autofillHints,
          textCapitalization: w.textCapitalization,
          inputFormatters: w.inputFormatters,
          onChanged: w.onChanged,
          onSubmitted: w.onSubmitted,
          style: AuthText.input,
          cursorColor: AppColors.accent,
          // the focused field scrolls clear of the button kept above the keyboard, with its label in view
          scrollPadding: const EdgeInsets.fromLTRB(20, 40, 20, 100),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: AppColors.surface,
            hintText: w.hint,
            hintStyle: AuthText.hint,
            constraints: const BoxConstraints(minHeight: AuthField.height),
            contentPadding: const EdgeInsets.fromLTRB(0, 17, 16, 17),
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 16, right: 12),
              child: ExcludeSemantics(child: AppIcon(w.icon, color: AppColors.muted, size: 22)),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            suffixIcon: w.trailing,
            suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            enabledBorder: border(hasError ? AppColors.danger : AppColors.fieldBorder, hasError ? 1.5 : 1),
            focusedBorder: border(hasError ? AppColors.danger : AppColors.accent, 2),
            border: border(AppColors.fieldBorder, 1),
          ),
        ),
      ),
      if (hasError) AuthError(w.error!) else if (w.helper != null) w.helper!,
    ]);
  }
}

/// The label-row link of an [AuthField]: 48 dp high, the words at its foot on the label line.
class _LabelLink extends StatelessWidget {
  const _LabelLink(this.action);

  final AuthFieldAction action;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: action.text,
      excludeSemantics: true,
      child: InkWell(
        onTap: action.onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 8),
            child: Align(
              alignment: Alignment.bottomRight,
              widthFactor: 1,
              child: Text(action.text, style: AuthText.link),
            ),
          ),
        ),
      ),
    );
  }
}

/// Show / hide toggle at the end of a password field (48 dp target).
class PasswordToggle extends StatelessWidget {
  const PasswordToggle({super.key, required this.hidden, required this.onTap});

  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = hidden ? 'Show password' : 'Hide password';
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: 22,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Center(child: AppIcon(hidden ? 'eye' : 'eyeOff', color: AppColors.muted, size: 22)),
          ),
        ),
      ),
    );
  }
}

/// Password length: three segments and a line of text. The rule stays "at least 8 characters".
class PasswordMeter extends StatelessWidget {
  const PasswordMeter({super.key, required this.length});

  final int length;

  static const minLength = 8;

  /// Segments filled for [length]: one from 1 character, two from 5, three at 8.
  static int filled(int length) => length >= minLength ? 3 : (length >= 5 ? 2 : (length >= 1 ? 1 : 0));

  static String text(int length) {
    if (length == 0) return 'At least $minLength characters.';
    if (length >= minLength) return 'Looks good';
    final n = minLength - length;
    return 'Almost there: $n more character${n == 1 ? '' : 's'}';
  }

  @override
  Widget build(BuildContext context) {
    final done = length >= minLength;
    final n = filled(length);
    final fill = done ? AppColors.success : AppColors.accent;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ExcludeSemantics(
          child: Row(children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: AnimatedContainer(
                  duration: Motion.micro,
                  height: 4,
                  decoration: BoxDecoration(
                    color: i < n ? fill : const Color(0xFFE3D9CE),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 8),
        Row(children: [
          if (done) ...[
            const ExcludeSemantics(child: AppIcon('check', color: AppColors.successText, size: 14)),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(text(length),
                style: done ? AuthText.helper.copyWith(color: AppColors.successText) : AuthText.helper),
          ),
        ]),
      ]),
    );
  }
}

/// Helper text under a field.
class AuthHelper extends StatelessWidget {
  const AuthHelper(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 8), child: Text(text, style: AuthText.helper));
}

/// Which side of an [AuthLink] lines its words up with the page margin.
enum LinkEdge { none, start, end }

/// A text link with a 48 dp target.
class AuthLink extends StatelessWidget {
  const AuthLink(this.text, {super.key, required this.onTap, this.style, this.edge = LinkEdge.none});

  final String text;
  final VoidCallback? onTap;
  final TextStyle? style;

  /// For a link on its own at the start or end of a line: the words sit on the margin like the fields
  /// around them, and the target reaches into the margin.
  final LinkEdge edge;

  static const _pad = 6.0;

  @override
  Widget build(BuildContext context) {
    final button = TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: _pad),
        tapTargetSize: MaterialTapTargetSize.padded,
        foregroundColor: AppColors.accentStrong,
        disabledForegroundColor: AppColors.muted,
        textStyle: style ?? AuthText.link,
      ),
      child: Text(text),
    );
    if (edge == LinkEdge.none) return button;
    final ltr = Directionality.of(context) == TextDirection.ltr;
    final towardsEnd = (edge == LinkEdge.end) == ltr;
    return Transform.translate(offset: Offset(towardsEnd ? _pad : -_pad, 0), child: button);
  }
}

/// "New here? Create account" and the like: a muted question and a link.
class AuthSwitch extends StatelessWidget {
  const AuthSwitch(this.question, this.action, {super.key, required this.onTap});

  final String question;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(question, style: AuthText.body),
          AuthLink(action, onTap: onTap),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ guide
/// The guide mascot, the welcome screen's character. By default a row: the mascot (56 dp) with a short
/// balloon to its right ([balloon]); with `balloon: false` only the mascot, for a panel that shows the words
/// itself ([shownLine] and [AuthGuideState.balloonValue] still follow what it says). It flies in from the
/// welcome stage as a Hero (between auth pages it crossfades with the form). While a password field has the focus its visor comes
/// down ("I'm not looking"). The row keeps the height of the tallest balloon in [lines], so the form below
/// never moves when the sentence changes. Decorative for screen readers: what it says is on the page too.
class AuthGuide extends StatefulWidget {
  const AuthGuide({
    super.key,
    required this.mood,
    required this.line,
    this.visor = false,
    this.lines = const [],
    this.size = mascotWidth,
    this.balloon = true,
  });

  final MascotMood mood;
  final String line;
  final bool visor;

  /// Every sentence the page may show (for the row height).
  final List<String> lines;

  /// Width of the mascot.
  final double size;
  final bool balloon;

  static const visorLine = "Visor down. I'm not looking.";
  static const mascotWidth = 56.0;

  @override
  State<AuthGuide> createState() => AuthGuideState();
}

class AuthGuideState extends State<AuthGuide> with TickerProviderStateMixin {
  static Future<MascotAssets>? _loading;
  static MascotAssets? _assets;

  late final AnimationController _mood = AnimationController(vsync: this, duration: Motion.moodCrossfade, value: 1);
  late final AnimationController _visor =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 220), value: widget.visor ? 1 : 0);
  late final AnimationController _balloon = AnimationController(vsync: this, value: 0);
  late final AnimationController _talk = AnimationController(vsync: this, duration: Motion.talk);
  late final AnimationController _blink = AnimationController(vsync: this, duration: Motion.blink);
  MascotMood? _fromMood;
  late String _shown = _say;
  Timer? _blinkTimer;
  Timer? _balloonTimer;
  final math.Random _random = math.Random(7);
  bool _started = false;

  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  String get _say => widget.visor ? AuthGuide.visorLine : widget.line;

  /// The sentence in the balloon now (tests, and the panel that shows it).
  String get shownLine => _shown;

  /// How far the visor is down (tests).
  @visibleForTesting
  double get visorValue => _visor.value;

  /// Balloon opacity: the words are shown once the guide has landed (also the panel's status line).
  double get balloonValue => _balloon.value;

  /// Notifies on every change of the shown line or its opacity (for a panel that shows the words).
  Listenable get speech => _balloon;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_assets == null) {
      _loading ??= MascotAssets.load(DefaultAssetBundle.of(context), createLocalImageConfiguration(context))
          .then((a) => _assets = a);
      _loading!.then((_) {
        if (mounted) setState(() {});
      }, onError: (Object e) {
        _loading = null; // decorative: the page works without it
      });
    }
    if (!_started) {
      _started = true;
      _startBalloon();
      _scheduleBlink();
    }
  }

  /// The balloon comes once the page has arrived (after the guide's flight), and goes first when the page
  /// is closed (before the guide flies back). On the first frame of a route with heroes the page is built
  /// offstage with its animation reading 'completed' (so the heroes can measure where they land): that
  /// frame is not an arrival.
  void _startBalloon() {
    final modal = ModalRoute.of(context);
    final route = modal?.animation;
    _route = route;
    if (route == null || (route.isCompleted && !modal!.offstage)) {
      _arrived();
    }
    route?.addStatusListener(_routeStatus);
  }

  /// The page's route animation (listened to for its arrival and its closing).
  Animation<double>? _route;

  /// The page has arrived once; the balloon has been shown.
  bool _hasArrived = false;

  void _routeStatus(AnimationStatus s) {
    if (s == AnimationStatus.completed && !_hasArrived) {
      _balloonTimer = Timer(Motion.balloonDelay, _arrived);
    } else if (s == AnimationStatus.reverse) {
      _balloonTimer?.cancel();
      _balloon.animateTo(0, duration: Motion.balloonOut, curve: Motion.accelerate);
    }
  }

  void _arrived() {
    if (!mounted || _hasArrived) return;
    _hasArrived = true;
    _balloon.animateTo(1, duration: Motion.balloonIn, curve: Motion.decelerate);
    if (!_reduced) _talk.forward(from: 0);
  }

  void _scheduleBlink() {
    _blinkTimer?.cancel();
    if (_reduced) return;
    final gap = Motion.blinkGapMin.inMilliseconds +
        _random.nextInt(Motion.blinkGapMax.inMilliseconds - Motion.blinkGapMin.inMilliseconds);
    _blinkTimer = Timer(Duration(milliseconds: gap), () {
      if (!mounted) return;
      _blink.forward(from: 0).whenComplete(() => _blink.value = 0);
      _scheduleBlink();
    });
  }

  @override
  void didUpdateWidget(AuthGuide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood) {
      _fromMood = oldWidget.mood;
      _mood.forward(from: 0);
    }
    if (oldWidget.visor != widget.visor) {
      widget.visor ? _visor.forward() : _visor.reverse();
    }
    final say = _say;
    if (say != _shown) _swap(say);
  }

  /// The old balloon goes (120 ms), the new one grows in from its tail (180 ms) and the mouth moves.
  Future<void> _swap(String say) async {
    if (_balloon.value > 0) {
      await _balloon.animateTo(0, duration: Motion.balloonOut, curve: Motion.accelerate).orCancel.catchError((_) {});
    }
    if (!mounted || _say != say) return;
    setState(() => _shown = say);
    _balloon.animateTo(1, duration: Motion.balloonIn, curve: Motion.decelerate);
    if (!_reduced) _talk.forward(from: 0);
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _balloonTimer?.cancel();
    _route?.removeStatusListener(_routeStatus);
    for (final c in [_mood, _visor, _balloon, _talk, _blink]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Mouth movement while talking (about 6 Hz, easing in and out), as on the welcome screen.
  double get _talkValue {
    if (!_talk.isAnimating) return 0;
    final t = _talk.value * Motion.talk.inMicroseconds / 1e6;
    final total = Motion.talk.inMicroseconds / 1e6;
    return math.sin(math.pi * t / total) * (0.5 - 0.5 * math.cos(2 * math.pi * Motion.talkHz * t));
  }

  /// Balloon size for [s] at the current text scale, at most [maxWidth] wide.
  static Size _size(String s, TextScaler scaler, double maxWidth) {
    final tp = _AuthBalloonPainter.text(s, scaler, 1)..layout(maxWidth: math.max(40, maxWidth - 2 * GuideMetrics.padH));
    return Size(tp.width.ceilToDouble() + 2 * GuideMetrics.padH, tp.height + 2 * GuideMetrics.padV);
  }

  Widget _figure(double mw, double mh, bool reduced) {
    final blink = reduced ? 0.0 : math.sin(math.pi * _blink.value);
    return SizedBox(
      width: mw,
      height: mh,
      child: GuideHero(
        // between two auth pages the guide crossfades with the form (only the welcome screen hands it over)
        enabled: !reduced && !AuthRoute.between(context),
        figure: GuideFigure(
          assets: _assets,
          mood: widget.mood,
          from: _fromMood,
          moodT: _mood.value,
          blink: blink,
          talk: _talkValue,
          visor: _visor.value,
          visorFade: reduced,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final mw = widget.size;
    final mh = mw * mascotAspect;
    final faceY = mh * 0.58;
    final left = mw + 10;
    final reduced = _reduced;
    final ticks = Listenable.merge([_mood, _visor, _balloon, _talk, _blink]);
    if (!widget.balloon) {
      return ExcludeSemantics(
        child: AnimatedBuilder(animation: ticks, builder: (context, _) => _figure(mw, mh, reduced)),
      );
    }
    return ExcludeSemantics(
      child: LayoutBuilder(builder: (context, c) {
        final maxW = c.maxWidth - left;
        double topFor(Size s) => math.max(0.0, faceY - s.height / 2);
        var height = mh;
        for (final s in {...widget.lines, widget.line, AuthGuide.visorLine}) {
          final b = _size(s, scaler, maxW);
          height = math.max(height, topFor(b) + b.height);
        }
        return SizedBox(
          height: height,
          child: AnimatedBuilder(
            animation: ticks,
            builder: (context, _) {
              final b = _size(_shown, scaler, maxW);
              final top = topFor(b);
              final grow = reduced ? 1.0 : 0.92 + 0.08 * _balloon.value;
              return Stack(clipBehavior: Clip.none, children: [
                Positioned(left: 0, top: 0, width: mw, height: mh, child: _figure(mw, mh, reduced)),
                if (_balloon.value > 0.01)
                  Positioned(
                    left: left,
                    top: top,
                    width: b.width,
                    height: b.height,
                    child: Transform.scale(
                      scale: grow,
                      alignment: Alignment(-1, ((faceY - top) / b.height * 2 - 1).clamp(-1.0, 1.0)),
                      child: CustomPaint(
                        painter: _AuthBalloonPainter(
                          line: _shown,
                          scaler: scaler,
                          tip: Offset(mw - mw * 0.08 - left, faceY - top),
                          alpha: _balloon.value,
                        ),
                      ),
                    ),
                  ),
              ]);
            },
          ),
        );
      }),
    );
  }
}

/// The welcome screen's balloon (white, hairline border, radius 14, a tail toward the mascot) with the auth
/// pages' larger words (16/22 semibold).
class _AuthBalloonPainter extends CustomPainter {
  _AuthBalloonPainter({required this.line, required this.scaler, required this.tip, required this.alpha});

  final String line;
  final TextScaler scaler;

  /// Tail tip in the painter's coordinates (beside the balloon, at the mascot).
  final Offset tip;
  final double alpha;

  static TextPainter text(String s, TextScaler scaler, double alpha) => TextPainter(
        text: TextSpan(text: s, style: AuthText.guide.copyWith(color: AppColors.text.withValues(alpha: alpha))),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        textWidthBasis: TextWidthBasis.longestLine,
      );

  @override
  void paint(Canvas canvas, Size size) {
    if (alpha <= 0.01) return;
    final r = Offset.zero & size;
    final path = GuideBalloon.outline(r, tailRight: false, tip: tip);
    canvas.drawPath(path.shift(const Offset(0, 1.5)), Paint()..color = AppColors.text.withValues(alpha: 0.035 * alpha));
    canvas.drawPath(path, Paint()..color = AppColors.surface.withValues(alpha: alpha));
    canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.border.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    final tp = text(line, scaler, alpha)..layout(maxWidth: size.width - 2 * GuideMetrics.padH + 0.5);
    tp.paint(canvas, const Offset(GuideMetrics.padH, GuideMetrics.padV));
  }

  @override
  bool shouldRepaint(_AuthBalloonPainter old) =>
      old.line != line || old.scaler != scaler || old.tip != tip || old.alpha != alpha;
}

// ------------------------------------------------------------------ segmented control
/// A row of joined segments (52 dp high, 1 dp border, radius 14). The selected one has a peach background
/// and an orange check before its label.
class AuthSegments<T> extends StatelessWidget {
  const AuthSegments({
    super.key,
    required this.values,
    required this.label,
    required this.selected,
    required this.onTap,
    this.semanticLabel,
  });

  final List<T> values;
  final String Function(T) label;
  final T? selected;
  final ValueChanged<T> onTap;

  /// What a screen reader says for a segment (its label by default).
  final String Function(T)? semanticLabel;

  static const height = 52.0;
  static const selectedColor = Color(0xFFFADFD1);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.fieldBorder),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const ColoredBox(color: AppColors.fieldBorder, child: SizedBox(width: 1)),
            Expanded(child: _segment(values[i])),
          ],
        ]),
      ),
    );
  }

  Widget _segment(T v) {
    final on = v == selected;
    return Semantics(
      button: true,
      selected: on,
      label: semanticLabel?.call(v) ?? label(v),
      excludeSemantics: true,
      child: Material(
        color: on ? selectedColor : AppColors.surface,
        child: InkWell(
          onTap: () => onTap(v),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (on) ...[
                    const AppIcon('check', color: AppColors.accent, size: 18),
                    const SizedBox(width: 6),
                  ],
                  Text(label(v), style: sans(15, FontWeight.w600, AppColors.text, 20 / 15)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ code
/// Six digit boxes for the reset code (JetBrains Mono). One text field lies over them, so typing moves
/// along by itself, backspace goes back, and a pasted or autofilled code (with spaces or dashes) fills
/// every box.
class CodeBoxes extends StatefulWidget {
  const CodeBoxes({
    super.key,
    required this.controller,
    this.focusNode,
    this.hasError = false,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
  });

  static const length = 6;

  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool hasError;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<CodeBoxes> createState() => _CodeBoxesState();
}

class _CodeBoxesState extends State<CodeBoxes> {
  FocusNode? _own;
  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
    widget.controller.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_changed);
    widget.controller.removeListener(_changed);
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.controller.text;
    final focused = _focus.hasFocus;
    return SizedBox(
      height: AuthField.height,
      child: Stack(children: [
        ExcludeSemantics(
          child: Row(children: [
            for (var i = 0; i < CodeBoxes.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: widget.hasError
                          ? AppColors.danger
                          : (focused && i == math.min(code.length, CodeBoxes.length - 1)
                              ? AppColors.accent
                              : AppColors.fieldBorder),
                      width:
                          widget.hasError ? 1.5 : (focused && i == math.min(code.length, CodeBoxes.length - 1) ? 2 : 1),
                    ),
                  ),
                  child: Center(
                    child: Text(i < code.length ? code[i] : '', style: mono(24, FontWeight.w500, AppColors.text)),
                  ),
                ),
              ),
            ],
          ]),
        ),
        Positioned.fill(
          child: Semantics(
            label: '6-digit code',
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              autofocus: widget.autofocus,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(CodeBoxes.length),
              ],
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              showCursor: false,
              // the boxes, the demo hint and Resend code scroll clear of the button above the keyboard; the
              // "Code" label and the email above it stay in view under the folded band
              scrollPadding: const EdgeInsets.fromLTRB(20, 48, 20, 150),
              // fills the boxes, so a tap on any of them lands in the field
              expands: true,
              maxLines: null,
              enableSuggestions: false,
              autocorrect: false,
              style: const TextStyle(color: Color(0x00000000), fontSize: 1),
              cursorColor: const Color(0x00000000),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isCollapsed: true,
                counterText: '',
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// "Demo code: 123456" (the digits in mono), shown with demo data only.
class DemoCodeHint extends StatelessWidget {
  const DemoCodeHint(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text.rich(TextSpan(children: [
        TextSpan(text: 'Demo code: ', style: AuthText.helper),
        TextSpan(text: code, style: mono(13, FontWeight.w500, AppColors.text, 18 / 13)),
      ])),
    );
  }
}

/// A banner under the hairline, over the form (success or error), as the rest of the app shows them.
Widget authBanner(String text, {bool error = false, Key? key}) => Padding(
    key: key, padding: const EdgeInsets.only(bottom: 16), child: error ? ErrorBanner(text) : SuccessBanner(text));
