import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/motion.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import 'component_detail_screen.dart';
import 'dashboard_screen.dart';
import 'dashboard_theme.dart';
import 'history_screen.dart';
import 'record_maintenance_screen.dart';
import 'sheets.dart';

// Components: every component of the selected motorcycle, in the family of the dashboard and My motorcycles
// (dark band, white cards). The reference (.review/reference/component_status_mockup.html) is drawn 360 dp wide;
// sizes follow the width as on those screens ([DashType], with [DashType.listReferenceWidth]).

String motorcycleLine(AppState app, Motorcycle m) =>
    '${app.catalogOf(m).name} · ${m.plateNumber} · ${fmtKm(m.currentOdometer)}';

/// The reference's regular text (400 in its HTML) is drawn a step heavier in its picture, as heavy as Medium
/// (as on My motorcycles); its 600 to 800 match.
const _regular = FontWeight.w500;

/// Share of the interval used, km or months, whichever is higher (in percent): what the status comes from.
double progressOf(ComponentStatus s) => math.max(s.kmPercent, s.timePercent);

/// Whether the status comes from the months alone (as on the dashboard: the km alone would give a milder one).
bool _byTime(ComponentStatus s) => MaintenanceStatus.fromPercent(s.kmPercent) != s.status;

/// The components in the order of the list (and of the health bar): those that need attention as in the
/// dashboard's Needs attention (overdue first, the most overdue first; then due soon, the nearest first), then
/// those on track, the soonest due first, one each.
(List<ComponentStatus>, List<ComponentStatus>) componentGroups(List<ComponentStatus> statuses) =>
    (attentionRows(statuses), [for (final row in onTrackRows(statuses)) ...row]);

/// "1 overdue", "1 due soon", "4 on track" (no zero counts), or "All 6 parts on track".
List<String> healthLegend(List<ComponentStatus> statuses) {
  int count(MaintenanceStatus st) => statuses.where((s) => s.status == st).length;
  final overdue = count(MaintenanceStatus.overdue), soon = count(MaintenanceStatus.dueSoon);
  final onTrack = count(MaintenanceStatus.onTrack);
  if (overdue == 0 && soon == 0) return ['All $onTrack ${onTrack == 1 ? 'part' : 'parts'} on track'];
  return [
    if (overdue > 0) '$overdue overdue',
    if (soon > 0) '$soon due soon',
    if (onTrack > 0) '$onTrack on track',
  ];
}

/// "2 Mar", or "2 Mar 2025" when it is not this year.
String shortDate(DateTime d) {
  final full = fmtDate(d);
  return d.year == today().year ? full.substring(0, full.lastIndexOf(' ')) : full;
}

/// "Serviced 4,200 km · 2 Mar", or "Since new" when the component was never serviced.
String servicedLine(ComponentStatus s) {
  final r = s.lastRecord;
  return r == null ? 'Since new' : 'Serviced ${fmtKm(r.odometerKm)} · ${shortDate(r.serviceDate)}';
}

/// When a component that needs attention is due: "Due 8,200 km" (overdue: what it was due at, the km or the
/// date, whichever set it off), "Due 8,700 km or 28 Dec" (due soon, with months in the rule).
String dueAtLine(ComponentStatus s) {
  if (s.status == MaintenanceStatus.overdue) {
    return _byTime(s) ? 'Due ${shortDate(s.nextDate)}' : 'Due ${fmtKm(s.nextKm)}';
  }
  return s.rule.intervalMonths > 0 ? 'Due ${fmtKm(s.nextKm)} or ${shortDate(s.nextDate)}' : 'Due ${fmtKm(s.nextKm)}';
}

/// "250 km overdue" as read: "250 kilometres overdue".
String spoken(String text) => text.replaceAll(RegExp(r'\bkm\b'), 'kilometres');

