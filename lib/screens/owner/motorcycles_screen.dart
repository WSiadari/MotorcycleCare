import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/motion.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import '../auth/welcome/figure_labels.dart' show mono;
import 'add_motorcycle_screen.dart';
import 'bike_art.dart';
import 'dashboard_screen.dart';
import 'dashboard_theme.dart';
import 'profile_screen.dart';

// My motorcycles: the owner's list before a dashboard, in the dashboard's family (dark band, white cards).
// The reference (.review/reference/motorcycles_mockup.html) is drawn 360 dp wide; sizes follow the width as on
// the dashboard ([DashType], with [DashType.listReferenceWidth]).

/// The reference's regular text (400 in its HTML) is drawn a step heavier in its picture, as heavy as Medium;
/// its 600 to 800 match. This screen's regular text is Medium to look the same.
const _regular = FontWeight.w500;

/// "2 motorcycles · 1 needs service", "1 motorcycle · all on track", or "Your garage is empty".
/// [needService]: motorcycles whose worst status is due soon or overdue.
String garageSummary(int motorcycles, int needService) {
  if (motorcycles == 0) return 'Your garage is empty';
  final count = motorcycles == 1 ? '1 motorcycle' : '$motorcycles motorcycles';
  if (needService == 0) return '$count · all on track';
  return '$count · $needService ${needService == 1 ? 'needs' : 'need'} service';
}

/// What the bottom line of a motorcycle's card says, from the same statuses as its dashboard.
class CardStatusLine {
  const CardStatusLine({required this.status, required this.name, this.due, this.second});

  /// Overdue or due soon: the most urgent component ([name]) and how far off it is ([due], "250 km overdue"),
  /// as first in the dashboard's Needs attention; [second] counts the others ("1 more due soon"). On track:
  /// the component due next ([name]) and [second] "at 22,000 km · 700 km to go".
  final MaintenanceStatus status;
  final String name;
  final String? due, second;

  /// The first line as read: "Gear Oil · " and the coloured [due], or "Next: Engine Oil".
  String get lead => due == null ? 'Next: $name' : '$name · ';

  /// For a screen reader: "overdue: Gear Oil 250 km overdue, 1 more due soon".
  String get spoken => [
        due == null ? 'on track: next $name, ${second!}' : '${statusWord(status)}: $name $due',
        if (due != null && second != null) second!,
      ].join(', ');
}

String statusWord(MaintenanceStatus s) => switch (s) {
      MaintenanceStatus.overdue => 'overdue',
      MaintenanceStatus.dueSoon => 'due soon',
      MaintenanceStatus.onTrack => 'on track',
    };

/// The card's status line of a motorcycle at [odometer] km with [statuses], or null when it has no components.
CardStatusLine? cardStatusLine(List<ComponentStatus> statuses, int odometer) {
  final attention = attentionRows(statuses);
  if (attention.isNotEmpty) {
    final first = attention.first;
    final rest = attention.skip(1);
    final overdue = rest.where((s) => s.status == MaintenanceStatus.overdue).length;
    final soon = rest.where((s) => s.status == MaintenanceStatus.dueSoon).length;
    final more = [
      if (overdue > 0) '$overdue more overdue',
      if (soon > 0) overdue > 0 ? '$soon due soon' : '$soon more due soon',
    ].join(' · ');
    return CardStatusLine(
      status: first.status,
      name: first.rule.componentName,
      due: dueText(first, odometer),
      second: more.isEmpty ? null : more,
    );
  }
  final next = onTrackRows(statuses).firstOrNull;
  if (next == null) return null;
  final s = next.first;
  return CardStatusLine(
    status: MaintenanceStatus.onTrack,
    name: joinNames([for (final c in next) c.rule.componentName]),
    second: 'at ${fmtKm(s.nextKm)} · ${fmtKm(s.kmLeft(odometer))} to go',
  );
}

