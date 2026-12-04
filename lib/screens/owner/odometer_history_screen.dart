import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/motion.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import 'dashboard_screen.dart';
import 'dashboard_theme.dart';
import 'update_odometer_screen.dart';

// Odometer: the readings of the selected motorcycle (odometer_readings) as a chart and a timeline, in the family of
// the dashboard, Components and Service history (dark band, white cards). The reference
// (.review/reference/odometer_mockup.html) is drawn 360 dp wide; sizes follow the width as on those screens
// ([DashType], with [DashType.listReferenceWidth]).

/// The reference's regular text (400 in its HTML) is drawn a step heavier in its picture, as heavy as Medium
/// (as on My motorcycles, Components and Service history); its 500 to 800 match.
const _regular = FontWeight.w500;

const _fullMonths = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _shortMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "21 November 2026", as read out.
String _spokenDate(DateTime d) => '${d.day} ${_fullMonths[d.month - 1]} ${d.year}';

/// Whole calendar months from [from] to [to] (2 Feb to 4 Dec: 10).
int _fullMonthsBetween(DateTime from, DateTime to) {
  final a = dateOnly(from), b = dateOnly(to);
  var m = (b.year - a.year) * 12 + b.month - a.month;
  if (m > 0 && addMonths(a, m).isAfter(b)) m--;
  return math.max(0, m);
}

/// How long ago [d] was: "today", "yesterday", "13 days ago", "1 month ago", "4 months ago".
String relativeDay(DateTime d, {DateTime? now}) {
  final to = dateOnly(now ?? today());
  final days = to.difference(dateOnly(d)).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  final months = _fullMonthsBetween(d, to);
  if (months < 1) return '$days days ago';
  return months == 1 ? '1 month ago' : '$months months ago';
}

/// How long the odometer has been tracked, from the first reading [from] to [now]: "12 days", "10 mo",
/// "1 yr 2 mo", "2 yr"; [spoken]: "12 days", "10 months", "1 year 2 months".
String trackedTime(DateTime from, {DateTime? now, bool spoken = false}) {
  final to = dateOnly(now ?? today());
  final months = _fullMonthsBetween(from, to);
  if (months < 1) {
    final days = math.max(0, to.difference(dateOnly(from)).inDays);
    return days == 1 ? '1 day' : '$days days';
  }
  final years = months ~/ 12, rest = months % 12;
  if (spoken) {
    String unit(int n, String one) => n == 1 ? '1 $one' : '$n ${one}s';
    return [if (years > 0) unit(years, 'year'), if (rest > 0) unit(rest, 'month')].join(' ');
  }
  if (years == 0) return '$months mo';
  return rest == 0 ? '$years yr' : '$years yr $rest mo';
}

/// The time between two readings: "in 54 days", "in 1 day", "same day".
String readingGap(int days) => days <= 0 ? 'same day' : (days == 1 ? 'in 1 day' : 'in $days days');

/// Kilometres a month since [first], up to the current odometer [currentKm]: null while the readings span less
/// than 30 days (the formula of the earlier screen).
double? averagePerMonth(OdometerReading first, int currentKm, {DateTime? now}) {
  final days = dateOnly(now ?? today()).difference(dateOnly(first.recordedAt)).inDays;
  return days < 30 ? null : (currentKm - first.valueKm) / days * 30.44;
}

/// The top of the chart: a round number above the highest reading [km] (8,450: 9,000; 2,700: 3,000).
int chartMax(int km) {
  if (km <= 0) return 1000;
  var unit = math.pow(10, '$km'.length - 1).toInt();
  if (km / unit < 3 && unit >= 10) unit ~/= 2;
  return (km ~/ unit + 1) * unit;
}

/// A chart label: "0", "750", "4.5k", "9k", "12.5k".
String kmLabel(num km) {
  if (km < 1000) return '${km.round()}';
  var s = (km / 1000).toStringAsFixed(2);
  s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return '${s}k';
}

