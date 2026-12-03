import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/motion.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import 'bike_art.dart';
import 'component_detail_screen.dart';
import 'component_status_screen.dart';
import 'dashboard_hero.dart';
import 'dashboard_theme.dart';
import 'history_screen.dart';
import 'odometer_history_screen.dart';
import 'profile_screen.dart';
import 'sheets.dart';
import 'update_odometer_screen.dart';

/// "Was due at 8,200 km" / "Next at 8,700 km or 28 Dec 2026"
String scheduleLine(ComponentStatus s) => s.status == MaintenanceStatus.overdue
    ? 'Was due at ${fmtKm(s.nextKm)}'
    : 'Next at ${fmtKm(s.nextKm)} or ${fmtDate(s.nextDate)}';

/// Whether the status comes from the months alone: the km alone would give a milder one. Otherwise the km is
/// what the owner watches (it is on the odometer).
bool _byTime(ComponentStatus s) => MaintenanceStatus.fromPercent(s.kmPercent) != s.status;

/// Share of the interval used, km or months, whichever is higher.
double _used(ComponentStatus s) => math.max(s.kmPercent, s.timePercent);

/// The line under a component that needs attention: "Due at 8,200 km", "Due on 3 Nov 2026" (overdue by
/// time), "8,700 km or 28 Dec 2026" (due soon).
String dueLine(ComponentStatus s) => s.status == MaintenanceStatus.overdue
    ? (_byTime(s) ? 'Due on ${fmtDate(s.nextDate)}' : 'Due at ${fmtKm(s.nextKm)}')
    : '${fmtKm(s.nextKm)} or ${fmtDate(s.nextDate)}';

/// How far off a component is, in km, or in days when the status comes from the months alone:
/// "250 km overdue", "250 km left", "12 days overdue", "Due today".
String dueText(ComponentStatus s, int odometer) {
  String days(int n) => n == 1 ? '1 day' : '$n days';
  if (_byTime(s)) {
    final d = dateOnly(s.nextDate).difference(today()).inDays;
    return d == 0 ? 'Due today' : (d < 0 ? '${days(-d)} overdue' : '${days(d)} left');
  }
  final left = s.kmLeft(odometer);
  return left == 0 ? 'Due now' : (left < 0 ? '${fmtKm(-left)} overdue' : '${fmtKm(left)} left');
}

/// [text] with no line break inside a distance ("8,200 km") or a date ("28 Dec 2026"): with large text a line
/// breaks between them.
String keepTogether(String text) => text
    .replaceAllMapped(RegExp(r'(\d) (km)\b'), (m) => '${m[1]}\u00A0${m[2]}')
    .replaceAllMapped(RegExp(r'\b(\d{1,2}) ([A-Z][a-z]{2}) (\d{4})\b'), (m) => '${m[1]}\u00A0${m[2]}\u00A0${m[3]}');

/// "Air Filter & Spark Plug", "Brake Pads, CVT Belt & Gear Oil".
String joinNames(List<String> names) =>
    names.length < 2 ? names.join() : '${names.sublist(0, names.length - 1).join(', ')} & ${names.last}';

/// The components that need attention, one row each: overdue first (the most overdue first), then due soon
/// (the nearest first).
List<ComponentStatus> attentionRows(List<ComponentStatus> statuses) {
  List<ComponentStatus> withStatus(MaintenanceStatus st) =>
      statuses.where((s) => s.status == st).toList()..sort((a, b) => _used(b).compareTo(_used(a)));
  return [...withStatus(MaintenanceStatus.overdue), ...withStatus(MaintenanceStatus.dueSoon)];
}

/// The components on track, the soonest due first; those due at the same km and on the same date share a row
/// (in the order of the rules).
List<List<ComponentStatus>> onTrackRows(List<ComponentStatus> statuses) {
  final onTrack = statuses.indexed.where((e) => e.$2.status == MaintenanceStatus.onTrack).toList()
    ..sort((a, b) {
      final byKm = a.$2.nextKm.compareTo(b.$2.nextKm);
      if (byKm != 0) return byKm;
      final byDate = dateOnly(a.$2.nextDate).compareTo(dateOnly(b.$2.nextDate));
      return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
    });
  final rows = <List<ComponentStatus>>[];
  for (final (_, s) in onTrack) {
    final last = rows.isEmpty ? null : rows.last.first;
    if (last != null && last.nextKm == s.nextKm && dateOnly(last.nextDate) == dateOnly(s.nextDate)) {
      rows.last.add(s);
    } else {
      rows.add([s]);
    }
  }
  return rows;
}

