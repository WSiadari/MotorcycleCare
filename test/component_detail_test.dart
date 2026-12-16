import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/component_detail_screen.dart';
import 'package:motorcyclecare/screens/owner/dashboard_theme.dart';
import 'package:motorcyclecare/screens/owner/history_screen.dart';
import 'package:motorcyclecare/screens/owner/record_maintenance_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';

import 'component_detail_support.dart';
import 'demo_date.dart';

double _contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final la = lum(a), lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// [fg] with its alpha laid over [bg].
Color _over(Color fg, Color bg) => Color.lerp(bg, fg.withValues(alpha: 1), fg.a)!;

Finder _key(String k) => find.byKey(ValueKey(k));

String _text(WidgetTester tester, Finder f) {
  final w = tester.widget(f);
  return switch (w) {
    Text(data: final d?) => d,
    Text(textSpan: final s?) => s.toPlainText(),
    _ => throw StateError('not a text: $w'),
  };
}

Color? _colour(WidgetTester tester, Finder f) => tester.widget<Text>(f).style?.color;

/// [finder] inside the widget with the key [k].
Finder _in(String k, Finder finder) => find.descendant(of: _key(k), matching: finder);

/// The value of a card row ('Date', 'Work', 'By', 'Interval', 'Set by').
String _row(WidgetTester tester, String label) =>
    _text(tester, _in('row-${label.toLowerCase().replaceAll(' ', '-')}', _key('row-value')));

/// The page's scroll view.
Finder get _page => find.descendant(of: find.byType(ComponentDetailScreen), matching: find.byType(Scrollable)).first;

Future<void> _reveal(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 200, scrollable: _page);
  await tester.pump();
}