/// The chart read as one sentence: "Odometer from 0 kilometres in February 2026 to 8,450 kilometres in November
/// 2026" ([readings] newest first).
String chartSentence(List<OdometerReading> readings) {
  final first = readings.last, last = readings.first;
  String at(OdometerReading r) =>
      '${fmtNum(r.valueKm)} kilometres in ${_fullMonths[r.recordedAt.month - 1]} ${r.recordedAt.year}';
  return 'Odometer from ${at(first)} to ${at(last)}';
}

/// The years of the readings: "2026", "2025–2026".
String yearRange(List<OdometerReading> readings) {
  final years = readings.map((r) => r.recordedAt.year);
  final lo = years.reduce(math.min), hi = years.reduce(math.max);
  return lo == hi ? '$lo' : '$lo–$hi';
}

/// One reading of the timeline, with what it is compared with.
class ReadingRow {
  const ReadingRow({required this.reading, this.previous, this.atService = false, this.by});

  final OdometerReading reading;

  /// The reading before it (null: the starting reading).
  final OdometerReading? previous;

  /// A service of the motorcycle was recorded the same day at the same odometer.
  final bool atService;

  /// Who saved it, when that is not the current user.
  final String? by;

  bool get starting => previous == null;
  int get deltaKm => reading.valueKm - (previous?.valueKm ?? reading.valueKm);
  int get days => previous == null ? 0 : dateOnly(reading.recordedAt).difference(dateOnly(previous!.recordedAt)).inDays;

  /// "8,450 kilometres on 21 November 2026, 1,750 kilometres more in 54 days".
  String get sentence {
    final parts = <String>['${fmtNum(reading.valueKm)} kilometres on ${_spokenDate(reading.recordedAt)}'];
    if (starting) {
      parts.add('starting reading, when the motorcycle was added');
    } else {
      parts.add('${fmtNum(deltaKm)} kilometres more ${days <= 0 ? 'the same day' : readingGap(days)}');
      if (atService) parts.add('at a service');
      if (by != null) parts.add('recorded by $by');
    }
    return parts.join(', ');
  }
}

/// The rows of the timeline for [readings] (newest first): what each adds to the one before it, whether a service
/// of [records] matches it (same day, same odometer), and who saved it when not [myUserId] ([names]: user id to
/// name, as the app knows them from the service records; others are "Mechanic").
List<ReadingRow> readingRows(
  List<OdometerReading> readings,
  List<ServiceRecord> records, {
  required String? myUserId,
  Map<String, String> names = const {},
}) =>
    [
      for (final (i, r) in readings.indexed)
        ReadingRow(
          reading: r,
          previous: i + 1 < readings.length ? readings[i + 1] : null,
          atService: records.any((s) => dateOnly(s.serviceDate) == dateOnly(r.recordedAt) && s.odometerKm == r.valueKm),
          by: r.recordedBy == null || r.recordedBy == myUserId ? null : (names[r.recordedBy] ?? 'Mechanic'),
        ),
    ];

/// Odometer history of the selected motorcycle: the dark band (the current reading, the average, the readings and
/// how long they go back, Update odometer), the distance over time, and every reading, newest first. The oldest
/// reading was saved when the motorcycle was added.
class OdometerHistoryScreen extends StatefulWidget {
  const OdometerHistoryScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
        builder: (_) => const OdometerHistoryScreen(),
        settings: const RouteSettings(name: '/odometer-history'),
      );

  static const title = 'Odometer';
  static const updateLabel = 'Update odometer';
  static const startTag = 'Starting reading';
  static const footer = "A reading can't go below the one before it. Each new reading updates the service schedule.";

  @override
  State<OdometerHistoryScreen> createState() => _OdometerHistoryScreenState();
}

class _OdometerHistoryScreenState extends State<OdometerHistoryScreen> with SingleTickerProviderStateMixin {
  /// The line draws in once, in about 600 ms.
  static final _drawIn = Motion.long + Motion.micro;

