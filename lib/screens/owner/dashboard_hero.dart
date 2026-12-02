import 'dart:math' as math;
import 'dart:ui' as ui show FontFeature;

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/motion.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import '../auth/welcome/figure_labels.dart' show sans, studioColor;
import 'bike_art.dart';

// The owner dashboard's hero, in the same family as the auth pages' hero band: the studio background, an
// ink title, a render of the bike over a flat peach disc cut by the right edge of the screen, and a hairline
// under it. On the left the motorcycle and its odometer, the number the owner keeps up to date.

/// Text styles of the owner dashboard.
class DashText {
  DashText._();

  static const _tabular = [ui.FontFeature.tabularFigures()];

  static TextStyle get title => sans(28, FontWeight.w800, AppColors.text, 34 / 28).copyWith(letterSpacing: -0.5);
  static TextStyle get model => sans(24, FontWeight.w700, AppColors.text, 30 / 24).copyWith(letterSpacing: -0.3);
  static TextStyle get details => sans(15, FontWeight.w400, AppColors.muted, 20 / 15);
  static TextStyle get small => sans(14, FontWeight.w400, AppColors.muted, 18 / 14);
  static TextStyle get odometer =>
      sans(48, FontWeight.w800, AppColors.text, 52 / 48).copyWith(letterSpacing: -1, fontFeatures: _tabular);
  static TextStyle get unit => sans(24, FontWeight.w700, AppColors.text, 30 / 24);
  static TextStyle get link => sans(15, FontWeight.w600, AppColors.accentStrong, 20 / 15);
  static TextStyle get primaryButton => sans(15, FontWeight.w600, Colors.white, 20 / 15);
  static TextStyle get secondaryButton => sans(15, FontWeight.w600, AppColors.text, 20 / 15);
  static TextStyle get badge => sans(11, FontWeight.w700, Colors.white, 14 / 11);
  static TextStyle get chip =>
      sans(13, FontWeight.w700, Colors.white, 16 / 13).copyWith(fontFeatures: _tabular);
  static TextStyle get cardTitle => sans(16, FontWeight.w600, AppColors.text, 20 / 16);
  static TextStyle get body => sans(14, FontWeight.w400, AppColors.muted, 20 / 14);
  static TextStyle get count => sans(28, FontWeight.w800, AppColors.text, 32 / 28).copyWith(fontFeatures: _tabular);
  static TextStyle get section => sans(17, FontWeight.w700, AppColors.text, 22 / 17);
  static TextStyle get group => sans(15, FontWeight.w600, AppColors.text, 20 / 15);
  static TextStyle get groupCount =>
      sans(15, FontWeight.w600, AppColors.muted, 20 / 15).copyWith(fontFeatures: _tabular);
  static TextStyle get rowName => sans(16, FontWeight.w600, AppColors.text, 22 / 16);
  static TextStyle get rowNameCalm => sans(16, FontWeight.w500, AppColors.text, 22 / 16);
  static TextStyle get rowStatus =>
      sans(14, FontWeight.w600, AppColors.text, 20 / 14).copyWith(fontFeatures: _tabular);
  static TextStyle get rowDetail =>
      sans(14, FontWeight.w400, AppColors.muted, 20 / 14).copyWith(fontFeatures: _tabular);
}

/// Side margin of the dashboard.
const dashSide = 24.0;

