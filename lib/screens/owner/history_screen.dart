import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/motion.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/common.dart';
import 'component_status_screen.dart';
import 'dashboard_screen.dart';
import 'dashboard_theme.dart';
import 'record_maintenance_screen.dart';
import 'sheets.dart';

// Service history: the records of the selected motorcycle as a timeline, in the family of the dashboard, My
// motorcycles and Components (dark band, white cards). The reference (.review/reference/history_mockup.html) is
// drawn 360 dp wide; sizes follow the width as on those screens ([DashType], with [DashType.listReferenceWidth]).

/// The reference's regular text (400 in its HTML) is drawn a step heavier in its picture, as heavy as Medium
/// (as on My motorcycles and Components); its 500 to 800 match.
const _regular = FontWeight.w500;

const _fullMonths = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// The short name of [d]'s month ("Sep").
String _monthShort(DateTime d) => fmtDate(d).split(' ')[1];

/// "Gear Oil, Air Filter" and how many more (the title shows two names at most).
(String, int) historyTitle(List<String> names) => (names.take(2).join(', '), math.max(0, names.length - 2));

/// Who did the work, as in [recordedByText] without its "Mechanic" prefix: "Eko Saputra · AHASS Sudirman",
/// "You · self-service", "You · at AHASS Sudirman".
String historyWho(ServiceRecord r, String? myUserId) {
  if (!r.byMechanic) return recordedByText(r, myUserId);
  final name = r.recordedByName?.trim();
  return [
    if (name != null && name.isNotEmpty) name else 'Mechanic',
    if (r.atWorkshop) r.workshopName!.trim(),
  ].join(' · ');
}

/// Up to two initials of a mechanic's name ("ES").
String initialsOf(String? name) {
  final words = (name ?? '').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  final letters = words.take(2).map((w) => w.characters.first.toUpperCase()).join();
  return letters.isEmpty ? 'M' : letters;
}

/// The record read as one sentence: "28 September 2026, Engine Oil, replaced engine oil, at 6,700 kilometres, by
/// Eko Saputra, AHASS Sudirman. Latest."
String historySentence(ServiceRecord r, List<String> names, String who, {required bool latest}) {
  final d = r.serviceDate;
  final spokenNames =
      names.length < 2 ? names.join() : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  String? work;
  if (names.length > 1) {
    work = '${names.length} parts';
  } else {
    final w = r.description.trim();
    if (w.isNotEmpty) work = w[0].toLowerCase() + w.substring(1);
  }
  final by = who.replaceAll(' · ', ', ');
  return [
        '${d.day} ${_fullMonths[d.month - 1]} ${d.year}',
        spokenNames,
        if (work != null) work,
        'at ${fmtNum(r.odometerKm)} kilometres',
        'by ${by.startsWith('You') ? 'you${by.substring(3)}' : by}',
      ].join(', ') +
      (latest ? '. Latest.' : '.');
}

/// [records] (newest first) in runs of one year each, in the same order: a new run starts where the year changes.
List<(int, List<ServiceRecord>)> groupByYear(List<ServiceRecord> records) {
  final groups = <(int, List<ServiceRecord>)>[];
  for (final r in records) {
    final year = r.serviceDate.year;
    if (groups.isEmpty || groups.last.$1 != year) groups.add((year, []));
    groups.last.$2.add(r);
  }
  return groups;
}