/// The owner's motorcycles on white cards over the dark band (the photo of the type, the odometer, the plate
/// and what needs attention), then Add motorcycle; or, with none yet, an empty state that leads to it.
class MotorcyclesScreen extends StatefulWidget {
  const MotorcyclesScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
        builder: (_) => const MotorcyclesScreen(),
        settings: const RouteSettings(name: '/motorcycles'),
      );

  static const title = 'My motorcycles';
  static const addLabel = 'Add motorcycle';
  static const profileLabel = 'Profile and settings';

  /// Where the band ends under the subtitle: the first card overlaps it by [overlap] (with motorcycles).
  static const bandBelow = 64.0, overlap = 46.0, emptyBandBelow = 26.0;

  @override
  State<MotorcyclesScreen> createState() => _MotorcyclesScreenState();
}

class _MotorcyclesScreenState extends State<MotorcyclesScreen> with SingleTickerProviderStateMixin {
  /// The blocks come in once, [Motion.cardStagger] apart; after [_maxStagger] blocks they come in together.
  static const _maxStagger = 6;

  late final AnimationController _enter =
      AnimationController(vsync: this, duration: Motion.cardIn + Motion.cardStagger * (_maxStagger - 1));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        _enter.value = 1;
      } else {
        _enter.forward();
      }
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  void _open(Motorcycle m) {
    AppScope.read(context).selectMotorcycle(m.motorcycleId);
    Navigator.of(context).push(DashboardScreen.route());
  }

  void _add() => Navigator.of(context).push(AddMotorcycleScreen.route());

  void _profile() => Navigator.of(context).push(OwnerProfileScreen.route());

  Future<void> _refresh() async {
    final err = await AppScope.read(context).refresh();
    if (err != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
  }

  Widget _rise(int index, Widget child) => _Rise(enter: _enter, index: math.min(index, _maxStagger - 1), child: child);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final motos = app.myMotorcycles;
    final t = DashType.of(context, reference: DashType.listReferenceWidth);
    final insets = MediaQuery.paddingOf(context);
    final needService = motos.where((m) => app.worstStatus(m) != MaintenanceStatus.onTrack).length;
    final side = t.gap(16);

    final Widget content;
    if (motos.isEmpty) {
      content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Band(
          t: t,
          subtitle: garageSummary(0, 0),
          below: t.gap(MotorcyclesScreen.emptyBandBelow),
          onProfile: _profile,
        ),
        _rise(0, _EmptyGarage(t: t, onAdd: _add)),
        SizedBox(height: insets.bottom),
      ]);
    } else {
      content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Band(
          t: t,
          subtitle: garageSummary(motos.length, needService),
          below: t.gap(MotorcyclesScreen.bandBelow - MotorcyclesScreen.overlap),
          onProfile: _profile,
        ),
        Stack(children: [
          // the rest of the band, under the top of the first card
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: t.gap(MotorcyclesScreen.overlap),
            child: const ColoredBox(color: DashColors.hero),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: side),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, m) in motos.indexed) ...[
                _rise(
                    i,
                    MotorcycleCard(
                        key: ValueKey('motorcycle-${m.motorcycleId}'), motorcycle: m, t: t, onTap: () => _open(m))),
                SizedBox(height: t.gap(14)),
              ],
              SizedBox(height: t.gap(4)),
              _rise(motos.length, _AddButton(t: t, onTap: _add)),
            ]),
          ),
        ]),
        SizedBox(height: t.gap(26) + insets.bottom),
      ]);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // light status bar icons over the dark band, as on the dashboard
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: DashColors.page,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: DashColors.page,
        body: Column(children: [
          // the status bar keeps the band's colour while the page scrolls under it
          SizedBox(height: insets.top, width: double.infinity, child: const ColoredBox(color: DashColors.hero)),
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: RefreshIndicator(
                  color: DashColors.accent,
                  onRefresh: _refresh,
                  child: SingleChildScrollView(physics: const AlwaysScrollableScrollPhysics(), child: content),
                ),
              ),
              // the page fades out under the status bar instead of being cut at its edge
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: statusFade,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [DashColors.hero, Color(0x001D1E1C)],
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A block coming in once when the screen opens: a fade and an 8 dp rise, [Motion.cardStagger] after the one
/// before.
class _Rise extends StatelessWidget {
  const _Rise({required this.enter, required this.index, required this.child});

  final AnimationController enter;
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final total = enter.duration!.inMicroseconds;
    final start = (Motion.cardStagger * index).inMicroseconds / total;
    final end = math.min(1.0, (Motion.cardStagger * index + Motion.cardIn).inMicroseconds / total);
    final t = CurvedAnimation(parent: enter, curve: Interval(start, end, curve: Motion.decelerate));
    return AnimatedBuilder(
      animation: t,
      builder: (context, child) => Opacity(
        opacity: t.value,
        child: Transform.translate(offset: Offset(0, 8 * (1 - t.value)), child: child),
      ),
      child: child,
    );
  }
}

