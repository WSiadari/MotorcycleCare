import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../theme/app_colors.dart';
import '../../theme/motion.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/common.dart';
import 'login_screen.dart';
import 'register_screen.dart';
import 'welcome/component_bar.dart';
import 'welcome/figure_camera.dart';
import 'welcome/figure_labels.dart';
import 'welcome/figure_manifest.dart';
import 'welcome/figure_stage.dart';
import 'welcome/figure_timeline.dart';
import 'welcome/focus_director.dart';
import 'welcome/inspection.dart';
import 'welcome/odometer_strip.dart';
import 'welcome/welcome_demo.dart';
import 'welcome/welcome_layout.dart';
import 'welcome/welcome_route.dart';

/// Welcome screen: a demo sport bike (3D model rendered in layers) on a studio floor. After a short intro
/// (orbit clip, odometer rolling to 12,750 km) a virtual camera tours the components by service priority
/// without end: it moves and zooms to each one, the component comes out of the bike and grows, its status
/// is shown, and it goes back. Taps on a component, its glyph or the component bar cut in; the km ruler
/// can be scrubbed at any time.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    this.bundle,
    this.enableReveal = true,
    this.pinT,
    this.pinKm,
    this.pinFocus,
  });

  /// Asset bundle of the figure (tests inject a failing one).
  final AssetBundle? bundle;

  /// Plays the pre-rendered orbit clip on the first intro.
  final bool enableReveal;

  /// Freezes the intro at 0..1 (screenshots and goldens). Debug builds also read
  /// --dart-define=WELCOME_T / WELCOME_KM / WELCOME_FOCUS.
  final double? pinT;
  final double? pinKm;

  /// Freezes the loop on a settled shot: a component key, or 'wide'.
  final String? pinFocus;

  /// Focus shots in use (tests may try other ones).
  @visibleForTesting
  static Map<String, FocusSpec> specs = focusSpecs;

  /// The intro runs once per app session; afterwards the loop starts right away.
  static bool autoplayedThisSession = false;

  /// Decoded bytes of the figure images and load time of the last welcome screen (measurements).
  static int debugDecodedBytes = 0;
  static Duration? debugAssetLoadTime;

  /// Last loop frame shown (debug builds only; tests read the current shot).
  @visibleForTesting
  static DirectorFrame? debugFrame;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

bool _licensesRegistered = false;

void _registerLicenses(AssetBundle bundle) {
  if (_licensesRegistered) return;
  _licensesRegistered = true;
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(['Motorcycle SZH2I2 Demo (3D model)'], '''
"Motorcycle SZH2I2 Demo" (https://skfb.ly/6RzN6) by ChamberSu is licensed under Creative Commons Attribution 4.0 International (CC BY 4.0), https://creativecommons.org/licenses/by/4.0/.

Modified for MotorcycleCare: low-detail variant, plate text and battery logo removed; HD parts grouped into layers; front calipers split per side; new procedural materials; studio lighting; camera orbit; exploded-view poses; rendered to layered images and a short video. See docs/ASSETS.md.''');
    for (final (pkg, file) in [
      ('Plus Jakarta Sans', 'OFL-PlusJakartaSans.txt'),
      ('JetBrains Mono', 'OFL-JetBrainsMono.txt'),
    ]) {
      try {
        yield LicenseEntryWithLineBreaks([pkg], await bundle.loadString('assets/fonts/$file'));
      } catch (_) {}
    }
  });
}