/// The hero: title row (Profile, Reminders), the motorcycle (model, plate and year, Switch), the odometer
/// (label, the number in 48/52 extra bold with tabular figures, the date of the reading) and, on the right,
/// the render of the motorcycle's type ([BikeArt]); then Update odometer and Odometer history.
///
/// The text column takes at least half of the screen, more when the odometer or a word of the model name
/// needs it; the image gets the rest, so it never covers the words, and goes when less than [minArtWidth] is
/// left. A type without an image keeps the disc alone at the screen edge and the column widens. The number
/// counts up from [previousOdometer] when the dashboard opens, and from the number on screen when a new
/// reading arrives (not with reduced motion).
class DashboardHero extends StatefulWidget {
  const DashboardHero({
    super.key,
    required this.name,
    required this.details,
    required this.odometer,
    this.previousOdometer,
    required this.updatedAt,
    this.art,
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
  final String? art;

  /// Unread reminders (the badge on the bell).
  final int unread;
  final VoidCallback onProfile, onReminders, onSwitch, onUpdate, onHistory;

  static const updateLabel = 'Update odometer';
  static const historyLabel = 'Odometer history';

  /// Share of the width the text column takes at least (with the left margin).
  static const textShare = 0.5;

  /// Space between the text column and the image.
  static const artGap = 8.0;

  /// The narrowest piece of the bike worth showing.
  static const minArtWidth = 96.0;

  /// Without an image: the disc alone at the screen edge, more than half of it in view so it reads as a
  /// circle (about the size of the disc behind a bike).
  static const discOnlyVisible = 104.0;
  static const discOnlyDiameter = 180.0;

  @override
  State<DashboardHero> createState() => DashboardHeroState();
}

class DashboardHeroState extends State<DashboardHero> with SingleTickerProviderStateMixin {
  late final AnimationController _count = AnimationController(vsync: this, duration: Motion.odometerCount, value: 1);
  late int _from = widget.previousOdometer ?? widget.odometer;
  late int _to = widget.odometer;
  bool _started = false;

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
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(builder: (context, c) {
      final g = _HeroGeometry.of(width: c.maxWidth, scaler: scaler, name: w.name, odometer: fmtNum(w.odometer), art: w.art);
      return Material(
        color: studioColor,
        child: ClipRect(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(dashSide, 4, 12, 0),
              child: Row(children: [
                Expanded(child: Semantics(header: true, child: Text('My Motorcycle', style: DashText.title))),
                _HeroIcon('user', tooltip: 'Profile & settings', onTap: w.onProfile),
                _HeroIcon('bell', tooltip: 'Reminders', badge: w.unread, onTap: w.onReminders),
              ]),
            ),
            const SizedBox(height: 4),
            Stack(clipBehavior: Clip.none, children: [
              if (g.art != null || g.disc)
                Positioned(
                  left: dashSide + g.col + DashboardHero.artGap,
                  top: 0,
                  bottom: 0,
                  right: 0,
                  child: ExcludeSemantics(child: _HeroArt(art: g.art)),
                ),
              Padding(
                padding: const EdgeInsets.only(left: dashSide),
                child: SizedBox(key: const ValueKey('dashboard-hero-text'), width: g.col, child: _block(w)),
              ),
            ]),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: dashSide),
              child: _HeroActions(onUpdate: w.onUpdate, onHistory: w.onHistory),
            ),
            const SizedBox(height: 12),
            const SizedBox(height: 1, child: ColoredBox(color: AppColors.border)),
          ]),
        ),
      );
    });
  }

  Widget _block(DashboardHero w) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(w.name, style: DashText.model, maxLines: 2, overflow: TextOverflow.ellipsis),
      const SizedBox(height: 4),
      Text(w.details, style: DashText.details),
      _SwitchButton(onTap: w.onSwitch),
      const SizedBox(height: 2),
      Semantics(
        container: true,
        label: 'Odometer ${fmtNum(w.odometer)} kilometres',
        excludeSemantics: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Odometer', style: DashText.small),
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
                  Text(fmtNum(_shown), key: const ValueKey('dashboard-odometer'), style: DashText.odometer),
                  const SizedBox(width: 6),
                  Text('km', style: DashText.unit),
                ],
              ),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 2),
      Text('Updated ${fmtDate(w.updatedAt)}', style: DashText.small),
    ]);
  }
}

/// Width of the text column, and what sits on its right.
class _HeroGeometry {
  const _HeroGeometry(this.col, this.art, this.disc);

  final double col;

  /// The image shown, if any.
  final String? art;

  /// The disc alone, without an image.
  final bool disc;

  static double _width(String text, TextStyle style, TextScaler scaler) =>
      (TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: scaler)
            ..layout())
          .width;

  factory _HeroGeometry.of(
      {required double width, required TextScaler scaler, required String name, required String odometer, String? art}) {
    final full = width - 2 * dashSide;
    final number = _width(odometer, DashText.odometer, scaler) + 6 + _width('km', DashText.unit, scaler);
    final word = name.split(' ').map((w) => _width(w, DashText.model, scaler)).fold(0.0, math.max);
    final needed = math.max(number, word) + 1;
    if (art != null) {
      final col = math.min(full, math.max(width * DashboardHero.textShare - dashSide, needed));
      final room = width - dashSide - col - DashboardHero.artGap;
      if (room >= DashboardHero.minArtWidth) return _HeroGeometry(col, art, false);
    }
    // the disc alone keeps 12 dp clear of the column
    final col = width - dashSide - DashboardHero.discOnlyVisible - 12;
    if (needed <= col) return _HeroGeometry(col, null, true);
    return _HeroGeometry(full, null, false);
  }
}

/// The right of the hero (a box from the text column to the screen edge, as high as the column): the bike
/// standing on the column's last line, as big as the box allows, over the disc; or the disc alone.
class _HeroArt extends StatelessWidget {
  const _HeroArt({required this.art});

  final String? art;