/// The dark band: "My motorcycles", the summary under it, and the profile button; [below] of band under the
/// summary.
class _Band extends StatelessWidget {
  const _Band({required this.t, required this.subtitle, required this.below, required this.onProfile});

  final DashType t;
  final String subtitle;
  final double below;
  final VoidCallback onProfile;

  /// Space between the status bar and the title (the reference's status bar is 15 dp taller than a phone's).
  static const top = 36.0;

  @override
  Widget build(BuildContext context) {
    // the profile button takes 48 dp: 3 dp beyond its 42 dp ring on each side
    final slop = math.max(0.0, (48 - t.gap(42)) / 2);
    return ColoredBox(
      color: DashColors.hero,
      child: Padding(
        padding: EdgeInsets.fromLTRB(dashHeroSide, t.gap(top) - slop, dashHeroSide - slop, below),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: slop),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(
                  header: true,
                  child: Text(MotorcyclesScreen.title,
                      style: t.style(28, FontWeight.w800, DashColors.onHero, spacing: -0.5)),
                ),
                SizedBox(height: t.gap(4)),
                Text(subtitle,
                    key: const ValueKey('garage-summary'), style: t.style(15, _regular, DashColors.onHero72)),
              ]),
            ),
          ),
          SizedBox(width: t.gap(12)),
          _ProfileButton(size: t.gap(42), icon: t.gap(21), onTap: onProfile),
        ]),
      ),
    );
  }
}

/// A 42 dp ring with the user icon, taking the taps 48 dp wide.
class _ProfileButton extends StatelessWidget {
  const _ProfileButton({required this.size, required this.icon, required this.onTap});

  final double size, icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final box = math.max(48.0, size);
    return Tooltip(
      message: MotorcyclesScreen.profileLabel,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: MotorcyclesScreen.profileLabel,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: box / 2,
          highlightColor: Colors.white10,
          splashColor: Colors.white24,
          child: SizedBox(
            width: box,
            height: box,
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: DashColors.onHeroRing)),
                alignment: Alignment.center,
                child: AppIcon('user', color: DashColors.onHero, size: icon),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One motorcycle: the photo panel (status pill, odometer, the photo of its type or the type written large),
/// the model name with the plate, type and year, and its status line. The whole card opens its dashboard.
class MotorcycleCard extends StatefulWidget {
  const MotorcycleCard({super.key, required this.motorcycle, required this.t, required this.onTap});

  final Motorcycle motorcycle;
  final DashType t;
  final VoidCallback onTap;