  late final AnimationController _draw = AnimationController(vsync: this, duration: _drawIn);
  late final Animation<double> _drawn = CurvedAnimation(parent: _draw, curve: Motion.standard);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        _draw.value = 1;
      } else {
        _draw.forward();
      }
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final moto = app.selected;
    if (moto == null) return const Scaffold(body: SizedBox.shrink());
    final t = DashType.of(context, reference: DashType.listReferenceWidth);
    final insets = MediaQuery.paddingOf(context);
    final first = app.firstReadingOf(moto);
    final all = app.readingsFor(moto);
    final readings = all.isEmpty ? [first] : all;
    final records = app.recordsFor(moto);
    // names of mechanics are known from the service records they saved
    final names = {
      for (final r in records)
        if (r.recordedByUserId != null && r.recordedByName != null) r.recordedByUserId!: r.recordedByName!,
    };
    final rows = readingRows(readings, records, myUserId: app.currentUser?.userId, names: names);
    final side = t.gap(dashPageSide);

    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Band(
        t: t,
        // the plate never breaks inside
        subtitle: '${app.catalogOf(moto).name} · ${moto.plateNumber.replaceAll(' ', ' ')}',
        km: moto.currentOdometer,
        updatedAt: moto.odometerUpdatedAt,
        average: averagePerMonth(first, moto.currentOdometer),
        count: readings.length,
        since: first.recordedAt,
        onBack: () => Navigator.of(context).maybePop(),
        onUpdate: () => Navigator.of(context).push(UpdateOdometerScreen.route()),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(side, t.gap(16), side, t.gap(4)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (readings.length >= 2) _ChartCard(t: t, readings: readings, drawn: _drawn),
          Semantics(
            header: true,
            child: Padding(
              padding: EdgeInsets.fromLTRB(t.gap(4), t.gap(readings.length >= 2 ? 18 : 2), t.gap(4), t.gap(10)),
              child: Text('Readings', style: t.style(15, FontWeight.w700, DashColors.ink)),
            ),
          ),
          Container(
            key: const ValueKey('readings-card'),
            decoration: _cardDecoration(t),
            padding: EdgeInsets.fromLTRB(t.gap(16), t.gap(16), t.gap(16), 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, row) in rows.indexed)
                _ReadingEntry(key: ValueKey('reading-${row.reading.readingId}'), t: t, row: row, newest: i == 0),
            ]),
          ),
          _Footer(t: t),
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

BoxDecoration _cardDecoration(DashType t) => BoxDecoration(
      color: DashColors.card,
      borderRadius: BorderRadius.circular(t.gap(dashCardRadius)),
      border: Border.all(color: DashColors.cardBorder),
    );

/// The dark band: back, "Odometer", the motorcycle, the current reading and when it was saved, the stats and
/// Update odometer.
class _Band extends StatelessWidget {
  const _Band({
    required this.t,
    required this.subtitle,
    required this.km,
    required this.updatedAt,
    required this.average,
    required this.count,
    required this.since,
    required this.onBack,
    required this.onUpdate,
  });

  final DashType t;
  final String subtitle;
  final int km;
  final DateTime updatedAt;

  /// Kilometres a month (null: the readings span less than 30 days), how many readings, since when.
  final double? average;
  final int count;
  final DateTime since;
  final VoidCallback onBack, onUpdate;

  /// Space between the status bar and the back button's ring, as on Components and Service history.
  static const top = 16.0;