/// Every component of the selected motorcycle: the dark band (the health bar, Record service, History), what
/// needs attention (one row each, with the due point on its track and Log this service), and what is on track.
/// Everything comes from [AppState.statusesFor] and is rebuilt when it changes.
class ComponentStatusScreen extends StatefulWidget {
  const ComponentStatusScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
        builder: (_) => const ComponentStatusScreen(),
        settings: const RouteSettings(name: '/status'),
      );

  static const title = 'Components';
  static const recordLabel = 'Record service';
  static const historyLabel = 'History';
  static const logLabel = 'Log this service';
  static const footer = 'Schedules follow the service intervals for this model. Tap a part to see its history.';
  static const empty = 'No service schedule for this model yet.';

  @override
  State<ComponentStatusScreen> createState() => _ComponentStatusScreenState();
}

class _ComponentStatusScreenState extends State<ComponentStatusScreen> with SingleTickerProviderStateMixin {
  /// Rows come in [Motion.cardStagger] apart (a fade); from the [_maxStagger]th on they come in together. The
  /// tracks fill in [Motion.long] as their row comes in.
  static const _maxStagger = 8;

  late final AnimationController _enter =
      AnimationController(vsync: this, duration: Motion.long + Motion.cardStagger * (_maxStagger - 1));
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

  Future<void> _refresh() async {
    final err = await AppScope.read(context).refresh();
    if (err != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
  }

  void _push(Route<void> route) => Navigator.of(context).push(route);

  /// The part of [_enter] of the [index]th row lasting [length] (curve [Motion.decelerate]).
  Animation<double> _phase(int index, Duration length) {
    final total = _enter.duration!.inMicroseconds;
    final start = Motion.cardStagger * math.min(index, _maxStagger - 1);
    return CurvedAnimation(
      parent: _enter,
      curve: Interval(start.inMicroseconds / total, math.min(1.0, (start + length).inMicroseconds / total),
          curve: Motion.decelerate),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final moto = app.selected;
    if (moto == null) return const Scaffold(body: SizedBox.shrink());
    final statuses = app.statusesFor(moto);
    final (attention, onTrack) = componentGroups(statuses);
    final t = DashType.of(context, reference: DashType.listReferenceWidth);
    final insets = MediaQuery.paddingOf(context);
    final odometer = moto.currentOdometer;
    final side = t.gap(dashPageSide);

    Widget row(int index, Widget child) => FadeTransition(opacity: _phase(index, Motion.cardIn), child: child);
    void open(String key) => _push(ComponentDetailScreen.route(key));
    void record(Set<String> keys) => _push(RecordMaintenanceScreen.route(keys));

    final cards = <Widget>[
      if (attention.isNotEmpty)
        _Card(t: t, children: [
          row(0, _CardHeader(t: t, left: Text('Needs attention', style: t.style(15, FontWeight.w700, DashColors.ink)))),
          for (final (i, s) in attention.indexed)
            row(
              i,
              _AttentionRow(s,
                  key: ValueKey('attention-${s.rule.componentKey}'),
                  t: t,
                  first: i == 0,
                  odometer: odometer,
                  fill: _phase(i, Motion.long),
                  onOpen: () => open(s.rule.componentKey),
                  onLog: () => record({s.rule.componentKey})),
            ),
        ]),
      if (onTrack.isNotEmpty)
        _Card(t: t, children: [
          row(
            attention.length,
            _CardHeader(
              t: t,
              left: Text('On track', style: t.style(15, FontWeight.w700, DashColors.onTrack)),
              right: Text('${onTrack.length} ${onTrack.length == 1 ? 'part' : 'parts'}',
                  style: t.style(15, _regular, DashColors.secondary)),
            ),
          ),
          for (final (i, s) in onTrack.indexed)
            row(
              attention.length + i,
              _OnTrackRow(s,
                  key: ValueKey('on-track-${s.rule.componentKey}'),
                  t: t,
                  first: i == 0,
                  odometer: odometer,
                  fill: _phase(attention.length + i, Motion.long),
                  onOpen: () => open(s.rule.componentKey)),
            ),
        ]),
    ];

    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Band(
        t: t,
        // the items never break inside; a separator goes with the item after it
        subtitle: [
          app.catalogOf(moto).name,
          moto.plateNumber.replaceAll(' ', ' '),
          keepTogether(fmtKm(odometer)),
        ].join(' · '),
        order: [...attention, ...onTrack],
        legend: healthLegend(statuses),
        unread: app.unreadReminders(moto),
        onBack: () => Navigator.of(context).maybePop(),
        onReminders: () => showReminders(context),
        onRecord: () => record({}),
        onHistory: () => _push(HistoryScreen.route()),
      ),
      if (statuses.isEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(dashHeroSide, t.gap(20), dashHeroSide, t.gap(20)),
          child: Text(ComponentStatusScreen.empty, style: t.style(15, _regular, DashColors.muted, height: 1.4)),
        )
      else ...[
        Padding(
          padding: EdgeInsets.fromLTRB(side, t.gap(16), side, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, card) in cards.indexed) ...[if (i > 0) SizedBox(height: t.gap(dashGap)), card],
          ]),
        ),
        row(statuses.length, _Footer(t: t)),
      ],
      SizedBox(height: insets.bottom),
    ]);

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

