import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/motion.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import 'component_status_screen.dart';
import 'dashboard_screen.dart';
import 'dashboard_theme.dart';
import 'history_screen.dart';
import 'motorcycles_screen.dart';
import 'record_maintenance_screen.dart';
import 'sheets.dart';

// Component detail: the status and service details of one component of the selected motorcycle, in the family of
// the dashboard, Components, Service history and Odometer (dark band, white cards). The reference
// (.review/reference/component_detail_mockup.html) is drawn 360 dp wide; sizes follow the width as on those
// screens ([DashType], with [DashType.listReferenceWidth]). Use cases (docs/CONSISTENCY.md): View Maintenance
// Schedule (the band), Record Maintenance (the button), Receive Maintenance Reminder (the reminder line), Manage
// Maintenance Rules (the rule, set by the Admin) and View Maintenance History (See all).

/// The reference's regular text (400 in its HTML) is drawn a step heavier in its picture, as heavy as Medium
/// (as on the other screens of the family); its 600 to 800 match.
const _regular = FontWeight.w500;

const _fullMonths = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// Whether the date sets the status off (the km alone would give a milder one), as on the dashboard.
bool _byTime(ComponentStatus s) => MaintenanceStatus.fromPercent(s.kmPercent) != s.status;

/// The line under the headline: "Was due at 8,200 km · now 8,450 km", "Due at 8,700 km · now 8,450 km", or
/// with the date when it sets the status off: "Was due on 14 Dec 2026 · now 8,450 km".
String detailDueLine(ComponentStatus s, int odometer) {
  final at = _byTime(s) ? 'on ${fmtDate(s.nextDate)}' : 'at ${fmtKm(s.nextKm)}';
  return '${s.status == MaintenanceStatus.overdue ? 'Was due' : 'Due'} $at · now ${fmtKm(odometer)}';
}

/// Months of the interval used, to one decimal ("5.7", "0", "6").
String elapsedMonths(ComponentStatus s) {
  final m = (s.timePercent / 100 * s.rule.intervalMonths * 10).round() / 10;
  return m == m.roundToDouble() ? '${m.round()}' : m.toStringAsFixed(1);
}

/// "Every 4,000 km or 6 months" (only the parts the rule has).
String intervalText(MaintenanceRule r) => 'Every ${[
      if (r.intervalKm > 0) fmtKm(r.intervalKm),
      if (r.intervalMonths > 0) fmtMonths(r.intervalMonths),
    ].join(' or ')}';

/// "Admin · Owner's manual": the Admin sets the rules, from the source in [MaintenanceRule.sourceReference].
String setByText(MaintenanceRule r) =>
    'Admin · ${r.sourceReference.trim().isEmpty ? "Owner's manual" : r.sourceReference.trim()}';

/// Who saved a record, short: the mechanic's name, "You", or the owner's name.
String shortWho(ServiceRecord r, String? myUserId) {
  if (r.byMechanic) return r.recordedByName?.trim().isNotEmpty == true ? r.recordedByName!.trim() : 'Mechanic';
  return r.recordedByUserId == myUserId ? 'You' : (r.recordedByName ?? 'Owner');
}

/// The band read as one sentence: "Gear Oil, overdue, 250 kilometres overdue, was due at 8,200 kilometres, now
/// 8,450. Distance 106 percent of interval, time 95 percent."
String detailSentence(ComponentStatus s, int odometer) {
  final line = detailDueLine(s, odometer).split(' · now ').first;
  final date = RegExp(r'(\d{1,2}) ([A-Z][a-z]{2}) (\d{4})');
  final spokenLine = spoken(line).replaceAllMapped(date, (m) {
    const short = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${m[1]} ${_fullMonths[short.indexOf(m[2]!)]} ${m[3]}';
  });
  final parts = [
    if (s.rule.intervalKm > 0) 'Distance ${s.kmPercent.round()} percent of interval',
    if (s.rule.intervalMonths > 0) '${s.rule.intervalKm > 0 ? 'time' : 'Time'} ${s.timePercent.round()} percent',
  ];
  return '${s.rule.componentName}, ${statusWord(s.status)}, ${spoken(dueText(s, odometer))}, '
      '${spokenLine[0].toLowerCase()}${spokenLine.substring(1)}, now ${fmtNum(odometer)}. ${parts.join(', ')}.';
}