  @override
  Widget build(BuildContext context) {
    final ring = t.gap(42);
    // the button takes 48 dp: beyond its ring on each side
    final slop = math.max(0.0, (48 - ring) / 2);
    // Update odometer is 46 dp high; its target 48
    final buttonSlop = math.max(0.0, (48 - t.gap(46)) / 2);
    final ago = relativeDay(updatedAt);
    final avg = average;
    return ColoredBox(
      color: DashColors.hero,
      child: Padding(
        padding:
            EdgeInsets.fromLTRB(dashHeroSide, t.gap(top) - slop, dashHeroSide, math.max(0.0, t.gap(22) - buttonSlop)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Transform.translate(
              offset: Offset(-slop, 0),
              child: _BackButton(size: ring, t: t, onTap: onBack),
            ),
          ),
          SizedBox(height: t.gap(16) - slop),
          Semantics(
            header: true,
            child: Text(OdometerHistoryScreen.title,
                style: t.style(28, FontWeight.w800, DashColors.onHero, spacing: -0.5, height: 1.2)),
          ),
          SizedBox(height: t.gap(4)),
          Text(subtitle, key: const ValueKey('motorcycle-line'), style: t.style(14, _regular, DashColors.onHero72)),
          SizedBox(height: t.gap(16)),
          Semantics(
            container: true,
            label: 'Current reading ${fmtNum(km)} kilometres, updated ${_spokenDate(updatedAt)}, $ago',
            excludeSemantics: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Current reading', style: t.style(13, _regular, DashColors.onHero72)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(children: [
                    // the space is the number's, as in the reference (it sets the gap before "km")
                    TextSpan(text: '${fmtNum(km)} '),
                    TextSpan(text: 'km', style: t.style(20, FontWeight.w700, DashColors.onHero)),
                  ]),
                  key: const ValueKey('current-value'),
                  style: t.style(40, FontWeight.w800, DashColors.onHero, spacing: -1, height: 1.1),
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
              SizedBox(height: t.gap(3)),
              Text(
                'Updated ${keepTogether(fmtDate(updatedAt))} · $ago',
                key: const ValueKey('updated'),
                style: t.style(13, _regular, DashColors.onHero70),
              ),
            ]),
          ),
          SizedBox(height: t.gap(16)),
          _Stats(t: t, values: [
            (
              'stat-average',
              avg == null ? '—' : fmtNum(avg),
              'km / month',
              avg == null ? 'Kilometres a month: not known yet' : '${fmtNum(avg)} kilometres a month on average',
            ),
            (
              'stat-readings',
              '$count',
              count == 1 ? 'reading' : 'readings',
              '$count ${count == 1 ? 'reading' : 'readings'}'
            ),
            ('stat-tracked', trackedTime(since), 'tracked', 'Tracked for ${trackedTime(since, spoken: true)}'),
          ]),
          SizedBox(height: math.max(0.0, t.gap(18) - buttonSlop)),
          FilledButton(
            key: const ValueKey('update-odometer'),
            onPressed: onUpdate,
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
              AppIcon('gauge', color: Colors.white, size: t.gap(18)),
              SizedBox(width: t.gap(8)),
              Flexible(
                child: Text(OdometerHistoryScreen.updateLabel,
                    style: t.style(15, FontWeight.w600, Colors.white, height: 1.25), maxLines: 1, softWrap: false),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A 42 dp ring with the white back arrow, taking the taps 48 dp wide (as on Components and Service history).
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

/// Three equal columns under a line (as on Service history): the average, the readings, the time tracked. The
/// values never wrap: when one does not fit its column they all go a step smaller, and below that they shrink.
class _Stats extends StatelessWidget {
  const _Stats({required this.t, required this.values});

  final DashType t;

  /// Key, value, label, the column read out.
  final List<(String, String, String, String)> values;

  /// The column gap after a line between columns.
  static const pad = 14.0;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final label = t.style(12, _regular, DashColors.onHero65);
    return LayoutBuilder(builder: (context, c) {
      // as in the reference's flex columns: the lines and the space after them are outside the equal thirds
      final column = (c.maxWidth - 2 * (1 + t.gap(pad))) / 3;
      double width(String text, TextStyle style) =>
          (TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: scaler)
                ..layout())
              .width;
      TextStyle valueStyle(double sp) => t.style(sp, FontWeight.w800, DashColors.onHero, height: 1.2, tabular: true);
      final sp = values.every((v) => width(v.$2, valueStyle(20)) <= column - 2) ? 20.0 : 18.0;
      final value = valueStyle(sp);
      return Container(
        key: const ValueKey('stats'),
        padding: EdgeInsets.only(top: t.gap(14)),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: DashColors.onHeroLine))),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, v) in values.indexed) ...[
              if (i > 0) ...[
                SizedBox(width: 1, child: ColoredBox(color: DashColors.onHeroLine)),
                SizedBox(width: t.gap(pad)),
              ],
              Expanded(
                child: Semantics(
                  label: v.$4,
                  excludeSemantics: true,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(v.$2, key: ValueKey(v.$1), style: value, maxLines: 1, softWrap: false),
                    ),
                    SizedBox(height: t.gap(2)),
                    Text(v.$3, style: label),
                  ]),
                ),
              ),
            ],
          ]),
        ),
      );
    });
  }
}