  static const _disc = DecoratedBox(decoration: BoxDecoration(color: AppColors.heroDisc, shape: BoxShape.circle));

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final rw = c.maxWidth, rh = c.maxHeight;
      final art = this.art;
      if (art == null) {
        final d = math.min(DashboardHero.discOnlyDiameter, rh);
        return Stack(clipBehavior: Clip.none, children: [
          Positioned(left: rw - DashboardHero.discOnlyVisible, top: (rh - d) / 2, width: d, height: d, child: _disc),
        ]);
      }
      // as wide as the box (its visible part), or less so the disc stays under the title row
      final discTop = BikeArt.discCentre.dy - BikeArt.discDiameter / 2;
      final h = math.min(rw / BikeArt.visibleShare / BikeArt.aspect, (rh + 8) / (BikeArt.groundLine - discTop));
      final w = h * BikeArt.aspect;
      final left = rw - w * BikeArt.visibleShare;
      final top = rh - h * BikeArt.groundLine;
      final d = h * BikeArt.discDiameter;
      // the disc keeps 12 dp clear of the text column (the box starts 8 dp after it)
      final cx = math.max(left + w * BikeArt.discCentre.dx, 4 + d / 2);
      final cy = top + h * BikeArt.discCentre.dy;
      return Stack(clipBehavior: Clip.none, children: [
        Positioned(left: cx - d / 2, top: cy - d / 2, width: d, height: d, child: _disc),
        Positioned(
          left: left,
          top: top,
          width: w,
          height: h,
          child: Image.asset(
            art,
            width: w,
            height: h,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            excludeFromSemantics: true,
          ),
        ),
      ]);
    });
  }
}

/// A 24 dp icon in a 48 dp target, with an optional count badge.
class _HeroIcon extends StatelessWidget {
  const _HeroIcon(this.icon, {required this.tooltip, required this.onTap, this.badge = 0});

  final String icon, tooltip;
  final VoidCallback onTap;
  final int badge;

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
          child: SizedBox(
            width: 48,
            height: 48,
            child: Stack(clipBehavior: Clip.none, children: [
              Center(child: AppIcon(icon, color: AppColors.text, size: 24)),
              if (badge > 0)
                Positioned(
                  left: 25,
                  top: 6,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: AppColors.danger,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: studioColor, width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: Text('$badge', style: DashText.badge, textScaler: TextScaler.noScaling),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// "Switch ⌄": back to the list of motorcycles. 48 dp high; the label lines up with the column.
class _SwitchButton extends StatelessWidget {
  const _SwitchButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Switch motorcycle',
      excludeSemantics: true,
      child: Transform.translate(
        offset: const Offset(-8, 0),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Switch', style: DashText.link),
                const SizedBox(width: 4),
                const AppIcon('chevD', color: AppColors.accentStrong, size: 18),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Update odometer (the main button) and Odometer history (a text button with a clock), side by side when both
/// labels fit, otherwise one above the other.
class _HeroActions extends StatelessWidget {
  const _HeroActions({required this.onUpdate, required this.onHistory});

  final VoidCallback onUpdate, onHistory;

  static const _pad = 10.0, _gap = 12.0, _icon = 20.0, _iconGap = 8.0;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    double width(String s, TextStyle style) =>
        (TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, textScaler: scaler)
              ..layout())
            .width;
    final update = _ActionButton(DashboardHero.updateLabel, primary: true, onTap: onUpdate);
    final history = _ActionButton(DashboardHero.historyLabel, icon: 'history', onTap: onHistory);
    return LayoutBuilder(builder: (context, c) {
      final a = width(DashboardHero.updateLabel, DashText.primaryButton) + 2 * _pad;
      final b = _icon + _iconGap + width(DashboardHero.historyLabel, DashText.secondaryButton) + 2 * _pad;
      final room = c.maxWidth - _gap;
      if (a + b > room) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [update, const SizedBox(height: 4), history]);
      }
      final (wa, wb) = math.max(a, b) <= room / 2 ? (room / 2, room / 2) : (a + (room - a - b) / 2, b + (room - a - b) / 2);
      return Row(children: [
        SizedBox(width: wa, child: update),
        const SizedBox(width: _gap),
        SizedBox(width: wb, child: history),
      ]);
    });
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton(this.label, {required this.onTap, this.icon, this.primary = false});

  final String label;
  final String? icon;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: SizedBox(
        height: 48,
        child: Material(
          color: primary ? AppColors.accentStrong : Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (icon != null) ...[
                      // the label says it all; an icon inside a button would make it read as an image
                      ExcludeSemantics(child: AppIcon(icon!, color: AppColors.text, size: _HeroActions._icon)),
                      const SizedBox(width: _HeroActions._iconGap),
                    ],
                    Text(label, style: primary ? DashText.primaryButton : DashText.secondaryButton, maxLines: 1),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