class _WelcomeScreenState extends State<WelcomeScreen> with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: Acts.inspectionStart));
  late final AnimationController _entrance =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 570));
  late final AnimationController _scrubBack = AnimationController.unbounded(vsync: this);
  late final Ticker _springTicker = createTicker(_tickSprings);

  // focus loop: a ticker while something moves, a timer while the stage stands still
  late final Ticker _loopTicker = createTicker(_tickLoop);
  FocusDirector? _director;
  DirectorFrame? _frame;
  double _clockAt = 0;
  final Stopwatch _sinceClock = Stopwatch();
  double _tickBase = 0;
  Timer? _wakeTimer;
  Timer? _thawTimer;
  Timer? _blockTimer;
  bool _backgrounded = false;
  bool _covered = false;
  bool _screenReader = false;

  FigureAssets? _assets;
  FigureManifest? _manifest;
  bool _figureFailed = false;
  bool _layersFailed = false;
  VideoPlayerController? _video;
  bool _revealing = false;
  bool _introDone = false;

  /// The intro timeline was played (not set to its end): the loop then goes straight into the inspection.
  bool _introPlaying = false;
  double? _scrubKm;
  double _scrubFrom = 0;
  final Map<String, _Spring> _lifts = {};
  Duration _lastSpringTick = Duration.zero;
  bool _loading = false;
  WelcomeLayout? _layout;
  StageGeometry? _geometry;

  /// Frames left in which the layers are painted under the opaque reveal poster, so that their textures
  /// are ready before the handoff instead of costing a frame at the handoff.
  int _prewarmFrames = 0;

  AssetBundle get _bundle => widget.bundle ?? DefaultAssetBundle.of(context);

  double? get _pinT {
    if (widget.pinT != null) return widget.pinT;
    if (!kDebugMode) return null;
    const v = String.fromEnvironment('WELCOME_T');
    return v.isEmpty ? null : double.tryParse(v);
  }

  double? get _pinKm {
    if (widget.pinKm != null) return widget.pinKm;
    if (!kDebugMode) return null;
    const v = String.fromEnvironment('WELCOME_KM');
    return v.isEmpty ? null : double.tryParse(v);
  }

  String? get _pinFocus {
    if (widget.pinFocus != null) return widget.pinFocus;
    if (!kDebugMode) return null;
    const v = String.fromEnvironment('WELCOME_FOCUS');
    return v.isEmpty ? null : v;
  }

  bool get _pinned => _pinT != null || _pinKm != null || _pinFocus != null;

  bool get _reducedMotion => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  Map<String, FocusSpec> get _specs => WelcomeScreen.specs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _intro.addListener(_onIntro);
    _intro.addStatusListener((s) {
      if (s == AnimationStatus.completed) _finishIntro(played: _introPlaying);
    });
    _scrubBack.addListener(() {
      if (_scrubKm != null && _scrubBack.isAnimating) {
        _scrubKm = _scrubFrom + (WelcomeDemo.odometerKm - _scrubFrom) * _scrubBack.value;
      }
    });
    _scrubBack.addStatusListener((s) {
      if (s == AnimationStatus.completed) setState(() => _scrubKm = null);
    });
    _entrance.forward();
    FigureText.prewarm();
    // text is measured for the layout: measure again once the bundled fonts are registered
    PaintingBinding.instance.systemFonts.addListener(_onFonts);
  }

  void _onFonts() {
    if (!mounted) return;
    setState(() => _relayout(MediaQuery.of(context)));
  }

  void _relayout(MediaQueryData mq) {
    final l = WelcomeLayout.of(mq);
    final changed = l.hero != _layout?.hero || l.size != _layout?.size;
    _layout = l;
    final m = _manifest;
    if (!changed || m == null) return;
    _geometry = _geometryFor(l, m);
    final d = _director;
    if (d != null) d.rig = _rigFor(_geometry!, m);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _registerLicenses(_bundle);
    _relayout(MediaQuery.of(context));
    if (!_loading) {
      _loading = true;
      _load();
    }
    // a route covering the welcome screen mutes its tickers: the clip and the loop stop with them
    final covered = !TickerMode.valuesOf(context).enabled;
    if (covered != _covered) {
      _covered = covered;
      if (covered) {
        _video?.pause();
        _pauseLoop();
      } else {
        _resumeLoop();
      }
    }
    _director?.reducedMotion = _reducedMotion;
    // a screen reader turns the automatic advance off (after a short debounce); taps still focus
    final reader = MediaQuery.maybeAccessibleNavigationOf(context) ?? false;
    if (reader != _screenReader) {
      _screenReader = reader;
      _blockTimer?.cancel();
      _blockTimer = Timer(reader ? Motion.loopBlockDebounce : Duration.zero, () {
        if (!mounted || _screenReader != reader) return;
        final d = _director;
        if (d == null || !d.started) return;
        d.autoAdvance = !reader;
        d.start(_clock);
        _kickLoop();
      });
    }
  }

  // ------------------------------------------------------------------ loading and intro
  StageGeometry _geometryFor(WelcomeLayout l, FigureManifest m) => StageGeometry.of(
        Size(l.size.width, l.hero),
        top: l.topInset + WelcomeLayout.wordmarkHeight,
        frameAspect: m.aspect,
        bikeWidthFraction: m.bikeWidthFraction,
        bike: m.assembledBounds,
      );

  Future<void> _load() async {
    final config = createLocalImageConfiguration(context);
    try {
      _manifest = await FigureAssetLoader.manifest(_bundle);
    } catch (_) {
      if (mounted) setState(() => _figureFailed = true);
      return;
    }
    if (!mounted) return;
    _geometry = _geometryFor(_layout!, _manifest!);
    // the poster (first frame of the reveal) is on screen while the layers decode
    Future<bool>? videoReady;
    if (_willReveal) {
      setState(() => _revealing = true);
      videoReady = _initVideo(_manifest!);
    } else {
      setState(() {});
    }
    final watch = Stopwatch()..start();
    try {
      final assets = await FigureAssetLoader.load(_bundle, config);
      WelcomeScreen.debugDecodedBytes = assets.decodedBytes;
      WelcomeScreen.debugAssetLoadTime = watch.elapsed;
      if (!mounted) {
        assets.dispose();
        return;
      }
      _assets = assets;
      _prewarmFrames = 2;
    } catch (_) {
      _layersFailed = true;
    }
    if (!mounted) return;
    setState(() {});
    _start(videoReady == null ? false : await videoReady);
  }

  bool get _willReveal =>
      !_pinned &&
      !_reducedMotion &&
      !WelcomeScreen.autoplayedThisSession &&
      widget.enableReveal &&
      _manifest?.video != null;

  Future<bool> _initVideo(FigureManifest m) async {
    final c = VideoPlayerController.asset('$welcomeAssetDir/${m.video}');
    _video = c;
    try {
      await c.initialize().timeout(const Duration(seconds: 3));
      await c.setVolume(0);
      return true;
    } catch (_) {
      return false;
    }
  }

  void _start(bool videoReady) {
    if (!mounted) return;
    if (_pinned) {
      _intro.value = (_pinT ?? 1).clamp(0.0, 1.0);
      if (_pinKm != null) _scrubKm = _pinKm;
      _introDone = _intro.value >= 1;
      _resetSprings();
      if (_pinFocus != null) {
        _director = _newDirector();
        _frame = _director?.settledFrame(_pinFocus == 'wide' ? null : _pinFocus);
        _introDone = true;
      }
      setState(() {});
      return;
    }
    if (_reducedMotion || _layersFailed || WelcomeScreen.autoplayedThisSession) {
      setState(() => _revealing = false);
      _intro.value = 1;
      _finishIntro();
      return;
    }
    WelcomeScreen.autoplayedThisSession = true;
    _introPlaying = true;
    if (_revealing && videoReady && _video != null) {
      _video!.play();
      _intro.forward(from: 0);
    } else {
      // no clip on this device: the intro starts at the kilometres act
      setState(() => _revealing = false);
      _intro.forward(from: Acts.kmStart / Acts.inspectionStart);
    }
  }

  void _onIntro() {
    final t = _intro.value * Acts.inspectionStart;
    if (_revealing && t > Acts.revealEnd + 200) {
      _revealing = false;
      _video?.pause();
    }
  }

  /// End of the intro timeline. [played]: the kilometres act ran, so the loop goes straight into the
  /// inspection (reveal, kilometres, inspection); otherwise it starts at the wide shot.
  void _finishIntro({bool played = false}) {
    if (_introDone) return;
    _introDone = true;
    _revealing = false;
    _video?.pause();
    _resetSprings();
    if (!mounted) return;
    setState(() {});
    // the loop's clock and timers start with the next frame
    SchedulerBinding.instance.addPostFrameCallback((_) => _startLoop(atInspection: played));
  }

  // ------------------------------------------------------------------ focus loop
  CameraRig _rigFor(StageGeometry g, FigureManifest m) => CameraRig.of(g, m, _specs);

  FocusDirector? _newDirector() {
    final g = _geometry, m = _manifest;
    if (g == null || m == null || _layersFailed) return null;
    return FocusDirector(rig: _rigFor(g, m), reducedMotion: _reducedMotion, autoAdvance: !_screenReader);
  }

  double get _clock => _clockAt + _sinceClock.elapsedMicroseconds / 1000;

  void _setClock(double t) {
    _clockAt = t;
    _sinceClock
      ..reset()
      ..start();
  }

  void _startLoop({bool atInspection = false}) {
    if (!mounted || _pinned) return;
    _director ??= _newDirector();
    final d = _director;
    if (d == null) return;
    _setClock(0);
    d.start(0, atInspection: atInspection);
    _frame = d.sample(0);
    if (!_backgrounded && !_covered) _kickLoop();
  }

  /// Samples the loop now and runs the ticker if the stage moves, or sleeps until it changes.
  void _kickLoop() {
    final d = _director;
    if (d == null || !mounted || _backgrounded || _covered) return;
    _wakeTimer?.cancel();
    final now = _clock;
    final f = d.sample(now);
    setState(() => _frame = f);
    assert(() {
      WelcomeScreen.debugFrame = f;
      return true;
    }());
    if (f.moving) {
      if (!_loopTicker.isActive) {
        _tickBase = now;
        _loopTicker.start();
      }
    } else {
      if (_loopTicker.isActive) _loopTicker.stop();
      _sleepUntilChange(now);
    }
  }

  void _sleepUntilChange(double now) {
    final next = _director?.nextChange(now);
    if (next == null) return;
    _wakeTimer = Timer(Duration(microseconds: ((next - now) * 1000).ceil().clamp(0, 1 << 40)), () {
      if (!mounted) return;
      _setClock(next);
      _kickLoop();
    });
  }

  void _tickLoop(Duration elapsed) {
    final d = _director;
    if (d == null) return;
    final now = _tickBase + elapsed.inMicroseconds / 1000;
    _setClock(now);
    final f = d.sample(now);
    setState(() => _frame = f);
    assert(() {
      WelcomeScreen.debugFrame = f;
      return true;
    }());
    if (!f.moving) {
      _loopTicker.stop();
      _sleepUntilChange(now);
    }
  }

  void _pauseLoop() {
    _wakeTimer?.cancel();
    _thawTimer?.cancel();
    if (_loopTicker.isActive) _loopTicker.stop();
    _director?.freeze(_clock);
  }

  void _resumeLoop() {
    if (_backgrounded || _covered) return;
    final d = _director;
    if (d == null || !d.started) return;
    d.advance(_clock);
    _kickLoop();
  }

  // ------------------------------------------------------------------ lift springs (scrub at the wide shot)
  void _resetSprings() {
    final km = (_scrubKm ?? (_intro.value * Acts.inspectionStart >= Acts.kmEnd ? WelcomeDemo.odometerKm : 0)).round();
    for (final e in FigureTimeline.targetLifts(km).entries) {
      _lifts[e.key] = _Spring(e.value);
    }
  }

  Map<String, double>? get _liftOverrides =>
      _introDone && _lifts.isNotEmpty ? {for (final e in _lifts.entries) e.key: e.value.x} : null;

  void _retarget() {
    final km = (_scrubKm ?? WelcomeDemo.odometerKm.toDouble()).round();
    for (final e in FigureTimeline.targetLifts(km).entries) {
      final s = _lifts.putIfAbsent(e.key, () => _Spring(e.value));
      if (_reducedMotion) {
        s
          ..x = e.value
          ..v = 0
          ..target = e.value;
      } else {
        s.target = e.value;
      }
    }
    if (!_springTicker.isActive && !_reducedMotion) {
      _lastSpringTick = Duration.zero;
      _springTicker.start();
    }
  }

  void _tickSprings(Duration elapsed) {
    final dt = _lastSpringTick == Duration.zero ? 1 / 60 : (elapsed - _lastSpringTick).inMicroseconds / 1e6;
    _lastSpringTick = elapsed;
    var moving = false;
    for (final s in _lifts.values) {
      moving |= s.step(math.min(dt, 1 / 30));
    }
    if (!moving && !_scrubBack.isAnimating) _springTicker.stop();
    setState(() {});
  }

  // ------------------------------------------------------------------ interactions
  void _finishIntroNow() {
    if (_introDone) return;
    _intro.stop();
    _intro.value = 1;
    _finishIntro();
  }

  void _tapComponent(String key) {
    _finishIntroNow();
    final d = _director;
    if (d == null) return;
    _thawTimer?.cancel();
    d.tap(key, _clock);
    _kickLoop();
  }

  void _tapEmpty() {
    final d = _director;
    if (!_introDone || d == null) return;
    _thawTimer?.cancel();
    d.tapEmpty(_clock);
    _kickLoop();
  }

  /// Focus at the moment of a scrub: the strip and the label follow the scrubbed km, the stage stays.
  String? get _focus => _frame?.focus;

  void _scrubStart() {
    _finishIntroNow();
    _thawTimer?.cancel();
    _scrubBack.stop();
    _scrubKm ??= WelcomeDemo.odometerKm.toDouble();
    // the loop stops; during the inspection the bike first goes back together (300 ms)
    _director?.freeze(_clock, animate: true);
    _kickLoop();
  }

  void _scrubUpdate(double deltaKm) {
    final from = _scrubKm ?? WelcomeDemo.odometerKm.toDouble();
    final to = (from + deltaKm).clamp(0.0, WelcomeDemo.maxKm.toDouble());
    for (final c in WelcomeDemo.components) {
      final due = WelcomeDemo.statusAt(c, to.round()).nextKm;
      if ((from < due && to >= due) || (from >= due && to < due)) haptic(hapticSelection);
    }
    setState(() => _scrubKm = to);
    if (_focus == null) _retarget();
  }

  void _scrubEnd() {
    final from = _scrubKm;
    if (from == null) return;
    _scrubFrom = from;
    if (_reducedMotion) {
      setState(() => _scrubKm = null);
      _retarget();
    } else {
      const spring = SpringDescription(mass: 1, stiffness: 110, damping: 21);
      _scrubBack.value = 0;
      _scrubBack.animateWith(SpringSimulation(spring, 0, 1, 0)).whenComplete(_retarget);
      _retarget();
    }
    // the loop goes on 6 s after the release, where it stopped
    _thawTimer?.cancel();
    _thawTimer = Timer(Motion.loopResumeIdle, () {
      if (!mounted || _backgrounded || _covered) return;
      _director?.thaw(_clock);
      _kickLoop();
    });
  }

  void _open(Widget page) {
    haptic(hapticLight);
    Navigator.of(context).push(WelcomeRoute(builder: (_) => page));
  }

  // ------------------------------------------------------------------ lifecycle
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 'inactive' also fires for brief focus changes (system overlays); only a real pause stops things
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _backgrounded = true;
      _intro.stop();
      _video?.pause();
      _pauseLoop();
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      if (!_introDone && _manifest != null) {
        _intro.value = 1;
        _finishIntro();
      } else {
        _resumeLoop();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PaintingBinding.instance.systemFonts.removeListener(_onFonts);
    _wakeTimer?.cancel();
    _thawTimer?.cancel();
    _blockTimer?.cancel();
    _springTicker.dispose();
    _loopTicker.dispose();
    for (final c in [_intro, _entrance, _scrubBack]) {
      c.dispose();
    }
    _video?.dispose();
    _assets?.dispose();
    super.dispose();
  }

  bool _consumePrewarm() {
    if (_prewarmFrames <= 0) return false;
    _prewarmFrames--;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _prewarmFrames > 0) setState(() {});
    });
    return true;
  }

  // ------------------------------------------------------------------ build
  Widget _entry(int i, Widget child) {
    final a = CurvedAnimation(
      parent: _entrance,
      curve: Interval(i * 50 / 570, (i * 50 + 320) / 570, curve: Motion.decelerate),
    );
    return AnimatedBuilder(
      animation: a,
      child: child,
      builder: (context, child) => Opacity(
        opacity: a.value,
        child: Transform.translate(offset: Offset(0, 8 * (1 - a.value)), child: child),
      ),
    );
  }

  /// Status bar and wordmark row, kept clear of the zoomed stage.
  double get _wordmarkBand => (_layout?.topInset ?? 0) + 44;

  /// Km of the data shown (scrub, or the odometer of the intro / today).
  double _dataKm(FigureState st) => _scrubKm ?? st.km;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final layout = _layout ?? WelcomeLayout.of(mq);
    final page = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      SizedBox(height: layout.hero, child: WelcomeExitTransition(child: _hero(layout))),
      if (!_figureFailed)
        _entry(1, SizedBox(height: layout.bar, child: AnimatedBuilder(animation: _intro, builder: (_, __) => _bar()))),
      if (!_figureFailed)
        _entry(
            2,
            SizedBox(
              height: layout.strip,
              child: AnimatedBuilder(animation: Listenable.merge([_intro, _scrubBack]), builder: (_, __) => _strip()),
            )),
      _entry(
          3,
          Padding(
            padding: const EdgeInsets.fromLTRB(WelcomeLayout.side, 12, WelcomeLayout.side, 0),
            child: Semantics(header: true, child: Text(WelcomeCopy.headline, style: WelcomeCopy.headlineStyle)),
          )),
      _entry(
          4,
          Padding(
            padding: const EdgeInsets.fromLTRB(WelcomeLayout.side, 6, WelcomeLayout.side, 12),
            child: Text(WelcomeCopy.body, style: WelcomeCopy.bodyStyle),
          )),
      if (!layout.scrolls) const Spacer(),
      _entry(5, _cta(mq)),
    ]);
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
        body: layout.scrolls ? SingleChildScrollView(child: page) : SizedBox(height: mq.size.height, child: page),
      ),
    );
  }

  /// Stage state for the current intro time or loop frame.
  FigureState _stageState() {
    final man = _manifest!;
    final f = _frame;
    final t = (_intro.value * Acts.inspectionStart).round();
    if (f == null || !_introDone) {
      return FigureTimeline.at(t, man, scrubKm: _scrubKm, liftOverrides: _liftOverrides);
    }
    final key = f.popKey;
    final spec = key == null ? null : _specs[key];
    final panelOpen = (f.pop * 1.6).clamp(0.0, 1.0);
    final inFocus = f.focus != null;
    // panels: the inspection's, or the ones a focus shot opens for its component
    final panels = <String, double>{...f.panels};
    for (final e in (spec?.panels ?? const <String, double>{}).entries) {
      panels[e.key] = math.max(panels[e.key] ?? 0, e.value * panelOpen);
    }
    // lifts: today's (or the scrubbed ones at the wide shot), carried toward the inspection lifts
    var lifts = inFocus ? null : _liftOverrides;
    if (f.parts > 0) {
      final base = lifts ?? FigureTimeline.targetLifts(WelcomeDemo.odometerKm);
      lifts = {
        for (final c in WelcomeDemo.components)
          c.anchor: (base[c.anchor] ?? 0) +
              ((Inspection.parts[c.anchor] ?? base[c.anchor] ?? 0) - (base[c.anchor] ?? 0)) * f.parts,
      };
    }
    return FigureTimeline.at(
      Acts.total,
      man,
      // during a focus the stage keeps today's lifts; only the focused component's data follows a scrub
      scrubKm: inFocus ? null : _scrubKm,
      liftOverrides: lifts,
      panels: panels,
      glow: f.parts,
      veil: 0.15 * f.dim,
      lit: key == 'spark_plug' ? f.pop : 0,
      hidden: key != null && f.pop > 0 ? popLayers[key]!.toSet() : const {},
    );
  }

  PopOut? _popOut(FigureState st, DirectorFrame f, StageGeometry g) {
    final key = f.popKey;
    if (key == null || f.pop <= 0) return null;
    final layers = popLayers[key]!;
    final spec = _specs[key]!;
    final present = spec.present;
    if (layers.isEmpty || present == null) return null;
    final man = _manifest!;
    Rect? r;
    for (final id in layers) {
      final l = man.layer(id);
      final b = st.layerDestRect(l, l.isolated, g.box);
      r = r == null ? b : r.expandToInclude(b);
    }
    final centre = r!.center;
    // path on screen: leaves along the mounting axis, then bends to the presentation place
    final e = man.layer(layers.first).exploded.offset;
    final dir = Offset(e.dx * g.box.width, e.dy * g.box.height);
    final axis = dir.distance == 0 ? const Offset(0, -1) : dir / dir.distance;
    final cam = f.camera;
    final rest = g.wideToScreen(centre, cam);
    final ctrl = rest + axis * spec.popTravel;
    final target = g.inRoom(present);
    final t = f.pop;
    final onPath = rest * ((1 - t) * (1 - t)) + ctrl * (2 * (1 - t) * t) + target * (t * t);
    final screenOffset = onPath - rest + Offset(0, -f.float);
    return PopOut(centre: centre, offset: screenOffset / cam.zoom, scale: spec.popScale, amount: t);
  }

  Widget _hero(WelcomeLayout layout) {
    final man = _manifest;
    final g = _geometry;
    return ClipRect(
      child: Stack(fit: StackFit.expand, children: [
        if (man != null && g != null && !_figureFailed)
          AnimatedBuilder(
            animation: Listenable.merge([_intro, _scrubBack]),
            builder: (context, _) => _stage(man, g),
          ),
        Positioned(
          left: WelcomeLayout.side,
          top: layout.topInset + 8,
          height: 40,
          child: _entry(0, const _Wordmark()),
        ),
      ]),
    );
  }

  Widget _stage(FigureManifest man, StageGeometry g) {
    final st = _stageState();
    final f = _frame ?? DirectorFrame(shot: Shot.overview, camera: g.wide);
    final cam = _introDone ? f.camera : g.wide;
    final pop = _introDone ? _popOut(st, f, g) : null;
    final km = _dataKm(st).round();
    final t = st.tMs;
    final videoOpacity = _revealing ? 1 - ((t - (Acts.revealEnd - 150)) / 150).clamp(0.0, 1.0) : 0.0;
    final reveal = _revealing && videoOpacity > 0;
    final videoRect = man.revealSize == null
        ? g.box
        : Rect.fromLTWH(
            g.box.left, g.box.top, g.box.width, g.box.width * man.revealSize!.height / man.revealSize!.width);

    // screen positions of the anchors: layer transform, then the pop-out, then the camera
    Offset anchorOnScreen(String key) {
      var p = st.anchorWide(man.anchors[key]!, g.box);
      if (pop != null && f.popKey == key) p = pop.map(p);
      return g.wideToScreen(p, cam);
    }

    final inFocus = _introDone && f.focus != null;
    final glyphs = <String, (Offset, double)>{
      for (final c in WelcomeDemo.components)
        c.anchor: (
          anchorOnScreen(c.anchor),
          // at the wide shot every status shows; in focus only the focused one stays
          st.glyph(c.anchor) * (c.anchor == f.labelKey ? 1 : 1 - (_introDone ? f.dim : 0)),
        ),
    };
    final labelKey = _introDone ? f.labelKey : null;
    final spec = labelKey == null ? null : _specs[labelKey];
    final labelPoint =
        spec == null || labelKey == null ? null : _labelPoint(spec, WelcomeDemo.byAnchor(labelKey), km, g);
    final label = labelKey == null ? 0.0 : f.label;
    final layers = pop == null ? const <FigureLayer>[] : [for (final id in popLayers[f.popKey]!) man.layer(id)];

    return Stack(fit: StackFit.expand, children: [
      // stage: one camera transform over the layers and the component that came out
      Semantics(
        label: figureSummary(km),
        image: true,
        child: Transform(
          transform: g.matrix(cam),
          child: Stack(fit: StackFit.expand, children: [
            RepaintBoundary(
              child: _assets != null && (!(reveal && videoOpacity >= 1) || _consumePrewarm())
                  ? CustomPaint(
                      painter: FigurePainter(assets: _assets!, state: st, box: g.box, warmUp: reveal),
                      size: Size.infinite)
                  : _layersFailed
                      ? Stack(children: [
                          FallbackFigure(
                              image: AssetImage('$welcomeAssetDir/${man.fallback}', bundle: _bundle), box: g.box)
                        ])
                      : const SizedBox.expand(),
            ),
            if (pop != null && _assets != null)
              RepaintBoundary(
                child: CustomPaint(
                  painter: PopPainter(assets: _assets!, state: st, box: g.box, layers: layers, pop: pop),
                  size: Size.infinite,
                ),
              ),
          ]),
        ),
      ),
      if (_revealing)
        RevealVideo(
          controller: _video,
          poster: man.poster == null ? null : AssetImage('$welcomeAssetDir/${man.poster}', bundle: _bundle),
          rect: videoRect,
          opacity: videoOpacity,
        ),
      // in focus the zoomed stage dissolves into the studio colour under the wordmark and above the bar
      if (_introDone && f.dim > 0)
        IgnorePointer(
          child: CustomPaint(painter: _HeroFadePainter(band: _wordmarkBand, strength: f.dim)),
        ),
      // reduced motion: shots change through the studio colour
      if (_introDone && f.cut > 0) ColoredBox(color: studioColor.withValues(alpha: f.cut.clamp(0.0, 1.0))),
      // status glyphs and the focused label's leader
      IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: FigureMarksPainter(
              glyphs: glyphs,
              km: km,
              leader: labelKey == null || labelPoint == null ? null : (glyphs[labelKey]!.$1, labelPoint),
              leaderOpacity: label,
            ),
          ),
        ),
      ),
      if (labelKey != null && labelPoint != null && label > 0.01)
        _label(WelcomeDemo.byAnchor(labelKey), km, labelPoint, spec!.labelOnLeft && !spec.labelInBand, label),
      // taps: a glyph, the component that came out or its label focuses it; elsewhere back to the wide shot
      GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: (d) => _onStageTap(d.localPosition, glyphs, pop, layers, st, g, cam, labelPoint, inFocus),
      ),
    ]);
  }

  /// Outer end of the leader: from the spec, or (band labels) just left of a label right-aligned in the
  /// wordmark row.
  Offset _labelPoint(FocusSpec spec, DemoComponent c, int km, StageGeometry g) {
    if (!spec.labelInBand) return g.inRoom(spec.label);
    final size = FocusLabel.measure(c, km, MediaQuery.textScalerOf(context));
    return Offset(g.hero.width - WelcomeLayout.side - size.width - 8, (_layout?.topInset ?? 0) + 28);
  }

  Widget _label(DemoComponent c, int km, Offset point, bool onLeft, double opacity) {
    final scaler = MediaQuery.textScalerOf(context);
    final size = FocusLabel.measure(c, km, scaler);
    final lineH = scaler.scale(17) * 22 / 17;
    final slide = 6 * (1 - opacity);
    return Positioned(
      left: onLeft ? point.dx - 8 - size.width : point.dx + 8,
      top: point.dy - lineH / 2 + slide,
      child: IgnorePointer(
        child: FocusLabel(component: c, km: km, opacity: opacity, alignRight: onLeft),
      ),
    );
  }

  void _onStageTap(Offset p, Map<String, (Offset, double)> glyphs, PopOut? pop, List<FigureLayer> layers,
      FigureState st, StageGeometry g, FigureCamera cam, Offset? labelPoint, bool inFocus) {
    // the component that came out
    if (pop != null && layers.isNotEmpty && _frame?.popKey != null) {
      for (final l in layers) {
        final r = g.wideRectToScreen(pop.mapRect(st.layerDestRect(l, l.isolated, g.box)), cam);
        if (r.inflate(8).contains(p)) return _tapComponent(_frame!.popKey!);
      }
    }
    // nearest visible glyph within 24 dp (48 dp target)
    String? best;
    var bestD = 24.0;
    for (final e in glyphs.entries) {
      if (e.value.$2 < 0.3) continue;
      final d = (e.value.$1 - p).distance;
      if (d < bestD) {
        bestD = d;
        best = e.key;
      }
    }
    if (best != null) return _tapComponent(best);
    // the label
    if (labelPoint != null && inFocus && (p - labelPoint).distance < 80) return _tapComponent(_frame!.labelKey!);
    if (inFocus) _tapEmpty();
  }

  Widget _bar() {
    final st = _manifest == null ? null : _stageState();
    final km = (st == null ? WelcomeDemo.odometerKm.toDouble() : _dataKm(st)).round();
    return ComponentBar(active: _introDone ? _frame?.focus : null, km: km, onTap: _tapComponent);
  }

  Widget _strip() {
    final st = _manifest == null ? null : _stageState();
    final km = st == null ? WelcomeDemo.odometerKm.toDouble() : _dataKm(st);
    final f = _frame;
    return OdometerStrip(
      km: km,
      focus: _introDone ? f?.focus : null,
      bar: f == null ? 0 : Motion.decelerate.transform(f.label.clamp(0.0, 1.0)),
      reveal: st?.rulerReveal ?? 1,
      onScrubStart: _scrubStart,
      onScrubUpdate: _scrubUpdate,
      onScrubEnd: _scrubEnd,
    );
  }

  Widget _cta(MediaQueryData mq) {
    return Padding(
      padding: EdgeInsets.fromLTRB(WelcomeLayout.side, 0, WelcomeLayout.side, 4 + mq.padding.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _PressScale(child: AppButton('Get started', height: 52, onPressed: () => _open(const RegisterScreen()))),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Flexible(
            child: Text('Already have an account?',
                style: sans(14, FontWeight.w400, AppColors.muted, 20 / 14),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
          TextButton(
            onPressed: () => _open(const LoginScreen()),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              foregroundColor: AppColors.accentStrong,
              textStyle: sans(14, FontWeight.w700, AppColors.accentStrong),
            ),
            child: const Text('Log in'),
          ),
        ]),
        Semantics(
          button: true,
          label: 'Credits and licences. ${WelcomeCopy.credit}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showLicensePage(context: context, applicationName: 'MotorcycleCare'),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Center(
                child: ExcludeSemantics(
                  child: Text(WelcomeCopy.credit, textAlign: TextAlign.center, style: WelcomeCopy.creditStyle),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Studio-coloured fades at the top (under the status bar and the wordmark) and the bottom of the hero.
class _HeroFadePainter extends CustomPainter {
  _HeroFadePainter({required this.band, required this.strength});

  /// Height of the band kept clear for the status bar and the wordmark.
  final double band;
  final double strength;

  static const fade = 28.0;

  @override
  void paint(Canvas canvas, Size size) {
    final a = strength.clamp(0.0, 1.0);
    if (a <= 0.01) return;
    final solid = studioColor.withValues(alpha: a);
    final clear = studioColor.withValues(alpha: 0);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, band), Paint()..color = solid);
    final t = Rect.fromLTWH(0, band, size.width, fade);
    canvas.drawRect(t, Paint()..shader = ui.Gradient.linear(t.topLeft, t.bottomLeft, [solid, clear]));
    final b = Rect.fromLTWH(0, size.height - fade, size.width, fade);
    canvas.drawRect(b, Paint()..shader = ui.Gradient.linear(b.topLeft, b.bottomLeft, [clear, solid]));
  }

  @override
  bool shouldRepaint(_HeroFadePainter old) => old.strength != strength || old.band != band;
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const AppIcon('bike', color: AppColors.text, size: 20),
      const SizedBox(width: 8),
      Text('MotorcycleCare', style: sans(15, FontWeight.w700, AppColors.text)),
    ]);
  }
}

/// Scales its child to 0.97 while pressed (UI spring), like a physical button.
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child});

  final Widget child;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController.unbounded(vsync: this, value: 1);

  void _to(double v) => _c.animateWith(SpringSimulation(Motion.uiSpring, _c.value, v, _c.velocity));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _to(0.97),
        onPointerUp: (_) => _to(1),
        onPointerCancel: (_) => _to(1),
        child: ScaleTransition(scale: _c, child: widget.child),
      );
}

/// Critically damped spring toward a target (component lifts while scrubbing).
class _Spring {
  _Spring(this.x) : target = x;

  double x;
  double v = 0;
  double target;

  /// Advances by [dt] seconds; returns true while moving.
  bool step(double dt) {
    const k = 140.0, c = 23.0;
    final a = -k * (x - target) - c * v;
    v += a * dt;
    x += v * dt;
    if ((x - target).abs() < 0.001 && v.abs() < 0.01) {
      x = target;
      v = 0;
      return false;
    }
    return true;
  }
}