/// The Component status card's line: "1 overdue", "2 due soon" or "All on track", and its colour.
(String, Color) statusSummary(List<ComponentStatus> statuses) {
  final overdue = statuses.where((s) => s.status == MaintenanceStatus.overdue).length;
  final soon = statuses.where((s) => s.status == MaintenanceStatus.dueSoon).length;
  if (overdue > 0) return ('$overdue overdue', DashColors.overdue);
  if (soon > 0) return ('$soon due soon', DashColors.dueSoon);
  return ('All on track', DashColors.onTrack);
}

/// Dashboard of the selected motorcycle: the dark hero (odometer, Update odometer, History), Component status
/// and Maintenance history, then the service schedule: what needs attention, one row per component, then what is
/// on track, components due together on one row. Everything comes from [AppState] and is rebuilt when it
/// changes.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
        builder: (_) => const DashboardScreen(),
        settings: const RouteSettings(name: '/dashboard'),
      );

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

/// How far the page fades out under the status bar when it scrolls.
const statusFade = 8.0;

class _DashboardScreenState extends State<DashboardScreen> with SingleTickerProviderStateMixin {
  /// Blocks under the hero that come in one after the other: the two cards, the banner, the schedule.
  static const _blocks = 3;

  late final AnimationController _enter =
      AnimationController(vsync: this, duration: Motion.cardIn + Motion.cardStagger * (_blocks - 1));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (reduced) {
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

  Future<void> _refresh() async {
    final err = await AppScope.read(context).refresh();
    if (err != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
  }

  void _push(Route<void> route) => Navigator.of(context).push(route);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final moto = app.selected;
    if (moto == null) return const Scaffold(body: SizedBox.shrink());
    final cat = app.catalogOf(moto);
    final statuses = app.statusesFor(moto);
    final attention = attentionRows(statuses);
    final onTrack = onTrackRows(statuses);
    final today = app.servicedToday(moto);
    final servicedToday = [
      for (final s in statuses)
        if (s.status == MaintenanceStatus.onTrack && today.contains(s.rule.componentKey)) s.rule.componentName,
    ];
    final records = app.recordsFor(moto).length;
    final previous = app.readingsFor(moto).where((r) => r.valueKm < moto.currentOdometer).firstOrNull?.valueKm;
    final (summary, summaryColor) = statusSummary(statuses);
    final insets = MediaQuery.paddingOf(context);
    final t = DashType.of(context);
    var i = 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // light status bar icons over the dark hero (other screens keep their own style)
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: DashColors.page,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: DashColors.page,
        body: Column(children: [
          // the status bar keeps the hero's colour while the page scrolls under it
          SizedBox(height: insets.top, width: double.infinity, child: const ColoredBox(color: DashColors.hero)),
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: RefreshIndicator(
                  color: DashColors.accent,
                  onRefresh: _refresh,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      DashboardHero(
                        name: cat.name,
                        details: '${moto.plateNumber} · ${cat.modelYear}',
                        odometer: moto.currentOdometer,
                        previousOdometer: previous,
                        updatedAt: moto.odometerUpdatedAt,
                        shot: BikeArt.of(cat.motorcycleType),
                        heroTag: bikeHeroTag(moto.motorcycleId),
                        unread: app.unreadReminders(moto),
                        onProfile: () => _push(OwnerProfileScreen.route()),
                        onReminders: () => showReminders(context),
                        onSwitch: () => Navigator.of(context).maybePop(),
                        onUpdate: () => _push(UpdateOdometerScreen.route()),
                        onHistory: () => _push(OdometerHistoryScreen.route()),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                            t.gap(dashPageSide), t.gap(dashGap), t.gap(dashPageSide), 24 + insets.bottom),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          _Rise(
                            enter: _enter,
                            index: i++,
                            child: _SummaryPair(
                              t: t,
                              first: _SummaryCard(
                                key: const ValueKey('card-status'),
                                t: t,
                                icon: 'speedo',
                                title: 'Component status',
                                count: statuses.length,
                                unit: statuses.length == 1 ? 'part' : 'parts',
                                status: summary,
                                statusColor: summaryColor,
                                onTap: () => _push(ComponentStatusScreen.route()),
                              ),
                              second: _SummaryCard(
                                key: const ValueKey('card-history'),
                                t: t,
                                icon: 'clock',
                                title: 'Maintenance history',
                                count: records,
                                unit: records == 1 ? 'record' : 'records',
                                onTap: () => _push(HistoryScreen.route()),
                              ),
                            ),
                          ),
                          if (servicedToday.isNotEmpty) ...[
                            SizedBox(height: t.gap(dashGap)),
                            _Rise(enter: _enter, index: i++, child: _ServicedToday(servicedToday, t: t)),
                          ],
                          SizedBox(height: t.gap(dashGap)),
                          _Rise(
                            enter: _enter,
                            index: i++,
                            child: _ScheduleCard(
                              t: t,
                              attention: attention,
                              onTrack: onTrack,
                              odometer: moto.currentOdometer,
                              onSeeAll: () => _push(ComponentStatusScreen.route()),
                              onOpen: (key) => _push(ComponentDetailScreen.route(key)),
                            ),
                          ),
                        ]),
                      ),
                    ]),
                  ),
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

