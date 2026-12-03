import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/component_detail_screen.dart';
import 'package:motorcyclecare/screens/owner/component_status_screen.dart';
import 'package:motorcyclecare/screens/owner/dashboard_screen.dart';
import 'package:motorcyclecare/screens/owner/dashboard_theme.dart';
import 'package:motorcyclecare/screens/owner/history_screen.dart';
import 'package:motorcyclecare/screens/owner/record_maintenance_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/utils/format.dart';

import 'component_status_support.dart';

/// WCAG contrast ratio of two opaque colours.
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

/// The keys of the rows on screen, top to bottom.
List<String> _rowKeys(WidgetTester tester) {
  final rows = find.byWidgetPredicate((w) {
    final k = w.key;
    return k is ValueKey<String> && (k.value.startsWith('attention-') || k.value.startsWith('on-track-'));
  });
  final found = rows.evaluate().map((e) => (e.widget.key! as ValueKey<String>).value).toList();
  found.sort((a, b) => tester.getTopLeft(componentRow(a)).dy.compareTo(tester.getTopLeft(componentRow(b)).dy));
  return found;
}

String _text(WidgetTester tester, String row, String key) =>
    tester.widget<Text>(inRow(row, find.byKey(ValueKey(key)))).data!;

/// A rule of the demo Vario renamed to [name].
Future<void> Function(AppState) _rename(String key, String name) => (app) async {
      final r = app.ruleFor(app.selected!, key);
      final err = await app.saveRule(MaintenanceRule(
        ruleId: r.ruleId,
        catalogId: r.catalogId,
        componentKey: r.componentKey,
        componentName: name,
        intervalKm: r.intervalKm,
        intervalMonths: r.intervalMonths,
        sourceReference: r.sourceReference,
      ));
      expect(err, isNull);
    };

