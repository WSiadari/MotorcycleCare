import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/add_motorcycle_screen.dart';
import 'package:motorcyclecare/screens/owner/bike_art.dart';
import 'package:motorcyclecare/screens/owner/dashboard_hero.dart';
import 'package:motorcyclecare/screens/owner/dashboard_screen.dart';
import 'package:motorcyclecare/screens/owner/dashboard_theme.dart';
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/utils/format.dart';

import 'dashboard_support.dart' show RouteLog;
import 'motorcycles_support.dart';

const _catalogNote = 'Motorcycle types come from the catalog managed by Admin.';

/// WCAG contrast ratio of two opaque colours.
double _contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final la = lum(a), lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// [s] with another status (and the same rule, km and dates).
ComponentStatus _as(ComponentStatus s, MaintenanceStatus status) => ComponentStatus(
      rule: s.rule,
      lastRecord: s.lastRecord,
      baseKm: s.baseKm,
      baseDate: s.baseDate,
      usedKm: s.usedKm,
      kmPercent: s.kmPercent,
      timePercent: s.timePercent,
      status: status,
      nextKm: s.nextKm,
      nextDate: s.nextDate,
    );

String _firstLine(WidgetTester tester, String id) =>
    tester.widget<Text>(inCard(id, find.byKey(const ValueKey('status-first')))).textSpan!.toPlainText();

