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
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/screens/owner/record_maintenance_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_colors.dart';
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

/// The hero's peach disc.
final _disc = find.byWidgetPredicate(
    (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == AppColors.heroDisc);

/// The opacity of the entrance around [block] (1 when it has come in).
double _entrance(WidgetTester tester, Finder block) =>
    tester.widget<Opacity>(find.ancestor(of: block, matching: find.byType(Opacity)).first).opacity;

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
      await opens(find.text('Record service'), '/record');
      await opens(find.text('Maintenance history'), '/history');
      await opens(find.text('See all'), '/status');
      await opens(find.byTooltip('Profile & settings'), '/profile');
      await opens(scheduleRow('attention-gear'), '/component/gear');
      await opens(scheduleRow('attention-engine'), '/component/engine');
      await opens(scheduleRow('on-track-cvt'), '/component/cvt');
    });

    testWidgets('Record service opens the form with no component picked', (tester) async {
      await pumpDashboard(tester);
      await tester.tap(find.text('Record service'));
      await settle(tester, rounds: 3);
      expect(tester.widget<RecordMaintenanceScreen>(find.byType(RecordMaintenanceScreen)).preselected, isEmpty);
    });

    testWidgets('Reminders opens the reminders sheet', (tester) async {
      await pumpDashboard(tester);
      await tester.tap(find.byTooltip('Reminders'));
      await settle(tester, rounds: 3);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Gear Oil · Overdue'), findsOneWidget);
    });

    testWidgets('Switch goes back to the list of motorcycles', (tester) async {
      await pumpDashboard(tester);
      await tester.tap(find.text('Switch'));
      await settle(tester, rounds: 3);
      expect(find.byType(DashboardScreen), findsNothing);
      expect(find.byType(MotorcyclesScreen), findsOneWidget);
    });
  });

  group('Service schedule', () {
    for (final (account, tag) in [(demoOwner, 'matic'), (sportOwner, 'sport')]) {
      testWidgets('$tag: groups, counts, order and texts come from statusesFor, one row per component', (tester) async {
        final semantics = tester.ensureSemantics();
        final app = await pumpDashboard(tester, account: account);
        final moto = app.selected!;
        final statuses = app.statusesFor(moto);
        final attention = statuses.where((s) => s.status != MaintenanceStatus.onTrack).toList();
        final onTrack = statuses.where((s) => s.status == MaintenanceStatus.onTrack).toList();
        expect(attention.length + onTrack.length, statuses.length);
        expect(scheduleRows('attention'), findsNWidgets(attention.length));
        expect(scheduleRows('on-track'), findsNWidgets(onTrack.length));
        if (attention.isNotEmpty) {
          expect(find.bySemanticsLabel('Needs attention, ${attention.length} parts'), findsOneWidget);
        }
        expect(find.bySemanticsLabel('On track, ${onTrack.length} parts'), findsOneWidget);
        for (final s in attention) {
          final row = scheduleRow('attention-${s.rule.componentKey}');
          for (final text in [s.rule.componentName, dueText(s, moto.currentOdometer), dueLine(s)]) {
            expect(find.descendant(of: row, matching: find.text(text)), findsOneWidget);
          }
        }
        for (final s in onTrack) {
          final row = scheduleRow('on-track-${s.rule.componentKey}');
          expect(find.descendant(of: row, matching: find.text(s.rule.componentName)), findsOneWidget);
          expect(find.descendant(of: row, matching: find.text(nextDueText(s))), findsOneWidget);
        }
        // overdue above due soon, and every group under its header
        double y(ComponentStatus s, String group) => tester.getTopLeft(scheduleRow('$group-${s.rule.componentKey}')).dy;
        final overdue = attention.where((s) => s.status == MaintenanceStatus.overdue);
        final soon = attention.where((s) => s.status == MaintenanceStatus.dueSoon);
        if (overdue.isNotEmpty && soon.isNotEmpty) {
          expect(overdue.map((s) => y(s, 'attention')).reduce(math.max),
              lessThan(soon.map((s) => y(s, 'attention')).reduce(math.min)));
        }
        if (attention.isNotEmpty) {
          expect(attention.map((s) => y(s, 'attention')).reduce(math.max),
              lessThan(onTrack.map((s) => y(s, 'on-track')).reduce(math.min)));
        }
        // on track: the soonest due first
        final byPosition = [...onTrack]..sort((a, b) => y(a, 'on-track').compareTo(y(b, 'on-track')));
        for (var n = 1; n < byPosition.length; n++) {
          expect(byPosition[n].nextKm, greaterThanOrEqualTo(byPosition[n - 1].nextKm));
        }
        semantics.dispose();
      });
    }

    testWidgets('demo B 4521 KXR (8,450 km): Gear Oil 250 km overdue, Engine Oil 250 km left, 4 rows on track',
        (tester) async {
      final app = await pumpDashboard(tester);
      expect(app.selected!.plateNumber, 'B 4521 KXR');
      expect(find.text('8,450'), findsOneWidget);
      final gear = scheduleRow('attention-gear'), engine = scheduleRow('attention-engine');
      expect(find.descendant(of: gear, matching: find.text('250 km overdue')), findsOneWidget);
      expect(find.descendant(of: gear, matching: find.text('Due at 8,200 km')), findsOneWidget);
      expect(find.descendant(of: engine, matching: find.text('250 km left')), findsOneWidget);
      expect(find.descendant(of: engine, matching: find.text('8,700 km or 28 Dec 2026')), findsOneWidget);
      expect(tester.getTopLeft(gear).dy, lessThan(tester.getTopLeft(engine).dy));
      // a row is as high as its two lines (22 + 2 + 20) and its padding, nothing more
      expect(tester.getSize(gear).height, moreOrLessEquals(64, epsilon: 1));
      expect(scheduleRows('attention'), findsNWidgets(2));
      // four on track, each on its own row, also the two with the same interval and the same next service
      expect(scheduleRows('on-track'), findsNWidgets(4));
      for (final key in ['air', 'spark', 'brake', 'cvt']) {
        expect(scheduleRow('on-track-$key'), findsOneWidget);
      }
      expect(find.text('12,200 km or 14 Jun 2027'), findsNWidgets(2));
    },
        // the demo's Engine Oil passes its 3-month interval on 28 Dec 2026 and is overdue from then on
        skip: !today().isBefore(DateTime(2026, 12, 28)));

    testWidgets('nothing to look at: one calm "All parts on track" line, every part on its row', (tester) async {
      final app = AppState.seeded();
      await tester.runAsync(() async {
        await app.login(demoOwner.$1, demoOwner.$2);
        app.selectMotorcycle(demoOwner.$3);
        final moto = app.selected!;
        await app.saveRecord(
            motorcycle: moto,
            serviceDate: today(),
            odometerKm: moto.currentOdometer,
            items: {'gear': 'Replaced gear oil', 'engine': 'Replaced engine oil'},
            workshopName: 'AHASS Sudirman');
      });
      await pumpDashboard(tester, app: app);
      expect(app.statusesFor(app.selected!).every((s) => s.status == MaintenanceStatus.onTrack), isTrue);
      expect(find.text('All parts on track'), findsOneWidget);
      expect(find.text('Needs attention'), findsNothing);
      expect(scheduleRows('attention'), findsNothing);
      expect(scheduleRows('on-track'), findsNWidgets(6));
      // the serviced-today banner stays, above the schedule
      expect(find.text('Gear Oil, Engine Oil serviced today.'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Gear Oil, Engine Oil serviced today.')).dy,
          lessThan(tester.getTopLeft(find.text('Service schedule')).dy));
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

    testWidgets('the image follows the motorcycle type; a type without one keeps the disc and a wider column',
        (tester) async {
      expect(BikeArt.of(MotorcycleType.sport), 'assets/bikes/sport.webp');
      for (final t in [MotorcycleType.matic, MotorcycleType.underbone, MotorcycleType.trail]) {
        expect(BikeArt.of(t), isNull, reason: '$t has no licensed 3D model yet');
      }
      await pumpDashboard(tester, account: sportOwner);
      expect(bikeImage, findsOneWidget);
      expect((tester.widget<Image>(bikeImage).image as AssetImage).assetName, BikeArt.of(MotorcycleType.sport));
      expect(_disc, findsOneWidget);
      final withBike = tester.getRect(find.text('Updated 21 Nov 2026')).right;
      final sportColumn = tester.getSize(find.byKey(const ValueKey('dashboard-hero-text'))).width;

      for (final account in [demoOwner, ('hendra@mail.com', 'hendra123', 'm6')]) {
        await pumpDashboard(tester, account: account);
        expect(bikeImage, findsNothing);
        expect(_disc, findsOneWidget);
        expect(tester.getSize(find.byKey(const ValueKey('dashboard-hero-text'))).width, greaterThan(sportColumn));
        expect(tester.getRect(_disc).left, greaterThan(withBike));
      }
    });

    testWidgets('the rendered images are within budget', (tester) async {
      var total = 0;
      for (final path in ['assets/bikes/sport.webp', 'assets/bikes/3.0x/sport.webp']) {
        final size = File(path).lengthSync();
        expect(size, lessThanOrEqualTo(200 * 1024), reason: path);
        total += size;
      }
      for (final f in Directory('assets/bikes').listSync(recursive: true).whereType<File>()) {
        if (!['assets/bikes/sport.webp', 'assets/bikes/3.0x/sport.webp'].contains(f.path.replaceAll(r'\', '/'))) {
          total += f.lengthSync();
        }
      }
      expect(total, lessThanOrEqualTo(1024 * 1024));
    });

    testWidgets('semantics: the odometer in words, the title a header, the image and the disc left out',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpDashboard(tester, account: sportOwner);
      expect(find.bySemanticsLabel('Odometer 9,800 kilometres'), findsOneWidget);
      expect(tester.getSemantics(find.text('My Motorcycle')).flagsCollection.isHeader, isTrue);
      expect(find.ancestor(of: bikeImage, matching: find.byType(ExcludeSemantics)), findsWidgets);
      expect(find.ancestor(of: _disc, matching: find.byType(ExcludeSemantics)), findsWidgets);
      expect(find.bySemanticsLabel('Switch motorcycle'), findsOneWidget);
      // buttons and cards with an icon are announced as buttons, not as images
      for (final label in [DashboardHero.historyLabel, 'Record service', 'Maintenance history']) {
        final flags = tester.getSemantics(find.text(label)).flagsCollection;
        expect(flags.isButton, isTrue, reason: label);
        expect(flags.isImage, isFalse, reason: label);
      }
      semantics.dispose();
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
      final cards = find.text('Record service'), schedule = find.text('Service schedule');
      expect(_entrance(tester, cards), greaterThan(0));
      expect(_entrance(tester, schedule), 0, reason: 'the schedule starts 40 ms after the cards');
      await tester.pump(const Duration(milliseconds: 60));
      expect(_entrance(tester, schedule), greaterThan(0));
      expect(_entrance(tester, schedule), lessThan(_entrance(tester, cards)));
      await tester.pump(Motion.odometerCount);
      expect(heroState(tester).shownOdometer, 8450);
      await tester.pump(const Duration(milliseconds: 400));
      expect(_entrance(tester, cards), 1);
      expect(_entrance(tester, schedule), 1);
    });

    testWidgets('reduced motion: the number and the cards are there at once', (tester) async {
      await pumpDashboard(tester, reducedMotion: true, settled: false);
      await tester.pump(); // the new route's first frame is laid out offstage
      await tester.pump();
      expect(heroState(tester).shownOdometer, 8450);
      expect(_entrance(tester, find.text('Record service')), 1);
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
      expect(find.descendant(of: scheduleRow('attention-gear'), matching: find.text('400 km overdue')), findsOneWidget);
      expect(find.descendant(of: scheduleRow('attention-engine'), matching: find.text('100 km left')), findsOneWidget);
    });

    testWidgets('after Record service the part leaves Needs attention and the banner says so', (tester) async {
      final app = await pumpDashboard(tester);
      await tester.tap(find.text('Record service'));
      await settle(tester, rounds: 3);
      await tester.tap(find.text('Gear Oil'));
      await tester.pump();
      await tester.tap(find.text('Myself'));
      await tester.pump();
      await tester.ensureVisible(find.text('Save Maintenance Record'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Maintenance Record'));
      await settle(tester, rounds: 3);
      expect(find.text('Maintenance saved'), findsOneWidget);
      await tester.tap(find.text('Back to Component Status'));
      await settle(tester, rounds: 3);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await settle(tester, rounds: 3);
      expect(find.byType(DashboardHero), findsOneWidget);
      expect(app.statusOf(app.selected!, app.ruleFor(app.selected!, 'gear')).status, MaintenanceStatus.onTrack);
      expect(scheduleRow('attention-gear'), findsNothing);
      expect(scheduleRow('on-track-gear'), findsOneWidget);
      expect(scheduleRows('attention'), findsOneWidget);
      expect(find.text('Gear Oil serviced today.'), findsOneWidget);
      final historyCard = find.ancestor(of: find.text('Maintenance history'), matching: find.byType(InkWell)).first;
      expect(find.descendant(of: historyCard, matching: find.text('5')), findsOneWidget); // records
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
    for (final (account, tag) in [(demoOwner, 'matic'), (sportOwner, 'sport')]) {
      for (final size in dashboardScreens) {
        for (final scale in [1.0, 1.3]) {
          testWidgets('$tag ${size.width.round()}x${size.height.round()} text x$scale: no overflow, nothing under the bike',
              (tester) async {
            await pumpDashboard(tester, account: account, size: size, textScale: scale);
            expect(tester.takeException(), isNull);
            final column = tester.getRect(find.byKey(const ValueKey('dashboard-hero-text')));
            if (bikeImage.evaluate().isNotEmpty) {
              final art = tester.getRect(bikeImage);
              expect(art.left, greaterThanOrEqualTo(column.right), reason: 'the bike starts after the text column');
              expect(size.width - art.left, lessThanOrEqualTo(size.width * 0.5), reason: 'at most half the screen');
            }
            if (_disc.evaluate().isNotEmpty) {
              expect(tester.getRect(_disc).left, greaterThanOrEqualTo(column.right + 12 - 0.01));
            }
            // the odometer fits its column (it may get smaller)
            expect(tester.getRect(find.byKey(const ValueKey('dashboard-odometer'))).right,
                lessThanOrEqualTo(column.right + 0.01));
            // buttons and rows are at least 48 dp high
            for (final label in [DashboardHero.updateLabel, DashboardHero.historyLabel]) {
              final button = find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first;
              expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
            }
            expect(tester.getSize(find.ancestor(of: find.text('Switch'), matching: find.byType(InkWell)).first).height,
                greaterThanOrEqualTo(48));
            for (final row in scheduleRows('on-track').evaluate()) {
              expect(tester.getSize(find.byWidget(row.widget)).height, greaterThanOrEqualTo(48));
            }
            // the whole page scrolls into view without trouble
            await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -3000));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}