/// A block coming in once when the dashboard opens: a fade and a 12 dp rise, [Motion.cardStagger] after the
/// one before.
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
        child: Transform.translate(offset: Offset(0, 12 * (1 - t.value)), child: child),
      ),
      child: child,
    );
  }
}

/// "Gear Oil serviced today." after a service logged today (the parts are back on track): a card like the
/// others, with the On track check.
class _ServicedToday extends StatelessWidget {
  const _ServicedToday(this.names, {required this.t});

  final List<String> names;
  final DashType t;

  @override
  Widget build(BuildContext context) => _DashCard(
        t: t,
        child: Padding(
          padding: EdgeInsets.all(t.gap(dashCardPadding)),
          child: Row(children: [
            ExcludeSemantics(child: _OnTrackCheck(t: t)),
            SizedBox(width: t.gap(12)),
            Expanded(child: Text('${names.join(', ')} serviced today.', style: t.banner)),
          ]),
        ),
      );
}

/// The filled green circle with a white check (On track, serviced today).
class _OnTrackCheck extends StatelessWidget {
  const _OnTrackCheck({required this.t});

  final DashType t;

  @override
  Widget build(BuildContext context) => Container(
        width: t.gap(24),
        height: t.gap(24),
        decoration: const BoxDecoration(color: DashColors.onTrack, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: AppIcon('check', color: Colors.white, size: t.gap(15)),
      );
}

/// White card, 1 dp border, radius 16 (in the reference), a barely visible shadow.
class _DashCard extends StatelessWidget {
  const _DashCard({required this.t, required this.child, this.onTap});

  final DashType t;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(t.gap(dashCardRadius));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [BoxShadow(color: DashColors.cardShadow, blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Material(
        color: DashColors.card,
        shape: RoundedRectangleBorder(borderRadius: radius, side: const BorderSide(color: DashColors.cardBorder)),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? child : InkWell(onTap: onTap, child: child),
      ),
    );
  }
}

/// The two cards side by side at the same height, or one above the other when a word of a title would not
/// fit on its line (large text on a narrow phone).
class _SummaryPair extends StatefulWidget {
  const _SummaryPair({required this.t, required this.first, required this.second});

  final DashType t;
  final _SummaryCard first, second;

  @override
  State<_SummaryPair> createState() => _SummaryPairState();
}

class _SummaryPairState extends State<_SummaryPair> {
  /// Bumped when the fonts load: the equal-height row is built afresh, so no size measured with the fallback
  /// font is kept.
  int _fonts = 0;

