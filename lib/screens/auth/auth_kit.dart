import 'dart:async';
import 'dart:math' as math;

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

// Log in, Create account and Reset password share the welcome screen's room: the studio background, the
// logo and wordmark in the top left, Plus Jakarta Sans, the guide mascot under the header. No cards, no
// decorative gradients; 24 dp side margins on an 8 dp grid.

/// Text styles of the auth pages.
class AuthText {
  AuthText._();

  static TextStyle get title => sans(28, FontWeight.w700, AppColors.text, 34 / 28).copyWith(letterSpacing: -0.5);
  static TextStyle get subtitle => sans(15, FontWeight.w400, AppColors.muted, 22 / 15);
  static TextStyle get step => sans(13, FontWeight.w600, AppColors.muted, 18 / 13);
  static TextStyle get label => sans(13, FontWeight.w600, AppColors.text, 18 / 13);
  static TextStyle get input => sans(15, FontWeight.w500, AppColors.text, 20 / 15);
  static TextStyle get hint => sans(15, FontWeight.w400, AppColors.muted, 20 / 15);
  static TextStyle get helper => sans(12, FontWeight.w500, AppColors.muted, 16 / 12);
  static TextStyle get error => sans(12, FontWeight.w600, AppColors.danger, 16 / 12);
  static TextStyle get body => sans(14, FontWeight.w400, AppColors.muted, 20 / 14);
  static TextStyle get link => sans(14, FontWeight.w700, AppColors.accentStrong, 20 / 14);
}

/// Side margin of the auth pages.
const authSide = 24.0;

/// Logo and wordmark, as on the welcome screen, with a back arrow (48 dp) when there is somewhere to go back.
class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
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
        SvgPicture.asset('assets/brand/logo_mark.svg', width: 24, height: 24, semanticsLabel: 'MotorcycleCare logo'),
        const SizedBox(width: 8),
        Flexible(
          child: Text('MotorcycleCare',
              style: sans(15, FontWeight.w700, AppColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ]),
    );
  }
}

/// Page frame of the auth screens: header, the guide, the form, the main button and what follows it.
/// While the keyboard is up the main button stays just above it (the form scrolls underneath), so it is
/// always in view; the focused field scrolls into view by itself.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.guide,
    required this.content,
    required this.primary,
    this.footer = const [],
    this.onBack,
  });

  final Widget guide;
  final List<Widget> content;
  final Widget primary;
  final List<Widget> footer;

  /// The back arrow; null: it pops the page when there is one below.
  final VoidCallback? onBack;

  static bool keyboardOpen(BuildContext context) => MediaQuery.viewInsetsOf(context).bottom > 0;

  /// The main button, announced as a button.
  Widget get _button => Semantics(container: true, button: true, child: primary);

  @override
  Widget build(BuildContext context) {
    final keyboard = keyboardOpen(context);
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final back = onBack ?? (canPop ? () => Navigator.of(context).maybePop() : null);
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
          child: Column(children: [
            AuthHeader(onBack: back),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    authSide, 8, authSide, (keyboard ? 16 : 24) + MediaQuery.paddingOf(context).bottom),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  guide,
                  const SizedBox(height: 16),
                  ...content,
                  if (!keyboard) ...[const SizedBox(height: 24), _button],
                  ...footer,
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
    );
  }
}

/// The steps of a page (Create account, Reset password): the new step crossfades in, sliding a little from
/// the side it comes from (only the crossfade with reduced motion).
class AuthSteps extends StatefulWidget {
  const AuthSteps({super.key, required this.step, required this.child});

  final int step;
  final Widget child;

  @override
  State<AuthSteps> createState() => _AuthStepsState();
}

class _AuthStepsState extends State<AuthSteps> {
  late int _from = widget.step;

  @override
  void didUpdateWidget(AuthSteps oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.step != widget.step) _from = oldWidget.step;
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final step = widget.step;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Motion.decelerate,
      switchOutCurve: Motion.accelerate,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, if (current != null) current],
      ),
      transitionBuilder: (child, animation) {
        final fade = FadeTransition(opacity: animation, child: child);
        if (reduced) return fade;
        final k = (child.key as ValueKey<int>).value;
        // the incoming step enters from the side it comes from; the outgoing one leaves the other way
        final dx = k == step ? (step > _from ? 0.06 : -0.06) : (step > k ? -0.06 : 0.06);
        return SlideTransition(
          position: Tween(begin: Offset(dx, 0), end: Offset.zero).animate(animation),
          child: fade,
        );
      },
      child: KeyedSubtree(key: ValueKey(step), child: widget.child),
    );
  }
}

/// Small line above a title ("Step 1 of 2").
class AuthStep extends StatelessWidget {
  const AuthStep(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(text, style: AuthText.step));
}

/// Page title (28/34) and its line below (15/22, muted).
class AuthTitle extends StatelessWidget {
  const AuthTitle(this.title, this.subtitle, {super.key});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(header: true, child: Text(title, style: AuthText.title)),
      if (subtitle != null) ...[const SizedBox(height: 8), Text(subtitle!, style: AuthText.subtitle)],
    ]);
  }
}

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
          padding: EdgeInsets.only(top: 1),
          child: ExcludeSemantics(child: AppIcon('alert', color: AppColors.danger, size: 14)),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: AuthText.error)),
      ]),
    );
  }
}