/// The colour of a progress fill on the band by its own share of the interval.
Color bandFillColour(double percent) => switch (MaintenanceStatus.fromPercent(percent)) {
      MaintenanceStatus.overdue => DashColors.onHeroOverdue,
      MaintenanceStatus.dueSoon => DashColors.onHeroDueSoon,
      MaintenanceStatus.onTrack => DashColors.onHeroOnTrack,
    };

/// The headline's colour on the band.
Color headlineColour(MaintenanceStatus s) => switch (s) {
      MaintenanceStatus.overdue => DashColors.onHeroOverdueText,
      MaintenanceStatus.dueSoon => DashColors.onHeroDueSoonText,
      MaintenanceStatus.onTrack => DashColors.onHeroOnTrackText,
    };

/// Status and service details of one component: the dark band (its status, how far off it is, the distance and
/// the time used, Record maintenance), then the reminder, the next service, the last service, the maintenance
/// rule and the service history.
class ComponentDetailScreen extends StatefulWidget {
  const ComponentDetailScreen({super.key, required this.componentKey});

  final String componentKey;

  static Route<void> route(String key) => MaterialPageRoute(
        builder: (_) => ComponentDetailScreen(componentKey: key),
        settings: RouteSettings(name: '/component/$key'),
      );

  /// The button of the Record Maintenance use case.
  static const recordLabel = 'Record maintenance';
  static const firstComes = 'Whichever comes first sets the due point.';
  static const noHistory = 'No service recorded yet.';

  @override
  State<ComponentDetailScreen> createState() => _ComponentDetailScreenState();
}

class _ComponentDetailScreenState extends State<ComponentDetailScreen> with SingleTickerProviderStateMixin {
  /// The cards come in [Motion.cardStagger] apart (a fade); the progress fills grow in [Motion.long] (about
  /// 500 ms) once, as the screen opens.
  static const _cards = 6;

  late final AnimationController _enter =
      AnimationController(vsync: this, duration: Motion.long + Motion.cardStagger * (_cards - 1));
  late final Animation<double> _fill = CurvedAnimation(
    parent: _enter,
    curve: Interval(0, Motion.long.inMicroseconds / _enter.duration!.inMicroseconds, curve: Motion.decelerate),
  );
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

  /// The fade of the [index]th card (curve [Motion.decelerate]).
  Animation<double> _phase(int index) {
    final total = _enter.duration!.inMicroseconds;
    final start = Motion.cardStagger * math.min(index, _cards - 1);
    return CurvedAnimation(
      parent: _enter,
      curve: Interval(start.inMicroseconds / total, math.min(1.0, (start + Motion.cardIn).inMicroseconds / total),
          curve: Motion.decelerate),
    );
  }

  void _push(Route<void> route) => Navigator.of(context).push(route);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final moto = app.selected;
    if (moto == null) return const Scaffold(body: SizedBox.shrink());
    final key = widget.componentKey;
    final rule = app.ruleFor(moto, key);
    // the status as ComponentStatus.calculate gives it (a rule has both km and months: schema.sql)
    final s = app.statusOf(moto, rule);
    final t = DashType.of(context, reference: DashType.listReferenceWidth);
    final insets = MediaQuery.paddingOf(context);
    final odometer = moto.currentOdometer;
    final me = app.currentUser?.userId;
    final last = app.lastServiceOf(moto, key);
    final history = app.recordsFor(moto).where((r) => r.covers(key)).take(3).toList();
    final reminder = app.reminderFor(moto, s);
    final side = t.gap(dashPageSide);