/// The dark band: back and the bell, "Components", the motorcycle, the health bar with its legend, then
/// Record service and History.
class _Band extends StatelessWidget {
  const _Band({
    required this.t,
    required this.subtitle,
    required this.order,
    required this.legend,
    required this.unread,
    required this.onBack,
    required this.onReminders,
    required this.onRecord,
    required this.onHistory,
  });

  final DashType t;
  final String subtitle;
  final List<ComponentStatus> order;
  final List<String> legend;
  final int unread;
  final VoidCallback onBack, onReminders, onRecord, onHistory;

  /// Space between the status bar and the buttons' rings (the reference's status bar is 13 dp taller than a
  /// phone's).
  static const top = 16.0;

  @override
  Widget build(BuildContext context) {
    final ring = t.gap(42);
    // the buttons take 48 dp: beyond their rings on each side
    final slop = math.max(0.0, (48 - ring) / 2);
    return ColoredBox(
      color: DashColors.hero,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            dashHeroSide, t.gap(top) - slop, dashHeroSide, math.max(0.0, t.gap(22) - _Actions.slop(t))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // the rings on the band's edges, their 48 dp targets beyond them
          Row(children: [
            Transform.translate(
              offset: Offset(-slop, 0),
              child: _RingButton(
                  key: const ValueKey('back'), icon: 'arrowL', label: 'Back', size: ring, t: t, onTap: onBack),
            ),
            const Spacer(),
            Transform.translate(
              offset: Offset(slop, 0),
              child: _RingButton(
                  key: const ValueKey('reminders'),
                  icon: 'bell',
                  label: 'Reminders',
                  size: ring,
                  t: t,
                  badge: unread,
                  onTap: onReminders),
            ),
          ]),
          SizedBox(height: t.gap(16) - slop),
          Semantics(
            header: true,
            child: Text(ComponentStatusScreen.title,
                style: t.style(28, FontWeight.w800, DashColors.onHero, spacing: -0.5, height: 1.2)),
          ),
          SizedBox(height: t.gap(4)),
          Text(subtitle, key: const ValueKey('motorcycle-line'), style: t.style(14, _regular, DashColors.onHero72)),
          if (order.isNotEmpty) ...[
            SizedBox(height: t.gap(18)),
            _HealthBar(t: t, order: order, label: legend.join(', ')),
            SizedBox(height: t.gap(9)),
            ExcludeSemantics(
              child: Wrap(
                key: const ValueKey('health-legend'),
                spacing: t.gap(16),
                children: [
                  for (final item in legend)
                    Text(item, style: t.style(13, _regular, Colors.white.withValues(alpha: 0.8))),
                ],
              ),
            ),
          ],
          SizedBox(height: math.max(0.0, t.gap(18) - _Actions.slop(t))),
          _Actions(t: t, onRecord: onRecord, onHistory: onHistory),
        ]),
      ),
    );
  }
}

