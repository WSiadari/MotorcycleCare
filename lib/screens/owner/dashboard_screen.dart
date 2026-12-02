import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/motion.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import '../auth/welcome/figure_labels.dart' show studioColor;
import 'bike_art.dart';
import 'component_detail_screen.dart';
import 'component_status_screen.dart';
import 'dashboard_hero.dart';
import 'history_screen.dart';
import 'odometer_history_screen.dart';
import 'profile_screen.dart';
import 'record_maintenance_screen.dart';
import 'sheets.dart';
import 'update_odometer_screen.dart';

/// "Was due at 8,200 km" / "Next at 8,700 km or 28 Dec 2026"
String scheduleLine(ComponentStatus s) =>
    s.status == MaintenanceStatus.overdue ? 'Was due at ${fmtKm(s.nextKm)}' : 'Next at ${fmtKm(s.nextKm)} or ${fmtDate(s.nextDate)}';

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

/// "10,000 km or 2 Feb 2027" for a component on track (whichever comes first, as in [dueLine]); it only
/// breaks before "or".
String nextDueText(ComponentStatus s) =>
    '${fmtKm(s.nextKm).replaceAll(' ', ' ')} or ${fmtDate(s.nextDate).replaceAll(' ', ' ')}';

/// Dashboard of the selected motorcycle: the hero (odometer, Update odometer, Odometer history), Record
/// service and Maintenance history, then the service schedule: what needs attention first, then every part
/// on track on a row of its own. Everything comes from [AppState] and is rebuilt when it changes.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
        builder: (_) => const DashboardScreen(),
        settings: const RouteSettings(name: '/dashboard'),
      );

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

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
    // needs attention: overdue, then due soon, the furthest along first; on track: the soonest due first
    List<ComponentStatus> withStatus(MaintenanceStatus st) =>
        statuses.where((s) => s.status == st).toList()..sort((a, b) => _used(b).compareTo(_used(a)));
    final attention = [...withStatus(MaintenanceStatus.overdue), ...withStatus(MaintenanceStatus.dueSoon)];
    final onTrack = withStatus(MaintenanceStatus.onTrack)
      ..sort((a, b) {
        final byKm = a.nextKm.compareTo(b.nextKm);
        return byKm != 0 ? byKm : a.nextDate.compareTo(b.nextDate);
      });
    final today = app.servicedToday(moto);
    final servicedToday = [
      for (final s in statuses)
        if (s.status == MaintenanceStatus.onTrack && today.contains(s.rule.componentKey)) s.rule.componentName,
    ];
    final records = app.recordsFor(moto).length;
    final previous = app.readingsFor(moto).where((r) => r.valueKm < moto.currentOdometer).firstOrNull?.valueKm;
    final insets = MediaQuery.paddingOf(context);
    var i = 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0x00000000),
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: studioColor,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        // the studio background under the hairline too, as on the auth pages; the cards are white on it
        backgroundColor: studioColor,
        body: Column(children: [
          // the status bar keeps the hero's background while the page scrolls under it
          SizedBox(height: insets.top, width: double.infinity, child: const ColoredBox(color: studioColor)),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: RefreshIndicator(
                color: AppColors.accent,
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
                      art: BikeArt.of(cat.motorcycleType),
                      unread: app.unreadReminders(moto),
                      onProfile: () => _push(OwnerProfileScreen.route()),
                      onReminders: () => showReminders(context),
                      onSwitch: () => Navigator.of(context).maybePop(),
                      onUpdate: () => _push(UpdateOdometerScreen.route()),
                      onHistory: () => _push(OdometerHistoryScreen.route()),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(dashSide, 16, dashSide, 24 + insets.bottom),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _Rise(
                          enter: _enter,
                          index: i++,
                          child: _SummaryPair(
                            _SummaryCard(
                              icon: 'wrench',
                              title: 'Record service',
                              onTap: () => _push(RecordMaintenanceScreen.route(const <String>{})),
                              child: Text('Log a service and receipt', style: DashText.body),
                            ),
                            _SummaryCard(
                              icon: 'clock',
                              title: 'Maintenance history',
                              onTap: () => _push(HistoryScreen.route()),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text('$records', style: DashText.count),
                                  const SizedBox(width: 6),
                                  Flexible(child: Text(records == 1 ? 'record' : 'records', style: DashText.body)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (servicedToday.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _Rise(
                            enter: _enter,
                            index: i++,
                            child: _ServicedToday(servicedToday),
                          ),
                        ],
                        const SizedBox(height: 16),
                        _Rise(
                          enter: _enter,
                          index: i++,
                          child: _ScheduleCard(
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

/// "Gear Oil serviced today." after a service logged today (the parts are back on track).
class _ServicedToday extends StatelessWidget {
  const _ServicedToday(this.names);

  final List<String> names;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: AppColors.successSoft, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          const ExcludeSemantics(child: AppIcon('check', color: AppColors.successIcon, size: 18)),
          const SizedBox(width: 10),
          Expanded(child: Text('${names.join(', ')} serviced today.', style: DashText.body.copyWith(color: AppColors.successText))),
        ]),
      );
}

/// White card, 1 dp border, radius 18, no shadow.
class _DashCard extends StatelessWidget {
  const _DashCard({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AppColors.cardBorder)),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? child : InkWell(onTap: onTap, child: child),
      );
}

/// The two summary cards side by side, or one above the other when a word of a title would not fit on its
/// line (large text on a narrow phone).
class _SummaryPair extends StatefulWidget {
  const _SummaryPair(this.first, this.second);

  final _SummaryCard first, second;

  @override
  State<_SummaryPair> createState() => _SummaryPairState();
}

class _SummaryPairState extends State<_SummaryPair> {
  static const _gap = 12.0;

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
    double width(String word) =>
        (TextPainter(text: TextSpan(text: word, style: DashText.cardTitle), textDirection: TextDirection.ltr, textScaler: scaler)
              ..layout())
            .width;
    return LayoutBuilder(builder: (context, c) {
      final inner = (c.maxWidth - _gap) / 2 - 2 * _SummaryCard.padding;
      final longest = [first.title, second.title].expand((t) => t.split(' ')).map(width).fold(0.0, math.max);
      if (longest > inner) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [first, const SizedBox(height: _gap), second]);
      }
      return IntrinsicHeight(
        key: ValueKey(_fonts),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: first),
          const SizedBox(width: _gap),
          Expanded(child: second),
        ]),
      );
    });
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.icon, required this.title, required this.onTap, required this.child});

  final String icon, title;
  final VoidCallback onTap;
  final Widget child;

  static const padding = 14.0;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Semantics(
          button: true,
          child: _DashCard(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(padding),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ExcludeSemantics(child: AppIcon(icon, color: AppColors.accentStrong, size: 24)),
                const SizedBox(height: 10),
                Text(title, style: DashText.cardTitle),
                const SizedBox(height: 4),
                child,
              ]),
            ),
          ),
        ),
      );
}

