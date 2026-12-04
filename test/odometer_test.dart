import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/dashboard_theme.dart';
import 'package:motorcyclecare/screens/owner/odometer_history_screen.dart';
import 'package:motorcyclecare/utils/format.dart';
import 'package:motorcyclecare/widgets/app_icon.dart';

import 'odometer_support.dart';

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

String _text(WidgetTester tester, Finder f) {
  final w = tester.widget(f);
  return switch (w) {
    Text(data: final d?) => d,
    Text(textSpan: final s?) => s.toPlainText(),
    _ => throw StateError('not a text: $w'),
  };
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// The page's scroll view.
Finder get _page => find.descendant(of: find.byType(OdometerHistoryScreen), matching: find.byType(Scrollable)).first;

OdometerReading _reading(String id, int km, DateTime at, {String? by = 'u1'}) =>
    OdometerReading(readingId: id, motorcycleId: 'm', valueKm: km, recordedAt: at, recordedBy: by);

ServiceRecord _record(DateTime date, int km) =>
    ServiceRecord(recordId: 'r', motorcycleId: 'm', serviceDate: date, odometerKm: km);

/// The demo owner's readings, newest first, and the day the motorcycle was added.
const _demo = ['o6', 'o5', 'o4', 'o3', 'o2', 'o1'];

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('helpers', () {
    final now = DateTime(2026, 12, 4);

    test('how long ago: today, yesterday, days, then whole months', () {
      expect(relativeDay(DateTime(2026, 12, 4, 7), now: now), 'today');
      expect(relativeDay(DateTime(2026, 12, 3, 23), now: now), 'yesterday');
      expect(relativeDay(DateTime(2026, 11, 21, 7, 45), now: now), '13 days ago');
      expect(relativeDay(DateTime(2026, 11, 5), now: now), '29 days ago');
      expect(relativeDay(DateTime(2026, 11, 4), now: now), '1 month ago');
      expect(relativeDay(DateTime(2026, 8, 1), now: now), '4 months ago');
    });

    test('time tracked: days under a month, then months, then years and months', () {
      expect(trackedTime(DateTime(2026, 12, 4), now: now), '0 days');
      expect(trackedTime(DateTime(2026, 12, 3), now: now), '1 day');
      expect(trackedTime(DateTime(2026, 11, 22), now: now), '12 days');
      expect(trackedTime(DateTime(2026, 2, 2, 10), now: now), '10 mo');
      expect(trackedTime(DateTime(2025, 10, 1), now: now), '1 yr 2 mo');
      expect(trackedTime(DateTime(2024, 12, 4), now: now), '2 yr');
      expect(trackedTime(DateTime(2025, 10, 1), now: now, spoken: true), '1 year 2 months');
      expect(trackedTime(DateTime(2026, 11, 4), now: now, spoken: true), '1 month');
    });

    test('time between readings', () {
      expect(readingGap(54), 'in 54 days');
      expect(readingGap(1), 'in 1 day');
      expect(readingGap(0), 'same day');
    });

    test('the average is null while the readings span less than 30 days', () {
      final first = _reading('a', 1200, DateTime(2026, 11, 5));
      expect(averagePerMonth(first, 2000, now: now), isNull);
      final old = _reading('a', 0, DateTime(2026, 2, 2, 10));
      expect(fmtNum(averagePerMonth(old, 8450, now: now)!), '843');
    });

    test('the chart top is a round number above the highest reading; its labels', () {
      expect(chartMax(8450), 9000);
      expect(chartMax(9000), 10000);
      expect(chartMax(2700), 3000);
      expect(chartMax(1000), 1500);
      expect(chartMax(0), 1000);
      expect([kmLabel(0), kmLabel(4500), kmLabel(9000), kmLabel(750), kmLabel(12500)],
          ['0', '4.5k', '9k', '750', '12.5k']);
    });

    test('month labels: up to five, evenly chosen, the first and the last month when they can', () {
      final ticks = OdometerChartPainter.monthTicks(DateTime(2026, 2, 2, 10), DateTime(2026, 11, 21, 7, 45));
      expect(ticks.map((t) => t.$1), ['Feb', 'May', 'Aug', 'Nov']);
      expect(ticks.first.$2, DateTime(2026, 2, 2, 10)); // at the first reading, not before it
      final year = OdometerChartPainter.monthTicks(DateTime(2025, 1, 10), DateTime(2026, 12, 1));
      expect(year.length, lessThanOrEqualTo(5));
      final days = OdometerChartPainter.monthTicks(DateTime(2026, 11, 3), DateTime(2026, 11, 20));
      expect(days.map((t) => t.$1), ['3 Nov', '20 Nov']);
    });

    test('years and the chart sentence', () {
      final rs = [_reading('b', 8450, DateTime(2026, 11, 21)), _reading('a', 0, DateTime(2025, 2, 2))];
      expect(yearRange(rs), '2025–2026');
      expect(yearRange(rs.take(1).toList()), '2026');
      expect(chartSentence(rs), 'Odometer from 0 kilometres in February 2025 to 8,450 kilometres in November 2026');
    });

    test('rows: deltas, the time between, "at service" only on the same day and odometer, "by" only for others', () {
      final rs = [
        _reading('d', 9000, DateTime(2026, 11, 22, 18), by: 'u12'),
        _reading('c', 8450, DateTime(2026, 11, 21, 7)),
        _reading('b', 6700, DateTime(2026, 9, 28, 9)),
        _reading('a', 0, DateTime(2026, 2, 2, 10), by: 'u9'),
      ];
      final rows = readingRows(
        rs,
        [
          _record(DateTime(2026, 9, 28), 6700),
          _record(DateTime(2026, 11, 21), 8400),
          _record(DateTime(2026, 11, 20), 8450)
        ],
        myUserId: 'u1',
        names: {'u12': 'Eko Saputra'},
      );
      expect([for (final r in rows) r.deltaKm], [550, 1750, 6700, 0]);
      expect([for (final r in rows) r.days], [1, 54, 238, 0]);
      expect([for (final r in rows) r.atService], [false, false, true, false]);
      expect([for (final r in rows) r.by], ['Eko Saputra', null, null, 'Mechanic']);
      expect([for (final r in rows) r.starting], [false, false, false, true]);
      expect(rows[1].sentence, '8,450 kilometres on 21 November 2026, 1,750 kilometres more in 54 days');
      expect(rows[0].sentence,
          '9,000 kilometres on 22 November 2026, 550 kilometres more in 1 day, recorded by Eko Saputra');
      expect(rows[2].sentence, contains('at a service'));
      expect(rows[3].sentence, '0 kilometres on 2 February 2026, starting reading, when the motorcycle was added');
    });
  });

  group('header', () {
    testWidgets('title, motorcycle, the current reading and when it was updated', (tester) async {
      final app = await pumpOdometer(tester);
      final m = app.selected!;
      expect(find.text(OdometerHistoryScreen.title), findsOneWidget);
      expect(_text(tester, _key('motorcycle-line')), 'Honda Vario 160 · B 4521 KXR');
      expect(_text(tester, _key('current-value')), '8,450 km');
      expect(_text(tester, _key('updated')), 'Updated 21 Nov 2026 · ${relativeDay(m.odometerUpdatedAt)}');
      // the old screen's parts are gone
      expect(find.text('Odometer History'), findsNothing);
      expect(find.text('Registration'), findsNothing);
    });

    testWidgets('stats: the average, the readings and the time tracked', (tester) async {
      final app = await pumpOdometer(tester);
      final m = app.selected!;
      final first = app.firstReadingOf(m);
      expect(_text(tester, _key('stat-average')), fmtNum(averagePerMonth(first, m.currentOdometer)!));
      expect(find.text('km / month'), findsOneWidget);
      expect(_text(tester, _key('stat-readings')), '6');
      expect(find.text('readings'), findsOneWidget);
      expect(_text(tester, _key('stat-tracked')), trackedTime(first.recordedAt));
      expect(find.text('tracked'), findsOneWidget);
    });

    testWidgets('a new motorcycle: no average yet, one reading, days tracked, no chart', (tester) async {
      await pumpOdometer(tester, prepare: addBareMotorcycle);
      expect(_text(tester, _key('stat-average')), '—');
      expect(_text(tester, _key('stat-readings')), '1');
      expect(find.text('reading'), findsOneWidget);
      expect(_text(tester, _key('stat-tracked')), '0 days');
      expect(_text(tester, _key('updated')), endsWith('· today'));
      expect(_key('chart-card'), findsNothing);
      expect(find.text('Distance over time'), findsNothing);
      // its one row is the starting reading
      expect(_key('tag-start'), findsOneWidget);
      expect(_text(tester, _key('reading-date')), endsWith('· when the motorcycle was added'));
    });
  });

  group('chart', () {
    testWidgets('shows the years and reads as one sentence', (tester) async {
      await pumpOdometer(tester);
      expect(_key('chart-card'), findsOneWidget);
      expect(_text(tester, _key('chart-years')), '2026');
      expect(
        tester.getSemantics(_key('chart')).label,
        'Odometer from 0 kilometres in February 2026 to 8,450 kilometres in November 2026',
      );
    });

    testWidgets('the line draws in once; at once with reduced motion', (tester) async {
      await pumpOdometer(tester, settled: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final painter = tester
          .widget<CustomPaint>(find.descendant(of: _key('chart'), matching: find.byType(CustomPaint)))
          .painter! as OdometerChartPainter;
      expect(painter.progress.value, inExclusiveRange(0, 1));
      await settle(tester);
      expect(painter.progress.value, 1);

      await pumpOdometer(tester, settled: false, reducedMotion: true);
      await tester.pump();
      final reduced = tester
          .widget<CustomPaint>(find.descendant(of: _key('chart'), matching: find.byType(CustomPaint)))
          .painter! as OdometerChartPainter;
      expect(reduced.progress.value, 1);
    });
  });

  group('readings', () {
    testWidgets('newest first, with the km added and the days since the reading before', (tester) async {
      await pumpOdometer(tester);
      final rows = tester.widgetList(find.byWidgetPredicate((w) => '${w.key}'.contains("'reading-o"))).toList();
      expect(rows.map((w) => (w.key! as ValueKey<String>).value), [for (final id in _demo) 'reading-$id']);
      expect(_text(tester, inReading('o6', _key('reading-km'))), '8,450 km');
      expect(_text(tester, inReading('o6', _key('reading-delta'))), '+1,750 km');
      expect(_text(tester, inReading('o6', _key('reading-gap'))), 'in 54 days');
      expect(_text(tester, inReading('o2', _key('reading-delta'))), '+2,700 km');
      expect(_text(tester, inReading('o2', _key('reading-gap'))), 'in 107 days');
      // deltas are ink, not orange
      final delta = tester.widget<Text>(inReading('o6', _key('reading-delta')));
      expect(delta.style!.color, DashColors.ink);
    });

    testWidgets('"at service" only where a record has the same day and odometer', (tester) async {
      await pumpOdometer(tester);
      // the demo's services were at 2,700, 4,200, 4,700 and 6,700 km on the days of those readings
      for (final id in ['o5', 'o4', 'o3', 'o2']) {
        expect(_text(tester, inReading(id, _key('reading-date'))), contains('at service'), reason: id);
      }
      expect(_text(tester, inReading('o6', _key('reading-date'))), '21 Nov 2026');
      expect(find.textContaining('by '), findsNothing); // every reading is the owner's own
    });

    testWidgets('"by <name>" for a reading saved by someone else', (tester) async {
      final handle = tester.ensureSemantics();
      final app = await pumpOdometer(tester, prepare: (app) async {
        await app.backend.addOdometerReading(motorcycleId: 'm1', valueKm: 8600, recordedBy: 'u12');
        // load again, as at the next login
        await app.logout();
        await app.login(demoOwner.$1, demoOwner.$2);
        app.selectMotorcycle('m1');
      });
      final newest = app.readingsFor(app.selected!).first;
      expect(newest.valueKm, 8600);
      expect(_text(tester, inReading(newest.readingId, _key('reading-date'))), endsWith('· by Eko Saputra'));
      expect(find.bySemanticsLabel(RegExp(r'^8,600 kilometres on .*, recorded by Eko Saputra$')), findsOneWidget);
      // the owner's own readings say nothing
      expect(_text(tester, inReading('o6', _key('reading-date'))), '21 Nov 2026');
      handle.dispose();
    });

    testWidgets('the starting reading: grey ring, no line, its tag and when the motorcycle was added', (tester) async {
      await pumpOdometer(tester);
      final start = readingEntry('o1');
      await tester.scrollUntilVisible(start, 200, scrollable: _page);
      expect(inReading('o1', _key('tag-start')), findsOneWidget);
      expect(find.text(OdometerHistoryScreen.startTag), findsOneWidget);
      expect(_text(tester, inReading('o1', _key('reading-date'))), '2 Feb 2026 · when the motorcycle was added');
      expect(inReading('o1', _key('rail-line')), findsNothing);
      expect(inReading('o1', _key('reading-delta')), findsNothing);
      final dot = tester.widget<Container>(inReading('o1', _key('dot-start')));
      expect(((dot.decoration! as BoxDecoration).border! as Border).top.color, DashColors.secondary);
      // the newest is filled, the rest are rings with a line down
      expect(inReading('o6', _key('dot-latest')), findsOneWidget);
      expect(inReading('o5', _key('dot')), findsOneWidget);
      expect(inReading('o5', _key('rail-line')), findsOneWidget);
    });

    testWidgets('no gauge icons or times of day in the rows; the footer note', (tester) async {
      await pumpOdometer(tester);
      final card = _key('readings-card');
      expect(find.descendant(of: card, matching: find.byType(AppIcon)), findsNothing);
      expect(find.descendant(of: card, matching: find.textContaining(RegExp(r'\d{1,2}:\d{2}'))), findsNothing);
      expect(find.descendant(of: card, matching: find.textContaining('You')), findsNothing);
      await tester.scrollUntilVisible(_key('footer'), 200, scrollable: _page);
      expect(find.text(OdometerHistoryScreen.footer), findsOneWidget);
    });

    testWidgets('each reading reads as one sentence; the rail is left out', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpOdometer(tester);
      expect(
        find.bySemanticsLabel('8,450 kilometres on 21 November 2026, 1,750 kilometres more in 54 days'),
        findsOneWidget,
      );
      expect(
          find.bySemanticsLabel(
              RegExp(r'^6,700 kilometres on 28 September 2026, 2,000 kilometres more in 54 days, at a service$')),
          findsOneWidget);
      expect(find.descendant(of: readingEntry('o6'), matching: find.byType(ExcludeSemantics)), findsWidgets);
      handle.dispose();
    });
  });

  group('actions', () {
    testWidgets('Update odometer opens the update screen; the new reading shows after saving', (tester) async {
      final log = RouteLog();
      final app = await pumpOdometer(tester, observers: [log]);
      await tester.tap(_key('update-odometer'));
      await settle(tester, rounds: 3);
      expect(log.pushed.last, '/odometer');
      await tester.enterText(find.byType(TextField), '8600');
      await tester.pump();
      await tester.tap(find.text('Save Odometer'));
      await settle(tester, rounds: 3);
      await tester.tap(find.text('Confirm'));
      await settle(tester, rounds: 4);
      expect(find.byType(OdometerHistoryScreen), findsOneWidget);
      expect(app.selected!.currentOdometer, 8600);
      expect(_text(tester, _key('current-value')), '8,600 km');
      expect(_text(tester, _key('stat-readings')), '7');
      final newest = app.readingsFor(app.selected!).first;
      expect(_text(tester, inReading(newest.readingId, _key('reading-delta'))), '+150 km');
      expect(_text(tester, inReading(newest.readingId, _key('reading-gap'))),
          readingGap(today().difference(DateTime(2026, 11, 21)).inDays));
      expect(inReading(newest.readingId, _key('dot-latest')), findsOneWidget);
      expect(_text(tester, _key('updated')), endsWith('· today'));
    });

    testWidgets('back returns to the dashboard; targets are 48 dp', (tester) async {
      await pumpOdometer(tester);
      for (final k in ['back', 'update-odometer']) {
        final size = tester.getSize(_key(k));
        expect(math.min(size.width, size.height), greaterThanOrEqualTo(48), reason: k);
      }
      await tester.tap(_key('back'));
      await settle(tester, rounds: 3);
      expect(find.byType(OdometerHistoryScreen), findsNothing);
    });
  });

  group('layout', () {
    for (final size in const [Size(320, 640), Size(360, 780), Size(412, 915)]) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets('${size.width.round()}x${size.height.round()} text $scale: no overflow, stats on one line',
            (tester) async {
          await pumpOdometer(tester, size: size, textScale: scale);
          expect(tester.takeException(), isNull);
          // the stats' values stay on one line
          for (final k in ['stat-average', 'stat-readings', 'stat-tracked']) {
            final p = tester.renderObject<RenderParagraph>(_key(k));
            expect(p.didExceedMaxLines, isFalse, reason: k);
          }
          // no text cut with an ellipsis, the right column of the rows on one line
          for (final p in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
            expect(p.didExceedMaxLines, isFalse);
            expect(p.overflow, isNot(TextOverflow.ellipsis));
          }
          for (final id in _demo.take(5)) {
            for (final k in ['reading-delta', 'reading-gap']) {
              final p = tester.renderObject<RenderParagraph>(inReading(id, _key(k)));
              expect(p.size.height, lessThan(p.text.style!.fontSize! * 2.6), reason: '$id $k');
            }
          }
          await tester.scrollUntilVisible(_key('footer'), 300, scrollable: _page);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  test('text contrast reaches AA (4.5:1)', () {
    const band = DashColors.hero;
    final pairs = {
      'subtitle and "Current reading" (72 %) on the band': (_over(DashColors.onHero72, band), band),
      '"Updated" (70 %) on the band': (_over(DashColors.onHero70, band), band),
      'stat labels (65 %) on the band': (_over(DashColors.onHero65, band), band),
      'white on Update odometer': (Colors.white, DashColors.accent),
      'ink on white': (DashColors.ink, DashColors.card),
      'secondary on white (dates, years, chart labels)': (DashColors.secondary, DashColors.card),
      'link on white (at service, by)': (DashColors.link, DashColors.card),
      'muted on the tag': (DashColors.muted, DashColors.tag),
      'ink on the page ("Readings")': (DashColors.ink, DashColors.page),
      'secondary on the page (footer)': (DashColors.secondary, DashColors.page),
    };
    for (final MapEntry(key: what, value: (fg, bg)) in pairs.entries) {
      expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: what);
    }
  });
}