/// A 42 dp ring with a white icon (back, the bell with the unread count), taking the taps 48 dp wide.
class _RingButton extends StatelessWidget {
  const _RingButton({
    super.key,
    required this.icon,
    required this.label,
    required this.size,
    required this.t,
    required this.onTap,
    this.badge = 0,
  });

  final String icon, label;
  final double size;
  final DashType t;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final box = math.max(48.0, size);
    final inset = (box - size) / 2;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: badge > 0 ? '$label, $badge unread' : label,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: box / 2,
          highlightColor: Colors.white10,
          splashColor: Colors.white24,
          child: SizedBox(
            width: box,
            height: box,
            child: Stack(clipBehavior: Clip.none, children: [
              Center(
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: DashColors.onHeroRing)),
                  alignment: Alignment.center,
                  child: AppIcon(icon, color: DashColors.onHero, size: t.gap(20)),
                ),
              ),
              if (badge > 0)
                // on the ring's top right corner, 3 dp beyond it
                Positioned(
                  top: inset - 3,
                  right: inset - 3,
                  child: Container(
                    key: const ValueKey('reminder-badge'),
                    constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(color: DashColors.accent, borderRadius: BorderRadius.circular(9)),
                    alignment: Alignment.center,
                    child: Text('$badge', style: t.badge, textScaler: TextScaler.noScaling),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One segment per component in the order of the list, in its status colour on the dark band; read as one
/// label ("1 overdue, 1 due soon, 4 on track").
class _HealthBar extends StatelessWidget {
  const _HealthBar({required this.t, required this.order, required this.label});

  final DashType t;
  final List<ComponentStatus> order;
  final String label;

  static Color colourOf(MaintenanceStatus s) => switch (s) {
        MaintenanceStatus.overdue => DashColors.onHeroOverdue,
        MaintenanceStatus.dueSoon => DashColors.onHeroDueSoon,
        MaintenanceStatus.onTrack => DashColors.onHeroOnTrack,
      };

  @override
  Widget build(BuildContext context) => Semantics(
        key: const ValueKey('health-bar'),
        label: label,
        excludeSemantics: true,
        child: Row(children: [
          for (final (i, s) in order.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Container(
                key: ValueKey('health-${s.rule.componentKey}'),
                height: 7,
                decoration: BoxDecoration(color: colourOf(s.status), borderRadius: BorderRadius.circular(4)),
              ),
            ),
          ],
        ]),
      );
}

/// Record service (filled, 44 dp, one line) and History (a clock and the word) 22 dp after it. When the two do
/// not fit on one line (large text), the button's padding and the space after it shrink (18 to 12 dp, 22 to
/// 12 dp); when they still do not fit, History goes under it. Both take the taps 48 dp high.
class _Actions extends StatefulWidget {
  const _Actions({required this.t, required this.onRecord, required this.onHistory});

  final DashType t;
  final VoidCallback onRecord, onHistory;

  /// History's own side padding: its clock starts [gap] after Record service.
  static const textPad = 8.0;

  /// The button's side padding and the space after it, as in the reference, and as tight as they get.
  static const pad = 18.0, gap = 22.0, tightPad = 12.0, tightGap = 12.0;

  /// How far the 48 dp targets reach beyond the buttons, above and below.
  static double slop(DashType t) => math.max(0.0, (48 - t.gap(44)) / 2);

  @override
  State<_Actions> createState() => _ActionsState();
}

class _ActionsState extends State<_Actions> {
  @override
  void initState() {
    super.initState();
    // the labels are measured; measure again once the fonts have loaded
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
    final t = widget.t;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.gap(6)));
    final label = t.style(15, FontWeight.w600, Colors.white, height: 1.25);
    final textLabel = t.style(15, FontWeight.w500, DashColors.onHero, height: 1.25);
    final scaler = MediaQuery.textScalerOf(context);
    double width(String text, TextStyle style) =>
        (TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: scaler)
              ..layout())
            .width;
    final recordContent = t.gap(18) + t.gap(8) + width(ComponentStatusScreen.recordLabel, label);
    final historyWidth =
        2 * _Actions.textPad + t.gap(20) + t.gap(8) + width(ComponentStatusScreen.historyLabel, textLabel);