/// Logs a service today at the current odometer with [items], by the owner (self-service).
Future<void> Function(AppState) _logSelf(Map<String, String> items) => (app) async {
      final m = app.selected!;
      final (_, err) =
          await app.saveRecord(motorcycle: m, serviceDate: DateTime.now(), odometerKm: m.currentOdometer, items: items);
      expect(err, isNull);
    };

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('helpers', () {
    MaintenanceRule rule({int km = 4000, int months = 6, String source = "Owner's manual"}) => MaintenanceRule(
        ruleId: 'x',
        catalogId: 'vario',
        componentKey: 'gear',
        componentName: 'Gear Oil',
        intervalKm: km,
        intervalMonths: months,
        sourceReference: source);

    test('interval and who set the rule', () {
      expect(intervalText(rule()), 'Every 4,000 km or 6 months');
      expect(intervalText(rule(months: 0)), 'Every 4,000 km');
      expect(intervalText(rule(km: 0, months: 1)), 'Every 1 month');
      expect(setByText(rule()), "Admin · Owner's manual");
      expect(setByText(rule(source: '')), "Admin · Owner's manual");
      expect(setByText(rule(source: 'AHM service book')), 'Admin · AHM service book');
    });

    test('the months used, to one decimal', () {
      ComponentStatus at(double timePercent) => ComponentStatus(
            rule: rule(),
            lastRecord: null,
            baseKm: 0,
            baseDate: DateTime(2026),
            usedKm: 0,
            kmPercent: 0,
            timePercent: timePercent,
            status: MaintenanceStatus.onTrack,
            nextKm: 4000,
            nextDate: DateTime(2026, 7),
          );
      expect(elapsedMonths(at(0)), '0');
      expect(elapsedMonths(at(94.6)), '5.7');
      expect(elapsedMonths(at(100)), '6');
    });

    test('fill colours by their own share', () {
      expect(bandFillColour(106), DashColors.onHeroOverdue);
      expect(bandFillColour(95), DashColors.onHeroDueSoon);
      expect(bandFillColour(80), DashColors.onHeroDueSoon);
      expect(bandFillColour(79.9), DashColors.onHeroOnTrack);
    });
  });

  group('band', () {
    // the time row depends on today: on the demo day Gear Oil is 5.8 of 6 months old (not due yet in time)
    testWidgets('overdue: pill, headline, "Was due at", both rows and their colours, the due point at 100/106',
        (tester) => onDemoDay(() async {
      final app = await pumpDetail(tester);
      final m = app.selected!;
      final s = app.statusOf(m, app.ruleFor(m, 'gear'));
      expect(find.text('Gear Oil'), findsOneWidget);
      expect(_text(tester, _in('status-pill', find.byType(Text))), 'Overdue');
      expect(_text(tester, _key('headline')), '250 km overdue');
      expect(_colour(tester, _key('headline')), DashColors.onHeroOverdueText);
      expect(_text(tester, _key('due-line')), 'Was due at 8,200 km · now 8,450 km');
      expect(_text(tester, _in('progress-distance', _key('progress-value'))), '4,250 / 4,000 km');
      expect(_text(tester, _in('progress-time', _key('progress-value'))), '${elapsedMonths(s)} / 6 months');
      expect(find.text(ComponentDetailScreen.firstComes), findsOneWidget);

      BoxDecoration fill(String row) =>
          tester.widget<DecoratedBox>(_in(row, _key('track-fill'))).decoration as BoxDecoration;
      expect(fill('progress-distance').color, DashColors.onHeroOverdue);
      expect(fill('progress-time').color, bandFillColour(s.timePercent));

      // 106 %: the fill spans the whole track, the due point at 100 / 106 of it
      final track = tester.getRect(_in('progress-distance', find.byType(BandTrack)));
      final marker = tester.getRect(_in('progress-distance', _key('due-marker')));
      expect(tester.getRect(_in('progress-distance', _key('track-fill'))).width, closeTo(track.width, 0.5));
      expect(marker.center.dx - track.left, closeTo(track.width * 100 / 106.25, 0.5));
      // not due yet in time: the due point at the end
      final timeTrack = tester.getRect(_in('progress-time', find.byType(BandTrack)));
      expect(tester.getRect(_in('progress-time', _key('due-marker'))).right, closeTo(timeTrack.right, 0.5));
    }));

    testWidgets('due soon and on track: their pill, headline colour and "Due at"', (tester) async {
      await pumpDetail(tester, component: 'engine');
      expect(_text(tester, _in('status-pill', find.byType(Text))), 'Due soon');
      expect(_text(tester, _key('headline')), '250 km left');
      expect(_colour(tester, _key('headline')), DashColors.onHeroDueSoonText);
      expect(_text(tester, _key('due-line')), 'Due at 8,700 km · now 8,450 km');

      await pumpDetail(tester, component: 'air');
      expect(_text(tester, _in('status-pill', find.byType(Text))), 'On track');
      expect(_text(tester, _key('headline')), '3,750 km left');
      expect(_colour(tester, _key('headline')), DashColors.onHeroOnTrackText);
      expect(_text(tester, _key('due-line')), startsWith('Due at 12,200'));
    });

    testWidgets('a rule without months: only the Distance row, no "whichever", only the km column', (tester) async {
      // (the dashboard and Components do not take a rule without months: the detail opens on its own)
      await pumpDetail(tester, direct: true, prepare: (app) async {
        final r = app.ruleFor(app.selected!, 'gear');
        expect(
            await app.saveRule(MaintenanceRule(
                ruleId: r.ruleId,
                catalogId: r.catalogId,
                componentKey: r.componentKey,
                componentName: r.componentName,
                intervalKm: r.intervalKm,
                intervalMonths: 0,
                sourceReference: r.sourceReference)),
            isNull);
      });
      expect(_key('progress-distance'), findsOneWidget);
      expect(_key('progress-time'), findsNothing);
      expect(find.text(ComponentDetailScreen.firstComes), findsNothing);
      expect(_key('next-km'), findsOneWidget);
      expect(_key('next-date'), findsNothing);
      expect(_text(tester, _key('headline')), '250 km overdue');
    });

    testWidgets('reads as one sentence; the tracks are left out', (tester) async {
      final handle = tester.ensureSemantics();
      final app = await pumpDetail(tester);
      final m = app.selected!;
      final s = app.statusOf(m, app.ruleFor(m, 'gear'));
      expect(
        find.bySemanticsLabel('Gear Oil, overdue, 250 kilometres overdue, was due at 8,200 kilometres, now 8,450. '
            'Distance 106 percent of interval, time ${s.timePercent.round()} percent.'),
        findsOneWidget,
      );
      expect(find.descendant(of: find.byType(BandTrack), matching: find.byType(ExcludeSemantics)), findsWidgets);
      handle.dispose();
    });

    testWidgets('Record maintenance opens Record Maintenance with this component', (tester) async {
      final log = RouteLog();
      await pumpDetail(tester, observers: [log]);
      expect(find.text(ComponentDetailScreen.recordLabel), findsOneWidget);
      await tester.tap(_key('record-maintenance'));
      await settle(tester, rounds: 3);
      expect(log.pushed.last, '/record');
      expect(tester.widget<RecordMaintenanceScreen>(find.byType(RecordMaintenanceScreen)).preselected, {'gear'});
    });

    testWidgets('back returns to Components; targets are 48 dp', (tester) async {
      await pumpDetail(tester);
      for (final k in ['back', 'record-maintenance']) {
        final size = tester.getSize(_key(k));
        expect(math.min(size.width, size.height), greaterThanOrEqualTo(48), reason: k);
      }
      await tester.tap(_key('back'));
      await settle(tester, rounds: 3);
      expect(find.byType(ComponentDetailScreen), findsNothing);
    });
  });

  group('cards', () {
    testWidgets('the reminder line: only with a reminder, coloured by the status, opens the reminders', (tester) async {
      final app = await pumpDetail(tester);
      final m = app.selected!;
      final gear = app.reminderFor(m, app.statusOf(m, app.ruleFor(m, 'gear')))!;
      expect(_text(tester, _key('reminder-text')), 'Reminder sent ${fmt(gear.createdAt)}');
      expect(tester.widget<Material>(_key('reminder-line')).color, DashColors.overdueSoft);
      expect(_colour(tester, _key('reminder-text')), DashColors.overdue);
      expect(find.textContaining('reminder sent'), findsNothing); // the old long note
      await tester.tap(_key('reminder-line'));
      await settle(tester, rounds: 2);
      expect(find.text('Reminders'), findsOneWidget);

      await pumpDetail(tester, component: 'engine');
      expect(tester.widget<Material>(_key('reminder-line')).color, DashColors.dueSoonSoft);
      expect(_colour(tester, _key('reminder-text')), DashColors.dueSoon);

      await pumpDetail(tester, component: 'air');
      expect(_key('reminder-line'), findsNothing);
    });

    testWidgets('next service: the km and the date in two columns', (tester) async {
      await pumpDetail(tester);
      expect(_text(tester, _key('next-km')), '8,200 km');
      expect(_text(tester, _key('next-date')), '14 Dec 2026');
      expect(find.text('At odometer'), findsOneWidget);
      expect(find.text('Or by date'), findsOneWidget);
    });

    testWidgets('last service by a mechanic: date and km, work, who, View receipt', (tester) async {
      await pumpDetail(tester);
      await _reveal(tester, _key('view-receipt'));
      expect(_row(tester, 'Date'), '14 Jun 2026 · 4,200 km');
      expect(_row(tester, 'Work'), 'Replaced gear oil (120 ml)');
      expect(_row(tester, 'By'), 'Eko Saputra · AHASS Sudirman');
      expect(tester.getSize(_key('view-receipt')).height, greaterThanOrEqualTo(48));
      await tester.tap(_key('view-receipt'));
      await settle(tester, rounds: 2);
      expect(find.text('Service receipt'), findsOneWidget);
    });

    testWidgets('last service by the owner: "You · self-service", no receipt', (tester) async {
      await pumpDetail(tester, component: 'air', prepare: _logSelf({'air': 'Cleaned air filter'}));
      expect(_row(tester, 'By'), 'You · self-service');
      expect(_row(tester, 'Work'), 'Cleaned air filter');
      expect(_key('view-receipt'), findsNothing);
    });

    testWidgets('never serviced: counted from the first odometer reading', (tester) async {
      await pumpDetail(tester, component: 'cvt');
      expect(_text(tester, _key('not-serviced')),
          'Not serviced yet. Counted from the first odometer reading on 2 Feb 2026 (0 km).');
      expect(_key('row-date'), findsNothing);
      await _reveal(tester, _key('no-history'));
      expect(find.text(ComponentDetailScreen.noHistory), findsOneWidget);
    });

    testWidgets('maintenance rule: interval and "Set by: Admin · Owner\'s manual"', (tester) async {
      await pumpDetail(tester);
      await _reveal(tester, _key('maintenance-rule'));
      expect(_row(tester, 'Interval'), 'Every 4,000 km or 6 months');
      expect(_row(tester, 'Set by'), "Admin · Owner's manual");
    });

    testWidgets('service history: at most 3, newest first; See all opens the history of this component',
        (tester) async {
      final log = RouteLog();
      final app = await pumpDetail(tester,
          component: 'engine', observers: [log], prepare: _logSelf({'engine': 'Replaced engine oil'}));
      final engine = app.recordsFor(app.selected!).where((r) => r.covers('engine')).toList();
      expect(engine.length, 4);
      await _reveal(tester, _key('see-all'));
      final rows = find.byWidgetPredicate((w) => '${w.key}'.startsWith("[<'history-"));
      expect(rows, findsNWidgets(3));
      for (final r in engine.take(3)) {
        expect(_key('history-${r.recordId}'), findsOneWidget);
      }
      expect(_key('history-${engine.last.recordId}'), findsNothing);
      expect(find.text('8,450 km · You'), findsOneWidget);
      expect(tester.getSize(_key('see-all')).height, greaterThanOrEqualTo(48));
      await tester.tap(_key('see-all'));
      await settle(tester, rounds: 3);
      expect(log.pushed.last, '/history');
      expect(tester.widget<HistoryScreen>(find.byType(HistoryScreen)).filter, 'engine');
    });

    testWidgets('the old parts are gone', (tester) async {
      await pumpDetail(tester);
      await _reveal(tester, _key('service-history'));
      expect(find.text('Record Maintenance'), findsNothing); // the old bottom button
      expect(find.text('Whichever comes first, based on the Admin rule.'), findsNothing);
      expect(find.text('Applies to'), findsNothing);
      expect(find.text('View service receipt'), findsNothing);
      expect(find.textContaining('Due-soon reminder'), findsNothing);
      expect(find.textContaining('% used'), findsNothing);
    });
  });

  group('motion', () {
    testWidgets('the fills grow from 0 once; at once with reduced motion', (tester) async {
      await pumpDetail(tester, settled: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final grown = tester.getSize(_in('progress-distance', _key('track-fill'))).width;
      final full = tester.getSize(_in('progress-distance', find.byType(BandTrack))).width;
      expect(grown, lessThan(full));
      await settle(tester);
      expect(tester.getSize(_in('progress-distance', _key('track-fill'))).width, closeTo(full, 0.5));

      await pumpDetail(tester, settled: false, reducedMotion: true);
      await tester.pump();
      expect(tester.getSize(_in('progress-distance', _key('track-fill'))).width,
          closeTo(tester.getSize(_in('progress-distance', find.byType(BandTrack))).width, 0.5));
    });
  });

  group('layout', () {
    for (final size in const [Size(320, 640), Size(360, 780), Size(412, 915)]) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets('${size.width.round()}x${size.height.round()} text $scale: no overflow, button on one line',
            (tester) async {
          await pumpDetail(tester, size: size, textScale: scale);
          expect(tester.takeException(), isNull);
          final label = tester.renderObject<RenderParagraph>(find.text(ComponentDetailScreen.recordLabel));
          expect(label.didExceedMaxLines, isFalse);
          expect(label.size.height, lessThan(label.text.style!.fontSize! * scale * 2));
          for (final p in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
            expect(p.didExceedMaxLines, isFalse);
          }
          await _reveal(tester, _key('service-history'));
          expect(tester.takeException(), isNull);
          for (final p in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
            expect(p.didExceedMaxLines, isFalse);
          }
        });
      }
    }
  });

  test('text contrast reaches AA (4.5:1)', () {
    const band = DashColors.hero;
    final pairs = {
      'overdue headline': (DashColors.onHeroOverdueText, band),
      'due-soon headline': (DashColors.onHeroDueSoonText, band),
      'on-track headline': (DashColors.onHeroOnTrackText, band),
      'subtitle (72 %)': (_over(DashColors.onHero72, band), band),
      'due line (70 %)': (_over(DashColors.onHero70, band), band),
      'progress labels (82 %)': (_over(DashColors.onHeroDate, band), band),
      '"Whichever" (65 %)': (_over(DashColors.onHero65, band), band),
      'white on Record maintenance': (Colors.white, DashColors.accent),
      'overdue reminder': (DashColors.overdue, DashColors.overdueSoft),
      'due-soon reminder': (DashColors.dueSoon, DashColors.dueSoonSoft),
      'labels on white': (DashColors.secondary, DashColors.card),
      'values on white': (DashColors.ink, DashColors.card),
      'muted on white': (DashColors.muted, DashColors.card),
      'links on white': (DashColors.link, DashColors.card),
      'pill: overdue': (DashColors.overdue, DashColors.card),
      'pill: due soon': (DashColors.dueSoon, DashColors.card),
      'pill: on track': (DashColors.onTrack, DashColors.card),
    };
    for (final MapEntry(key: what, value: (fg, bg)) in pairs.entries) {
      expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: what);
    }
  });
}

/// "4 Dec 2026" with no break inside, as on the screen.
String fmt(DateTime d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}