    final cards = <Widget>[
      if (reminder != null)
        _ReminderLine(t: t, status: s.status, sent: reminder.createdAt, onTap: () => showReminders(context)),
      _Card(
        key: const ValueKey('next-service'),
        t: t,
        title: 'Next service',
        children: [_NextService(t: t, status: s)],
      ),
      _Card(
        key: const ValueKey('last-service'),
        t: t,
        title: 'Last service',
        children: last == null
            ? [
                _Row(
                  t: t,
                  first: true,
                  child: Text(
                    'Not serviced yet. Counted from the first odometer reading on '
                    '${keepTogether(fmtDate(s.baseDate))} (${keepTogether(fmtKm(s.baseKm))}).',
                    key: const ValueKey('not-serviced'),
                    style: t.style(14, _regular, DashColors.muted, height: 1.4),
                  ),
                ),
              ]
            : [
                _Pair(
                    t: t,
                    first: true,
                    label: 'Date',
                    value: '${keepTogether(fmtDate(last.serviceDate))} · ${keepTogether(fmtKm(last.odometerKm))}'),
                if ((last.workFor(key) ?? '').trim().isNotEmpty)
                  _Pair(t: t, label: 'Work', value: last.workFor(key)!.trim()),
                _Pair(t: t, label: 'By', value: historyWho(last, me)),
                if (last.receipt != null) _ReceiptRow(t: t, onTap: () => showReceipt(context, last)),
              ],
      ),
      _Card(
        key: const ValueKey('maintenance-rule'),
        t: t,
        title: 'Maintenance rule',
        children: [
          _Pair(t: t, first: true, label: 'Interval', value: intervalText(rule)),
          _Pair(t: t, label: 'Set by', value: setByText(rule)),
        ],
      ),
      _Card(
        key: const ValueKey('service-history'),
        t: t,
        title: 'Service history',
        action: _SeeAll(t: t, onTap: () => _push(HistoryScreen.route(filter: key))),
        children: history.isEmpty
            ? [
                _Row(
                  t: t,
                  first: true,
                  trim: _ActionHeader.overhang(context, t),
                  child: Text(ComponentDetailScreen.noHistory,
                      key: const ValueKey('no-history'), style: t.style(14, _regular, DashColors.muted)),
                ),
              ]
            : [
                for (final (i, r) in history.indexed)
                  _Row(
                    key: ValueKey('history-${r.recordId}'),
                    t: t,
                    first: i == 0,
                    trim: i == 0 ? _ActionHeader.overhang(context, t) : 0,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(keepTogether(fmtDate(r.serviceDate)),
                          style: t.style(14, FontWeight.w600, DashColors.ink), maxLines: 1, softWrap: false),
                      SizedBox(width: t.gap(12)),
                      Expanded(
                        child: Text('${keepTogether(fmtKm(r.odometerKm))} · ${shortWho(r, me)}',
                            textAlign: TextAlign.right, style: t.style(14, _regular, DashColors.secondary)),
                      ),
                    ]),
                  ),
              ],
      ),
    ];

    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Band(
        t: t,
        status: s,
        odometer: odometer,
        // the plate never breaks inside
        subtitle: '${app.catalogOf(moto).name} · ${moto.plateNumber.replaceAll(' ', ' ')}',
        fill: _fill,
        onBack: () => Navigator.of(context).maybePop(),
        onRecord: () => _push(RecordMaintenanceScreen.route({key})),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(side, t.gap(16), side, t.gap(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, card) in cards.indexed) ...[
            if (i > 0) SizedBox(height: t.gap(dashGap)),
            FadeTransition(opacity: _phase(i), child: card),
          ],
        ]),
      ),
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
                // the reference's text has no extra letter spacing (the theme adds 0.3)
                child: DefaultTextStyle.merge(
                  style: const TextStyle(letterSpacing: 0),
                  child: SingleChildScrollView(child: content),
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

/// The dark band: back and the status pill, the component and the motorcycle, how far off it is and when it is
/// due, the distance and the time used, and Record maintenance.
class _Band extends StatelessWidget {
  const _Band({
    required this.t,
    required this.status,
    required this.odometer,
    required this.subtitle,
    required this.fill,
    required this.onBack,
    required this.onRecord,
  });

  final DashType t;
  final ComponentStatus status;
  final int odometer;
  final String subtitle;
  final Animation<double> fill;
  final VoidCallback onBack, onRecord;

  /// Space between the status bar and the back button's ring, as on the other screens of the family.
  static const top = 16.0;

  @override
  Widget build(BuildContext context) {
    final s = status;
    final rule = s.rule;
    final ring = t.gap(42);
    // the button takes 48 dp: beyond its ring on each side
    final slop = math.max(0.0, (48 - ring) / 2);
    // Record maintenance is 46 dp high; its target 48
    final buttonSlop = math.max(0.0, (48 - t.gap(46)) / 2);
    final rows = [
      if (rule.intervalKm > 0)
        _Progress(
          key: const ValueKey('progress-distance'),
          t: t,
          label: 'Distance',
          value: '${fmtNum(s.usedKm)} / ${keepTogether(fmtKm(rule.intervalKm))}',
          percent: s.kmPercent,
          fill: fill,
        ),
      if (rule.intervalMonths > 0)
        _Progress(
          key: const ValueKey('progress-time'),
          t: t,
          label: 'Time',
          value: '${elapsedMonths(s)} / ${rule.intervalMonths} ${rule.intervalMonths == 1 ? 'month' : 'months'}',
          percent: s.timePercent,
          fill: fill,
        ),
    ];
    return ColoredBox(
      color: DashColors.hero,
      child: Padding(
        padding:
            EdgeInsets.fromLTRB(dashHeroSide, t.gap(top) - slop, dashHeroSide, math.max(0.0, t.gap(22) - buttonSlop)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Transform.translate(offset: Offset(-slop, 0), child: _BackButton(size: ring, t: t, onTap: onBack)),
            const Spacer(),
            ExcludeSemantics(child: StatusPill(t: t, status: s.status)),
          ]),
          SizedBox(height: t.gap(16) - slop),
          Semantics(
            container: true,
            header: true,
            label: detailSentence(s, odometer),
            excludeSemantics: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(rule.componentName,
                  style: t.style(28, FontWeight.w800, DashColors.onHero, spacing: -0.5, height: 1.2)),
              SizedBox(height: t.gap(4)),
              Text(subtitle, key: const ValueKey('motorcycle-line'), style: t.style(14, _regular, DashColors.onHero72)),
              SizedBox(height: t.gap(16)),
              Text(keepTogether(dueText(s, odometer)),
                  key: const ValueKey('headline'),
                  style: t.style(30, FontWeight.w800, headlineColour(s.status), spacing: -0.6)),
              SizedBox(height: t.gap(2)),
              Text(keepTogether(detailDueLine(s, odometer)),
                  key: const ValueKey('due-line'), style: t.style(13, _regular, DashColors.onHero70)),
              for (final (i, row) in rows.indexed) ...[SizedBox(height: t.gap(i == 0 ? 18 : 14)), row],
              if (rows.length == 2) ...[
                SizedBox(height: t.gap(10)),
                Text(ComponentDetailScreen.firstComes, style: t.style(13, _regular, DashColors.onHero65)),
              ],
            ]),
          ),
          SizedBox(height: math.max(0.0, t.gap(18) - buttonSlop)),
          FilledButton(
            key: const ValueKey('record-maintenance'),
            onPressed: onRecord,
            style: FilledButton.styleFrom(
              backgroundColor: DashColors.accent,
              foregroundColor: Colors.white,
              minimumSize: Size(double.infinity, t.gap(46)),
              padding: EdgeInsets.symmetric(horizontal: t.gap(16)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.gap(6))),
              tapTargetSize: MaterialTapTargetSize.padded,
              elevation: 0,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AppIcon('wrench', color: Colors.white, size: t.gap(18)),
              SizedBox(width: t.gap(8)),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(ComponentDetailScreen.recordLabel,
                      style: t.style(15, FontWeight.w600, Colors.white, height: 1.25), maxLines: 1, softWrap: false),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A 42 dp ring with the white back arrow, taking the taps 48 dp wide (as on the other screens of the family).
class _BackButton extends StatelessWidget {
  const _BackButton({required this.size, required this.t, required this.onTap});

  final double size;
  final DashType t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final box = math.max(48.0, size);
    return Tooltip(
      message: 'Back',
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: 'Back',
        onTap: onTap,
        excludeSemantics: true,
        child: InkResponse(
          key: const ValueKey('back'),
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
                child: AppIcon('arrowL', color: DashColors.onHero, size: t.gap(20)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One progress row on the band: the label and the value, then the track with its fill (coloured by its own
/// share of the interval) and the due point.
class _Progress extends StatelessWidget {
  const _Progress({
    super.key,
    required this.t,
    required this.label,
    required this.value,
    required this.percent,
    required this.fill,
  });

  final DashType t;
  final String label, value;
  final double percent;
  final Animation<double> fill;

  @override
  Widget build(BuildContext context) {
    final style = t.style(13, _regular, DashColors.onHeroDate);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Text(label, style: style, maxLines: 1, softWrap: false),
        SizedBox(width: t.gap(12)),
        Expanded(child: Text(value, key: const ValueKey('progress-value'), style: style, textAlign: TextAlign.right)),
      ]),
      SizedBox(height: t.gap(7)),
      BandTrack(percent: percent, height: t.gap(7), fill: fill),
    ]);
  }
}

/// A track on the band, as the Components track: it spans 0 to the larger of 100 % and [percent]; the fill
/// ([percent], growing with [fill]) is coloured by its own share ([bandFillColour]); the due point (100 %) is a
/// white 2 x 15 dp line, at the end while it is not due, at 100 / [percent] of the width once it is passed.
class BandTrack extends StatelessWidget {
  const BandTrack({super.key, required this.percent, required this.height, required this.fill});

  final double percent, height;
  final Animation<double> fill;

  double get span => math.max(100.0, percent);
  double get fillShare => (percent / span).clamp(0.0, 1.0);
  double get markerShare => 100 / span;

  static const markerWidth = 2.0, markerHeight = 15.0;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(4);
    return ExcludeSemantics(
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        return SizedBox(
          height: height,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
                child: DecoratedBox(decoration: BoxDecoration(color: DashColors.onHeroTrack, borderRadius: radius))),
            AnimatedBuilder(
              animation: fill,
              builder: (context, _) => Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: w * fillShare * fill.value,
                child: DecoratedBox(
                  key: const ValueKey('track-fill'),
                  decoration: BoxDecoration(color: bandFillColour(percent), borderRadius: radius),
                ),
              ),
            ),
            Positioned(
              left: (w * markerShare - markerWidth / 2).clamp(0.0, math.max(0.0, w - markerWidth)),
              top: (height - markerHeight) / 2,
              width: markerWidth,
              height: markerHeight,
              child: const ColoredBox(key: ValueKey('due-marker'), color: DashColors.onHero),
            ),
          ]),
        );
      }),
    );
  }
}