/// "Distance over time" and the years, over the chart.
class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.t, required this.readings, required this.drawn});

  final DashType t;
  final List<OdometerReading> readings;
  final Animation<double> drawn;

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('chart-card'),
        decoration: _cardDecoration(t),
        padding: EdgeInsets.fromLTRB(t.gap(16), t.gap(14), t.gap(16), t.gap(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(child: Text('Distance over time', style: t.style(15, FontWeight.w700, DashColors.ink))),
            SizedBox(width: t.gap(8)),
            Text(yearRange(readings),
                key: const ValueKey('chart-years'), style: t.style(13, _regular, DashColors.secondary), maxLines: 1),
          ]),
          SizedBox(height: t.gap(8)),
          _Chart(t: t, readings: readings, drawn: drawn),
        ]),
      );
}

/// The readings over time, drawn as in the reference's 280 x 118 picture and scaled to the card's width; one
/// label for screen readers.
class _Chart extends StatelessWidget {
  const _Chart({required this.t, required this.readings, required this.drawn});

  final DashType t;
  final List<OdometerReading> readings;
  final Animation<double> drawn;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final label = t.style(10, _regular, DashColors.secondary);
    return LayoutBuilder(builder: (context, c) {
      final s = c.maxWidth / 280;
      final lineH = (TextPainter(
        text: TextSpan(text: 'Feb', style: label),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout())
          .height;
      // the plot ends 100 units down, the month labels 5 under it
      final height = 105 * s + lineH;
      return Semantics(
        key: const ValueKey('chart'),
        container: true,
        image: true,
        label: chartSentence(readings),
        excludeSemantics: true,
        child: CustomPaint(
          size: Size(c.maxWidth, height),
          painter: OdometerChartPainter(
            readings: readings,
            label: label,
            scaler: scaler,
            progress: drawn,
          ),
        ),
      );
    });
  }
}

/// The chart: guides at 0, half and the top ([chartMax]) with their labels on the left, the line of the readings
/// (time across, real dates) with the area under it, a dot on each reading (filled on the newest) and up to five
/// month labels along the bottom. [progress] draws the line in from the left.
class OdometerChartPainter extends CustomPainter {
  OdometerChartPainter({required this.readings, required this.label, required this.scaler, required this.progress})
      : super(repaint: progress);

  /// Newest first.
  final List<OdometerReading> readings;
  final TextStyle label;
  final TextScaler scaler;
  final Animation<double> progress;

  TextPainter _text(String s) =>
      TextPainter(text: TextSpan(text: s, style: label), textDirection: TextDirection.ltr, textScaler: scaler)
        ..layout();