  @override
  State<MotorcycleCard> createState() => _MotorcycleCardState();
}

class _MotorcycleCardState extends State<MotorcycleCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final m = widget.motorcycle;
    final t = widget.t;
    final cat = app.catalogOf(m);
    final worst = app.worstStatus(m);
    final line = cardStatusLine(app.statusesFor(m), m.currentOdometer);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final radius = t.gap(dashCardRadius);
    final label = [
      cat.name,
      m.plateNumber,
      fmtKm(m.currentOdometer),
      line?.spoken ?? statusWord(worst),
    ].join(', ');

    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: AnimatedScale(
        scale: _pressed ? 0.98 : 1,
        duration: reduced ? Duration.zero : Motion.micro,
        curve: Motion.standard,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: DashColors.card,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: DashColors.cardBorder),
          ),
          child: Padding(
            padding: const EdgeInsets.all(1),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius - 1),
              child: Stack(children: [
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _PhotoPanel(t: t, motorcycle: m, type: cat.motorcycleType, status: worst),
                  _NameBlock(
                      t: t,
                      name: cat.name,
                      plate: m.plateNumber,
                      details: '${cat.motorcycleType.label} · ${cat.modelYear}'),
                  if (line != null) _StatusLine(t: t, line: line),
                ]),
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: widget.onTap,
                      onHighlightChanged: (v) => setState(() => _pressed = v),
                      splashColor: Colors.black12,
                      highlightColor: Colors.black.withValues(alpha: 0.03),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dark top of a card: the photo of the type on the right, bleeding off the top and right edges (166 dp
/// high), or the type written large and faint when the type has no photo (112 dp); the status pill top left
/// and the odometer bottom left. The photo shrinks rather than reach the odometer.
class _PhotoPanel extends StatefulWidget {
  const _PhotoPanel({required this.t, required this.motorcycle, required this.type, required this.status});

  final DashType t;
  final Motorcycle motorcycle;
  final MotorcycleType type;
  final MaintenanceStatus status;

  /// The photo in the reference: 182 dp high, 8 dp beyond the top and the right edges.
  static const photoHeight = 182.0, bleed = 8.0;

  /// Space kept between the odometer and the photo, and the smallest photo worth showing.
  static const photoGap = 12.0, minPhotoHeight = 100.0;

  @override
  State<_PhotoPanel> createState() => _PhotoPanelState();
}

class _PhotoPanelState extends State<_PhotoPanel> {
  @override
  void initState() {
    super.initState();
    // the odometer is measured; measure again once the fonts have loaded
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final t = w.t;
    final shot = BikeArt.of(w.type);
    final scaler = MediaQuery.textScalerOf(context);
    final km = fmtNum(w.motorcycle.currentOdometer);
    final value = TextSpan(children: [
      TextSpan(text: '$km ', style: t.style(26, FontWeight.w800, DashColors.onHero, spacing: -0.5, tabular: true)),
      TextSpan(text: 'km', style: t.style(15, FontWeight.w700, DashColors.onHero)),
    ]);
    final labelStyle = t.style(13, _regular, DashColors.onHero70);
    final height = t.gap(shot != null ? 166 : 112);

    return LayoutBuilder(builder: (context, c) {
      double width(InlineSpan span) =>
          (TextPainter(text: span, textDirection: TextDirection.ltr, textScaler: scaler)..layout()).width;
      final left = t.gap(16);
      final odometerEnd =
          left + math.max(width(value), shot != null ? width(TextSpan(text: 'Odometer', style: labelStyle)) : 0);

      Widget? photo;
      if (shot != null) {
        final bleed = t.gap(_PhotoPanel.bleed);
        final room = c.maxWidth + bleed - odometerEnd - t.gap(_PhotoPanel.photoGap);
        final pw = math.min(t.gap(_PhotoPanel.photoHeight) * shot.aspect, room);
        final ph = pw / shot.aspect;
        if (ph >= t.gap(_PhotoPanel.minPhotoHeight)) {
          photo = Positioned(
            right: -bleed,
            // the bottom stays where the full-size photo's is: a smaller one still stands on the floor
            top: height + bleed - ph,
            width: pw,
            height: ph,
            child: ExcludeSemantics(
              child: Hero(
                tag: bikeHeroTag(w.motorcycle.motorcycleId),
                child: Image.asset(
                  shot.asset,
                  key: const ValueKey('card-photo'),
                  width: pw,
                  height: ph,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          );
        }
      }

      return SizedBox(
        height: height,
        child: ColoredBox(
          color: DashColors.hero,
          child: Stack(children: [
            if (photo != null) photo,
            if (shot == null)
              Positioned(
                right: t.gap(14),
                top: t.gap(10),
                child: ExcludeSemantics(
                  // decoration (the type is written in the line under the name too): it keeps the reference's
                  // size at every text scale, so a large system text size cannot run it into the odometer
                  child: MediaQuery.withNoTextScaling(
                    child: Text(
                      w.type.label,
                      key: const ValueKey('card-type-mark'),
                      maxLines: 1,
                      softWrap: false,
                      style: t.style(40, FontWeight.w800, DashColors.typeMark, spacing: -1),
                    ),
                  ),
                ),
              ),
            Positioned(left: t.gap(14), top: t.gap(14), child: StatusPill(t: t, status: w.status)),
            Positioned(
              left: left,
              bottom: t.gap(shot != null ? 14 : 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (shot != null) Text('Odometer', style: labelStyle),
                Text.rich(value, key: const ValueKey('card-odometer'), softWrap: false),
              ]),
            ),
          ]),
        ),
      );
    });
  }
}

/// White pill with a dot: "Overdue", "Due soon" or "On track" (the motorcycle's worst status).
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.t, required this.status});

  final DashType t;
  final MaintenanceStatus status;

  static (String, Color, Color) look(MaintenanceStatus s) => switch (s) {
        MaintenanceStatus.overdue => ('Overdue', DashColors.overdueDot, DashColors.overdue),
        MaintenanceStatus.dueSoon => ('Due soon', DashColors.dueSoonBar, DashColors.dueSoon),
        MaintenanceStatus.onTrack => ('On track', DashColors.onTrackDot, DashColors.onTrack),
      };

  @override
  Widget build(BuildContext context) {
    final (label, dot, text) = look(status);
    return Container(
      key: const ValueKey('status-pill'),
      padding: EdgeInsets.fromLTRB(t.gap(9), t.gap(4), t.gap(12), t.gap(4)),
      decoration: BoxDecoration(color: DashColors.card, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: t.gap(7), height: t.gap(7), decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
        SizedBox(width: t.gap(6)),
        Text(label, style: t.style(13, FontWeight.w600, text)),
      ]),
    );
  }
}