/// Service schedule: "Needs attention" (overdue, then due soon) and "On track", one row per component.
class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({
    required this.attention,
    required this.onTrack,
    required this.odometer,
    required this.onSeeAll,
    required this.onOpen,
  });

  final List<ComponentStatus> attention, onTrack;
  final int odometer;
  final VoidCallback onSeeAll;
  final ValueChanged<String> onOpen;

  static const _rowDivider = Divider(height: 1, thickness: 1, indent: 16, endIndent: 16, color: AppColors.border);

  @override
  Widget build(BuildContext context) {
    return _DashCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 4, 0),
          child: Row(children: [
            Expanded(child: Semantics(header: true, child: Text('Service schedule', style: DashText.section))),
            _TextLink('See all', semanticsLabel: 'See all components', onTap: onSeeAll),
          ]),
        ),
        if (attention.isEmpty)
          const _AllOnTrack()
        else ...[
          _GroupHeader('Needs attention', attention.length,
              chip: attention.any((s) => s.status == MaintenanceStatus.overdue) ? AppColors.danger : AppColors.warnStrong),
          for (final (n, s) in attention.indexed) ...[
            if (n > 0) _rowDivider,
            _AttentionRow(s,
                key: ValueKey('attention-${s.rule.componentKey}'),
                odometer: odometer,
                onTap: () => onOpen(s.rule.componentKey)),
          ],
        ],
        if (onTrack.isNotEmpty) ...[
          const Divider(height: 1, thickness: 1, color: AppColors.border),
          _GroupHeader('On track', onTrack.length, check: true),
          for (final (n, s) in onTrack.indexed) ...[
            if (n > 0) _rowDivider,
            _OnTrackRow(s, key: ValueKey('on-track-${s.rule.componentKey}'), onTap: () => onOpen(s.rule.componentKey)),
          ],
        ],
        const SizedBox(height: 6),
      ]),
    );
  }
}

