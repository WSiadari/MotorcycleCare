import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../theme/motion.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import 'bike_art.dart';
import 'dashboard_theme.dart';

// The owner dashboard's hero: a dark band, edge to edge and behind the status bar. On the left the motorcycle
// and its odometer, the number the owner keeps up to date; on the right the image of its type standing on the
// line of the reading's date, over a soft glow; then Update odometer and History.

/// The hero: title row (Profile, Reminders), the motorcycle (model, plate and year, Switch), the odometer
/// (label, the number with tabular figures, the date of the reading) and, on the right, the image of the
/// motorcycle's type ([BikeArt]); then Update odometer and History (the odometer history).
///
/// The text column starts as wide as in the reference (the bike from [artStart] of the width) and widens when
/// the odometer, the model name or a line under it needs more; the bike takes what is left up to [artEnd],
/// never covering a word, and goes when it would be narrower than [minArtWidth] (then the glow stays alone).
/// The number counts up from [previousOdometer] when the dashboard opens, and from the number on screen when
/// a new reading arrives (not with reduced motion).
class DashboardHero extends StatefulWidget {
  const DashboardHero({
    super.key,
    required this.name,
    required this.details,
    required this.odometer,
    this.previousOdometer,
    required this.updatedAt,
    this.shot,
    this.heroTag,
    this.unread = 0,
    required this.onProfile,
    required this.onReminders,
    required this.onSwitch,
    required this.onUpdate,
    required this.onHistory,
  });

  /// Model name ("Honda Vario 160") and the line under it ("B 4521 KXR · 2023").
  final String name, details;
  final int odometer;
  final int? previousOdometer;
  final DateTime updatedAt;

  /// The image of the motorcycle's type ([BikeArt.of]), or null.
  final BikeShot? shot;

  /// The [Hero] tag of the image ([bikeHeroTag]): it flies in from the motorcycle's card in My motorcycles.
  final Object? heroTag;

  /// Unread reminders (the badge on the bell).
  final int unread;
  final VoidCallback onProfile, onReminders, onSwitch, onUpdate, onHistory;

  static const updateLabel = 'Update odometer';
  static const historyLabel = 'History';
  static const historySemantics = 'Odometer history';

  /// Where the bike starts and ends in the reference, as shares of the width.
  static const artStart = 0.53;
  static const artEnd = 0.96;

  /// Space between the text column and the bike.
  static const artGap = 8.0;

  /// The narrowest bike worth showing.
  static const minArtWidth = 120.0;

  /// The glow: its radius as a share of the band width, and its colour at the centre (white over the band:
  /// [DashColors.glow]); it fades out to the band.
  static const glowRadius = 0.6;
  static const glowCentre = Color(0x11FFFFFF);

  @override
  State<DashboardHero> createState() => DashboardHeroState();
}

class DashboardHeroState extends State<DashboardHero> with SingleTickerProviderStateMixin {
  late final AnimationController _count = AnimationController(vsync: this, duration: Motion.odometerCount, value: 1);
  late int _from = widget.previousOdometer ?? widget.odometer;
  late int _to = widget.odometer;
  bool _started = false;

  /// The band (where the glow is painted) and the text block (the glow's height).
  final _band = GlobalKey(), _block = GlobalKey();

  /// The number on screen (tests).
  @visibleForTesting
  int get shownOdometer => _shown;

  int get _shown => (_from + (_to - _from) * Motion.odometer.transform(_count.value)).round();

  @override
  void initState() {
    super.initState();
    // the layout measures the words; measure again once the fonts have loaded
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    if (mounted) setState(() {});
  }