  /// The month labels: "Feb", "May", ... as (text, date), evenly chosen over the months of the readings (the
  /// first and the last month when it can); within one month, the first and the last date.
  static List<(String, DateTime)> monthTicks(DateTime first, DateTime last) {
    final months = <DateTime>[];
    for (var m = DateTime(first.year, first.month); !m.isAfter(last); m = DateTime(m.year, m.month + 1)) {
      months.add(m);
    }
    if (months.length < 2) {
      final a = dateOnly(first), b = dateOnly(last);
      String day(DateTime d) => '${d.day} ${_shortMonths[d.month - 1]}';
      return [(day(a), a), if (b != a) (day(b), b)];
    }
    final step = ((months.length - 1) / 4).ceil();
    return [
      for (var i = 0; i < months.length; i += step)
        (_shortMonths[months[i].month - 1], months[i].isBefore(first) ? first : months[i]),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (readings.length < 2) return;
    final s = size.width / 280;
    final points = readings.reversed.toList();
    final top = chartMax(points.map((r) => r.valueKm).reduce(math.max));

    // the guides and their labels
    final yLabels = [
      for (final v in [0, top / 2, top]) _text(kmLabel(v))
    ];
    final left = math.max(22 * s, yLabels.map((p) => p.width).reduce(math.max) + 4 * s);
    final right = 272 * s, end = 270 * s;
    final yTop = 15 * s, yBase = 100 * s;
    double y(num km) => yBase - (yBase - yTop) * km / top;
    canvas.drawLine(
        Offset(left, yBase),
        Offset(right, yBase),
        Paint()
          ..color = DashColors.cardBorder
          ..strokeWidth = s);
    final dashed = Paint()
      ..color = DashColors.track
      ..strokeWidth = s;
    for (final gy in [y(top / 2), yTop]) {
      for (var x = left; x < right; x += 6 * s) {
        canvas.drawLine(Offset(x, gy), Offset(math.min(x + 3 * s, right), gy), dashed);
      }
    }
    for (final (i, gy) in [yBase, y(top / 2), yTop].indexed) {
      yLabels[i].paint(canvas, Offset(0, gy - yLabels[i].height / 2));
    }

    // time across
    final t0 = points.first.recordedAt, t1 = points.last.recordedAt;
    final span = t1.difference(t0).inMinutes;
    double x(DateTime d) => left + (end - left) * (span == 0 ? 0 : d.difference(t0).inMinutes / span);
    final at = [
      for (final (i, r) in points.indexed)
        Offset(span == 0 ? left + (end - left) * i / (points.length - 1) : x(r.recordedAt), y(r.valueKm)),
    ];

    // month labels, never overlapping
    final labelTop = yBase + 5 * s;
    var prevEnd = double.negativeInfinity;
    for (final (text, date) in monthTicks(t0, t1)) {
      final p = _text(text);
      // a label starts at its month (the first at the first reading); the last one ends at the plot's edge
      final start = span == 0 ? left : x(date);
      final double lx = start.clamp(left, math.max(left, right - p.width));
      if (lx < prevEnd + 6 * s) continue;
      p.paint(canvas, Offset(lx, labelTop));
      prevEnd = lx + p.width;
    }

    // the line and the area under it, drawn in up to [progress]
    final line = Path()..moveTo(at.first.dx, at.first.dy);
    for (final p in at.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    final f = progress.value.clamp(0.0, 1.0);
    final metric = line.computeMetrics().first;
    final drawnLength = metric.length * f;
    final head = metric.getTangentForOffset(drawnLength)?.position ?? at.first;
    final area = Path.from(line)
      ..lineTo(at.last.dx, yBase)
      ..lineTo(at.first.dx, yBase)
      ..close();
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, head.dx, size.height));
    canvas.drawPath(area, Paint()..color = DashColors.accent.withValues(alpha: 0.08));
    canvas.restore();
    canvas.drawPath(
      metric.extractPath(0, drawnLength),
      Paint()
        ..color = DashColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * s
        ..strokeJoin = StrokeJoin.round,
    );

    // a dot on each reading the line has reached
    final ring = Paint()
      ..color = DashColors.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * s;
    final fill = Paint()..color = DashColors.card;
    for (final (i, p) in at.indexed) {
      if (p.dx > head.dx + 0.5) break;
      if (i == at.length - 1) {
        if (f >= 1) canvas.drawCircle(p, 4.5 * s, Paint()..color = DashColors.accent);
      } else {
        canvas.drawCircle(p, 3 * s, fill);
        canvas.drawCircle(p, 3 * s, ring);
      }
    }
  }

  @override
  bool shouldRepaint(OdometerChartPainter old) =>
      old.readings != readings || old.label != label || old.scaler != scaler || old.progress != progress;
}

/// One reading: the rail (its dot and the line down to the next one) and two lines, the odometer and what it
/// added, the date and the time since the reading before it.
class _ReadingEntry extends StatelessWidget {
  const _ReadingEntry({super.key, required this.t, required this.row, required this.newest});

  final DashType t;
  final ReadingRow row;
  final bool newest;

