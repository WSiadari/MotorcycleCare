import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/data/mock_backend.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/bike_art.dart';
import 'package:motorcyclecare/screens/owner/dashboard_hero.dart';
import 'package:motorcyclecare/screens/owner/dashboard_screen.dart';
import 'package:motorcyclecare/screens/owner/dashboard_theme.dart';
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/screens/owner/record_maintenance_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/motion.dart';
import 'package:motorcyclecare/utils/format.dart';

import 'dashboard_support.dart';

/// Counts the reloads (pull to refresh).
class _CountingBackend extends MockBackend {
  int catalogLoads = 0;

  @override
  Future<(List<MotorcycleCatalog>, List<MaintenanceRule>)> loadCatalog() {
    catalogLoads++;
    return super.loadCatalog();
  }
}

/// A text on screen, whatever its non-breaking spaces ("8,200 km" is shown as one piece).
Finder _text(String text) =>
    find.byWidgetPredicate((w) => w is Text && w.data?.replaceAll('\u00A0', ' ') == text, description: 'text "$text"');

/// The opacity of the entrance around [block] (1 when it has come in).
double _entrance(WidgetTester tester, Finder block) =>
    tester.widget<Opacity>(find.ancestor(of: block, matching: find.byType(Opacity)).first).opacity;

final _statusCard = find.byKey(const ValueKey('card-status'));
final _historyCard = find.byKey(const ValueKey('card-history'));
final _statusLine = find.byKey(const ValueKey('card-status-line'));
final _heroText = find.byKey(const ValueKey('dashboard-hero-text'));

/// The glow behind the bike (the hero's background painter).
bool _glow(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.descendant(of: find.byType(DashboardHero), matching: find.byType(CustomPaint)))
    .any((p) => p.painter != null && p.painter.runtimeType.toString() == '_GlowPainter');

/// Logs a service of [items] today on the demo owner's motorcycle (before the dashboard is shown).
Future<AppState> _serviced(WidgetTester tester, Map<String, String> items) async {
  final app = AppState.seeded();
  await tester.runAsync(() async {
    await app.login(demoOwner.$1, demoOwner.$2);
    app.selectMotorcycle(demoOwner.$3);
    final moto = app.selected!;
    await app.saveRecord(
        motorcycle: moto,
        serviceDate: today(),
        odometerKm: moto.currentOdometer,
        items: items,
        workshopName: 'AHASS Sudirman');
  });
  return app;
}