  void _countUp() {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced || _from >= _to) {
      _from = _to;
      _count.value = 1;
    } else {
      _count.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _countUp();
    }
  }

  @override
  void didUpdateWidget(DashboardHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.odometer != _to) {
      _from = _shown;
      _to = widget.odometer;
      _countUp();
    }
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final t = DashType.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return LayoutBuilder(builder: (context, c) {
      final width = c.maxWidth;
      final g = _HeroGeometry.of(width: width, t: t, scaler: scaler, w: w);
      final artLeft = dashHeroSide + g.col + DashboardHero.artGap;
      // the glow sits behind the bike (or where it would be) and is drawn before everything else
      final glowX = g.art != null ? (artLeft + width * DashboardHero.artEnd) / 2 : width * 0.75;
      return Material(
        color: DashColors.hero,
        child: CustomPaint(
          key: _band,
          // an image with a dark backdrop of its own brings its own light (the glow would show as a darker
          // patch around it)
          painter:
              w.shot?.backdrop == true && g.art != null ? null : _GlowPainter(band: _band, block: _block, x: glowX),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              // the bell's outline ends at the side margin
              padding: EdgeInsets.fromLTRB(dashHeroSide, 4, dashHeroSide - (48 - t.gap(26)) / 2, 0),
              child: Row(children: [
                Expanded(child: Semantics(header: true, child: Text('My Motorcycle', style: t.title))),
                _HeroIcon('user', size: t.gap(26), tooltip: 'Profile & settings', onTap: w.onProfile),
                _HeroIcon('bell',
                    size: t.gap(26), tooltip: 'Reminders', badge: w.unread, style: t.badge, onTap: w.onReminders),
              ]),
            ),
            SizedBox(height: t.gap(12)),
            Stack(key: _block, clipBehavior: Clip.none, children: [
              if (g.art != null)
                Positioned(
                  left: artLeft,
                  right: width * (1 - DashboardHero.artEnd),
                  top: 0,
                  bottom: 0,
                  child: ExcludeSemantics(child: _HeroArt(shot: g.art!, reduced: reduced, heroTag: w.heroTag)),
                ),
              Padding(
                padding: const EdgeInsets.only(left: dashHeroSide),
                child: SizedBox(key: const ValueKey('dashboard-hero-text'), width: g.col, child: _text(w, t, g)),
              ),
            ]),
            // 18 and 22 dp around the buttons, part of it taken by their 48 dp targets
            SizedBox(height: t.gap(18) - _HeroActions.slop(t)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: dashHeroSide),
              child: _HeroActions(t: t, onUpdate: w.onUpdate, onHistory: w.onHistory),
            ),
            SizedBox(height: t.gap(22) - _HeroActions.slop(t)),
          ]),
        ),
      );
    });
  }

  Widget _text(DashboardHero w, DashType t, _HeroGeometry g) {
    // Switch reaches 48 dp over the lines around it; they take no taps, so it gets them
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      IgnorePointer(child: Text(w.name, style: t.model, maxLines: 2, overflow: TextOverflow.ellipsis)),
      SizedBox(height: t.gap(2)),
      IgnorePointer(child: Text(w.details, style: t.plate)),
      _SwitchButton(t: t, onTap: w.onSwitch),
      SizedBox(height: t.gap(8)),
      IgnorePointer(child: _odometer(w, t)),
      SizedBox(height: t.gap(4)),
      IgnorePointer(
          child: Text('Updated ${fmtDate(w.updatedAt)}', key: const ValueKey('dashboard-updated'), style: t.updated)),
    ]);
  }

  Widget _odometer(DashboardHero w, DashType t) {
    return Semantics(
      container: true,
      label: 'Odometer ${fmtNum(w.odometer)} kilometres',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Odometer', style: t.odometerLabel),
        const SizedBox(height: 2),
        AnimatedBuilder(
          animation: _count,
          builder: (context, _) => FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(fmtNum(_shown), key: const ValueKey('dashboard-odometer'), style: t.odometer),
                SizedBox(width: t.gap(_HeroGeometry.unitGap)),
                Text('km', style: t.unit),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

/// Width of the text column, and the image beside it if there is room.
class _HeroGeometry {
  const _HeroGeometry(this.col, this.art);

  final double col;

  /// The image shown, if any.
  final BikeShot? art;

  static const unitGap = 8.0;

  static double _width(String text, TextStyle style, TextScaler scaler) =>
      (TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: scaler)
            ..layout())
          .width;

  factory _HeroGeometry.of(
      {required double width, required DashType t, required TextScaler scaler, required DashboardHero w}) {
    final full = width - 2 * dashHeroSide;
    final lines = [
      _width(fmtNum(w.odometer), t.odometer, scaler) + t.gap(unitGap) + _width('km', t.unit, scaler),
      _width(w.details, t.plate, scaler),
      _width('Updated ${fmtDate(w.updatedAt)}', t.updated, scaler),
      _SwitchButton.width(t, scaler),
    ].fold(0.0, math.max);
    final name = _width(w.name, t.model, scaler);
    final word = w.name.split(' ').map((s) => _width(s, t.model, scaler)).fold(0.0, math.max);
    final start = width * DashboardHero.artStart - dashHeroSide - DashboardHero.artGap;
    final room = width * DashboardHero.artEnd - dashHeroSide - DashboardHero.artGap;
    if (w.shot != null) {
      // the model name on one line if the bike keeps a usable size, otherwise on two
      for (final needed in [math.max(lines, name), math.max(lines, word)]) {
        final col = math.min(full, math.max(start, needed + 1));
        if (room - col >= DashboardHero.minArtWidth) return _HeroGeometry(col, w.shot);
      }
    }
    return _HeroGeometry(full, null);
  }
}

/// The very soft glow behind the bike: white at [DashboardHero.glowCentre] fading out over
/// [DashboardHero.glowRadius] of the width, centred on the middle of the bike's box (the text block's height).
class _GlowPainter extends CustomPainter {
  _GlowPainter({required this.band, required this.block, required this.x});

  final GlobalKey band, block;
  final double x;

  @override
  void paint(Canvas canvas, Size size) {
    // read where the text block was laid out (the band repaints with anything in it, e.g. the count-up)
    final box = block.currentContext?.findRenderObject() as RenderBox?;
    final self = band.currentContext?.findRenderObject();
    if (box == null || !box.hasSize || self == null) return;
    final top = box.localToGlobal(Offset.zero, ancestor: self).dy;
    final centre = Offset(x, top + box.size.height / 2);
    final r = DashboardHero.glowRadius * size.width;
    const c = DashboardHero.glowCentre;
    // a smooth fall-off (no visible edge)
    final shader = RadialGradient(
      colors: [
        c,
        c.withValues(alpha: c.a * 0.72),
        c.withValues(alpha: c.a * 0.32),
        c.withValues(alpha: c.a * 0.08),
        c.withValues(alpha: 0)
      ],
      stops: const [0, 0.3, 0.55, 0.8, 1],
    ).createShader(Rect.fromCircle(center: centre, radius: r));
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.x != x;
}

/// The bike in its box (from the text column to [DashboardHero.artEnd], as high as the text block): as big as
/// the box allows, its right end on the box's right, the floor under its front tyre on the line of the reading's
/// date. The image fades in once loaded and cross-fades when the type changes.
class _HeroArt extends StatelessWidget {
  const _HeroArt({required this.shot, required this.reduced, this.heroTag});

  final BikeShot shot;
  final bool reduced;
  final Object? heroTag;

  /// The front tyre stands this far above the bottom of the text block (on the date's baseline, not under
  /// its descenders).
  static const groundLift = 3.0;

  /// The image under its [Hero] tag, if it has one.
  Widget _hero(Widget image) => heroTag == null ? image : Hero(tag: heroTag!, child: image);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final rw = c.maxWidth, rh = c.maxHeight - groundLift;
      final b = shot.bike;
      final h = math.min(rw / (b.width * shot.aspect), rh / b.height);
      final w = h * shot.aspect;
      final left = rw - b.right * w;
      final top = rh - b.bottom * h;
      return Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: left,
          top: top,
          width: w,
          height: h,
          child: _hero(
            AnimatedSwitcher(
              duration: reduced ? Duration.zero : Motion.short,
              child: Image.asset(
                shot.asset,
                key: ValueKey(shot.asset),
                width: w,
                height: h,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
                frameBuilder: (context, child, frame, sync) => sync
                    ? child
                    : AnimatedOpacity(
                        opacity: frame == null ? 0 : 1,
                        duration: reduced ? Duration.zero : Motion.medium,
                        curve: Motion.decelerate,
                        child: child,
                      ),
              ),
            ),
          ),
        ),
      ]);
    });
  }
}

