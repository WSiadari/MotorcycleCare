import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/dashboard_theme.dart';
import 'package:motorcyclecare/screens/owner/history_screen.dart';
import 'package:motorcyclecare/screens/owner/record_maintenance_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';

import 'history_support.dart';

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

/// The page's own (vertical) scroll view.
Finder get _page => find.descendant(of: find.byType(HistoryScreen), matching: find.byType(Scrollable)).first;

/// Logs a service today at the current odometer with [items] (component: work).
Future<void> Function(AppState) _log(Map<String, String> items, {String? workshop}) => (app) async {
      final m = app.selected!;
      final (_, err) = await app.saveRecord(
          motorcycle: m,
          serviceDate: DateTime.now(),
          odometerKm: m.currentOdometer,
          items: items,
          workshopName: workshop);
      expect(err, isNull);
    };

/// A chip's box (its coloured pill).
BoxDecoration _chipDecoration(WidgetTester tester, String id) => tester
    .widget<AnimatedContainer>(find.descendant(of: _key('chip-$id'), matching: find.byType(AnimatedContainer)))
    .decoration! as BoxDecoration;

ServiceRecord _record(String id, DateTime date, int km) => ServiceRecord(
      recordId: id,
      motorcycleId: 'm',
      serviceDate: date,
      odometerKm: km,
      items: const [ServiceRecordItem(ruleId: '1', componentKey: 'engine', workDescription: 'Replaced')],
    );

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('helpers', () {
    test('titles: one name, two, then two and how many more', () {
      expect(historyTitle(['Engine Oil']), ('Engine Oil', 0));
      expect(historyTitle(['Gear Oil', 'Air Filter']), ('Gear Oil, Air Filter', 0));
      expect(historyTitle(['Gear Oil', 'Air Filter', 'Spark Plug']), ('Gear Oil, Air Filter', 1));
      expect(historyTitle(['Gear Oil', 'Air Filter', 'Spark Plug', 'Brake Pads']), ('Gear Oil, Air Filter', 2));
    });

    test('records are grouped by year, newest first, in their order', () {
      final groups = groupByYear([
        _record('a', DateTime(2026, 9, 28), 6700),
        _record('b', DateTime(2026, 1, 5), 4700),
        _record('c', DateTime(2025, 11, 14), 4200),
        _record('d', DateTime(2024, 3, 2), 1200),
      ]);
      expect([for (final (y, rs) in groups) '$y: ${rs.map((r) => r.recordId).join(' ')}'],
          ['2026: a b', '2025: c', '2024: d']);
      expect(groupByYear(const []), isEmpty);
    });

    test('initials: up to two letters', () {
      expect(initialsOf('Eko Saputra'), 'ES');
      expect(initialsOf('budi santoso wijaya'), 'BS');
      expect(initialsOf('Eko'), 'E');
      expect(initialsOf(null), 'M');
    });
  });

  group('summary', () {
    testWidgets('services, the last one, the km since (all records, not the filtered ones)', (tester) async {
      await pumpHistory(tester, filter: 'gear');
      expect(_text(tester, _key('summary-count')), '4');
      expect(find.descendant(of: _key('summary'), matching: find.text('services')), findsOneWidget);
      expect(_text(tester, _key('summary-last')), '28 Sep');
      expect(_text(tester, _key('summary-since')), '1,750');
      expect(find.descendant(of: _key('summary'), matching: find.text('km since')), findsOneWidget);
    });

    testWidgets('no records: 0 services, dashes', (tester) async {
      await pumpHistory(tester, prepare: addBareMotorcycle);
      expect(_text(tester, _key('summary-count')), '0');
      expect(_text(tester, _key('summary-last')), '—');
      expect(_text(tester, _key('summary-since')), '—');
      expect(find.text(HistoryScreen.emptyTitle), findsOneWidget);
      expect(find.text(HistoryScreen.emptyBody), findsOneWidget);
      expect(find.byKey(const ValueKey('record-r4')), findsNothing);
    });

    testWidgets('one record: "service", km since never negative', (tester) async {
      await pumpHistory(tester, prepare: (app) async {
        await addBareMotorcycle(app);
        await _log({'engine': 'Replaced'})(app);
      });
      expect(_text(tester, _key('summary-count')), '1');
      expect(find.descendant(of: _key('summary'), matching: find.text('service')), findsOneWidget);
      expect(_text(tester, _key('summary-since')), '0');
    });
  });

  group('filters', () {
    testWidgets('chips with their counts; a component with no record has its name alone', (tester) async {
      await pumpHistory(tester);
      String chip(String id) => _text(tester, find.descendant(of: _key('chip-$id'), matching: find.byType(Text)));
      expect(chip('all'), 'All · 4');
      expect(chip('engine'), 'Engine Oil · 3');
      expect(chip('gear'), 'Gear Oil · 1');
      expect(chip('brake'), 'Brake Pads · 1');
      expect(chip('cvt'), 'CVT Belt');
      expect(find.textContaining('· 0'), findsNothing);
      expect(_chipDecoration(tester, 'all').color, DashColors.accent);
      expect(_chipDecoration(tester, 'engine').color, DashColors.card);
      // one row, not wrapping
      expect(tester.getCenter(_key('chip-cvt')).dy, tester.getCenter(_key('chip-all')).dy);
      expect(find.textContaining('newest first'), findsNothing);
    });

    testWidgets('the filter the screen opens with is selected and shown', (tester) async {
      await pumpHistory(tester, filter: 'cvt');
      expect(_chipDecoration(tester, 'cvt').color, DashColors.accent);
      expect(_chipDecoration(tester, 'all').color, DashColors.card);
      final chip = tester.getRect(find.descendant(of: _key('chip-cvt'), matching: find.byType(AnimatedContainer)));
      expect(chip.left, greaterThanOrEqualTo(0));
      expect(chip.right, lessThanOrEqualTo(360));
      expect(find.text('No service recorded for CVT Belt yet.'), findsOneWidget);
      expect(find.textContaining('first odometer reading'), findsOneWidget);
    });

    testWidgets('a chip already in view does not move the row', (tester) async {
      await pumpHistory(tester, filter: 'engine');
      expect(tester.getRect(_key('chip-all')).left, greaterThanOrEqualTo(0));
    });

    testWidgets('filtering shows the records that cover the component; All shows them all again', (tester) async {
      await pumpHistory(tester);
      for (final id in ['r1', 'r2', 'r3', 'r4']) {
        expect(recordEntry(id), findsOneWidget);
      }
      await tester.tap(_key('chip-gear'));
      await settle(tester, rounds: 2);
      expect(recordEntry('r2'), findsOneWidget);
      for (final id in ['r1', 'r3', 'r4']) {
        expect(recordEntry(id), findsNothing);
      }
      expect(_chipDecoration(tester, 'gear').color, DashColors.accent);
      // the newest record overall is not in this list: no Latest, no filled dot
      expect(find.byKey(const ValueKey('tag-latest')), findsNothing);
      expect(find.byKey(const ValueKey('dot-latest')), findsNothing);
      await tester.tap(_key('chip-all'));
      await settle(tester, rounds: 2);
      expect(recordEntry('r1'), findsOneWidget);
    });
  });

  group('timeline', () {
    testWidgets('one year label; the newest record has Latest, the filled dot and its border', (tester) async {
      await pumpHistory(tester);
      expect(_key('year-2026'), findsOneWidget);
      expect(tester.getTopLeft(_key('year-2026')).dy, lessThan(tester.getTopLeft(recordEntry('r4')).dy));
      expect(inRecord('r4', _key('tag-latest')), findsOneWidget);
      expect(inRecord('r4', _key('dot-latest')), findsOneWidget);
      expect(find.byKey(const ValueKey('tag-latest')), findsOneWidget);
      expect(find.byKey(const ValueKey('dot-latest')), findsOneWidget);
      for (final id in ['r1', 'r2', 'r3']) {
        expect(inRecord(id, _key('dot')), findsOneWidget);
      }
      Color border(String id) =>
          ((tester.widget<Container>(inRecord(id, _key('record-card'))).decoration! as BoxDecoration).border! as Border)
              .top
              .color;
      expect(border('r4'), DashColors.latestBorder);
      expect(border('r3'), DashColors.cardBorder);
    });

    testWidgets('the line runs under every dot but the last record\'s', (tester) async {
      await pumpHistory(tester);
      await tester.scrollUntilVisible(recordEntry('r1'), 300, scrollable: _page);
      for (final id in ['r4', 'r3', 'r2']) {
        expect(inRecord(id, _key('rail-line')), findsOneWidget, reason: id);
      }
      expect(inRecord('r1', _key('rail-line')), findsNothing);
    });

    testWidgets('titles and tags: one component and its work, several and "N parts"', (tester) async {
      await pumpHistory(tester);
      expect(_text(tester, inRecord('r4', _key('record-title'))), 'Engine Oil');
      expect(_text(tester, inRecord('r4', find.descendant(of: _key('tag-work'), matching: find.byType(Text)))),
          'Replaced engine oil (0.8 L)');
      expect(_text(tester, inRecord('r2', _key('record-title'))), 'Gear Oil, Air Filter +2');
      expect(
          _text(tester, inRecord('r2', find.descendant(of: _key('tag-work'), matching: find.byType(Text)))), '4 parts');
      expect(_text(tester, inRecord('r4', _key('record-km'))), 'at 6,700 km');
    });

    testWidgets('two components: both names, "2 parts"', (tester) async {
      final app = await pumpHistory(tester, prepare: _log({'air': 'Cleaned', 'spark': 'Replaced'}));
      final id = app.recordsFor(app.selected!).first.recordId;
      expect(_text(tester, inRecord(id, _key('record-title'))), 'Air Filter, Spark Plug');
      expect(
          _text(tester, inRecord(id, find.descendant(of: _key('tag-work'), matching: find.byType(Text)))), '2 parts');
      expect(inRecord(id, _key('tag-latest')), findsOneWidget);
    });

    testWidgets('a single component without work has no work tag', (tester) async {
      final app = await pumpHistory(tester, prepare: _log({'cvt': ''}));
      final id = app.recordsFor(app.selected!).first.recordId;
      expect(_text(tester, inRecord(id, _key('record-title'))), 'CVT Belt');
      expect(inRecord(id, _key('tag-work')), findsNothing);
      expect(inRecord(id, _key('tag-latest')), findsOneWidget);
    });

    testWidgets('who: the mechanic\'s initials and name · workshop, or the user icon and You · self-service',
        (tester) async {
      await pumpHistory(tester);
      expect(_text(tester, find.descendant(of: inRecord('r4', _key('avatar-initials')), matching: find.byType(Text))),
          'ES');
      expect(_text(tester, inRecord('r4', _key('record-who'))), 'Eko Saputra · AHASS Sudirman');
      expect(inRecord('r3', _key('avatar-self')), findsOneWidget);
      expect(inRecord('r3', _key('avatar-initials')), findsNothing);
      expect(_text(tester, inRecord('r3', _key('record-who'))), 'You · self-service');
      expect(find.textContaining('Logged by'), findsNothing);
      expect(find.textContaining('Mechanic ·'), findsNothing);
    });

    testWidgets('Receipt only with a receipt; no "No receipt attached"; no actions row without actions',
        (tester) async {
      await pumpHistory(tester);
      expect(inRecord('r4', _key('action-receipt')), findsOneWidget);
      expect(inRecord('r3', _key('action-receipt')), findsNothing);
      expect(inRecord('r3', _key('actions-line')), findsNothing);
      expect(inRecord('r3', _key('action-rate')), findsNothing);
      expect(find.text('No receipt attached'), findsNothing);
      expect(find.text('View receipt'), findsNothing);
      await tester.tap(inRecord('r4', _key('action-receipt')));
      await settle(tester, rounds: 2);
      expect(find.text('Service receipt'), findsOneWidget);
    });

    testWidgets('Rate mechanic, then "You rated 5/5" (not a button)', (tester) async {
      final app = await pumpHistory(tester);
      expect(inRecord('r4', _key('action-rate')), findsOneWidget);
      expect(inRecord('r4', _key('action-rated')), findsNothing);
      await tester.tap(inRecord('r4', _key('action-rate')));
      await settle(tester, rounds: 2);
      await tester.tap(find.text('Send Review'));
      await settle(tester, rounds: 2);
      expect(app.myReviewOf('u12')!.rating, 5);
      expect(inRecord('r4', _key('action-rate')), findsNothing);
      expect(find.descendant(of: inRecord('r4', _key('action-rated')), matching: find.text('You rated 5/5')),
          findsOneWidget);
      expect(find.descendant(of: inRecord('r4', _key('action-rated')), matching: find.byType(InkWell)), findsNothing);
    });

    testWidgets('an earlier rating shows its stars', (tester) async {
      await pumpHistory(tester, prepare: (app) async {
        final r4 = app.recordsFor(app.selected!).first;
        expect(await app.rateMechanic(record: r4, rating: 4, comment: ''), isNull);
      });
      expect(find.descendant(of: inRecord('r4', _key('action-rated')), matching: find.text('You rated 4/5')),
          findsOneWidget);
    });

    testWidgets('each record reads as one sentence; the actions stay buttons; the rail is left out', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHistory(tester);
      expect(
          find.bySemanticsLabel('28 September 2026, Engine Oil, replaced engine oil (0.8 L), at 6,700 kilometres, '
              'by Eko Saputra, AHASS Sudirman. Latest.'),
          findsOneWidget);
      expect(
          find.bySemanticsLabel('5 August 2026, Engine Oil, replaced engine oil (self-service), at 4,700 kilometres, '
              'by you, self-service.'),
          findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^14 June 2026, Gear Oil, Air Filter, Spark Plug and Brake Pads, 4 parts')),
          findsOneWidget);
      expect(tester.getSemantics(inRecord('r4', _key('action-receipt'))),
          matchesSemantics(label: 'Receipt', isButton: true, hasTapAction: true));
      expect(find.bySemanticsLabel('Sep'), findsNothing);
      handle.dispose();
    });
  });

  group('actions', () {
    testWidgets('Record service opens Record maintenance with nothing preselected', (tester) async {
      final log = RouteLog();
      await pumpHistory(tester, observers: [log]);
      await tester.tap(_key('record-service'));
      await settle(tester, rounds: 2);
      expect(log.pushed.last, '/record');
      expect(tester.widget<RecordMaintenanceScreen>(find.byType(RecordMaintenanceScreen)).preselected, isEmpty);
    });

    testWidgets('back returns to Components', (tester) async {
      await pumpHistory(tester);
      await tester.tap(_key('back'));
      await settle(tester, rounds: 3);
      expect(find.byType(HistoryScreen), findsNothing);
      expect(find.text('Components'), findsOneWidget);
    });

    testWidgets('touch targets are 48 dp or more', (tester) async {
      await pumpHistory(tester, size: const Size(320, 640));
      for (final f in [
        _key('back'),
        _key('record-service'),
        _key('chip-all'),
        _key('chip-engine'),
        inRecord('r4', _key('action-receipt')),
        inRecord('r4', _key('action-rate')),
      ]) {
        final s = tester.getSize(f);
        expect(s.height, greaterThanOrEqualTo(48), reason: '$f');
        expect(s.width, greaterThanOrEqualTo(48), reason: '$f');
      }
    });
  });

  group('motion', () {
    testWidgets('records come in staggered; with reduced motion at once', (tester) async {
      await pumpHistory(tester, settled: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      double opacity(String id) =>
          tester.widget<Opacity>(find.ancestor(of: recordEntry(id), matching: find.byType(Opacity)).first).opacity;
      expect(opacity('r4'), lessThan(1));
      expect(opacity('r4'), greaterThan(opacity('r2')));
      await settle(tester, rounds: 2);
      expect(opacity('r4'), 1);
      expect(opacity('r1'), 1);
    });

    testWidgets('reduced motion: no stagger', (tester) async {
      await pumpHistory(tester, settled: false, reducedMotion: true);
      await tester.pump();
      await tester.pump();
      final o = tester.widget<Opacity>(find.ancestor(of: recordEntry('r2'), matching: find.byType(Opacity)).first);
      expect(o.opacity, 1);
    });
  });

  group('layout', () {
    for (final size in const [Size(320, 640), Size(360, 780), Size(412, 915)]) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets('${size.width.round()} x ${size.height.round()}, text $scale: no overflow, no "…"', (tester) async {
          await pumpHistory(tester, size: size, textScale: scale);
          expect(tester.takeException(), isNull);
          for (final id in ['r4', 'r3', 'r2', 'r1']) {
            await tester.scrollUntilVisible(recordEntry(id), 200, scrollable: _page);
            await tester.pump();
            expect(tester.takeException(), isNull);
            // "at 6,700 km" on one line, at the right of the title's first line
            final km = tester.renderObject<RenderParagraph>(
                find.descendant(of: inRecord(id, _key('record-km')), matching: find.byType(RichText)));
            expect(km.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(km.size.width + 0.5));
            final title = tester.getRect(inRecord(id, _key('record-title')));
            expect(tester.getRect(inRecord(id, _key('record-km'))).top, lessThan(title.top + 12));
          }
          for (final p in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
            expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
            expect(p.overflow, isNot(TextOverflow.ellipsis), reason: p.text.toPlainText());
          }
          // the summary's values stay on one line
          for (final k in ['summary-count', 'summary-last', 'summary-since']) {
            final p =
                tester.renderObject<RenderParagraph>(find.descendant(of: _key(k), matching: find.byType(RichText)));
            expect(p.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(p.size.width + 0.5), reason: k);
          }
        });
      }
    }
  });

  test('text on the page, the cards and the band reaches AA', () {
    const white = DashColors.card, page = DashColors.page, band = DashColors.hero;
    for (final (fg, bg, what) in [
      (DashColors.ink, white, 'titles, chips'),
      (DashColors.secondary, white, '+N, at km'),
      (DashColors.muted, white, 'who'),
      (DashColors.link, white, 'actions'),
      (DashColors.muted, DashColors.tag, 'tags'),
      (DashColors.link, DashColors.accentSoft, 'Latest, initials'),
      (DashColors.link, page, 'year'),
      (DashColors.ink, page, 'day, empty title'),
      (DashColors.secondary, page, 'month'),
      (DashColors.muted, page, 'empty text'),
      (Colors.white, DashColors.accent, 'selected chip, Record service'),
    ]) {
      expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: what);
    }
    for (final a in [DashColors.onHero65, DashColors.onHero72]) {
      expect(_contrast(_over(a, band), band), greaterThanOrEqualTo(4.5));
    }
  });
}