/// Maintenance history of the selected motorcycle: the dark band (the summary and Record service), the component
/// filters, and the records grouped by year, newest first. Everything comes from [AppState.recordsFor].
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.filter});

  /// The component whose records are shown first (null: all).
  final String? filter;

  static Route<void> route({String? filter}) => MaterialPageRoute(
        builder: (_) => HistoryScreen(filter: filter),
        settings: const RouteSettings(name: '/history'),
      );

  static const title = 'Service history';
  static const recordLabel = 'Record service';
  static const emptyTitle = 'No service recorded yet.';
  static const emptyBody = 'Record the first service to start the history.';

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> with SingleTickerProviderStateMixin {
  /// Records come in [Motion.cardStagger] apart (a fade and a rise); from the [_maxStagger]th on together.
  static const _maxStagger = 8;

  /// How far a record rises as it comes in.
  static const _rise = 12.0;

  late String? _filter = widget.filter;
  late final AnimationController _enter =
      AnimationController(vsync: this, duration: Motion.cardIn + Motion.cardStagger * (_maxStagger - 1));
  final _chips = ScrollController();
  final _selectedChip = GlobalKey();
  bool _started = false;

  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _play();
      // the chip of the filter the screen opens with is shown
      if (_filter != null) WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelectedChip());
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    _chips.dispose();
    super.dispose();
  }

  void _play() {
    if (_reduced) {
      _enter.value = 1;
    } else {
      _enter.forward(from: 0);
    }
  }

  void _select(String? key) {
    if (key == _filter) return;
    setState(() => _filter = key);
    _play();
  }

  void _revealSelectedChip() {
    final box = _selectedChip.currentContext?.findRenderObject();
    if (!mounted || box == null || !_chips.hasClients) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    // as little as needed: not at all when the chip shows whole, else to it and the row's side margin past it
    final p = _chips.position;
    final margin = DashType.of(context, reference: DashType.listReferenceWidth).gap(16);
    final toStart = viewport.getOffsetToReveal(box, 0).offset - margin;
    final toEnd = viewport.getOffsetToReveal(box, 1).offset + margin;
    final double lo = math.min(toStart, toEnd), hi = math.max(toStart, toEnd);
    final double target = p.pixels.clamp(lo, hi);
    _chips.jumpTo(target.clamp(p.minScrollExtent, p.maxScrollExtent));
  }

  /// The part of [_enter] of the [index]th record (curve [Motion.decelerate]).
  Animation<double> _phase(int index) {
    final total = _enter.duration!.inMicroseconds;
    final start = Motion.cardStagger * math.min(index, _maxStagger - 1);
    return CurvedAnimation(
      parent: _enter,
      curve: Interval(start.inMicroseconds / total, math.min(1.0, (start + Motion.cardIn).inMicroseconds / total),
          curve: Motion.decelerate),
    );
  }

  Widget _entering(int index, Widget child) {
    final a = _phase(index);
    return AnimatedBuilder(
      animation: a,
      builder: (context, child) => Opacity(
        opacity: a.value,
        child: Transform.translate(offset: Offset(0, _rise * (1 - a.value)), child: child),
      ),
      child: child,
    );
  }

  Future<void> _rate(ServiceRecord r) async {
    final ok = await showRateMechanic(context, r);
    if (!ok || !mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Thanks! Your review was sent to the mechanic.')));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final moto = app.selected;
    if (moto == null) return const Scaffold(body: SizedBox.shrink());
    final t = DashType.of(context, reference: DashType.listReferenceWidth);
    final insets = MediaQuery.paddingOf(context);
    final rules = app.rulesFor(moto);
    final names = {for (final r in rules) r.componentKey: r.componentName};
    final all = app.recordsFor(moto);
    final newest = all.firstOrNull;
    final records = _filter == null ? all : all.where((r) => r.covers(_filter!)).toList();
    final side = t.gap(16);
    final me = app.currentUser?.userId;

    // the timeline: a year label where the year changes, then the records
    final timeline = <Widget>[];
    var i = 0;
    for (final (year, group) in groupByYear(records)) {
      timeline.add(_entering(
        i,
        Semantics(
          header: true,
          child: Padding(
            key: ValueKey('year-$year'),
            padding: EdgeInsets.fromLTRB(side, t.gap(12), side, t.gap(8)),
            child: Text('$year', style: t.style(13, FontWeight.w700, DashColors.link)),
          ),
        ),
      ));
      for (final r in group) {
        final mine = app.canRate(r) ? app.myReviewOf(r.mechanicId!) : null;
        timeline.add(_entering(
          i,
          _Entry(
            key: ValueKey('record-${r.recordId}'),
            t: t,
            record: r,
            names: [for (final k in r.componentKeys) names[k] ?? k],
            who: historyWho(r, me),
            latest: identical(r, newest),
            last: identical(r, records.last),
            canRate: app.canRate(r) && mine == null,
            rated: mine?.rating,
            onReceipt: () => showReceipt(context, r),
            onRate: () => _rate(r),
          ),
        ));
        i++;
      }
    }

    Widget emptyNote(String title, String body) => Padding(
          key: const ValueKey('history-empty'),
          padding: EdgeInsets.fromLTRB(side, t.gap(18), side, t.gap(8)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: t.style(15, FontWeight.w700, DashColors.ink, height: 1.35)),
            SizedBox(height: t.gap(4)),
            Text(body, style: t.style(14, _regular, DashColors.muted, height: 1.4)),
          ]),
        );

    final first = app.firstReadingOf(moto);
    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Band(
        t: t,
        // the items never break inside; a separator goes with the item after it
        subtitle: [
          app.catalogOf(moto).name,
          moto.plateNumber.replaceAll(' ', ' '),
          keepTogether(fmtKm(moto.currentOdometer)),
        ].join(' · '),
        count: all.length,
        last: newest == null ? null : shortDate(newest.serviceDate),
        since: newest == null ? null : math.max(0, moto.currentOdometer - newest.odometerKm),
        onBack: () => Navigator.of(context).maybePop(),
        onRecord: () => Navigator.of(context).push(RecordMaintenanceScreen.route({})),
      ),
      _Filters(
        t: t,
        controller: _chips,
        selectedKey: _selectedChip,
        reduced: _reduced,
        selected: _filter,
        chips: [
          (null, 'All', all.length),
          for (final r in rules) (r.componentKey, r.componentName, all.where((x) => x.covers(r.componentKey)).length),
        ],
        onSelect: _select,
      ),
      if (all.isEmpty)
        emptyNote(HistoryScreen.emptyTitle, HistoryScreen.emptyBody)
      else if (records.isEmpty)
        emptyNote(
          'No service recorded for ${names[_filter] ?? _filter} yet.',
          'Its status is counted from the first odometer reading '
              '(${keepTogether(fmtKm(first.valueKm))}, ${keepTogether(fmtDate(first.recordedAt))}).',
        )
      else
        ...timeline,
      SizedBox(height: t.gap(12) + insets.bottom),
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