/// The model name, then the plate chip and "Matic · 2023".
class _NameBlock extends StatelessWidget {
  const _NameBlock({required this.t, required this.name, required this.plate, required this.details});

  final DashType t;
  final String name, plate, details;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(t.gap(16), t.gap(14), t.gap(16), t.gap(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.style(19, FontWeight.w700, DashColors.ink)),
        SizedBox(height: t.gap(7)),
        Row(children: [
          PlateChip(t: t, plate: plate),
          SizedBox(width: t.gap(10)),
          Flexible(child: Text(details, style: t.style(14, _regular, DashColors.secondary))),
        ]),
      ]),
    );
  }
}

/// The plate as stored ("B 4521 KXR"), white monospace on black; it never breaks inside.
class PlateChip extends StatelessWidget {
  const PlateChip({super.key, required this.t, required this.plate});

  /// The reference's system monospace sets its lines tighter than JetBrains Mono's own 1.32: the chip is 21 dp
  /// high there.
  static const lineHeight = 1.17;

  final DashType t;
  final String plate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: t.gap(8), vertical: t.gap(2)),
      decoration: BoxDecoration(
        color: DashColors.plate,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: DashColors.plateBorder),
      ),
      child: Text(
        plate,
        key: const ValueKey('plate-chip'),
        maxLines: 1,
        softWrap: false,
        style: mono(t.size(13), FontWeight.w400, DashColors.onHero, lineHeight).copyWith(letterSpacing: 0.5),
      ),
    );
  }
}

/// The bottom line: a 3 dp bar in the status colour, what needs attention most (or what is due next) and the
/// rest, and a chevron.
class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.t, required this.line});

  final DashType t;
  final CardStatusLine line;

  @override
  Widget build(BuildContext context) {
    final (bar, dueColor) = switch (line.status) {
      MaintenanceStatus.overdue => (DashColors.overdueBar, DashColors.overdue),
      MaintenanceStatus.dueSoon => (DashColors.dueSoonBar, DashColors.dueSoon),
      MaintenanceStatus.onTrack => (DashColors.onTrackDot, DashColors.onTrack),
    };
    final first = t.style(14, _regular, DashColors.ink, height: 1.35);
    return DecoratedBox(
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: DashColors.hairline))),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: t.gap(16), vertical: t.gap(13)),
        child: Row(children: [
          Container(
            key: const ValueKey('status-bar'),
            width: 3,
            height: t.gap(30),
            decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(2)),
          ),
          SizedBox(width: t.gap(10)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(
                TextSpan(style: first, children: [
                  TextSpan(text: line.lead),
                  if (line.due != null)
                    TextSpan(
                        text: keepTogether(line.due!),
                        style: first.copyWith(color: dueColor, fontWeight: FontWeight.w600)),
                ]),
                key: const ValueKey('status-first'),
              ),
              if (line.second != null)
                Text(keepTogether(line.second!),
                    key: const ValueKey('status-second'),
                    style: t.style(13, _regular, DashColors.secondary, height: 1.35)),
            ]),
          ),
          SizedBox(width: t.gap(10)),
          AppIcon('chevR', color: DashColors.secondary, size: t.gap(18)),
        ]),
      ),
    );
  }
}