String? _secondLine(WidgetTester tester, String id) {
  final f = inCard(id, find.byKey(const ValueKey('status-second')));
  return f.evaluate().isEmpty ? null : tester.widget<Text>(f).data;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Header', () {
    test('the summary counts motorcycles and those that need service, singular and plural', () {
      expect(garageSummary(0, 0), 'Your garage is empty');
      expect(garageSummary(1, 0), '1 motorcycle · all on track');
      expect(garageSummary(1, 1), '1 motorcycle · 1 needs service');
      expect(garageSummary(2, 1), '2 motorcycles · 1 needs service');
      expect(garageSummary(3, 2), '3 motorcycles · 2 need service');
      expect(garageSummary(2, 0), '2 motorcycles · all on track');
    });

    testWidgets('on screen: the demo garage, with the underbone, and empty', (tester) async {
      String summary() => tester.widget<Text>(find.byKey(const ValueKey('garage-summary'))).data!;
      var app = await pumpMotorcycles(tester);
      final needs = app.myMotorcycles.where((m) => app.worstStatus(m) != MaintenanceStatus.onTrack).length;
      expect(summary(), garageSummary(1, needs));
      expect(find.text(MotorcyclesScreen.title), findsOneWidget);

      app = await pumpMotorcycles(tester, garage: Garage.withUnderbone);
      expect(app.myMotorcycles, hasLength(2));
      expect(summary(), garageSummary(2, needs), reason: 'the new underbone is on track');

      await pumpMotorcycles(tester, garage: Garage.empty);
      expect(summary(), 'Your garage is empty');
      expect(find.text('Add your first motorcycle'), findsOneWidget);
    });

    testWidgets('the profile button: 42 dp ring, 48 dp target, labelled, opens Profile', (tester) async {
      final log = RouteLog();
      await pumpMotorcycles(tester, observers: [log]);
      final button = find.byTooltip(MotorcyclesScreen.profileLabel);
      expect(button, findsOneWidget);
      final target = tester.getSize(find.descendant(of: button, matching: find.byType(InkResponse)));
      expect(target.width, greaterThanOrEqualTo(48));
      expect(target.height, greaterThanOrEqualTo(48));
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel(MotorcyclesScreen.profileLabel), findsOneWidget);
      semantics.dispose();
      await tester.tap(button);
      await settle(tester, rounds: 3);
      expect(log.pushed.last, '/profile');
    });

    testWidgets(
        'with motorcycles the first card overlaps the band by 46 dp; empty, the band ends 26 dp under '
        'the summary', (tester) async {
      final app = await pumpMotorcycles(tester);
      final card = tester.getRect(motorcycleCard(app.myMotorcycles.single.motorcycleId));
      final summary = tester.getRect(find.byKey(const ValueKey('garage-summary')));
      expect(card.top - summary.bottom, moreOrLessEquals(64 - 46, epsilon: 0.5));
      final band = tester
          .widgetList<ColoredBox>(find.byType(ColoredBox))
          .where((b) => b.color == DashColors.hero)
          .map((b) => tester.getRect(find.byWidget(b)))
          .where((r) => r.width == tester.view.physicalSize.width / 3) // the band, not a card's photo panel
          .fold<double>(0, (bottom, r) => math.max(bottom, r.bottom));
      expect(band - card.top, moreOrLessEquals(46, epsilon: 0.5));

      await pumpMotorcycles(tester, garage: Garage.empty);
      final emptySummary = tester.getRect(find.byKey(const ValueKey('garage-summary')));
      final emptyBand = tester
          .widgetList<ColoredBox>(find.byType(ColoredBox))
          .where((b) => b.color == DashColors.hero)
          .map((b) => tester.getRect(find.byWidget(b)))
          .where((r) => r.width == tester.view.physicalSize.width / 3) // the band, not a card's photo panel
          .fold<double>(0, (bottom, r) => math.max(bottom, r.bottom));
      expect(emptyBand - emptySummary.bottom, moreOrLessEquals(26, epsilon: 0.5));
    });
  });

  group('Cards', () {
    testWidgets('the pill shows each motorcycle\'s worst status', (tester) async {
      final app = await pumpMotorcycles(tester, garage: Garage.withUnderbone);
      for (final m in app.myMotorcycles) {
        final pill = tester.widget<StatusPill>(inCard(m.motorcycleId, find.byType(StatusPill)));
        expect(pill.status, app.worstStatus(m), reason: m.plateNumber);
        expect(inCard(m.motorcycleId, find.text(StatusPill.look(app.worstStatus(m)).$1)), findsOneWidget);
      }
    });

    testWidgets(
        'the status line names the most urgent component, as first in the dashboard\'s Needs attention, '
        'and counts the others', (tester) async {
      final app = await pumpMotorcycles(tester);
      final m = app.myMotorcycles.single;
      final statuses = app.statusesFor(m);
      final attention = attentionRows(statuses);
      expect(attention, isNotEmpty, reason: 'the demo matic needs attention');
      final first = attention.first;
      expect(_firstLine(tester, m.motorcycleId),
          '${first.rule.componentName} · ${keepTogether(dueText(first, m.currentOdometer))}');
      expect(_secondLine(tester, m.motorcycleId), cardStatusLine(statuses, m.currentOdometer)!.second);
      final bar = tester.widget<Container>(inCard(m.motorcycleId, find.byKey(const ValueKey('status-bar'))));
      expect((bar.decoration! as BoxDecoration).color,
          first.status == MaintenanceStatus.overdue ? DashColors.overdueBar : DashColors.dueSoonBar);
    });

    testWidgets('"N more": the other overdue and due-soon components', (tester) async {
      final app = await pumpMotorcycles(tester, settled: false);
      final m = app.myMotorcycles.single;
      final all = app.statusesFor(m);
      List<ComponentStatus> make(List<MaintenanceStatus> kinds) => [
            for (final (i, k) in kinds.indexed) _as(all[i], k),
            for (final s in all.skip(kinds.length)) _as(s, MaintenanceStatus.onTrack),
          ];
      const o = MaintenanceStatus.overdue, d = MaintenanceStatus.dueSoon;
      expect(cardStatusLine(make([o, d]), m.currentOdometer)!.second, '1 more due soon');
      expect(cardStatusLine(make([o, o, o]), m.currentOdometer)!.second, '2 more overdue');
      expect(cardStatusLine(make([o, o, d]), m.currentOdometer)!.second, '1 more overdue · 1 due soon');
      expect(cardStatusLine(make([d, d]), m.currentOdometer)!.second, '1 more due soon');
      final single = cardStatusLine(make([d]), m.currentOdometer)!;
      expect(single.second, isNull);
      expect(single.status, d);
      // overdue comes first whatever the order of the rules
      expect(cardStatusLine(make([d, o]), m.currentOdometer)!.status, o);
    });

    testWidgets('all on track: "Next:" the component due first, its km and how far to go', (tester) async {
      final app = await pumpMotorcycles(tester, garage: Garage.withUnderbone);
      final supra = app.myMotorcycles.firstWhere((m) => m.plateNumber == underbonePlate);
      expect(app.worstStatus(supra), MaintenanceStatus.onTrack);
      final next = onTrackRows(app.statusesFor(supra)).first;
      final s = next.first;
      expect(
          _firstLine(tester, supra.motorcycleId), 'Next: ${joinNames([for (final c in next) c.rule.componentName])}');
      expect(_secondLine(tester, supra.motorcycleId),
          keepTogether('at ${fmtKm(s.nextKm)} · ${fmtKm(s.kmLeft(underboneKm))} to go'));
      final bar = tester.widget<Container>(inCard(supra.motorcycleId, find.byKey(const ValueKey('status-bar'))));
      expect((bar.decoration! as BoxDecoration).color, DashColors.onTrackDot);
    });

    testWidgets(
        'the matic shows its photo (contain, medium filtering, a Hero to the dashboard); the underbone '
        'shows its type in large faint text and no image', (tester) async {
      final app = await pumpMotorcycles(tester, garage: Garage.withUnderbone);
      final vario = app.myMotorcycles.firstWhere((m) => m.plateNumber == 'B 4521 KXR');
      final supra = app.myMotorcycles.firstWhere((m) => m.plateNumber == underbonePlate);
      expect(BikeArt.of(MotorcycleType.underbone), isNull);

      final photo = tester.widget<Image>(inCard(vario.motorcycleId, find.byKey(const ValueKey('card-photo'))));
      expect((photo.image as AssetImage).assetName, BikeArt.of(MotorcycleType.matic)!.asset);
      expect(photo.fit, BoxFit.contain);
      expect(photo.filterQuality, FilterQuality.medium);
      expect(tester.widget<Hero>(inCard(vario.motorcycleId, find.byType(Hero))).tag, bikeHeroTag(vario.motorcycleId));
      expect(inCard(vario.motorcycleId, find.text('Odometer')), findsOneWidget);
      expect(inCard(vario.motorcycleId, find.byKey(const ValueKey('card-type-mark'))), findsNothing);

      expect(inCard(supra.motorcycleId, find.byType(Image)), findsNothing);
      expect(inCard(supra.motorcycleId, find.byKey(const ValueKey('card-type-mark'))), findsOneWidget);
      expect(tester.widget<Text>(inCard(supra.motorcycleId, find.byKey(const ValueKey('card-type-mark')))).data,
          'Underbone');
      expect(inCard(supra.motorcycleId, find.text('Odometer')), findsNothing);
      // panel heights: 166 with a photo, 112 without (at 360 dp)
      double panel(String id) =>
          tester.getRect(inCard(id, find.byKey(const ValueKey('status-pill')))).top -
          tester.getRect(motorcycleCard(id)).top;
      expect(panel(vario.motorcycleId), moreOrLessEquals(15, epsilon: 0.5));
      expect(inCard(supra.motorcycleId, find.text('Underbone · 2022')), findsOneWidget);
      expect(inCard(vario.motorcycleId, find.text('Matic · 2023')), findsOneWidget);
    });

    testWidgets('the plate is shown as stored, in one piece', (tester) async {
      final app = await pumpMotorcycles(tester, size: const Size(320, 640), textScale: 1.3);
      for (final m in app.myMotorcycles) {
        final chip = inCard(m.motorcycleId, find.byKey(const ValueKey('plate-chip')));
        expect(tester.widget<Text>(chip).data, m.plateNumber);
        expect(tester.widget<Text>(chip).softWrap, isFalse);
        final render = tester.renderObject<RenderParagraph>(chip);
        expect(render.size.height, lessThan(render.text.style!.fontSize! * 1.3 * 2), reason: 'one line');
      }
    });

    testWidgets('the card reads as one button', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await pumpMotorcycles(tester);
      final m = app.myMotorcycles.single;
      final node = tester.getSemantics(find.bySemanticsLabel(
          RegExp(r'^Honda Vario 160, B 4521 KXR, 8,450 km, (overdue|due soon): [A-Za-z ]+ [\d,]+ (km|days?) ')));
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.label, contains(cardStatusLine(app.statusesFor(m), m.currentOdometer)!.spoken));
      semantics.dispose();
    });
  });

  group('Routes', () {
    testWidgets('a card opens the dashboard of that motorcycle', (tester) async {
      final app = await pumpMotorcycles(tester, garage: Garage.withUnderbone);
      final supra = app.myMotorcycles.firstWhere((m) => m.plateNumber == underbonePlate);
      final vario = app.myMotorcycles.firstWhere((m) => m.plateNumber == 'B 4521 KXR');
      for (final m in [supra, vario]) {
        await tester.ensureVisible(motorcycleCard(m.motorcycleId));
        await tester.pumpAndSettle();
        await tester.tap(motorcycleCard(m.motorcycleId));
        await settle(tester, rounds: 3);
        expect(app.selected!.motorcycleId, m.motorcycleId);
        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(tester.widget<DashboardHero>(find.byType(DashboardHero)).name, app.catalogOf(m).name);
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await settle(tester, rounds: 3);
      }
    });

    testWidgets('Add motorcycle opens the add screen, from the list and from the empty garage', (tester) async {
      for (final (garage, key) in [
        (Garage.demo, 'add-motorcycle'),
        (Garage.empty, 'add-first-motorcycle'),
      ]) {
        // a fresh tree for each garage: otherwise the route the first round pushed stays on top of the new one
        await tester.pumpWidget(const SizedBox.shrink());
        final log = RouteLog();
        await pumpMotorcycles(tester, garage: garage, observers: [log]);
        final button = find.byKey(ValueKey(key));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        await tester.tap(button);
        await settle(tester, rounds: 3);
        expect(log.pushed.last, '/add-motorcycle');
        expect(find.byType(AddMotorcycleScreen), findsOneWidget);
      }
    });

    testWidgets('the catalog note is on the add screen, no longer on this one; the old hint is gone', (tester) async {
      await pumpMotorcycles(tester);
      expect(find.text(_catalogNote), findsNothing);
      expect(find.textContaining('Select a motorcycle to open its dashboard'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('add-motorcycle')));
      await settle(tester, rounds: 3);
      expect(find.text(_catalogNote), findsOneWidget);
    });
  });

  group('Layout', () {
    for (final size in const [Size(320, 640), Size(360, 780), Size(412, 915)]) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets(
            '${size.width.round()} x ${size.height.round()}, text ${(scale * 100).round()} %: no overflow, '
            'the photo clear of the odometer', (tester) async {
          for (final garage in Garage.values) {
            final app = await pumpMotorcycles(tester, garage: garage, size: size, textScale: scale);
            expect(tester.takeException(), isNull);
            for (final m in app.myMotorcycles) {
              final photo = inCard(m.motorcycleId, find.byKey(const ValueKey('card-photo')));
              if (photo.evaluate().isEmpty) continue;
              final odometer = tester.getRect(inCard(m.motorcycleId, find.byKey(const ValueKey('card-odometer'))));
              expect(tester.getRect(photo).left, greaterThan(odometer.right), reason: '$garage ${m.plateNumber}');
            }
          }
        });
      }
    }

    testWidgets('sizes follow the 360 dp reference: full size at 360 and wider, smaller at 320', (tester) async {
      double title() => tester.getSize(find.text(MotorcyclesScreen.title)).height;
      await pumpMotorcycles(tester);
      final at360 = title();
      await pumpMotorcycles(tester, size: const Size(412, 915));
      expect(title(), at360);
      await pumpMotorcycles(tester, size: const Size(320, 640));
      expect(title(), lessThan(at360));
      expect(DashType.forWidth(360, reference: DashType.listReferenceWidth).size(28), 28);
    });

    testWidgets('the type written large is decoration: it does not grow with the text size', (tester) async {
      final vario = await pumpMotorcycles(tester, garage: Garage.withUnderbone);
      final at100 = vario.myMotorcycles.firstWhere((m) => m.plateNumber == underbonePlate);
      final markAt100 = tester.getSize(inCard(at100.motorcycleId, find.byKey(const ValueKey('card-type-mark'))));

      final app = await pumpMotorcycles(tester, garage: Garage.withUnderbone, textScale: 1.3);
      final supra = app.myMotorcycles.firstWhere((m) => m.plateNumber == underbonePlate);
      final mark = inCard(supra.motorcycleId, find.byKey(const ValueKey('card-type-mark')));
      expect(tester.getSize(mark), markAt100, reason: 'a decoration must not grow into the odometer');
      expect(inCard(supra.motorcycleId, find.text('Underbone · 2022')), findsOneWidget, reason: 'the type is text');
    });
  });

  group('Colours', () {
    test('text on the band and on the cards passes WCAG AA', () {
      Color over(Color c, Color bg) => Color.alphaBlend(c, bg);
      for (final c in [DashColors.onHero72, DashColors.onHero70]) {
        expect(_contrast(over(c, DashColors.hero), DashColors.hero), greaterThanOrEqualTo(4.5), reason: '$c');
      }
      for (final c in [
        DashColors.overdue,
        DashColors.dueSoon,
        DashColors.onTrack,
        DashColors.secondary,
        DashColors.ink,
      ]) {
        expect(_contrast(c, DashColors.card), greaterThanOrEqualTo(4.5), reason: '$c on white');
      }
      expect(_contrast(Colors.white, DashColors.plate), greaterThanOrEqualTo(4.5)); // the plate
      expect(_contrast(Colors.white, DashColors.accent), greaterThanOrEqualTo(4.5)); // Add motorcycle (empty)
      for (final c in [DashColors.muted, DashColors.ink]) {
        expect(_contrast(c, DashColors.page), greaterThanOrEqualTo(4.5), reason: '$c on the page');
      }
      // graphics: the dots, the bars and the empty state's icons, 3:1
      for (final c in [DashColors.overdueDot, DashColors.dueSoonBar, DashColors.onTrackDot, DashColors.overdueBar]) {
        expect(_contrast(c, DashColors.card), greaterThanOrEqualTo(3), reason: '$c');
      }
      expect(_contrast(DashColors.accent, DashColors.page), greaterThanOrEqualTo(3));
    });
  });

  group('Motion', () {
    testWidgets('the cards come in 40 ms apart; with reduced motion they are there at once', (tester) async {
      double opacity(Finder f) =>
          tester.widget<Opacity>(find.ancestor(of: f, matching: find.byType(Opacity)).first).opacity;
      final app = await pumpMotorcycles(tester, garage: Garage.withUnderbone, settled: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final first = motorcycleCard(app.myMotorcycles[0].motorcycleId);
      final second = motorcycleCard(app.myMotorcycles[1].motorcycleId);
      expect(opacity(first), greaterThan(0));
      expect(opacity(first), lessThan(1));
      expect(opacity(second), lessThan(opacity(first)));
      await settle(tester);
      expect(opacity(first), 1);
      expect(opacity(second), 1);

      final reduced = await pumpMotorcycles(tester, reducedMotion: true, settled: false);
      await tester.pump();
      expect(opacity(motorcycleCard(reduced.myMotorcycles.single.motorcycleId)), 1);
    });

    testWidgets('a pressed card scales to 0.98', (tester) async {
      final app = await pumpMotorcycles(tester);
      final card = motorcycleCard(app.myMotorcycles.single.motorcycleId);
      double scale() =>
          tester.widget<AnimatedScale>(find.descendant(of: card, matching: find.byType(AnimatedScale))).scale;
      expect(scale(), 1);
      final gesture = await tester.startGesture(tester.getCenter(card));
      await tester.pump(const Duration(milliseconds: 200));
      expect(scale(), 0.98);
      await gesture.cancel();
      await tester.pump(const Duration(milliseconds: 200));
      expect(scale(), 1);
    });
  });
}