/// "Reminder sent 4 Dec 2026" in a slim card coloured by the status; it opens the reminders.
class _ReminderLine extends StatelessWidget {
  const _ReminderLine({required this.t, required this.status, required this.sent, required this.onTap});

  final DashType t;
  final MaintenanceStatus status;
  final DateTime sent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final overdue = status == MaintenanceStatus.overdue;
    final colour = overdue ? DashColors.overdue : DashColors.dueSoon;
    final text = 'Reminder sent ${keepTogether(fmtDate(sent))}';
    return Semantics(
      button: true,
      label: '$text. Open reminders',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        key: const ValueKey('reminder-line'),
        color: overdue ? DashColors.overdueSoft : DashColors.dueSoonSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.gap(dashCardRadius)),
          side: BorderSide(color: overdue ? DashColors.overdueSoftBorder : DashColors.dueSoonSoftBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: t.gap(16), vertical: t.gap(12)),
              child: Row(children: [
                AppIcon('bell', color: colour, size: t.gap(16)),
                SizedBox(width: t.gap(10)),
                Expanded(child: Text(text, key: const ValueKey('reminder-text'), style: t.style(14, _regular, colour))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A white card with its title (and a link on the right), then its rows.
class _Card extends StatelessWidget {
  const _Card({super.key, required this.t, required this.title, required this.children, this.action});

  final DashType t;
  final String title;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final heading = Text(title, style: t.style(15, FontWeight.w700, DashColors.ink));
    return Material(
      color: DashColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.gap(dashCardRadius)),
        side: const BorderSide(color: DashColors.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      // the content inside the border, as in the reference
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
            header: true,
            child: action == null
                ? Padding(padding: EdgeInsets.fromLTRB(t.gap(18), t.gap(14), t.gap(18), t.gap(6)), child: heading)
                : _ActionHeader(t: t, heading: heading, action: action!),
          ),
          ...children,
        ]),
      ),
    );
  }
}