/// "Needs attention" with its count in a chip of the most urgent status's colour, or "On track" (with a
/// check) and its count on the right.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.label, this.count, {this.check = false, this.chip});

  final String label;
  final int count;
  final bool check;
  final Color? chip;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: '$label, $count ${count == 1 ? 'part' : 'parts'}',
        excludeSemantics: true,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, chip != null ? 4 : 14, 16, 4),
          child: Row(children: [
            if (check) ...[
              const AppIcon('check', color: AppColors.successIcon, size: 18),
              const SizedBox(width: 6),
            ],
            if (chip != null) ...[
              Text(label, style: DashText.group),
              const SizedBox(width: 8),
              Container(
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(color: chip, borderRadius: BorderRadius.circular(12)),
                alignment: Alignment.center,
                child: Text('$count', style: DashText.chip),
              ),
              const Spacer(),
            ] else ...[
              Expanded(child: Text(label, style: DashText.group)),
              Text('$count', style: DashText.groupCount),
            ],
          ]),
        ),
      );
}

/// The calm line when nothing needs attention.
class _AllOnTrack extends StatelessWidget {
  const _AllOnTrack();

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(children: [
            const ExcludeSemantics(child: AppIcon('check', color: AppColors.successIcon, size: 20)),
            const SizedBox(width: 8),
            Expanded(child: Text('All parts on track', style: DashText.rowName.copyWith(color: AppColors.successText))),
          ]),
        ),
      );
}

/// A component that needs attention: a 4 dp status line, the name and how far off it is in the status colour,
/// then when it was or is due.
class _AttentionRow extends StatelessWidget {
  const _AttentionRow(this.s, {super.key, required this.odometer, required this.onTap});

  final ComponentStatus s;
  final int odometer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = s.status == MaintenanceStatus.overdue ? AppColors.danger : AppColors.warnStrong;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            // the line takes the height of the words (no intrinsic sizing: it would keep a measurement made
            // before the fonts loaded)
            child: Stack(children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 4,
                child: DecoratedBox(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Text(s.rule.componentName, style: DashText.rowName)),
                    const SizedBox(width: 12),
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(dueText(s, odometer), style: DashText.rowStatus.copyWith(color: color)),
                    ),
                  ]),
                  const SizedBox(height: 2),
                  Text(dueLine(s), style: DashText.rowDetail),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A component on track: the name, and when it is next due.
class _OnTrackRow extends StatelessWidget {
  const _OnTrackRow(this.s, {super.key, required this.onTap});

  final ComponentStatus s;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                // the date keeps its natural width (it breaks only at the dot, and only with large text)
                child: LayoutBuilder(
                  builder: (context, c) => Row(children: [
                    Expanded(child: Text(s.rule.componentName, style: DashText.rowNameCalm)),
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: c.maxWidth * 0.62),
                      child: Text(nextDueText(s), style: DashText.rowDetail, textAlign: TextAlign.right),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// A text link with a 48 dp target.
class _TextLink extends StatelessWidget {
  const _TextLink(this.label, {required this.onTap, this.semanticsLabel});

  final String label;
  final String? semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semanticsLabel,
        excludeSemantics: semanticsLabel != null,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(widthFactor: 1, child: Text(label, style: DashText.link)),
            ),
          ),
        ),
      );
}