/// A form field of the auth pages: the label above (13 semibold), a 52 dp white input with a 1 dp hairline
/// (2 dp accent while focused, red with an error), a muted icon on the left, and the error or a helper
/// below. [onBlur] runs when the focus leaves it.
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
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.onBlur,
  });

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
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onBlur;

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
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c, width: width),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ExcludeSemantics(child: Text(w.label, style: AuthText.label)),
      const SizedBox(height: 8),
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
          // the focused field scrolls clear of the button kept above the keyboard
          scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: AppColors.surface,
            hintText: w.hint,
            hintStyle: AuthText.hint,
            constraints: const BoxConstraints(minHeight: 52),
            contentPadding: const EdgeInsets.fromLTRB(0, 16, 16, 16),
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 16, right: 12),
              child: ExcludeSemantics(child: AppIcon(w.icon, color: AppColors.muted, size: 18)),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            suffixIcon: w.trailing,
            suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            enabledBorder: border(hasError ? AppColors.danger : AppColors.border, hasError ? 1.5 : 1),
            focusedBorder: border(hasError ? AppColors.danger : AppColors.accent, 2),
            border: border(AppColors.border, 1),
          ),
        ),
      ),
      if (hasError) AuthError(w.error!) else if (w.helper != null) w.helper!,
    ]);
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
            width: 48,
            height: 48,
            child: Center(child: AppIcon(hidden ? 'eye' : 'eyeOff', color: AppColors.muted, size: 20)),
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
      padding: const EdgeInsets.only(top: 8),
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
/// The guide mascot under the header with a short balloon to its right, as on the welcome screen. It
/// flies in from the welcome stage (or the auth page before) as a Hero. While a password field has the
/// focus its visor comes down ("I'm not looking"). The row keeps the height of the tallest balloon in
/// [lines], so the form below never moves when the sentence changes. Decorative for screen readers: what
/// it says is on the page too.
class AuthGuide extends StatefulWidget {
  const AuthGuide({
    super.key,
    required this.mood,
    required this.line,
    this.visor = false,
    this.lines = const [],
  });

  final MascotMood mood;
  final String line;
  final bool visor;

  /// Every sentence the page may show (for the row height).
  final List<String> lines;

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

  /// The sentence in the balloon now (tests).
  @visibleForTesting
  String get shownLine => _shown;

  /// How far the visor is down (tests).
  @visibleForTesting
  double get visorValue => _visor.value;

  /// Balloon opacity (tests).
  @visibleForTesting
  double get balloonValue => _balloon.value;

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

  static GuideLine _line(String s) => GuideLine([GuideRun(s)]);

  /// Balloon size for [s] at the current text scale.
  static Size _size(String s, TextScaler scaler) => GuideBalloon.measure(_line(s), scaler);

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    const mw = AuthGuide.mascotWidth;
    const mh = mw * mascotAspect;
    const faceY = mh * 0.58;
    const left = mw + 10;
    double topFor(Size s) => math.max(0.0, faceY - s.height / 2);
    var height = mh;
    for (final s in {...widget.lines, widget.line, AuthGuide.visorLine}) {
      final b = _size(s, scaler);
      height = math.max(height, topFor(b) + b.height);
    }
    final reduced = _reduced;
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: AnimatedBuilder(
          animation: Listenable.merge([_mood, _visor, _balloon, _talk, _blink]),
          builder: (context, _) {
            final b = _size(_shown, scaler);
            final top = topFor(b);
            final grow = reduced ? 1.0 : 0.92 + 0.08 * _balloon.value;
            final blink = reduced ? 0.0 : math.sin(math.pi * _blink.value);
            return Stack(clipBehavior: Clip.none, children: [
              Positioned(
                left: 0,
                top: 0,
                width: mw,
                height: mh,
                child: GuideHero(
                  enabled: !reduced,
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
              ),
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
                      painter: GuideBalloonPainter(
                        line: _line(_shown),
                        scaler: scaler,
                        tailRight: false,
                        tip: Offset(mw - mw * 0.08 - left, faceY - top),
                        alpha: _balloon.value,
                      ),
                    ),
                  ),
                ),
            ]);
          },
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
      height: 56,
      child: Stack(children: [
        ExcludeSemantics(
          child: Row(children: [
            for (var i = 0; i < CodeBoxes.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: widget.hasError
                          ? AppColors.danger
                          : (focused && i == math.min(code.length, CodeBoxes.length - 1)
                              ? AppColors.accent
                              : AppColors.border),
                      width: widget.hasError
                          ? 1.5
                          : (focused && i == math.min(code.length, CodeBoxes.length - 1) ? 2 : 1),
                    ),
                  ),
                  child: Center(
                    child: Text(i < code.length ? code[i] : '', style: mono(22, FontWeight.w500, AppColors.text)),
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
              // the boxes, the demo hint and Resend code scroll clear of the button above the keyboard
              scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 140),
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
        TextSpan(text: code, style: mono(12, FontWeight.w500, AppColors.text, 16 / 12)),
      ])),
    );
  }
}

/// A banner over the form (success or error), as the rest of the app shows them.
Widget authBanner(String text, {bool error = false}) =>
    Padding(padding: const EdgeInsets.only(bottom: 16), child: error ? ErrorBanner(text) : SuccessBanner(text));
