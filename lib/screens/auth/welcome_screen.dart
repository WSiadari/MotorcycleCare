import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:video_player/video_player.dart';

import '../../theme/app_colors.dart';
import '../../theme/motion.dart';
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
import 'welcome/guide.dart';
import 'welcome/guide_layer.dart';
import 'welcome/mascot.dart';
import 'welcome/odometer_strip.dart';
import 'welcome/stage_composer.dart';
import 'welcome/welcome_demo.dart';
import 'welcome/welcome_layout.dart';
import 'welcome/welcome_route.dart';

/// Welcome screen: a demo sport bike (3D model rendered in layers) on a studio floor. After a short intro
/// (orbit clip, odometer rolling to 12,750 km) a virtual camera tours the components by service priority
/// without end: it moves and zooms to each one, the component comes out of the bike and grows, and the
/// guide mascot, which follows the camera from corner to corner, says in its balloon why that part needs
/// a service or not yet, by its km. Taps on a component, its glyph or the component bar cut in; the km
/// ruler can be scrubbed at any time.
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
  double? _scrubKm;

  /// The guide mascot (null until loaded, or when it cannot be).
  MascotAssets? _mascot;

  /// Spots of the guide per topic and balloon size, and the last one used per topic (kept while it works,
  /// so the guide does not jump when its sentence changes).
  final Map<Object, GuidePlacement> _spots = {};
  final Map<GuideTopic, GuidePlacement> _lastSpot = {};

  /// Km the guide speaks of: the demo odometer, or the scrubbed km (at most every 150 ms).
  int _guideKm = WelcomeDemo.odometerKm;
  Timer? _guideTimer;
  double _scrubFrom = 0;
  final Map<String, _Spring> _lifts = {};
  Duration _lastSpringTick = Duration.zero;
  bool _loading = false;
  WelcomeLayout? _layout;
  StageGeometry? _geometry;
  StageComposer? _composer;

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
      if (s == AnimationStatus.completed) _finishIntro();
    });
    _scrubBack.addListener(() {
      if (_scrubKm != null && _scrubBack.isAnimating) {
        _scrubKm = _scrubFrom + (WelcomeDemo.odometerKm - _scrubFrom) * _scrubBack.value;
        _followKm();
      }
    });
    _scrubBack.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        setState(() => _scrubKm = null);
        _followKm();
      }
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
    _spots.clear();
    _lastSpot.clear();
    _geometry = _geometryFor(l, m);
    _composer = StageComposer(manifest: m, geometry: _geometry!, specs: _specs);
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
        lane: l.lane,
        side: WelcomeLayout.side,
        frameAspect: m.aspect,
        bike: m.standing,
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
    _composer = StageComposer(manifest: _manifest!, geometry: _geometry!, specs: _specs);
    // the poster (first frame of the reveal) is on screen while the layers decode
    Future<bool>? videoReady;
    if (_willReveal) {
      setState(() => _revealing = true);
      videoReady = _initVideo(_manifest!);
    } else {
      setState(() {});
    }
    final watch = Stopwatch()..start();
    // the guide loads alongside; without it the page works as before
    final mascot = MascotAssets.load(_bundle, config).then<MascotAssets?>((a) => a, onError: (_) => null);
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
    final guide = await mascot;
    if (!mounted) {
      guide?.dispose();
      return;
    }
    _mascot = guide;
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

  /// End of the intro timeline: the loop starts at the wide shot, where the guide greets, then the
  /// inspection follows.
  void _finishIntro() {
    if (_introDone) return;
    _introDone = true;
    _revealing = false;
    _video?.pause();
    _resetSprings();
    if (!mounted) return;
    setState(() {});
    // the loop's clock and timers start with the next frame
    SchedulerBinding.instance.addPostFrameCallback((_) => _startLoop());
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

  void _startLoop() {
    if (!mounted || _pinned) return;
    _director ??= _newDirector();
    final d = _director;
    if (d == null) return;
    _setClock(0);
    d.start(0);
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
    _followKm();
    if (_focus == null) _retarget();
  }

  /// The guide's sentence and face follow the scrubbed km at most every 150 ms, and settle 150 ms after
  /// the last change (back on the demo km once the ruler is released).
  void _followKm() {
    if ((_scrubKm ?? WelcomeDemo.odometerKm).round() == _guideKm) return;
    if (_guideTimer?.isActive ?? false) return;
    _guideTimer = Timer(Motion.guideScrubDebounce, () {
      if (!mounted) return;
      final km = (_scrubKm ?? WelcomeDemo.odometerKm).round();
      if (km != _guideKm) setState(() => _guideKm = km);
      _followKm();
    });
  }

  /// A tap on the guide: it says its sentence again (the layer makes it talk and jump); the loop goes on.
  void _tapGuide() => haptic(hapticLight);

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
    _guideTimer?.cancel();
    _springTicker.dispose();
    _loopTicker.dispose();
    for (final c in [_intro, _entrance, _scrubBack]) {
      c.dispose();
    }
    _video?.dispose();
    _assets?.dispose();
    _mascot?.dispose();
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
    return _composer!.stage(f, scrubKm: _scrubKm, liftOverrides: _liftOverrides);
  }


  Widget _hero(WelcomeLayout layout) {
    final man = _manifest;
    final g = _geometry;
    return Stack(fit: StackFit.expand, children: [
      // the stage stays below the header: the zoomed bike never runs under the wordmark
      if (man != null && g != null && !_figureFailed)
        ClipRect(
          clipper: _RectClipper(g.room),
          child: AnimatedBuilder(
            animation: Listenable.merge([_intro, _scrubBack]),
            builder: (context, _) => _stage(man, g),
          ),
        ),
      Positioned(
        left: WelcomeLayout.side,
        top: layout.topInset + 8,
        height: 40,
        child: _entry(0, const _Wordmark()),
      ),
    ]);
  }

  /// Spot of the guide for [topic] with its current sentence (cached per balloon size).
  GuidePlacement _spotFor(GuideTopic topic, StageGeometry g, FigureManifest man, TextScaler scaler) {
    final line = Guide.line(topic, _guideKm);
    final balloons = line == null ? const <Size>[] : GuideBalloon.sizes(line, scaler);
    final key = (topic, line?.text, scaler);
    final cached = _spots[key];
    if (cached != null) return _lastSpot[topic] = cached;
    final d = _director ?? _newDirector()!;
    final spot =
        _composer!.guideSpot(topic, d, balloons: balloons, side: WelcomeLayout.side, keep: _lastSpot[topic]);
    if (_spots.length > 64) _spots.clear();
    return _spots[key] = _lastSpot[topic] = spot;
  }

  /// Where the guide stands on [spot]: at its topic's place, or along its walk between two places.
  Offset _guideAt(GuideSpot spot, StageGeometry g, FigureManifest man, TextScaler scaler) {
    final a = _spotFor(spot.from, g, man, scaler).mascot.topLeft;
    if (spot.settled) return _spotFor(spot.to, g, man, scaler).mascot.topLeft;
    return guidePath(a, _spotFor(spot.to, g, man, scaler).mascot.topLeft, spot.t);
  }

  Widget _stage(FigureManifest man, StageGeometry g) {
    final st = _stageState();
    final f = _frame ?? DirectorFrame(shot: Shot.overview, camera: g.wide);
    final cam = _introDone ? f.camera : g.wide;
    final pop = _introDone ? _composer!.popOut(st, f) : null;
    final km = _dataKm(st).round();
    final t = st.tMs;
    final scaler = MediaQuery.textScalerOf(context);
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

    final focus = _introDone ? f.focus : null;
    final glyphs = <String, (Offset, double)>{
      for (final c in WelcomeDemo.components)
        c.anchor: (
          anchorOnScreen(c.anchor),
          // at the wide shot every status shows; in focus only the focused one stays
          st.glyph(c.anchor) * (c.anchor == f.labelKey ? 1 : 1 - (_introDone ? f.dim : 0)),
        ),
    };
    final layers = pop == null ? const <FigureLayer>[] : [for (final id in popLayers[f.popKey]!) man.layer(id)];

    // the guide: hops in once the reveal clip has handed over to the layers
    final mascot = _mascot;
    final guideOn = mascot != null && _assets != null && (!_revealing || t >= Acts.revealEnd);
    Widget? guide;
    var leader = const <Offset>[];
    var leaderOpacity = 0.0;
    GuideLine? spoken;
    if (guideOn) {
      final topic = _introDone ? f.guide : GuideTopic.wide;
      final start = _introDone ? f.guideStart : const GuideSpot(GuideTopic.wide);
      final move = _introDone ? f.guideMove : 1.0;
      final target = _spotFor(topic, g, man, scaler);
      final from = _guideAt(start, g, man, scaler);
      final at = guidePath(from, target.mascot.topLeft, move);
      final body = at & target.mascot.size;
      final bt = _introDone ? f.balloonTopic : null;
      final spot = bt == null ? null : _spotFor(bt, g, man, scaler);
      final line = bt == null ? null : Guide.line(bt, _guideKm);
      spoken = line;
      final b = spot?.balloon;
      final part = bt?.part;
      if (spot != null && b != null && part != null && f.balloon > 0.01) {
        final grown = _reducedMotion
            ? b
            : GuideBalloon.grown(b, f.balloonGrow, balloonLeft: spot.balloonLeft, faceY: spot.face.dy);
        leader = routeLeader(glyphs[part]!.$1, grown);
        leaderOpacity = f.balloon;
      }
      final look = topic.part == null ? 0.0 : (glyphs[topic.part]!.$1.dx - body.center.dx).sign;
      guide = GuideLayer(
        assets: mascot,
        mascot: body,
        mood: Guide.mood(topic, _guideKm),
        look: look,
        line: line,
        balloonRect: b,
        balloonLeft: spot?.balloonLeft ?? true,
        balloon: f.balloon,
        balloonGrow: f.balloonGrow,
        settled: !_introDone || f.guideSettled,
        reducedMotion: _reducedMotion,
        onTap: _tapGuide,
      );
    }

    return Stack(fit: StackFit.expand, children: [
      // stage: one camera transform over the layers and the component that came out; in focus the
      // figure reads out what the guide says
      Semantics(
        label: focus != null && spoken != null ? spoken.text : figureSummary(km),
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
      // status glyphs and the leader from the glyph in focus to the guide's balloon
      IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: FigureMarksPainter(glyphs: glyphs, km: km, leader: leader, leaderOpacity: leaderOpacity),
          ),
        ),
      ),
      // taps: a glyph or the component that came out focuses it; elsewhere back to the wide shot
      GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: (d) => _onStageTap(d.localPosition, glyphs, pop, layers, st, g, cam, focus != null),
      ),
      if (guide != null) ExcludeSemantics(child: guide),
      // reduced motion: shots change through the studio colour
      if (_introDone && f.cut > 0) ColoredBox(color: studioColor.withValues(alpha: f.cut.clamp(0.0, 1.0))),
    ]);
  }

  void _onStageTap(Offset p, Map<String, (Offset, double)> glyphs, PopOut? pop, List<FigureLayer> layers,
      FigureState st, StageGeometry g, FigureCamera cam, bool inFocus) {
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
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final line in WelcomeCopy.creditLines)
                      Text(line, textAlign: TextAlign.center, style: WelcomeCopy.creditStyle),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Clips to a fixed rectangle (the stage room below the header).
class _RectClipper extends CustomClipper<Rect> {
  const _RectClipper(this.rect);

  final Rect rect;

  @override
  Rect getClip(Size size) => rect;

  @override
  bool shouldReclip(_RectClipper old) => old.rect != rect;
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SvgPicture.asset('assets/brand/logo_mark.svg', width: 24, height: 24, semanticsLabel: 'MotorcycleCare logo'),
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