    return LayoutBuilder(builder: (context, c) {
      bool fits(double pad, double gap) =>
          recordContent + 2 * t.gap(pad) + t.gap(gap) - _Actions.textPad + historyWidth <= c.maxWidth;
      final tight = !fits(_Actions.pad, _Actions.gap);
      final pad = tight ? _Actions.tightPad : _Actions.pad, gap = tight ? _Actions.tightGap : _Actions.gap;
      final record = FilledButton(
        key: const ValueKey('record-service'),
        onPressed: widget.onRecord,
        style: FilledButton.styleFrom(
          backgroundColor: DashColors.accent,
          foregroundColor: Colors.white,
          minimumSize: Size(0, t.gap(44)),
          padding: EdgeInsets.symmetric(horizontal: t.gap(pad)),
          shape: shape,
          tapTargetSize: MaterialTapTargetSize.padded,
          textStyle: label,
          elevation: 0,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AppIcon('wrench', color: Colors.white, size: t.gap(18)),
          SizedBox(width: t.gap(8)),
          Text(ComponentStatusScreen.recordLabel, style: label, maxLines: 1, softWrap: false),
        ]),
      );
      final history = Semantics(
        button: true,
        label: 'Maintenance history',
        excludeSemantics: true,
        child: TextButton(
          key: const ValueKey('history'),
          onPressed: widget.onHistory,
          style: TextButton.styleFrom(
            foregroundColor: DashColors.onHero,
            minimumSize: Size(0, t.gap(44)),
            padding: const EdgeInsets.symmetric(horizontal: _Actions.textPad),
            shape: shape,
            tapTargetSize: MaterialTapTargetSize.padded,
            textStyle: textLabel,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AppIcon('history', color: DashColors.onHero, size: t.gap(20)),
            SizedBox(width: t.gap(8)),
            Text(ComponentStatusScreen.historyLabel, style: textLabel, maxLines: 1, softWrap: false),
          ]),
        ),
      );
      return Wrap(
        spacing: t.gap(gap) - _Actions.textPad,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [record, history],
      );
    });
  }
}

/// A white card: radius 16, a 1 dp border.
class _Card extends StatelessWidget {
  const _Card({required this.t, required this.children});

  final DashType t;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        color: DashColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.gap(dashCardRadius)),
          side: const BorderSide(color: DashColors.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        // the content inside the border, as in the reference
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
}

/// A card's heading ("Needs attention", "On track  4 parts").
class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.t, required this.left, this.right});

  final DashType t;
  final Widget left;
  final Widget? right;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Padding(
          padding: EdgeInsets.fromLTRB(t.gap(18), t.gap(14), t.gap(18), t.gap(4)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(child: left),
            if (right != null) ...[const SizedBox(width: 12), right!],
          ]),
        ),
      );
}

/// The line above every row but the first of a card.
const _hairline = BoxDecoration(border: Border(top: BorderSide(color: DashColors.hairline)));

/// A component that needs attention: its name and how far off it is, the track with its due point, when it
/// was serviced and when it is due, and Log this service. The row opens the component; the link logs it.
class _AttentionRow extends StatelessWidget {
  const _AttentionRow(this.s,
      {super.key,
      required this.t,
      required this.first,
      required this.odometer,
      required this.fill,
      required this.onOpen,
      required this.onLog});

  final ComponentStatus s;
  final DashType t;
  final bool first;
  final int odometer;
  final Animation<double> fill;
  final VoidCallback onOpen, onLog;