/// The dark band: back, "Service history", the motorcycle, the summary (services, last service, km since) and
/// Record service.
class _Band extends StatelessWidget {
  const _Band({
    required this.t,
    required this.subtitle,
    required this.count,
    required this.last,
    required this.since,
    required this.onBack,
    required this.onRecord,
  });

  final DashType t;
  final String subtitle;
  final int count;

  /// The date of the newest record and the km since it (null without records).
  final String? last;
  final int? since;
  final VoidCallback onBack, onRecord;

  /// Space between the status bar and the back button's ring, as on Components.
  static const top = 16.0;

  @override
  Widget build(BuildContext context) {
    final ring = t.gap(42);
    // the button takes 48 dp: beyond its ring on each side
    final slop = math.max(0.0, (48 - ring) / 2);
    // Record service is 46 dp high; its target 48
    final buttonSlop = math.max(0.0, (48 - t.gap(46)) / 2);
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
            child: Text(HistoryScreen.title,
                style: t.style(28, FontWeight.w800, DashColors.onHero, spacing: -0.5, height: 1.2)),
          ),
          SizedBox(height: t.gap(4)),
          Text(subtitle, key: const ValueKey('motorcycle-line'), style: t.style(14, _regular, DashColors.onHero72)),
          SizedBox(height: t.gap(18)),
          _Summary(t: t, count: count, last: last, since: since),
          SizedBox(height: math.max(0.0, t.gap(18) - buttonSlop)),
          FilledButton(
            key: const ValueKey('record-service'),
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
              AppIcon('plus', color: Colors.white, size: t.gap(18)),
              SizedBox(width: t.gap(8)),
              Flexible(
                child: Text(HistoryScreen.recordLabel,
                    style: t.style(15, FontWeight.w600, Colors.white, height: 1.25), maxLines: 1, softWrap: false),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A 42 dp ring with the white back arrow, taking the taps 48 dp wide (as on Components).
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

/// Three equal columns under a line: how many services, the last one's date, the km since. The values never
/// wrap: when one does not fit its column they all go a step smaller, and below that they shrink to fit.
class _Summary extends StatelessWidget {
  const _Summary({required this.t, required this.count, required this.last, required this.since});

  final DashType t;
  final int count;
  final String? last;
  final int? since;

  /// The column gap after a line between columns.
  static const pad = 14.0;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final values = [
      ('summary-count', '$count', count == 1 ? 'service' : 'services', '$count ${count == 1 ? 'service' : 'services'}'),
      ('summary-last', last ?? '—', 'last service', last == null ? 'No last service' : 'Last service $last'),
      (
        'summary-since',
        since == null ? '—' : fmtNum(since!),
        'km since',
        since == null ? 'No kilometres since' : '${fmtNum(since!)} kilometres since',
      ),
    ];
    final label = t.style(12, _regular, DashColors.onHero65);
    return LayoutBuilder(builder: (context, c) {
      // as in the reference's flex columns: the lines and the space after them are outside the equal thirds
      final column = (c.maxWidth - 2 * (1 + t.gap(pad))) / 3;
      double width(String text, TextStyle style) =>
          (TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: scaler)
                ..layout())
              .width;
      bool fits(double sp) {
        final style = t.style(sp, FontWeight.w800, DashColors.onHero, height: 1.2, tabular: true);
        return [
          for (final v in values) width(v.$2, style) <= column - 2,
        ].every((ok) => ok);
      }

      final sp = fits(21) ? 21.0 : 18.0;
      final value = t.style(sp, FontWeight.w800, DashColors.onHero, height: 1.2, tabular: true);
      return Container(
        key: const ValueKey('summary'),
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

/// The component filters: one row that scrolls sideways (the last chip cut at the screen's edge), "All · 4" then
/// one chip per component of the model with its number of records.
class _Filters extends StatelessWidget {
  const _Filters({
    required this.t,
    required this.controller,
    required this.selectedKey,
    required this.reduced,
    required this.selected,
    required this.chips,
    required this.onSelect,
  });

  final DashType t;
  final ScrollController controller;
  final GlobalKey selectedKey;
  final bool reduced;
  final String? selected;

  /// Component key (null: all), name, number of records.
  final List<(String?, String, int)> chips;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    // 36 dp and the 1 dp border around it, as the reference draws it
    final chip = t.gap(38);
    // each chip takes the taps 48 dp high
    final slop = math.max(0.0, (48 - chip) / 2);
    return SingleChildScrollView(
      key: const ValueKey('history-filters'),
      controller: controller,
      scrollDirection: Axis.horizontal,
      padding:
          EdgeInsets.fromLTRB(t.gap(16), math.max(0.0, t.gap(16) - slop), t.gap(16), math.max(0.0, t.gap(6) - slop)),
      child: Row(children: [
        for (final (i, (key, name, n)) in chips.indexed) ...[
          if (i > 0) SizedBox(width: t.gap(8)),
          _Chip(
            key: key == selected ? selectedKey : null,
            id: key ?? 'all',
            t: t,
            height: chip,
            label: n > 0 ? '$name · $n' : name,
            spoken: '$name, ${n == 0 ? 'no' : n} ${n == 1 ? 'service' : 'services'}',
            on: key == selected,
            reduced: reduced,
            onTap: () => onSelect(key),
          ),
        ],
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.id,
    required this.t,
    required this.height,
    required this.label,
    required this.spoken,
    required this.on,
    required this.reduced,
    required this.onTap,
  });

  final String id;
  final DashType t;
  final double height;
  final String label, spoken;
  final bool on, reduced;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = reduced ? Duration.zero : Motion.short;
    return Semantics(
      button: true,
      selected: on,
      label: spoken,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey('chip-$id'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
            child: AnimatedContainer(
              duration: duration,
              curve: Motion.standard,
              constraints: BoxConstraints(minHeight: height),
              padding: EdgeInsets.symmetric(horizontal: t.gap(16)),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? DashColors.accent : DashColors.card,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: on ? DashColors.accent : DashColors.chipBorder),
              ),
              child: AnimatedDefaultTextStyle(
                duration: duration,
                curve: Motion.standard,
                style: t.style(14, FontWeight.w500, on ? Colors.white : DashColors.ink, height: 1.25),
                child: Text(label, maxLines: 1, softWrap: false),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One record: the rail (day, month, the dot and the line down to the next record) and its card.
class _Entry extends StatelessWidget {
  const _Entry({
    super.key,
    required this.t,
    required this.record,
    required this.names,
    required this.who,
    required this.latest,
    required this.last,
    required this.canRate,
    required this.rated,
    required this.onReceipt,
    required this.onRate,
  });

  final DashType t;
  final ServiceRecord record;
  final List<String> names;
  final String who;

  /// The newest record of the motorcycle (filled dot, Latest), the last one of the list (no line under its dot).
  final bool latest, last;

  /// Rate mechanic shows; or the rating already given.
  final bool canRate;
  final int? rated;
  final VoidCallback onReceipt, onRate;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final side = t.gap(16);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: side),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ExcludeSemantics(child: _Rail(t: t, date: r.serviceDate, latest: latest, line: !last)),
          SizedBox(width: t.gap(12)),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: t.gap(14)),
              child: _Card(
                t: t,
                record: r,
                names: names,
                who: who,
                latest: latest,
                canRate: canRate,
                rated: rated,
                onReceipt: onReceipt,
                onRate: onRate,
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The day and the month, a dot (filled for the newest record) and the line down to the next record.
class _Rail extends StatelessWidget {
  const _Rail({required this.t, required this.date, required this.latest, required this.line});

  final DashType t;
  final DateTime date;
  final bool latest, line;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: t.gap(38),
        child: Column(children: [
          SizedBox(height: t.gap(10)),
          Text('${date.day}', style: t.style(18, FontWeight.w800, DashColors.ink, tabular: true), maxLines: 1),
          Text(_monthShort(date), style: t.style(12, _regular, DashColors.secondary), maxLines: 1),
          SizedBox(height: t.gap(7)),
          Container(
            key: ValueKey(latest ? 'dot-latest' : 'dot'),
            // 11 dp inside the 2 dp border, as the reference draws it
            width: t.gap(15),
            height: t.gap(15),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: latest ? DashColors.accent : DashColors.page,
              border: Border.all(color: DashColors.accent, width: 2),
            ),
          ),
          if (line) ...[
            SizedBox(height: t.gap(4)),
            const Expanded(
                child: SizedBox(key: ValueKey('rail-line'), width: 2, child: ColoredBox(color: DashColors.rail))),
          ],
        ]),
      );
}

/// A record's card: the components and the odometer, the tags, who did it, and Receipt / Rate mechanic.
class _Card extends StatelessWidget {
  const _Card({
    required this.t,
    required this.record,
    required this.names,
    required this.who,
    required this.latest,
    required this.canRate,
    required this.rated,
    required this.onReceipt,
    required this.onRate,
  });

  final DashType t;
  final ServiceRecord record;
  final List<String> names;
  final String who;
  final bool latest, canRate;
  final int? rated;
  final VoidCallback onReceipt, onRate;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final (title, more) = historyTitle(names);
    final work = names.length > 1 ? '${names.length} parts' : r.description.trim();
    final secondary = t.style(13, _regular, DashColors.secondary);
    final actions = <Widget>[
      if (r.receipt != null)
        _Action(key: const ValueKey('action-receipt'), t: t, icon: 'receipt', label: 'Receipt', onTap: onReceipt),
      if (canRate)
        _Action(key: const ValueKey('action-rate'), t: t, icon: 'star', label: 'Rate mechanic', onTap: onRate)
      else if (rated != null)
        _Action(key: const ValueKey('action-rated'), t: t, icon: 'starFilled', label: 'You rated $rated/5'),
    ];
    final padH = t.gap(16), padV = t.gap(14);
    final scaler = MediaQuery.textScalerOf(context);
    // the actions take the taps 48 dp high: beyond their line, above and below
    final actionLine = math.max(scaler.scale(t.size(14)) * DashType.normal, t.gap(16));
    final actionSlop = math.max(0.0, (48 - actionLine) / 2);

    return Container(
      key: const ValueKey('record-card'),
      decoration: BoxDecoration(
        color: DashColors.card,
        borderRadius: BorderRadius.circular(t.gap(dashCardRadius)),
        border: Border.all(color: latest ? DashColors.latestBorder : DashColors.cardBorder),
      ),
      padding: EdgeInsets.fromLTRB(padH, padV, padH, actions.isEmpty ? padV : math.max(0.0, padV - actionSlop)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          container: true,
          label: historySentence(r, names, who, latest: latest),
          excludeSemantics: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: title),
                    if (more > 0)
                      TextSpan(
                          text: ' +$more', style: t.style(17, FontWeight.w500, DashColors.secondary, height: 1.25)),
                  ]),
                  key: const ValueKey('record-title'),
                  style: t.style(17, FontWeight.w700, DashColors.ink, height: 1.25),
                ),
              ),
              SizedBox(width: t.gap(10)),
              Text(keepTogether('at ${fmtKm(r.odometerKm)}'),
                  key: const ValueKey('record-km'), style: secondary, maxLines: 1, softWrap: false),
            ]),
            if (work.isNotEmpty || latest) ...[
              SizedBox(height: t.gap(7)),
              Wrap(spacing: t.gap(6), runSpacing: t.gap(6), children: [
                if (work.isNotEmpty) _Tag(key: const ValueKey('tag-work'), t: t, label: work),
                if (latest) _Tag(key: const ValueKey('tag-latest'), t: t, label: 'Latest', latest: true),
              ]),
            ],
            SizedBox(height: t.gap(11)),
            Row(children: [
              _Avatar(t: t, record: r),
              SizedBox(width: t.gap(9)),
              Expanded(
                child: Text(who, key: const ValueKey('record-who'), style: t.style(14, _regular, DashColors.muted)),
              ),
            ]),
          ]),
        ),
        if (actions.isNotEmpty)
          // the line and the 12 dp around it as in the reference; the actions' 48 dp rows reach over them
          Padding(
            padding: EdgeInsets.only(top: math.max(0.0, 2 * t.gap(12) + 1 - actionSlop)),
            child: Stack(clipBehavior: Clip.none, children: [
              Wrap(spacing: math.max(0.0, t.gap(18) - 2 * _Action.pad), children: actions),
              Positioned(
                top: actionSlop - t.gap(12) - 1,
                left: 0,
                right: 0,
                height: 1,
                child: const ColoredBox(key: ValueKey('actions-line'), color: DashColors.hairline),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// A small tag: what was done ("Replaced", "3 parts"), or Latest.
class _Tag extends StatelessWidget {
  const _Tag({super.key, required this.t, required this.label, this.latest = false});

  final DashType t;
  final String label;
  final bool latest;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: t.gap(9), vertical: t.gap(3)),
        decoration: BoxDecoration(
          color: latest ? DashColors.accentSoft : DashColors.tag,
          borderRadius: BorderRadius.circular(t.gap(6)),
        ),
        child: Text(label, style: t.style(12, FontWeight.w500, latest ? DashColors.link : DashColors.muted)),
      );
}

/// The mechanic's initials, or the owner's user icon, in a 26 dp circle.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.t, required this.record});

  final DashType t;
  final ServiceRecord record;

  @override
  Widget build(BuildContext context) {
    final mechanic = record.byMechanic;
    return Container(
      key: ValueKey(mechanic ? 'avatar-initials' : 'avatar-self'),
      width: t.gap(26),
      height: t.gap(26),
      alignment: Alignment.center,
      decoration:
          BoxDecoration(shape: BoxShape.circle, color: mechanic ? DashColors.accentSoft : DashColors.selfAvatar),
      child: mechanic
          ? Text(initialsOf(record.recordedByName),
              style: t.style(11, FontWeight.w700, DashColors.link, height: 1), textScaler: TextScaler.noScaling)
          : AppIcon('user', color: DashColors.muted, size: t.gap(13)),
    );
  }
}

/// Receipt, Rate mechanic (an icon and the words, one line) or the rating given (not a button). The row is
/// 48 dp high; the words sit on its middle line.
class _Action extends StatelessWidget {
  const _Action({super.key, required this.t, required this.icon, required this.label, this.onTap});

  final DashType t;
  final String icon, label;
  final VoidCallback? onTap;

  /// Side padding of the tap area (the words start this far inside it).
  static const pad = 4.0;

  @override
  Widget build(BuildContext context) {
    final style = t.style(14, FontWeight.w600, DashColors.link);
    final size = t.gap(16);
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: pad),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          icon == 'starFilled' ? _FilledStar(size: size) : AppIcon(icon, color: DashColors.link, size: size),
          SizedBox(width: t.gap(6)),
          Text(label, style: style, maxLines: 1, softWrap: false),
        ]),
      ),
    );
    // the words start at the card's edge: the tap area's padding sits outside it
    final shifted = Transform.translate(offset: const Offset(-pad, 0), child: content);
    if (onTap == null) return Semantics(label: label, excludeSemantics: true, child: shifted);
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Transform.translate(
        offset: const Offset(-pad, 0),
        child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(8), child: content),
      ),
    );
  }
}

/// The star of a rating already given, filled.
class _FilledStar extends StatelessWidget {
  const _FilledStar({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="#B04100" '
        'stroke="#B04100" stroke-width="2" stroke-linejoin="round"><polygon points="12 2 15.09 8.26 22 9.27 '
        '17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/></svg>',
        width: size,
        height: size,
      );
}