/// A new model with no rules yet, and a motorcycle of it selected.
Future<void> _noRules(AppState app) async {
  final (model, err) = await app.saveModel(const MotorcycleCatalog(
      catalogId: '', motorcycleType: MotorcycleType.matic, make: 'Honda', model: 'Stylo 160', modelYear: 2025));
  expect(err, isNull);
  expect(await app.addMotorcycle(catalogId: model!.catalogId, plateNumber: 'B 1234 XYZ', odometerKm: 120), isNull);
  final m = app.myMotorcycles.firstWhere((m) => m.catalogId == model.catalogId);
  app.selectMotorcycle(m.motorcycleId);
  expect(app.statusesFor(m), isEmpty);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Order and data', () {
    testWidgets('the rows come in the dashboard\'s order, one per component, never merged', (tester) async {
      final app = await pumpComponents(tester);
      final statuses = app.statusesFor(app.selected!);
      final expected = [
        for (final s in attentionRows(statuses)) 'attention-${s.rule.componentKey}',
        for (final row in onTrackRows(statuses))
          for (final s in row) 'on-track-${s.rule.componentKey}',
      ];
      expect(onTrackRows(statuses).any((r) => r.length > 1), isTrue,
          reason: 'Air Filter and Spark Plug share a row on the dashboard');
      expect(_rowKeys(tester), expected);
      expect(expected, hasLength(statuses.length));
      expect(expected.take(2), ['attention-gear', 'attention-engine']);
    });

    testWidgets('band: title, the motorcycle line, the bell badge; the old vehicle strip and info box are gone',
        (tester) async {
      final app = await pumpComponents(tester);
      final m = app.selected!;
      expect(find.text(ComponentStatusScreen.title), findsOneWidget);
      final line = tester.widget<Text>(find.byKey(const ValueKey('motorcycle-line'))).data!;
      expect(line.replaceAll(' ', ' '), motorcycleLine(app, m));
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('reminders')), matching: find.text('${app.unreadReminders(m)}')),
          findsOneWidget);
      expect(find.textContaining('Based on Admin rules'), findsNothing);
      expect(find.text('Component Status'), findsNothing);
      expect(find.text('View Maintenance History'), findsNothing);
      expect(find.text(ComponentStatusScreen.footer), findsOneWidget);
    });

    testWidgets('the badge is hidden at 0 unread', (tester) async {
      await pumpComponents(tester, prepare: (app) => app.markAllRemindersRead(app.selected!));
      expect(find.byKey(const ValueKey('reminder-badge')), findsNothing);
    });

    testWidgets('numbers come from the statuses: due text, serviced line, due line', (tester) async {
      final app = await pumpComponents(tester);
      final m = app.selected!;
      final gear = app.statusOf(m, app.ruleFor(m, 'gear'));
      final engine = app.statusOf(m, app.ruleFor(m, 'engine'));
      expect(_text(tester, 'attention-gear', 'due-text'), keepTogether(dueText(gear, m.currentOdometer)));
      expect(_text(tester, 'attention-gear', 'serviced').replaceAll(' ', ' '),
          'Serviced ${fmtKm(gear.lastRecord!.odometerKm)} · ${shortDate(gear.lastRecord!.serviceDate)}');
      expect(_text(tester, 'attention-gear', 'due-at').replaceAll(' ', ' '), 'Due ${fmtKm(gear.nextKm)}',
          reason: 'overdue by km: what it was due at');
      expect(_text(tester, 'attention-engine', 'due-at').replaceAll(' ', ' '),
          'Due ${fmtKm(engine.nextKm)} or ${shortDate(engine.nextDate)}',
          reason: 'due soon, with months in the rule');
      expect(_text(tester, 'on-track-air', 'left-text').replaceAll(' ', ' '),
          dueText(app.statusOf(m, app.ruleFor(m, 'air')), m.currentOdometer));
      expect(find.text('On track'), findsOneWidget);
      expect(find.text('4 parts'), findsOneWidget);
    });

    testWidgets('"Due …" stays in the right column, on its own line when the two texts do not fit', (tester) async {
      for (final (size, scale) in const [(Size(360, 780), 1.0), (Size(320, 640), 1.3)]) {
        await pumpComponents(tester, size: size, textScale: scale);
        final gearDue = tester.getRect(inRow('attention-gear', find.byKey(const ValueKey('due-at'))));
        final engineDue = tester.getRect(inRow('attention-engine', find.byKey(const ValueKey('due-at'))));
        final engineServed = tester.getRect(inRow('attention-engine', find.byKey(const ValueKey('serviced'))));
        expect(engineDue.right, closeTo(gearDue.right, 0.5));
        expect(engineDue.top, greaterThanOrEqualTo(engineServed.bottom), reason: 'under the left text, not over it');
        expect(tester.takeException(), isNull);
      }
    });

    test('dates: the year only when it is not this year; "Since new" without a record', () {
      final now = today();
      expect(shortDate(DateTime(now.year, 3, 2)), '2 Mar');
      expect(shortDate(DateTime(now.year - 1, 3, 2)), '2 Mar ${now.year - 1}');
    });

    testWidgets('"Since new" when the component was never serviced', (tester) async {
      final app = await pumpComponents(tester);
      final cvt = app.statusOf(app.selected!, app.ruleFor(app.selected!, 'cvt'));
      expect(cvt.lastRecord, isNull);
      expect(servicedLine(cvt), 'Since new');
      // an attention row of a component never serviced (Dodi's Suzuki Address: Gear Oil)
      await pumpComponents(tester, account: ('dodi@mail.com', 'dodi123', 'm4'));
      expect(_text(tester, 'attention-gear', 'serviced'), 'Since new');
    });

    testWidgets('long names wrap to two lines; the status text keeps its width', (tester) async {
      await pumpComponents(tester, prepare: _rename('gear', 'Final Drive Gear Oil and Transmission Seals'));
      expect(tester.takeException(), isNull);
      final name = inRow('attention-gear', find.text('Final Drive Gear Oil and Transmission Seals'));
      final due = inRow('attention-gear', find.byKey(const ValueKey('due-text')));
      expect(tester.getSize(name).height, greaterThan(tester.getSize(due).height * 1.5));
      expect(tester.getRect(name).right, lessThan(tester.getRect(due).left));
      final width = tester.getSize(due).width;
      await pumpComponents(tester);
      expect(tester.getSize(inRow('attention-gear', find.byKey(const ValueKey('due-text')))).width, width);
    });
  });

  group('Health bar', () {
    testWidgets('one segment per component, in the list\'s order and the status colours', (tester) async {
      final app = await pumpComponents(tester);
      final (attention, onTrack) = componentGroups(app.statusesFor(app.selected!));
      final order = [...attention, ...onTrack];
      final segments = [for (final s in order) find.byKey(ValueKey('health-${s.rule.componentKey}'))];
      for (final (i, s) in order.indexed) {
        expect(segments[i], findsOneWidget);
        final colour = (tester.widget<Container>(segments[i]).decoration! as BoxDecoration).color;
        expect(
            colour,
            switch (s.status) {
              MaintenanceStatus.overdue => DashColors.onHeroOverdue,
              MaintenanceStatus.dueSoon => DashColors.onHeroDueSoon,
              MaintenanceStatus.onTrack => DashColors.onHeroOnTrack,
            });
        if (i > 0) {
          expect(tester.getTopLeft(segments[i]).dx - tester.getTopRight(segments[i - 1]).dx, closeTo(4, 0.01));
        }
        expect(tester.getSize(segments[i]).height, 7);
      }
      expect(order, hasLength(6));
      expect(
          find.byWidgetPredicate((w) =>
              w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('health-') && w is Container),
          findsNWidgets(6));
      expect(find.bySemanticsLabel('1 overdue, 1 due soon, 4 on track'), findsOneWidget);
    });

    test('legend: no zero counts; all on track', () {
      ComponentStatus st(MaintenanceStatus s) => ComponentStatus(
            rule: const MaintenanceRule(
                ruleId: 'r',
                catalogId: 'c',
                componentKey: 'k',
                componentName: 'K',
                intervalKm: 1000,
                intervalMonths: 6,
                sourceReference: ''),
            lastRecord: null,
            baseKm: 0,
            baseDate: DateTime(2026),
            usedKm: 0,
            kmPercent: 0,
            timePercent: 0,
            status: s,
            nextKm: 1000,
            nextDate: DateTime(2026, 7),
          );
      const o = MaintenanceStatus.overdue, d = MaintenanceStatus.dueSoon, t = MaintenanceStatus.onTrack;
      expect(healthLegend([st(o), st(d), st(t), st(t)]), ['1 overdue', '1 due soon', '2 on track']);
      expect(healthLegend([st(o), st(t)]), ['1 overdue', '1 on track']);
      expect(healthLegend([st(d), st(d)]), ['2 due soon']);
      expect(healthLegend([st(t), st(t), st(t)]), ['All 3 parts on track']);
      expect(healthLegend([st(t)]), ['All 1 part on track']);
    });

    testWidgets('all on track: no Needs attention card, "All 6 parts on track"', (tester) async {
      await pumpComponents(tester, prepare: serviceEverything);
      expect(find.text('Needs attention'), findsNothing);
      expect(find.text('All 6 parts on track'), findsOneWidget);
      expect(find.text('6 parts'), findsOneWidget);
      expect(find.byKey(const ValueKey('log-service')), findsNothing);
    });

    testWidgets('no rules for the model: the message under the band, the actions kept', (tester) async {
      await pumpComponents(tester, prepare: _noRules);
      expect(find.text(ComponentStatusScreen.empty), findsOneWidget);
      expect(find.byKey(const ValueKey('health-bar')), findsNothing);
      expect(find.byKey(const ValueKey('record-service')), findsOneWidget);
      expect(find.byKey(const ValueKey('history')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Tracks', () {
    testWidgets('overdue: the fill reaches the end, the due marker at 100 / progress of the width', (tester) async {
      final app = await pumpComponents(tester);
      final gear = app.statusOf(app.selected!, app.ruleFor(app.selected!, 'gear'));
      expect(progressOf(gear), greaterThan(100));
      final track = inRow('attention-gear', find.byType(DueTrack));
      final rect = tester.getRect(track);
      final fill = tester.getRect(inRow('attention-gear', find.byKey(const ValueKey('track-fill'))));
      final marker = tester.getRect(inRow('attention-gear', find.byKey(const ValueKey('due-marker'))));
      expect(fill.width, closeTo(rect.width, 0.01));
      expect((marker.center.dx - rect.left) / rect.width, closeTo(100 / progressOf(gear), 0.005));
      expect(marker.size, const Size(2, 15));
      expect(marker.center.dy, closeTo(rect.center.dy, 0.01));
      expect(rect.height, 7);
      expect(
          const DueTrack(progress: 106, height: 7, colour: DashColors.overdueBar, fill: kAlwaysCompleteAnimation)
              .markerShare,
          closeTo(0.943, 0.001));
    });

    testWidgets('due soon: the fill at its progress, the marker at the end; on track: no marker', (tester) async {
      final app = await pumpComponents(tester);
      final engine = app.statusOf(app.selected!, app.ruleFor(app.selected!, 'engine'));
      final rect = tester.getRect(inRow('attention-engine', find.byType(DueTrack)));
      final fill = tester.getRect(inRow('attention-engine', find.byKey(const ValueKey('track-fill'))));
      final marker = tester.getRect(inRow('attention-engine', find.byKey(const ValueKey('due-marker'))));
      expect(fill.width / rect.width, closeTo(progressOf(engine) / 100, 0.005));
      expect(marker.right, closeTo(rect.right, 0.01));
      final fillColour = (tester
              .widget<DecoratedBox>(inRow('attention-engine', find.byKey(const ValueKey('track-fill'))))
              .decoration as BoxDecoration)
          .color;
      expect(fillColour, DashColors.dueSoonBar);
      expect(inRow('on-track-air', find.byKey(const ValueKey('due-marker'))), findsNothing);
      expect(tester.getSize(inRow('on-track-air', find.byType(DueTrack))).height, 5);
    });

    testWidgets('semantics: the row reads its progress and how far off it is', (tester) async {
      final handle = tester.ensureSemantics();
      final app = await pumpComponents(tester);
      final gear = app.statusOf(app.selected!, app.ruleFor(app.selected!, 'gear'));
      final pct = progressOf(gear).round();
      expect(find.bySemanticsLabel(RegExp('^Gear Oil, $pct percent of interval used, 250 kilometres overdue')),
          findsOneWidget);
      handle.dispose();
    });

    testWidgets('the fills grow once from 0; reduced motion shows them at once', (tester) async {
      await pumpComponents(tester, settled: false);
      await tester.pump();
      await tester.pump();
      final fill = inRow('attention-engine', find.byKey(const ValueKey('track-fill')));
      final start = tester.getSize(fill).width;
      await tester.pump(const Duration(milliseconds: 900));
      final end = tester.getSize(fill).width;
      expect(start, lessThan(end * 0.2));
      expect(end, greaterThan(0));

      await tester.pumpWidget(const SizedBox.shrink());
      await pumpComponents(tester, settled: false, reducedMotion: true);
      await tester.pump();
      await tester.pump();
      expect(
          tester.getSize(inRow('attention-engine', find.byKey(const ValueKey('track-fill')))).width, closeTo(end, 0.5));
    });
  });

  group('Navigation', () {
    Future<RouteLog> open(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      final log = RouteLog();
      await pumpComponents(tester, observers: [log]);
      return log;
    }

    Future<void> tap(WidgetTester tester, Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await settle(tester, rounds: 3);
    }

    testWidgets('Log this service opens Record maintenance with the component preselected', (tester) async {
      final log = await open(tester);
      await tap(tester, inRow('attention-gear', find.byKey(const ValueKey('log-service'))));
      expect(log.pushed.last, '/record');
      expect(tester.widget<RecordMaintenanceScreen>(find.byType(RecordMaintenanceScreen)).preselected, {'gear'});
    });

    testWidgets('Log this service takes the taps 48 dp high', (tester) async {
      final log = await open(tester);
      final link = inRow('attention-engine', find.byKey(const ValueKey('log-service')));
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      final r = tester.getRect(link);
      expect(r.height, lessThan(48));
      // just inside the 48 dp band above the words
      await tester.tapAt(Offset(r.center.dx, r.center.dy - 23));
      await settle(tester, rounds: 3);
      expect(log.pushed.last, '/record');
      expect(tester.widget<RecordMaintenanceScreen>(find.byType(RecordMaintenanceScreen)).preselected, {'engine'});
    });

    testWidgets('Record service opens Record maintenance with nothing preselected', (tester) async {
      final log = await open(tester);
      await tap(tester, find.byKey(const ValueKey('record-service')));
      expect(log.pushed.last, '/record');
      expect(tester.widget<RecordMaintenanceScreen>(find.byType(RecordMaintenanceScreen)).preselected, isEmpty);
    });

    testWidgets('History opens the maintenance history', (tester) async {
      final log = await open(tester);
      await tap(tester, find.byKey(const ValueKey('history')));
      expect(log.pushed.last, '/history');
      expect(find.byType(HistoryScreen), findsOneWidget);
    });

    testWidgets('a row opens the component\'s detail (attention and on track)', (tester) async {
      for (final (row, key) in [('attention-gear', 'gear'), ('on-track-brake', 'brake')]) {
        final log = await open(tester);
        await tap(tester, inRow(row, find.byKey(const ValueKey('track-fill'))));
        expect(log.pushed.last, '/component/$key');
        expect(find.byType(ComponentDetailScreen), findsOneWidget);
      }
    });

    testWidgets('back pops; the bell opens the reminders', (tester) async {
      await open(tester);
      await tap(tester, find.byKey(const ValueKey('reminders')));
      expect(find.text('Reminders'), findsWidgets);
      Navigator.of(tester.element(find.byType(ComponentStatusScreen))).pop();
      await settle(tester, rounds: 3);
      await tap(tester, find.byKey(const ValueKey('back')));
      expect(find.byType(ComponentStatusScreen), findsNothing);
      expect(find.byType(DashboardScreen), findsOneWidget);
    });
  });

  group('Layout', () {
    for (final size in const [Size(320, 640), Size(360, 780), Size(412, 915)]) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets(
            '${size.width.round()} x ${size.height.round()}, text ${(scale * 100).round()} %: no overflow, no '
            'ellipsis, Record service on one line, 48 dp targets', (tester) async {
          await pumpComponents(tester, size: size, textScale: scale);
          expect(tester.takeException(), isNull);
          for (final text in tester
              .widgetList<Text>(find.descendant(of: find.byType(ComponentStatusScreen), matching: find.byType(Text)))) {
            expect(text.overflow, isNot(TextOverflow.ellipsis));
          }
          final record = find.text(ComponentStatusScreen.recordLabel);
          final oneLine = TextPainter(
              text: TextSpan(text: 'X', style: tester.widget<Text>(record).style),
              textDirection: TextDirection.ltr,
              textScaler: TextScaler.linear(scale))
            ..layout();
          expect(tester.getSize(record).height, closeTo(oneLine.height, 0.5));
          for (final key in ['back', 'reminders', 'record-service', 'history']) {
            final s = tester.getSize(find.byKey(ValueKey(key)));
            expect(math.min(s.width, s.height), greaterThanOrEqualTo(48), reason: key);
          }
          final history = tester.getRect(find.byKey(const ValueKey('history')));
          final button = tester.getRect(find.byKey(const ValueKey('record-service')));
          if (size.width >= 360) {
            expect(history.center.dy, closeTo(button.center.dy, 0.5), reason: 'History beside Record service');
          }
          for (final row in _rowKeys(tester)) {
            expect(tester.getSize(componentRow(row)).height, greaterThanOrEqualTo(48));
          }
        });
      }
    }

    testWidgets('sizes follow the 360 dp reference: full size at 360 and wider, smaller at 320', (tester) async {
      double title() => tester.getSize(find.text(ComponentStatusScreen.title)).height;
      await pumpComponents(tester);
      final at360 = title();
      await pumpComponents(tester, size: const Size(412, 915));
      expect(title(), at360);
      await pumpComponents(tester, size: const Size(320, 640));
      expect(title(), lessThan(at360));
    });
  });

  group('Colours', () {
    test('due soon is amber, its text at least 4.5:1 on white', () {
      expect(DashColors.dueSoon, const Color(0xFF8A5A00));
      expect(DashColors.dueSoonBar, const Color(0xFFC08A1E));
      expect(_contrast(DashColors.dueSoon, Colors.white), greaterThanOrEqualTo(4.5));
    });

    test('text on white, on the page and on the band reaches AA', () {
      for (final c in [
        DashColors.overdue,
        DashColors.dueSoon,
        DashColors.onTrack,
        DashColors.link,
        DashColors.secondary,
        DashColors.ink
      ]) {
        expect(_contrast(c, DashColors.card), greaterThanOrEqualTo(4.5), reason: '$c on white');
      }
      expect(_contrast(DashColors.secondary, DashColors.page), greaterThanOrEqualTo(4.5), reason: 'the footer');
      expect(_contrast(DashColors.muted, DashColors.page), greaterThanOrEqualTo(4.5), reason: 'the empty message');
      for (final a in [0.72, 0.8]) {
        expect(_contrast(_over(Colors.white.withValues(alpha: a), DashColors.hero), DashColors.hero),
            greaterThanOrEqualTo(4.5));
      }
      expect(_contrast(Colors.white, DashColors.accent), greaterThanOrEqualTo(4.5), reason: 'Record service');
    });

    testWidgets('the due-soon colours on the dashboard and this screen', (tester) async {
      await pumpComponents(tester);
      expect(tester.widget<Text>(inRow('attention-engine', find.byKey(const ValueKey('due-text')))).style!.color,
          DashColors.dueSoon);
      expect(tester.widget<Text>(inRow('attention-gear', find.byKey(const ValueKey('due-text')))).style!.color,
          DashColors.overdue);
    });
  });
}