  @override
  Widget build(BuildContext context) {
    final overdue = s.status == MaintenanceStatus.overdue;
    final due = dueText(s, odometer);
    final progress = progressOf(s);
    final small = t.style(12, _regular, DashColors.secondary);
    final served = servicedLine(s), dueAt = dueAtLine(s);
    final name = s.rule.componentName;
    final label = '$name, ${progress.round()} percent of interval used, ${spoken(due)}. '
        '${spoken(served)}. ${spoken(dueAt)}';
    return DecoratedBox(
      decoration: first ? const BoxDecoration() : _hairline,
      child: InkWell(
        onTap: onOpen,
        excludeFromSemantics: true,
        child: Padding(
          padding: EdgeInsets.fromLTRB(t.gap(18), t.gap(16), t.gap(18), t.gap(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(
              button: true,
              label: label,
              onTap: onOpen,
              excludeSemantics: true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(child: Text(name, style: t.style(17, FontWeight.w700, DashColors.ink))),
                    const SizedBox(width: 12),
                    Text(keepTogether(due),
                        key: const ValueKey('due-text'),
                        style: t.style(15, FontWeight.w700, overdue ? DashColors.overdue : DashColors.dueSoon,
                            tabular: true)),
                  ],
                ),
                SizedBox(height: t.gap(11)),
                DueTrack(
                  progress: progress,
                  height: 7,
                  colour: overdue ? DashColors.overdueBar : DashColors.dueSoonBar,
                  marker: true,
                  fill: fill,
                ),
                SizedBox(height: t.gap(7)),
                _ServiceLine(served: keepTogether(served), dueAt: keepTogether(dueAt), style: small),
              ]),
            ),
            SizedBox(height: t.gap(11)),
            _LogLink(t: t, component: name, onTap: onLog),
          ]),
        ),
      ),
    );
  }
}

/// "Serviced 4,200 km · 2 Mar" on the left and "Due 8,200 km" on the right; when the two do not fit on one line,
/// "Due …" goes under it, still on the right (in the column of the rows above and below).
class _ServiceLine extends StatefulWidget {
  const _ServiceLine({required this.served, required this.dueAt, required this.style});

  final String served, dueAt;
  final TextStyle style;

  /// The least space between the two.
  static const gap = 8.0;

  @override
  State<_ServiceLine> createState() => _ServiceLineState();
}

class _ServiceLineState extends State<_ServiceLine> {
  @override
  void initState() {
    super.initState();
    // the texts are measured; measure again once the fonts have loaded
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
    final scaler = MediaQuery.textScalerOf(context);
    double width(String text) =>
        (TextPainter(text: TextSpan(text: text, style: w.style), textDirection: TextDirection.ltr, textScaler: scaler)
              ..layout())
            .width;
    final served = Text(w.served, key: const ValueKey('serviced'), style: w.style);
    final dueAt = Text(w.dueAt, key: const ValueKey('due-at'), style: w.style, textAlign: TextAlign.right);
    return LayoutBuilder(builder: (context, c) {
      if (width(w.served) + _ServiceLine.gap + width(w.dueAt) <= c.maxWidth) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: served),
          const SizedBox(width: _ServiceLine.gap),
          dueAt,
        ]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        served,
        const SizedBox(height: 2),
        Align(alignment: Alignment.centerRight, child: dueAt),
      ]);
    });
  }
}

/// "Log this service →": its words take the taps 48 dp high (over the lines around it).
class _LogLink extends StatelessWidget {
  const _LogLink({required this.t, required this.component, required this.onTap});