/// A card title with a link on the right whose 48 dp target reaches over the title's padding.
class _ActionHeader extends StatelessWidget {
  const _ActionHeader({required this.t, required this.heading, required this.action});

  final DashType t;
  final Widget heading, action;

  /// How far the 48 dp link reaches below the reference's heading (14 dp, the title's line, 6 dp): the first row
  /// under it starts that much higher, so the text sits where the reference has it.
  static double overhang(BuildContext context, DashType t) {
    final line = MediaQuery.textScalerOf(context).scale(t.size(15)) * DashType.normal;
    final slop = math.max(0.0, (48 - line) / 2);
    return math.max(0.0, t.gap(14) - slop) + math.max(48.0, line) - (t.gap(14) + line + t.gap(6));
  }

  @override
  Widget build(BuildContext context) {
    // the link is 48 dp high, centred on the title's line: the padding above and below gives way to it
    final line = MediaQuery.textScalerOf(context).scale(t.size(15)) * DashType.normal;
    final slop = math.max(0.0, (48 - line) / 2);
    return Padding(
      padding: EdgeInsets.fromLTRB(t.gap(18), math.max(0.0, t.gap(14) - slop), math.max(0.0, t.gap(18) - 8), 0),
      child: Row(children: [Expanded(child: heading), SizedBox(width: t.gap(12)), action]),
    );
  }
}