/// Add motorcycle under the cards: outlined, no fill.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.t, required this.onTap});

  final DashType t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(t.gap(12)),
      side: const BorderSide(color: DashColors.outline),
    );
    return Semantics(
      button: true,
      label: MotorcyclesScreen.addLabel,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        shape: shape,
        child: InkWell(
          key: const ValueKey('add-motorcycle'),
          onTap: onTap,
          customBorder: shape,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: math.max(48, t.gap(52))),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: t.gap(16), vertical: 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                AppIcon('plus', color: DashColors.ink, size: t.gap(20)),
                SizedBox(width: t.gap(8)),
                Flexible(child: Text(MotorcyclesScreen.addLabel, style: t.style(16, FontWeight.w600, DashColors.ink))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// No motorcycle yet: what MotorcycleCare does with one, and Add motorcycle.
class _EmptyGarage extends StatelessWidget {
  const _EmptyGarage({required this.t, required this.onAdd});

  final DashType t;
  final VoidCallback onAdd;

  static const features = [
    ('gauge', 'Service schedule per component'),
    ('bell', 'Reminders before it\'s overdue'),
    ('history', 'Full maintenance history'),
  ];

  @override
  Widget build(BuildContext context) {
    final body = t.style(14, _regular, DashColors.muted);
    return Padding(
      padding: EdgeInsets.fromLTRB(t.gap(24), t.gap(32), t.gap(24), t.gap(36)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ExcludeSemantics(
            child: Container(
              width: t.gap(60),
              height: t.gap(60),
              decoration:
                  BoxDecoration(color: DashColors.hero, borderRadius: BorderRadius.circular(t.gap(dashCardRadius))),
              alignment: Alignment.center,
              child: AppIcon('motorbike', color: DashColors.onHero, size: t.gap(30)),
            ),
          ),
        ),
        SizedBox(height: t.gap(18)),
        Semantics(
          header: true,
          child: Text('Add your first motorcycle', style: t.style(22, FontWeight.w700, DashColors.ink)),
        ),
        SizedBox(height: t.gap(8)),
        Text(
          'Enter its plate and odometer. MotorcycleCare then tracks each component and tells you when it\'s due.',
          style: t.style(15, _regular, DashColors.muted, height: 1.55),
        ),
        SizedBox(height: t.gap(16)),
        for (final (i, (icon, text)) in features.indexed) ...[
          if (i > 0) SizedBox(height: t.gap(10)),
          Row(children: [
            // the icon reaches beyond its line instead of making the row taller (rows 28 dp apart, as there)
            SizedBox(
              width: t.gap(19),
              height: t.size(14) * DashType.normal,
              child: OverflowBox(
                maxHeight: t.gap(19),
                child: ExcludeSemantics(child: AppIcon(icon, color: DashColors.accent, size: t.gap(19))),
              ),
            ),
            SizedBox(width: t.gap(10)),
            Expanded(child: Text(text, style: body)),
          ]),
        ],
        SizedBox(height: t.gap(26)),
        FilledButton(
          key: const ValueKey('add-first-motorcycle'),
          onPressed: onAdd,
          style: FilledButton.styleFrom(
            backgroundColor: DashColors.accent,
            foregroundColor: Colors.white,
            minimumSize: Size.fromHeight(math.max(48, t.gap(52))),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.gap(8))),
            elevation: 0,
          ),
          child: Text(MotorcyclesScreen.addLabel, style: t.style(16, FontWeight.w600, Colors.white)),
        ),
      ]),
    );
  }
}