  @override
  void initState() {
    super.initState();
    // the words are measured; measure again once the fonts have loaded
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    if (mounted) setState(() => _fonts++);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.first, second = widget.second;
    final scaler = MediaQuery.textScalerOf(context);
    double width(String word) => (TextPainter(
            text: TextSpan(text: word, style: widget.t.cardTitle), textDirection: TextDirection.ltr, textScaler: scaler)
          ..layout())
        .width;
    return LayoutBuilder(builder: (context, c) {
      final t = widget.t;
      final inner = (c.maxWidth - t.gap(dashGap)) / 2 - 2 * t.gap(dashCardPadding);
      final longest = [first.title, second.title].expand((t) => t.split(' ')).map(width).fold(0.0, math.max);
      if (longest > inner) {
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, SizedBox(height: t.gap(dashGap)), second]);
      }
      return IntrinsicHeight(
        key: ValueKey(_fonts),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: first),
          SizedBox(width: t.gap(dashGap)),
          Expanded(child: second),
        ]),
      );
    });
  }
}

/// A summary card: its icon and a chevron, the title on two lines, a count ("6 parts") and, for Component
/// status, the line saying what needs attention.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    super.key,
    required this.t,
    required this.icon,
    required this.title,
    required this.count,
    required this.unit,
    required this.onTap,
    this.status,
    this.statusColor,
  });

  final DashType t;
  final String icon, title, unit;
  final int count;
  final String? status;
  final Color? statusColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // the title breaks after its first word, as in the reference ("Component / status")
    final space = title.indexOf(' ');
    final shownTitle = space < 0 ? title : '${title.substring(0, space)}\n${title.substring(space + 1)}';
    return Semantics(
      button: true,
      label: [title, '$count $unit', if (status != null) status!].join(', '),
      excludeSemantics: true,
      child: _DashCard(
        t: t,
        onTap: onTap,
        child: Padding(
          // the icon's own margin makes up the rest of the reference's 18 dp at the top
          padding: EdgeInsets.fromLTRB(t.gap(dashCardPadding), t.gap(13), t.gap(dashCardPadding), t.gap(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              AppIcon(icon, color: DashColors.ink, size: t.gap(28)),
              const Spacer(),
              // the chevron's outline, not its box, on the card's inner edge
              Transform.translate(
                offset: Offset(t.gap(6), 0),
                child: AppIcon('chevR', color: DashColors.muted, size: t.gap(22)),
              ),
            ]),
            SizedBox(height: t.gap(4)),
            Text(shownTitle, style: t.cardTitle),
            SizedBox(height: t.gap(6)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('$count', style: t.count),
                  SizedBox(width: 8 * t.display),
                  Text(unit, style: t.countUnit),
                ],
              ),
            ),
            if (status != null) ...[
              SizedBox(height: t.gap(4)),
              Text(status!, key: const ValueKey('card-status-line'), style: t.cardStatus.copyWith(color: statusColor)),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Service schedule: "Needs attention" (overdue, then due soon, one row per component) and "On track"
/// (components due together share a row).
class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({
    required this.t,
    required this.attention,
    required this.onTrack,
    required this.odometer,
    required this.onSeeAll,
    required this.onOpen,
  });

  final DashType t;
  final List<ComponentStatus> attention;
  final List<List<ComponentStatus>> onTrack;
  final int odometer;
  final VoidCallback onSeeAll;
  final ValueChanged<String> onOpen;

  /// Where the words of an attention row start: after its 4 dp bar and the space after it.
  static const barSpace = 4.0 + 16.0;

  static const _divider = Divider(height: 1, thickness: 1, color: DashColors.cardBorder);

  @override
  Widget build(BuildContext context) {
    final parts = onTrack.fold(0, (n, row) => n + row.length);
    final side = t.gap(dashCardPadding);
    final divider = Padding(padding: EdgeInsets.symmetric(horizontal: side), child: _divider);
    return _DashCard(
      t: t,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          // the words 18 dp from the top; See all reaches 48 dp around its words
          padding: EdgeInsets.fromLTRB(side, math.max(0.0, side - 12), side - _TextLink.pad, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(child: Semantics(header: true, child: Text('Service schedule', style: t.section))),
            _TextLink('See all', style: t.link, semanticsLabel: 'See all components', onTap: onSeeAll),
          ]),
        ),
        if (attention.isNotEmpty) ...[
          _GroupHeader(
            side: side,
            label: 'Needs attention',
            count: attention.length,
            child: Text.rich(TextSpan(children: [
              TextSpan(text: 'Needs attention', style: t.group),
              TextSpan(text: '  ${attention.length}', style: t.groupCount),
            ])),
          ),
          for (final (n, s) in attention.indexed) ...[
            if (n > 0) Padding(padding: EdgeInsets.only(left: side + t.gap(barSpace), right: side), child: _divider),
            _AttentionRow(s,
                key: ValueKey('attention-${s.rule.componentKey}'),
                t: t,
                side: side,
                odometer: odometer,
                onTap: () => onOpen(s.rule.componentKey)),
          ],
        ],
        if (attention.isNotEmpty && onTrack.isNotEmpty) ...[
          SizedBox(height: t.gap(8)),
          divider,
        ],
        if (onTrack.isNotEmpty) ...[
          SizedBox(height: t.gap(attention.isEmpty ? 2 : 14)),
          _GroupHeader(
            side: side,
            label: 'On track',
            count: parts,
            child: Row(children: [
              _OnTrackCheck(t: t),
              SizedBox(width: t.gap(10)),
              Expanded(child: Text('On track', style: t.onTrack)),
              const SizedBox(width: 12),
              Text('$parts ${parts == 1 ? 'part' : 'parts'}', style: t.groupCount),
            ]),
          ),
          for (final (n, row) in onTrack.indexed) ...[
            if (n > 0) divider,
            _OnTrackRow(row,
                key: ValueKey('on-track-${row.map((s) => s.rule.componentKey).join('+')}'),
                t: t,
                side: side,
                onTap: () => onOpen(row.first.rule.componentKey)),
          ],
        ],
        SizedBox(height: math.max(0.0, side - 12)),
      ]),
    );
  }
}