/// An outline icon (26 dp in the reference) in a 48 dp target, with an optional count badge.
class _HeroIcon extends StatelessWidget {
  const _HeroIcon(this.icon,
      {required this.size, required this.tooltip, required this.onTap, this.badge = 0, this.style});

  final String icon, tooltip;
  final double size;
  final VoidCallback onTap;
  final int badge;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: badge > 0 ? '$tooltip, $badge unread' : tooltip,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: 24,
          highlightColor: Colors.white10,
          splashColor: Colors.white24,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Stack(clipBehavior: Clip.none, children: [
              Center(child: AppIcon(icon, color: DashColors.onHero, size: size)),
              if (badge > 0)
                // on the bell's shoulder, clear of the screen edge
                Positioned(
                  left: 24 + size * 0.05,
                  top: 24 - size * 0.5 - 6,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(color: DashColors.accent, borderRadius: BorderRadius.circular(8)),
                    alignment: Alignment.center,
                    child: Text('$badge', style: style, textScaler: TextScaler.noScaling),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// "Switch ⌄": back to the list of motorcycles. Its row is as high as the words; it takes the taps 48 dp
/// high (over the lines around it, which take none). The label lines up with the column.
class _SwitchButton extends StatelessWidget {
  const _SwitchButton({required this.t, required this.onTap});

  final DashType t;
  final VoidCallback onTap;

  static const _pad = 8.0, _gap = 4.0, _chevron = 18.0;

  /// The width the label and its chevron take in the column.
  static double width(DashType t, TextScaler scaler) =>
      (TextPainter(
              text: TextSpan(text: 'Switch', style: t.switcher), textDirection: TextDirection.ltr, textScaler: scaler)
            ..layout())
          .width +
      t.gap(_gap) +
      t.gap(_chevron);

  @override
  Widget build(BuildContext context) {
    final style = t.switcher;
    // the hit area outermost: a box around it would refuse the taps beyond its own bounds
    return _HitSlop(
      minHeight: 48,
      child: Semantics(
        button: true,
        label: 'Switch motorcycle',
        excludeSemantics: true,
        child: Transform.translate(
          offset: const Offset(-_pad, 0),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            highlightColor: Colors.white10,
            splashColor: Colors.white24,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _pad, vertical: 3),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text('Switch', style: style)),
                SizedBox(width: t.gap(_gap)),
                AppIcon('chevD', color: style.color!, size: t.gap(_chevron)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Takes the taps up to [minHeight] high around its child (half above, half below), like Material's padded
/// tap targets: a tap in the margin goes to the child's middle line. Only where its parent lays out the
/// margin too (the lines next to it) and nothing later takes the tap.
class _HitSlop extends SingleChildRenderObjectWidget {
  const _HitSlop({required this.minHeight, required super.child});

  final double minHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHitSlop(minHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderHitSlop renderObject) => renderObject.minHeight = minHeight;
}

class _RenderHitSlop extends RenderProxyBox {
  _RenderHitSlop(this.minHeight);

  double minHeight;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final extra = math.max(0.0, (minHeight - size.height) / 2);
    if (position.dx < 0 || position.dx > size.width || position.dy < -extra || position.dy > size.height + extra) {
      return false;
    }
    // a tap in the margin goes to the middle line (the bottom edge itself is outside a box)
    final inside = position.dy < 0 || position.dy >= size.height ? Offset(position.dx, size.height / 2) : position;
    if (hitTestChildren(result, position: inside)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}

/// Update odometer (filled, 44 dp in the reference) and History (a clock and the word), 28 dp apart; History
/// goes under it when the two do not fit on one line. Both take the taps 48 dp high.
class _HeroActions extends StatelessWidget {
  const _HeroActions({required this.t, required this.onUpdate, required this.onHistory});

  final DashType t;
  final VoidCallback onUpdate, onHistory;

  /// History's own side padding: its clock starts 28 dp after Update odometer.
  static const _textPad = 8.0;

  /// How far the 48 dp targets reach beyond the buttons, above and below.
  static double slop(DashType t) => math.max(0.0, (48 - t.gap(44)) / 2);

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.gap(6)));
    final update = FilledButton(
      onPressed: onUpdate,
      style: FilledButton.styleFrom(
        backgroundColor: DashColors.accent,
        foregroundColor: Colors.white,
        minimumSize: Size(0, t.gap(44)),
        padding: EdgeInsets.symmetric(horizontal: t.gap(18)),
        shape: shape,
        tapTargetSize: MaterialTapTargetSize.padded,
        textStyle: t.primaryButton,
        elevation: 0,
      ),
      child: Text(DashboardHero.updateLabel, style: t.primaryButton, maxLines: 1),
    );
    final history = Semantics(
      button: true,
      label: DashboardHero.historySemantics,
      excludeSemantics: true,
      child: TextButton(
        onPressed: onHistory,
        style: TextButton.styleFrom(
          foregroundColor: DashColors.onHero,
          minimumSize: Size(0, t.gap(44)),
          padding: const EdgeInsets.symmetric(horizontal: _textPad),
          shape: shape,
          tapTargetSize: MaterialTapTargetSize.padded,
          textStyle: t.textButton,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AppIcon('clock', color: DashColors.onHero, size: t.gap(24)),
          SizedBox(width: t.gap(10)),
          Text(DashboardHero.historyLabel, style: t.textButton, maxLines: 1),
        ]),
      ),
    );
    return Wrap(
      spacing: t.gap(28) - _textPad,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [update, history],
    );
  }
}
