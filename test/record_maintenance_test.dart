import 'dart:ui' show CheckedState;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/dashboard_screen.dart'
    show dueText, keepTogether;
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/screens/owner/record_maintenance_screen.dart';
import 'package:motorcyclecare/utils/format.dart';

import 'record_maintenance_support.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Components', () {
    testWidgets('one row per component: overdue, due soon, then on track by km',
        (tester) async {
      final app = await pumpRecord(tester);
      final m = app.selected!;
      ComponentStatus of(String key) => app.statusOf(m, app.ruleFor(m, key));
      // the demo data: Gear Oil overdue, Engine Oil due soon, the rest on track
      expect(of('gear').status, MaintenanceStatus.overdue);
      expect(of('engine').status, MaintenanceStatus.dueSoon);
      final onTrack = ['air', 'spark', 'brake', 'cvt'];
      for (final key in onTrack) {
        expect(of(key).status, MaintenanceStatus.onTrack, reason: key);
      }
      expect(of('air').nextKm, lessThanOrEqualTo(of('spark').nextKm));
      expect(of('spark').nextKm, lessThan(of('brake').nextKm));
      expect(of('brake').nextKm, lessThan(of('cvt').nextKm));

      const order = ['gear', 'engine', 'air', 'spark', 'brake', 'cvt'];
      expect(
          recordRows(app.statusesFor(m))
              .map((s) => s.rule.componentKey)
              .toList(),
          order);
      double top(String key) => tester.getTopLeft(recordRow(key)).dy;
      for (var i = 1; i < order.length; i++) {
        expect(top(order[i]), greaterThan(top(order[i - 1])),
            reason: '${order[i]} goes after ${order[i - 1]}');
      }
    });

    testWidgets('each row shows how far off its component is', (tester) async {
      final app = await pumpRecord(tester);
      final m = app.selected!;
      for (final s in app.statusesFor(m)) {
        final due = keepTogether(dueText(s, m.currentOdometer));
        expect(
            find.descendant(
                of: recordRow(s.rule.componentKey), matching: find.text(due)),
            findsOneWidget,
            reason: '${s.rule.componentKey}: $due');
      }
      expect(find.text(keepTogether('250 km overdue')), findsOneWidget);
      expect(find.text(keepTogether('250 km left')), findsOneWidget);
    });

    testWidgets(
        'preselected parts start checked; a tap toggles; the count follows',
        (tester) async {
      await pumpRecord(tester, preselected: const {'gear'});
      final semantics = tester.ensureSemantics();
      expect(
          tester
              .getSemantics(find.bySemanticsLabel('Gear Oil, 250 km overdue'))
              .flagsCollection
              .isChecked,
          CheckedState.isTrue);
      expect(
          tester
              .getSemantics(find.bySemanticsLabel('Engine Oil, 250 km left'))
              .flagsCollection
              .isChecked,
          CheckedState.isFalse);
      expect(find.text('1 selected'), findsOneWidget);

      await tapRow(tester, 'engine');
      expect(find.text('2 selected'), findsOneWidget);
      expect(
          tester
              .getSemantics(find.bySemanticsLabel('Engine Oil, 250 km left'))
              .flagsCollection
              .isChecked,
          CheckedState.isTrue);

      await tapRow(tester, 'gear');
      expect(find.text('1 selected'), findsOneWidget);

      await tapRow(tester, 'gear');
      expect(find.text('1 selected'), findsNothing,
          reason: 'the count is hidden when nothing is selected');
      semantics.dispose();
    });
  });

  group('When?', () {
    testWidgets('the minimum km hint: none picked, then the selected part',
        (tester) async {
      await pumpRecord(tester);
      expect(
          find.text('Pick a component to see the minimum km.'), findsOneWidget);

      await pumpRecord(tester, preselected: const {'gear'});
      expect(find.text('At least 4,200 km (last gear oil service).'),
          findsOneWidget);
    });
  });

  group('Who did the work?', () {
    testWidgets(
        'Mechanic shows the workshop field; Myself hides it and shows the self-service line',
        (tester) async {
      await pumpRecord(tester, preselected: const {'gear'});
      expect(find.byKey(const ValueKey('workshop')), findsOneWidget);
      expect(find.text('Logged as self-service. No workshop needed.'),
          findsNothing);

      await tester.ensureVisible(find.text('Myself'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Myself'));
      await tester.pump();
      expect(find.byKey(const ValueKey('workshop')), findsNothing);
      expect(find.text('Logged as self-service. No workshop needed.'),
          findsOneWidget);

      await tester.ensureVisible(find.text('Mechanic / workshop'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mechanic / workshop'));
      await tester.pump();
      expect(find.byKey(const ValueKey('workshop')), findsOneWidget);
      expect(find.text('Logged as self-service. No workshop needed.'),
          findsNothing);
    });
  });

  group('Validation', () {
    testWidgets(
        'asks for a component and a workshop when Save finds nothing picked',
        (tester) async {
      await pumpRecord(tester);
      await tester.tap(find.byKey(const ValueKey('save')));
      await settle(tester, rounds: 2);
      expect(find.text('Pick at least one component.'), findsOneWidget);
      expect(find.text('Enter the workshop name.'), findsOneWidget);
    });

    testWidgets('asks for the odometer when the field is empty',
        (tester) async {
      await pumpRecord(tester, preselected: const {'gear'});
      await tester.enterText(find.byKey(const ValueKey('odometer')), '');
      await tester.tap(find.byKey(const ValueKey('save')));
      await settle(tester, rounds: 2);
      expect(find.text('Enter the odometer at the time of service.'),
          findsOneWidget);
    });

    testWidgets(
        'asks for at least the last service odometer when the number is too low',
        (tester) async {
      await pumpRecord(tester, preselected: const {'gear'});
      await tester.enterText(find.byKey(const ValueKey('odometer')), '100');
      await tester.tap(find.byKey(const ValueKey('save')));
      await settle(tester, rounds: 2);
      expect(find.text('Must be at least 4,200 km (last gear oil service).'),
          findsOneWidget);
    });

    testWidgets('rejects a number far above the odometer', (tester) async {
      final app = await pumpRecord(tester, preselected: const {'gear'});
      await tester.enterText(find.byKey(const ValueKey('odometer')),
          '${app.selected!.currentOdometer + 20001}');
      await tester.tap(find.byKey(const ValueKey('save')));
      await settle(tester, rounds: 2);
      expect(find.text('That number looks too high.'), findsOneWidget);
    });
  });

  group('Keyboard', () {
    testWidgets('the sticky bar stays above the keyboard', (tester) async {
      await pumpRecord(tester, preselected: const {'gear'});
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final save = tester.getRect(find.byKey(const ValueKey('save')));
      expect(save.bottom, lessThanOrEqualTo(780 - 300),
          reason: 'Save rides above the keyboard');
      expect(save.bottom, greaterThan(0));
      final summary = tester.getRect(find.byKey(const ValueKey('summary')));
      expect(summary.bottom, lessThan(save.top),
          reason: 'the summary stays above the button');
    });
  });

  group('Summary', () {
    testWidgets('none, one, two, then three or more components',
        (tester) async {
      await pumpRecord(tester);
      final date = fmtDate(today());
      expect(summaryLine(tester), 'Pick at least one component');

      await tapRow(tester, 'engine');
      expect(summaryLine(tester), 'Engine Oil · $date · 8,450 km');

      await tapRow(tester, 'gear');
      expect(summaryLine(tester), 'Gear Oil, Engine Oil · $date · 8,450 km');

      await tapRow(tester, 'air');
      expect(summaryLine(tester), '3 components · $date · 8,450 km');
    });
  });

  group('Save and close', () {
    testWidgets(
        'Save with valid data records the service and opens the saved screen',
        (tester) async {
      final app = await pumpRecord(tester, preselected: const {'gear'});
      await tester.enterText(
          find.byKey(const ValueKey('workshop-input')), 'AHASS Sudirman');
      await tester.tap(find.byKey(const ValueKey('save')));
      await settle(tester, rounds: 3);
      expect(find.text('Maintenance saved'), findsOneWidget);

      final m = app.selected!;
      final record = app.recordsFor(m).first;
      expect(record.covers('gear'), isTrue);
      expect(record.workshopName, 'AHASS Sudirman');
      expect(record.odometerKm, 8450);
      expect(dateOnly(record.serviceDate), today());
      expect(app.statusOf(m, app.ruleFor(m, 'gear')).status,
          MaintenanceStatus.onTrack);
    });

    testWidgets('the close button pops the screen', (tester) async {
      await pumpRecord(tester);
      await tester.tap(find.byKey(const ValueKey('close')));
      await settle(tester, rounds: 3);
      expect(find.byType(RecordMaintenanceScreen), findsNothing);
      expect(find.byType(MotorcyclesScreen), findsOneWidget);
    });
  });
}