/// A group's heading, read as "Needs attention, 2 parts".
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.side, required this.label, required this.count, required this.child});

  final double side;
  final String label;
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: '$label, $count ${count == 1 ? 'part' : 'parts'}',
        excludeSemantics: true,
        child: Padding(padding: EdgeInsets.fromLTRB(side, 2, side, 2), child: child),
      );
}

/// A component that needs attention: a 4 dp bar in the status colour as high as the row, the name and when it
/// is due, and on the right how far off it is in the status colour.
class _AttentionRow extends StatelessWidget {
  const _AttentionRow(this.s,
      {super.key, required this.t, required this.side, required this.odometer, required this.onTap});

  final ComponentStatus s;
  final DashType t;
  final double side;
  final int odometer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final overdue = s.status == MaintenanceStatus.overdue;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: side, vertical: t.gap(9)),
              // the bar takes the height of the words (no intrinsic sizing: it would keep a measurement made
              // before the fonts loaded)
              child: Stack(children: [
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: t.gap(4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: overdue ? DashColors.overdueBar : DashColors.dueSoonBar,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(left: t.gap(_ScheduleCard.barSpace)),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.rule.componentName, style: t.rowName),
                        const SizedBox(height: 2),
                        Text(keepTogether(dueLine(s)), style: t.rowDetail),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Text(keepTogether(dueText(s, odometer)),
                        style: t.rowStatus.copyWith(color: overdue ? DashColors.overdue : DashColors.dueSoon)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Components on track due at the same km on the same date: their names, then the km and the date on the
/// right (that column keeps its width; the names wrap). Opens the first component.
class _OnTrackRow extends StatelessWidget {
  const _OnTrackRow(this.row, {super.key, required this.t, required this.side, required this.onTap});

  final List<ComponentStatus> row;
  final DashType t;
  final double side;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = row.first;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: side, vertical: t.gap(8)),
              child: Row(children: [
                Expanded(child: Text(joinNames([for (final c in row) c.rule.componentName]), style: t.rowNameCalm)),
                const SizedBox(width: 16),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(fmtKm(s.nextKm), style: t.rowKm),
                  Text(fmtDate(s.nextDate), style: t.rowDate),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A text link with a 48 dp target; its words line up with the edge [pad] beyond them.
class _TextLink extends StatelessWidget {
  const _TextLink(this.label, {required this.style, required this.onTap, this.semanticsLabel});

  final String label;
  final TextStyle style;
  final String? semanticsLabel;
  final VoidCallback onTap;

  static const pad = 10.0;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semanticsLabel,
        excludeSemantics: semanticsLabel != null,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: pad),
              child: Center(widthFactor: 1, child: Text(label, style: style)),
            ),
          ),
        ),
      );
}