/// WCAG contrast ratio of two opaque colours.
double _contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final la = lum(a), lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Routes', () {
    testWidgets('every button, card and row opens its page', (tester) async {
      final log = RouteLog();
      await pumpDashboard(tester, observers: [log]);
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      Future<void> opens(Finder target, String route) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await settle(tester, rounds: 3);
        expect(log.pushed.last, route);
        nav.pop();
        await settle(tester, rounds: 3);
        expect(find.byType(DashboardHero), findsOneWidget);
      }

      await opens(find.text(DashboardHero.updateLabel), '/odometer');
      await opens(find.text(DashboardHero.historyLabel), '/odometer-history');
      await opens(_statusCard, '/status');
      await opens(_historyCard, '/history');
      await opens(find.text('See all'), '/status');
      await opens(find.byTooltip('Profile & settings'), '/profile');
      await opens(scheduleRow('attention-gear'), '/component/gear');
      await opens(scheduleRow('attention-engine'), '/component/engine');
      // a shared row opens its first component
      await opens(scheduleRow('on-track-air+spark'), '/component/air');
      await opens(scheduleRow('on-track-cvt'), '/component/cvt');
    });

    testWidgets('recording a service is still reachable: a row, then Record Maintenance', (tester) async {
      await pumpDashboard(tester);
      expect(find.text('Record service'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      await tester.tap(scheduleRow('attention-gear'));
      await settle(tester, rounds: 3);
      await tester.ensureVisible(find.text('Record maintenance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record maintenance'));
      await settle(tester, rounds: 3);
      expect(tester.widget<RecordMaintenanceScreen>(find.byType(RecordMaintenanceScreen)).preselected, {'gear'});
    });

    testWidgets('Reminders opens the reminders sheet', (tester) async {
      await pumpDashboard(tester);
      await tester.tap(find.byTooltip('Reminders'));
      await settle(tester, rounds: 3);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Gear Oil')), findsOneWidget);
    });

    testWidgets('Switch goes back to the list of motorcycles, also from the edge of its 48 dp target', (tester) async {
      await pumpDashboard(tester);
      final label = tester.getCenter(find.text('Switch'));
      // its row is as high as the words; the taps 22 dp above and below its middle are still its own
      for (final dy in [-22.0, 22.0]) {
        final hits = tester.hitTestOnBinding(label + Offset(0, dy));
        expect(
            hits.path.any((e) =>
                e.target is RenderObject && (e.target as RenderObject).toStringShort().contains('_RenderHitSlop')),
            isTrue,
            reason: 'dy $dy');
      }
      await tester.tapAt(label + const Offset(0, 20));
      await settle(tester, rounds: 3);
      expect(find.byType(DashboardScreen), findsNothing);
      expect(find.byType(MotorcyclesScreen), findsOneWidget);
    });
  });

  group('Component status card', () {
    testWidgets('demo: "6 parts" (the components of this motorcycle) and "1 overdue" in red', (tester) async {
      final app = await pumpDashboard(tester);
      final parts = app.statusesFor(app.selected!).length;
      expect(parts, 6);
      expect(find.descendant(of: _statusCard, matching: find.text('$parts')), findsOneWidget);
      expect(find.descendant(of: _statusCard, matching: find.text('parts')), findsOneWidget);
      expect(tester.widget<Text>(_statusLine).data, '1 overdue');
      expect(tester.widget<Text>(_statusLine).style!.color, DashColors.overdue);
      expect(find.descendant(of: _historyCard, matching: find.text('4')), findsOneWidget);
      expect(find.descendant(of: _historyCard, matching: find.text('records')), findsOneWidget);
    });

    testWidgets('nothing overdue: "1 due soon" in amber', (tester) async {
      final app = await _serviced(tester, {'gear': 'Replaced gear oil'});
      await pumpDashboard(tester, app: app);
      expect(tester.widget<Text>(_statusLine).data, '1 due soon');
      expect(tester.widget<Text>(_statusLine).style!.color, DashColors.dueSoon);
    });

    testWidgets('everything on track: "All on track" in green, no Needs attention, the banner above the schedule',
        (tester) async {
      final app = await _serviced(tester, {'gear': 'Replaced gear oil', 'engine': 'Replaced engine oil'});
      await pumpDashboard(tester, app: app);
      expect(app.statusesFor(app.selected!).every((s) => s.status == MaintenanceStatus.onTrack), isTrue);
      expect(tester.widget<Text>(_statusLine).data, 'All on track');
      expect(tester.widget<Text>(_statusLine).style!.color, DashColors.onTrack);
      expect(find.textContaining('Needs attention'), findsNothing);
      expect(scheduleRows('attention'), findsNothing);
      expect(find.text('6 parts'), findsOneWidget); // On track counts components, not rows
      final banner = find.text('Gear Oil, Engine Oil serviced today.');
      expect(banner, findsOneWidget);
      expect(tester.getTopLeft(banner).dy, greaterThan(tester.getBottomLeft(_statusCard).dy));
      expect(tester.getTopLeft(banner).dy, lessThan(tester.getTopLeft(find.text('Service schedule')).dy));
    });
  });

  group('Service schedule', () {
    testWidgets('demo B 4521 KXR (8,450 km): Gear Oil 250 km overdue, Engine Oil 250 km left, 4 parts on track',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await pumpDashboard(tester);
      expect(app.selected!.plateNumber, 'B 4521 KXR');
      expect(find.text('8,450'), findsOneWidget);
      final gear = scheduleRow('attention-gear'), engine = scheduleRow('attention-engine');
      expect(find.descendant(of: gear, matching: _text('250 km overdue')), findsOneWidget);
      expect(find.descendant(of: gear, matching: _text('Due at 8,200 km')), findsOneWidget);
      expect(find.descendant(of: engine, matching: _text('250 km left')), findsOneWidget);
      expect(find.descendant(of: engine, matching: _text('8,700 km or 28 Dec 2026')), findsOneWidget);
      expect(tester.getTopLeft(gear).dy, lessThan(tester.getTopLeft(engine).dy));
      expect(find.bySemanticsLabel('Needs attention, 2 parts'), findsOneWidget);
      // on track: Air Filter and Spark Plug share 12,200 km and 14 Jun 2027; Brake Pads has the date but not the km
      expect(scheduleRows('on-track'), findsNWidgets(3));
      final shared = scheduleRow('on-track-air+spark');
      expect(find.descendant(of: shared, matching: find.text('Air Filter & Spark Plug')), findsOneWidget);
      expect(find.descendant(of: shared, matching: find.text('12,200 km')), findsOneWidget);
      expect(find.descendant(of: shared, matching: find.text('14 Jun 2027')), findsOneWidget);
      expect(find.descendant(of: scheduleRow('on-track-brake'), matching: find.text('16,200 km')), findsOneWidget);
      expect(find.descendant(of: scheduleRow('on-track-cvt'), matching: find.text('24,000 km')), findsOneWidget);
      expect(find.text('4 parts'), findsOneWidget);
      expect(find.bySemanticsLabel('On track, 4 parts'), findsOneWidget);
      semantics.dispose();
    },
        // the demo's Engine Oil passes its 3-month interval on 28 Dec 2026 and is overdue from then on
        skip: !today().isBefore(DateTime(2026, 12, 28)));

    for (final (account, tag) in [(demoOwner, 'matic'), (sportOwner, 'sport'), (hendraOwner, 'underbone')]) {
      testWidgets('$tag: every component once, Needs attention one row each in order, On track grouped and sorted',
          (tester) async {
        final semantics = tester.ensureSemantics();
        final app = await pumpDashboard(tester, account: account);
        final moto = app.selected!;
        final statuses = app.statusesFor(moto);
        final attention = statuses.where((s) => s.status != MaintenanceStatus.onTrack).toList();
        final onTrack = statuses.where((s) => s.status == MaintenanceStatus.onTrack).toList();
        expect(scheduleRows('attention'), findsNWidgets(attention.length));
        for (final s in attention) {
          final row = scheduleRow('attention-${s.rule.componentKey}');
          for (final text in [s.rule.componentName, dueText(s, moto.currentOdometer), dueLine(s)]) {
            expect(find.descendant(of: row, matching: _text(text)), findsOneWidget);
          }
        }
        if (attention.isNotEmpty) {
          expect(
              find.bySemanticsLabel('Needs attention, ${attention.length} ${attention.length == 1 ? 'part' : 'parts'}'),
              findsOneWidget);
        }
        // overdue above due soon
        double y(String key) => tester.getTopLeft(scheduleRow(key)).dy;
        final overdue = attention
            .where((s) => s.status == MaintenanceStatus.overdue)
            .map((s) => y('attention-${s.rule.componentKey}'));
        final soon = attention
            .where((s) => s.status == MaintenanceStatus.dueSoon)
            .map((s) => y('attention-${s.rule.componentKey}'));
        if (overdue.isNotEmpty && soon.isNotEmpty) expect(overdue.reduce(math.max), lessThan(soon.reduce(math.min)));
        // on track: every component in exactly one row, rows share km and date, sorted by km
        final rows = onTrackRows(statuses);
        expect(rows.expand((r) => r).map((s) => s.rule.componentKey).toSet(),
            onTrack.map((s) => s.rule.componentKey).toSet());
        expect(rows.fold(0, (n, r) => n + r.length), onTrack.length);
        expect(scheduleRows('on-track'), findsNWidgets(rows.length));
        for (final r in rows) {
          expect(
              r.every((s) => s.nextKm == r.first.nextKm && dateOnly(s.nextDate) == dateOnly(r.first.nextDate)), isTrue);
        }
        for (var n = 1; n < rows.length; n++) {
          expect(rows[n].first.nextKm, greaterThanOrEqualTo(rows[n - 1].first.nextKm));
          expect(y('on-track-${rows[n].map((s) => s.rule.componentKey).join('+')}'),
              greaterThan(y('on-track-${rows[n - 1].map((s) => s.rule.componentKey).join('+')}')));
        }
        if (onTrack.isNotEmpty) {
          expect(find.bySemanticsLabel('On track, ${onTrack.length} ${onTrack.length == 1 ? 'part' : 'parts'}'),
              findsOneWidget);
        }
        semantics.dispose();
      });
    }

    testWidgets('Needs attention never shares a row: Air Filter and Spark Plug of the R15 are due together',
        (tester) async {
      final app = await pumpDashboard(tester, account: sportOwner);
      final moto = app.selected!;
      final air = app.statusOf(moto, app.ruleFor(moto, 'air'));
      final spark = app.statusOf(moto, app.ruleFor(moto, 'spark'));
      expect(air.status, MaintenanceStatus.dueSoon);
      expect((air.nextKm, dateOnly(air.nextDate)), (spark.nextKm, dateOnly(spark.nextDate)));
      expect(scheduleRow('attention-air'), findsOneWidget);
      expect(scheduleRow('attention-spark'), findsOneWidget);
      expect(find.textContaining('&'), findsNothing);
    });

    testWidgets('rows share only the same km on the same date; names join as "A, B & C"', (tester) async {
      final app = AppState.seeded();
      await tester.runAsync(() => app.login(demoOwner.$1, demoOwner.$2));
      app.selectMotorcycle(demoOwner.$3);
      final moto = app.selected!;
      ComponentStatus at(String key, int km, DateTime date) {
        final s = app.statusOf(moto, app.ruleFor(moto, key));
        return ComponentStatus(
          rule: s.rule,
          lastRecord: s.lastRecord,
          baseKm: s.baseKm,
          baseDate: s.baseDate,
          usedKm: s.usedKm,
          kmPercent: 0.1,
          timePercent: 0.1,
          status: MaintenanceStatus.onTrack,
          nextKm: km,
          nextDate: date,
        );
      }

      final june = DateTime(2027, 6, 14);
      final rows = onTrackRows([
        at('air', 12200, june),
        at('spark', 12200, june.add(const Duration(hours: 5))), // same day
        at('brake', 12200, DateTime(2027, 6, 15)), // same km, another day
        at('cvt', 16200, june), // same day, other km
        at('gear', 12200, june),
      ]);
      expect([
        for (final r in rows) r.map((s) => s.rule.componentKey).toList()
      ], [
        ['air', 'spark', 'gear'],
        ['brake'],
        ['cvt'],
      ]);
      expect(joinNames(['Air Filter']), 'Air Filter');
      expect(joinNames(['Air Filter', 'Spark Plug']), 'Air Filter & Spark Plug');
      expect(joinNames(['Air Filter', 'Spark Plug', 'Gear Oil']), 'Air Filter, Spark Plug & Gear Oil');
    });
  });

  group('Hero', () {
    testWidgets('the reminder badge shows the unread count and goes when they are read', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await pumpDashboard(tester);
      final moto = app.selected!;
      final unread = app.unreadReminders(moto);
      expect(unread, greaterThan(0));
      expect(find.descendant(of: find.byTooltip('Reminders'), matching: find.text('$unread')), findsOneWidget);
      expect(find.bySemanticsLabel('Reminders, $unread unread'), findsOneWidget);
      await tester.runAsync(() => app.markAllRemindersRead(moto));
      await tester.pump();
      expect(find.descendant(of: find.byTooltip('Reminders'), matching: find.text('$unread')), findsNothing);
      expect(find.bySemanticsLabel('Reminders'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the image follows the motorcycle type; a type without one keeps the glow alone', (tester) async {
      expect(BikeArt.of(MotorcycleType.matic)!.asset, 'assets/bikes/matic.webp');
      expect(BikeArt.of(MotorcycleType.sport)!.asset, 'assets/bikes/sport.webp');
      for (final t in [MotorcycleType.underbone, MotorcycleType.trail]) {
        expect(BikeArt.of(t), isNull, reason: '$t has no image yet');
      }
      for (final (account, type) in [(demoOwner, MotorcycleType.matic), (sportOwner, MotorcycleType.sport)]) {
        await pumpDashboard(tester, account: account, size: const Size(412, 915));
        expect(bikeImage, findsOneWidget);
        expect((tester.widget<Image>(bikeImage).image as AssetImage).assetName, BikeArt.of(type)!.asset);
        expect(tester.widget<Image>(bikeImage).fit, BoxFit.contain);
        expect(tester.widget<Image>(bikeImage).filterQuality, FilterQuality.medium);
        // the photo brings its own dark backdrop and light; the render is transparent and gets the glow
        expect(_glow(tester), !BikeArt.of(type)!.backdrop);
      }
      await pumpDashboard(tester, account: hendraOwner, size: const Size(412, 915));
      expect(bikeImage, findsNothing);
      expect(_glow(tester), isTrue);
      expect(tester.getSize(_heroText).width, 412 - 2 * dashHeroSide);
    });

    testWidgets('the images are within budget', (tester) async {
      for (final f in Directory('assets/bikes').listSync(recursive: true).whereType<File>()) {
        expect(f.lengthSync(), lessThanOrEqualTo(120 * 1024), reason: f.path);
      }
    });

    testWidgets(
        'semantics: the odometer in words, the title a header, the image left out, History is the odometer '
        'history', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpDashboard(tester, account: sportOwner);
      expect(find.bySemanticsLabel('Odometer 9,800 kilometres'), findsOneWidget);
      expect(tester.getSemantics(find.text('My Motorcycle')).flagsCollection.isHeader, isTrue);
      expect(tester.getSemantics(find.text('Service schedule')).flagsCollection.isHeader, isTrue);
      expect(find.ancestor(of: bikeImage, matching: find.byType(ExcludeSemantics)), findsWidgets);
      expect(find.bySemanticsLabel('Switch motorcycle'), findsOneWidget);
      expect(find.bySemanticsLabel(DashboardHero.historySemantics), findsOneWidget);
      for (final finder in [
        find.bySemanticsLabel(DashboardHero.historySemantics),
        find.bySemanticsLabel(RegExp(r'^Component status, 6 parts, 1 overdue$')),
        find.bySemanticsLabel(RegExp(r'^Maintenance history, \d+ records?$')),
      ]) {
        final flags = tester.getSemantics(finder).flagsCollection;
        expect(flags.isButton, isTrue, reason: '$finder');
        expect(flags.isImage, isFalse, reason: '$finder');
      }
      semantics.dispose();
    });
  });

  group('Colours', () {
    test('text on the hero and status colours on white pass WCAG AA', () {
      Color over(Color c, Color bg) => Color.alphaBlend(c, bg);
      for (final bg in [DashColors.hero, over(DashboardHero.glowCentre, DashColors.hero)]) {
        for (final c in [
          DashColors.onHero,
          DashColors.onHero90,
          DashColors.onHero85,
          DashColors.onHero70,
          DashColors.onHeroLabel,
          DashColors.onHeroDate
        ]) {
          expect(_contrast(over(c, bg), bg), greaterThanOrEqualTo(4.5), reason: '$c on $bg');
        }
      }
      expect(_contrast(Colors.white, DashColors.accent), greaterThanOrEqualTo(4.5)); // button and badge text
      for (final c in [
        DashColors.overdue,
        DashColors.dueSoon,
        DashColors.onTrack,
        DashColors.link,
        DashColors.muted,
        DashColors.ink
      ]) {
        expect(_contrast(c, DashColors.card), greaterThanOrEqualTo(4.5), reason: '$c');
      }
      // the bars are graphics: 3:1
      for (final c in [DashColors.overdueBar, DashColors.dueSoonBar, DashColors.onTrack]) {
        expect(_contrast(c, DashColors.card), greaterThanOrEqualTo(3), reason: '$c');
      }
    });
  });

  group('Motion', () {
    testWidgets('on opening the odometer counts up from the previous reading in 400 ms, the cards 40 ms apart',
        (tester) async {
      final app = await pumpDashboard(tester, settled: false);
      final previous = app.readingsFor(app.selected!)[1].valueKm;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      final early = heroState(tester).shownOdometer;
      expect(early, greaterThanOrEqualTo(previous));
      expect(early, lessThan(8450));
      final schedule = find.text('Service schedule');
      expect(_entrance(tester, _statusCard), greaterThan(0));
      expect(_entrance(tester, schedule), 0, reason: 'the schedule starts 40 ms after the cards');
      await tester.pump(const Duration(milliseconds: 60));
      expect(_entrance(tester, schedule), greaterThan(0));
      expect(_entrance(tester, schedule), lessThan(_entrance(tester, _statusCard)));
      await tester.pump(Motion.odometerCount);
      expect(heroState(tester).shownOdometer, 8450);
      await tester.pump(const Duration(milliseconds: 400));
      expect(_entrance(tester, _statusCard), 1);
      expect(_entrance(tester, schedule), 1);
    });

    testWidgets('reduced motion: the number and the cards are there at once', (tester) async {
      await pumpDashboard(tester, reducedMotion: true, settled: false);
      await tester.pump(); // the new route's first frame is laid out offstage
      await tester.pump();
      expect(heroState(tester).shownOdometer, 8450);
      expect(_entrance(tester, _statusCard), 1);
      expect(_entrance(tester, find.text('Service schedule')), 1);
    });
  });

  group('Fresh data', () {
    testWidgets('after Update odometer the number counts up to the new reading and the statuses follow',
        (tester) async {
      final app = await pumpDashboard(tester);
      await tester.tap(find.text(DashboardHero.updateLabel));
      await settle(tester, rounds: 3);
      await tester.enterText(find.byType(TextField), '8600');
      await tester.pump();
      await tester.tap(find.text('Save Odometer'));
      await settle(tester, rounds: 3);
      await tester.tap(find.text('Confirm'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // back on the dashboard: no second entrance, the number on its way
      expect(_entrance(tester, find.text('Service schedule')), 1);
      await settle(tester, rounds: 3);
      expect(app.selected!.currentOdometer, 8600);
      expect(heroState(tester).shownOdometer, 8600);
      expect(find.text('8,600'), findsOneWidget);
      expect(find.descendant(of: scheduleRow('attention-gear'), matching: _text('400 km overdue')), findsOneWidget);
      expect(find.descendant(of: scheduleRow('attention-engine'), matching: _text('100 km left')), findsOneWidget);
    });

    testWidgets('after a service is recorded the part leaves Needs attention and the banner says so', (tester) async {
      final app = await pumpDashboard(tester);
      await tester.tap(scheduleRow('attention-gear'));
      await settle(tester, rounds: 3);
      await tester.ensureVisible(find.text('Record maintenance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record maintenance'));
      await settle(tester, rounds: 3);
      // "Who did the work?" is the third card of the form now: scroll to it like the owner does
      await tester.ensureVisible(find.text('Myself'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Myself'));
      await tester.pump();
      await tester.ensureVisible(find.text('Save maintenance record'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save maintenance record'));
      await settle(tester, rounds: 3);
      expect(find.text('Maintenance saved'), findsOneWidget);
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.popUntil((r) => r.settings.name == '/dashboard');
      await settle(tester, rounds: 3);
      expect(find.byType(DashboardHero), findsOneWidget);
      expect(app.statusOf(app.selected!, app.ruleFor(app.selected!, 'gear')).status, MaintenanceStatus.onTrack);
      expect(scheduleRow('attention-gear'), findsNothing);
      expect(scheduleRows('attention'), findsOneWidget);
      expect(find.text('Gear Oil serviced today.'), findsOneWidget);
      expect(tester.widget<Text>(_statusLine).data, '1 due soon');
      expect(find.descendant(of: _historyCard, matching: find.text('5')), findsOneWidget); // records
    });

    testWidgets('pull to refresh reloads from the backend', (tester) async {
      final backend = _CountingBackend();
      final app = AppState(backend);
      await tester.runAsync(() => app.login(demoOwner.$1, demoOwner.$2));
      await pumpDashboard(tester, app: app);
      final before = backend.catalogLoads;
      await tester.fling(find.text('My Motorcycle'), const Offset(0, 400), 1200);
      await tester.pump();
      await settle(tester, rounds: 3);
      expect(backend.catalogLoads, before + 1);
      expect(find.byType(DashboardHero), findsOneWidget);
    });
  });

  group('Layout', () {
    for (final (account, tag) in [(demoOwner, 'matic'), (sportOwner, 'sport'), (hendraOwner, 'underbone')]) {
      for (final size in [const Size(320, 640), ...dashboardScreens]) {
        for (final scale in [1.0, 1.3]) {
          testWidgets(
              '$tag ${size.width.round()}x${size.height.round()} text x$scale: no overflow, the bike clear of '
              'every word and button', (tester) async {
            await pumpDashboard(tester, account: account, size: size, textScale: scale);
            expect(tester.takeException(), isNull);
            final column = tester.getRect(_heroText);
            // the odometer fits its column (it may get smaller)
            expect(tester.getRect(find.byKey(const ValueKey('dashboard-odometer'))).right,
                lessThanOrEqualTo(column.right + 0.01));
            if (bikeImage.evaluate().isNotEmpty) {
              final art = tester.getRect(bikeImage);
              final shot = BikeArt.shots.values
                  .firstWhere((s) => s.asset == (tester.widget<Image>(bikeImage).image as AssetImage).assetName);
              final bike = Rect.fromLTRB(art.left + shot.bike.left * art.width, art.top + shot.bike.top * art.height,
                  art.left + shot.bike.right * art.width, art.top + shot.bike.bottom * art.height);
              expect(bike.width, greaterThanOrEqualTo(DashboardHero.minArtWidth - 0.01), reason: 'a usable size');
              expect(art.left, greaterThanOrEqualTo(column.right), reason: 'the picture starts after the text column');
              expect(bike.right, lessThanOrEqualTo(size.width * DashboardHero.artEnd + 0.01));
              final title = tester.getRect(find.text('My Motorcycle'));
              final buttons = tester.getRect(
                  find.ancestor(of: find.text(DashboardHero.updateLabel), matching: find.byType(Material)).first);
              expect(art.top, greaterThanOrEqualTo(title.bottom), reason: 'under the title row');
              expect(art.bottom, lessThanOrEqualTo(buttons.top), reason: 'above the buttons');
              // the front tyre on the line of the date
              final updated = tester.getRect(find.byKey(const ValueKey('dashboard-updated')));
              expect(bike.bottom, inInclusiveRange(updated.top, updated.bottom));
            }
            // buttons take the taps 48 dp high
            for (final button in [find.byType(FilledButton), find.byType(TextButton)]) {
              expect(tester.getSize(button.first).height, greaterThanOrEqualTo(48));
            }
            for (final row in [...scheduleRows('on-track').evaluate(), ...scheduleRows('attention').evaluate()]) {
              expect(tester.getSize(find.byWidget(row.widget)).height, greaterThanOrEqualTo(48));
            }
            // the two cards side by side are as high as each other
            if ((tester.getTopLeft(_statusCard).dy - tester.getTopLeft(_historyCard).dy).abs() < 1) {
              expect(tester.getSize(_statusCard).height,
                  moreOrLessEquals(tester.getSize(_historyCard).height, epsilon: 0.5));
            }
            // the whole page scrolls into view without trouble
            await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -3000));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    testWidgets(
        'the bike shows at 360 x 780 for the demo matic and the R15; on 320 dp and with text at 130 % it gets '
        'smaller or goes, never over the words (checked in the matrix above)', (tester) async {
      for (final account in [demoOwner, sportOwner]) {
        await pumpDashboard(tester, account: account);
        final at360 = tester.getSize(bikeImage).width;
        for (final (size, scale) in [(const Size(320, 640), 1.0), (const Size(360, 780), 1.3)]) {
          await pumpDashboard(tester, account: account, size: size, textScale: scale);
          if (bikeImage.evaluate().isNotEmpty) expect(tester.getSize(bikeImage).width, lessThan(at360));
        }
      }
    });

    test('distances and dates stay in one piece', () {
      expect(keepTogether('8,700 km or 28 Dec 2026'), '8,700\u00A0km or 28\u00A0Dec\u00A02026');
      expect(keepTogether('Due at 8,200 km'), 'Due at 8,200\u00A0km');
      expect(keepTogether('12 days overdue'), '12 days overdue');
    });
  });
}