  final DashType t;
  final String component;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = t.style(13, FontWeight.w600, DashColors.link);
    // the hit area outermost: a box around it would refuse the taps beyond its own bounds
    return _HitSlop(
      minHeight: 48,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          button: true,
          label: '${ComponentStatusScreen.logLabel}: $component',
          excludeSemantics: true,
          child: InkWell(
            key: const ValueKey('log-service'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(child: Text(ComponentStatusScreen.logLabel, style: style)),
              SizedBox(width: t.gap(4)),
              Transform.flip(
                  flipX: true,
                  child: AppIcon('arrowL',
                      color: DashColors.link, size: MediaQuery.textScalerOf(context).scale(t.size(13)))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A component on track: its name and how far off it is, and a thin green track. Opens the component.
class _OnTrackRow extends StatelessWidget {
  const _OnTrackRow(this.s,
      {super.key,
      required this.t,
      required this.first,
      required this.odometer,
      required this.fill,
      required this.onOpen});

  final ComponentStatus s;
  final DashType t;
  final bool first;
  final int odometer;
  final Animation<double> fill;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final left = dueText(s, odometer);
    final name = s.rule.componentName;
    return DecoratedBox(
      decoration: first ? const BoxDecoration() : _hairline,
      child: Semantics(
        button: true,
        label: '$name, on track, ${spoken(left)}, ${progressOf(s).round()} percent of interval used',
        excludeSemantics: true,
        child: InkWell(
          onTap: onOpen,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: t.gap(18), vertical: t.gap(15)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(child: Text(name, style: t.style(16, _regular, DashColors.ink))),
                    const SizedBox(width: 12),
                    Text(keepTogether(left),
                        key: const ValueKey('left-text'), style: t.style(15, _regular, DashColors.ink, tabular: true)),
                  ],
                ),
                SizedBox(height: t.gap(9)),
                DueTrack(progress: progressOf(s), height: 5, colour: DashColors.onTrackDot, fill: fill),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A progress track toward a component's due point: [progress] percent of its interval used, the track spanning
/// 0 to the larger of 100 % and [progress]. With [marker], the due point (100 %) is a 2 x 15 dp ink line across
/// the track: at the end while it is not due yet, at 100 / [progress] of the width once it is overdue. The fill
/// grows with [fill] (0 to 1).
class DueTrack extends StatelessWidget {
  const DueTrack({
    super.key,
    required this.progress,
    required this.height,
    required this.colour,
    required this.fill,
    this.marker = false,
  });

  final double progress, height;
  final Color colour;
  final bool marker;
  final Animation<double> fill;

  /// The span of the track, in percent of the interval.
  double get span => math.max(100.0, progress);

  /// Where the fill ends and where the due point is, as shares of the track's width.
  double get fillShare => (progress / span).clamp(0.0, 1.0);
  double get markerShare => 100 / span;

  static const markerWidth = 2.0, markerHeight = 15.0;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(4);
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return SizedBox(
        height: height,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
              child: DecoratedBox(decoration: BoxDecoration(color: DashColors.track, borderRadius: radius))),
          AnimatedBuilder(
            animation: fill,
            builder: (context, _) => Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: w * fillShare * fill.value,
              child: DecoratedBox(
                key: const ValueKey('track-fill'),
                decoration: BoxDecoration(color: colour, borderRadius: radius),
              ),
            ),
          ),
          if (marker)
            Positioned(
              left: (w * markerShare - markerWidth / 2).clamp(0.0, math.max(0.0, w - markerWidth)),
              top: (height - markerHeight) / 2,
              width: markerWidth,
              height: markerHeight,
              child: const ColoredBox(key: ValueKey('due-marker'), color: DashColors.ink),
            ),
        ]),
      );
    });
  }
}

/// The note under the cards: an info icon and one line, no box.
class _Footer extends StatelessWidget {
  const _Footer({required this.t});

  final DashType t;

  @override
  Widget build(BuildContext context) {
    final style = t.style(13, _regular, DashColors.secondary, height: 1.5);
    return Padding(
      // the reference's 4 dp under the cards and the note's own 14 dp
      padding: EdgeInsets.fromLTRB(dashHeroSide, t.gap(4 + 14), dashHeroSide, t.gap(22)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // the icon centred on the first line
        SizedBox(
          height: t.size(13) * 1.5 * MediaQuery.textScalerOf(context).scale(1),
          child: Center(child: AppIcon('info', color: DashColors.accent, size: t.gap(16))),
        ),
        SizedBox(width: t.gap(8)),
        Expanded(child: Text(ComponentStatusScreen.footer, key: const ValueKey('footer'), style: style)),
      ]),
    );
  }
}

/// Takes the taps up to [minHeight] high around its child (half above, half below), like Material's padded
/// tap targets: a tap in the margin goes to the child's middle line. Only where its parent lays out the
/// margin too (the lines next to it) and nothing later takes the tap. (As the dashboard's Switch.)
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
    final inside = position.dy < 0 || position.dy >= size.height ? Offset(position.dx, size.height / 2) : position;
    if (hitTestChildren(result, position: inside)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}