  @override
  Widget build(BuildContext context) {
    final r = row.reading;
    final small = t.style(13, _regular, DashColors.secondary);
    final date = keepTogether(fmtDate(r.recordedAt));
    final Widget right = row.starting
        ? Container(
            key: const ValueKey('tag-start'),
            padding: EdgeInsets.symmetric(horizontal: t.gap(9), vertical: t.gap(3)),
            decoration: BoxDecoration(color: DashColors.tag, borderRadius: BorderRadius.circular(t.gap(6))),
            child: Text(OdometerHistoryScreen.startTag,
                style: t.style(12, FontWeight.w500, DashColors.muted), maxLines: 1, softWrap: false),
          )
        : Text('+${keepTogether(fmtKm(row.deltaKm))}',
            key: const ValueKey('reading-delta'),
            style: t.style(14, FontWeight.w600, DashColors.ink),
            maxLines: 1,
            softWrap: false);
    final notes = [
      if (!row.starting && row.atService) 'at service',
      if (!row.starting && row.by != null) 'by ${row.by}',
    ];
    final line2 = row.starting
        ? Text('$date · when the motorcycle was added', key: const ValueKey('reading-date'), style: small)
        : Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: date),
                  // a note never breaks inside, and its separator goes with it
                  for (final n in notes) ...[
                    const TextSpan(text: ' · '),
                    TextSpan(text: n.replaceAll(' ', ' '), style: const TextStyle(color: DashColors.link)),
                  ],
                ]),
                key: const ValueKey('reading-date'),
                style: small,
              ),
            ),
            SizedBox(width: t.gap(8)),
            Text(readingGap(row.days), key: const ValueKey('reading-gap'), style: small, maxLines: 1, softWrap: false),
          ]);

    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ExcludeSemantics(child: _Rail(t: t, newest: newest, starting: row.starting)),
        SizedBox(width: t.gap(14)),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: t.gap(16)),
            child: Semantics(
              container: true,
              label: row.sentence,
              excludeSemantics: true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Expanded(
                    child: Text(keepTogether(fmtKm(r.valueKm)),
                        key: const ValueKey('reading-km'), style: t.style(18, FontWeight.w700, DashColors.ink)),
                  ),
                  SizedBox(width: t.gap(8)),
                  right,
                ]),
                line2,
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// A 12 dp dot (a ring, filled for the newest reading, grey for the starting one) and the line down to the next
/// reading.
class _Rail extends StatelessWidget {
  const _Rail({required this.t, required this.newest, required this.starting});

  final DashType t;
  final bool newest, starting;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: t.gap(14),
        child: Column(children: [
          SizedBox(height: t.gap(6)),
          Container(
            key: ValueKey(starting ? 'dot-start' : (newest ? 'dot-latest' : 'dot')),
            width: t.gap(12),
            height: t.gap(12),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: newest && !starting ? DashColors.accent : DashColors.card,
              border: Border.all(
                color: starting ? DashColors.secondary : DashColors.accent,
                width: 2,
              ),
            ),
          ),
          if (!starting) ...[
            SizedBox(height: t.gap(3)),
            const Expanded(
                child: SizedBox(key: ValueKey('rail-line'), width: 2, child: ColoredBox(color: DashColors.rail))),
          ],
        ]),
      );
}

/// The rule of the readings, in one plain line under the card.
class _Footer extends StatelessWidget {
  const _Footer({required this.t});

  final DashType t;

  @override
  Widget build(BuildContext context) {
    final style = t.style(13, _regular, DashColors.secondary, height: 1.5);
    final scaler = MediaQuery.textScalerOf(context);
    final icon = t.gap(16);
    // the icon sits on the middle of the first line
    final line = scaler.scale(style.fontSize!) * 1.5;
    return Padding(
      key: const ValueKey('footer'),
      padding: EdgeInsets.fromLTRB(t.gap(6), t.gap(14), t.gap(6), t.gap(22)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: EdgeInsets.only(top: math.max(0.0, (line - icon) / 2)),
          child: AppIcon('info', color: DashColors.accent, size: icon),
        ),
        SizedBox(width: t.gap(8)),
        Expanded(child: Text(OdometerHistoryScreen.footer, style: style)),
      ]),
    );
  }
}