/// "See all": the history of this component.
class _SeeAll extends StatelessWidget {
  const _SeeAll({required this.t, required this.onTap});

  final DashType t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'See all services of this component',
        onTap: onTap,
        excludeSemantics: true,
        child: InkWell(
          key: const ValueKey('see-all'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                widthFactor: 1,
                child:
                    Text('See all', style: t.style(14, FontWeight.w600, DashColors.link), maxLines: 1, softWrap: false),
              ),
            ),
          ),
        ),
      );
}

/// A row of a card: 12/18 dp padding and the line above it (not on the first row).
class _Row extends StatelessWidget {
  const _Row({super.key, required this.t, required this.child, this.first = false, this.trim = 0});

  final DashType t;
  final Widget child;
  final bool first;

  /// Taken off the top padding (under a heading with a link, [_ActionHeader.overhang]).
  final double trim;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: first
            ? const BoxDecoration()
            : const BoxDecoration(border: Border(top: BorderSide(color: DashColors.hairline))),
        child: Padding(
          padding: EdgeInsets.fromLTRB(t.gap(18), math.max(0.0, t.gap(12) - trim), t.gap(18), t.gap(12)),
          child: child,
        ),
      );
}

/// A label on the left (never wrapping) and its value on the right (wrapping when long).
class _Pair extends StatelessWidget {
  const _Pair({required this.t, required this.label, required this.value, this.first = false});

  final DashType t;
  final String label, value;
  final bool first;

  @override
  Widget build(BuildContext context) => _Row(
        key: ValueKey('row-${label.toLowerCase().replaceAll(' ', '-')}'),
        t: t,
        first: first,
        child: MergeSemantics(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.style(14, _regular, DashColors.secondary), maxLines: 1, softWrap: false),
            SizedBox(width: t.gap(12)),
            Expanded(
              child: Text(value,
                  key: const ValueKey('row-value'),
                  textAlign: TextAlign.right,
                  style: t.style(14, FontWeight.w600, DashColors.ink)),
            ),
          ]),
        ),
      );
}

/// "View receipt": the receipt of the last service, 48 dp high.
class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({required this.t, required this.onTap});

  final DashType t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'View receipt',
        onTap: onTap,
        excludeSemantics: true,
        child: InkWell(
          key: const ValueKey('view-receipt'),
          onTap: onTap,
          child: _Row(
            t: t,
            // the row is at least 48 dp high with its padding
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: math.max(0.0, 48 - 2 * t.gap(12))),
              child: Row(children: [
                AppIcon('receipt', color: DashColors.link, size: t.gap(16)),
                SizedBox(width: t.gap(8)),
                Flexible(child: Text('View receipt', style: t.style(14, FontWeight.w600, DashColors.link))),
              ]),
            ),
          ),
        ),
      );
}

/// The next service: the km and, when the rule has months, the date, in two equal columns.
class _NextService extends StatelessWidget {
  const _NextService({required this.t, required this.status});

  final DashType t;
  final ComponentStatus status;

  @override
  Widget build(BuildContext context) {
    final s = status;
    Widget column(String key, String label, String value) => Padding(
          padding: EdgeInsets.fromLTRB(t.gap(18), t.gap(4), t.gap(18), t.gap(14)),
          child: MergeSemantics(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: t.style(12, _regular, DashColors.secondary)),
              // one line: in a narrow column with large text the value shrinks rather than breaks
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    key: ValueKey(key),
                    style: t.style(18, FontWeight.w700, DashColors.ink),
                    maxLines: 1,
                    softWrap: false),
              ),
            ]),
          ),
        );
    final km = column('next-km', 'At odometer', keepTogether(fmtKm(s.nextKm)));
    if (s.rule.intervalMonths <= 0) return km;
    final date =
        column('next-date', s.rule.intervalKm > 0 ? 'Or by date' : 'By date', keepTogether(fmtDate(s.nextDate)));
    if (s.rule.intervalKm <= 0) return date;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: km),
        const SizedBox(width: 1, child: ColoredBox(color: DashColors.hairline)),
        Expanded(child: date),
      ]),
    );
  }
}
