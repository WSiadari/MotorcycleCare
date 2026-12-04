import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/component_detail_screen.dart';
import 'package:motorcyclecare/screens/owner/dashboard_screen.dart' show DashboardScreen, dueText, keepTogether;
import 'package:motorcyclecare/screens/owner/dashboard_theme.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/utils/format.dart';

import 'reminders_support.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  String summary(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('reminders-summary'))).data!;

  Reminder reminderFor(AppState app, String componentKey) {
    final moto = app.selected!;
    final rule = app.ruleFor(moto, componentKey);
    return app.remindersFor(moto).firstWhere((r) => r.ruleId == rule.ruleId);
  }

  /// The right-hand text a card should show: the live distance while unread, the grey label once read.
  String rightText(AppState app, Reminder r) {
    final moto = app.selected!;
    final s = app.statusesFor(moto).where((s) => s.rule.ruleId == r.ruleId && s.status == r.dueStatus).firstOrNull;
    if (!r.isRead && s != null) return keepTogether(dueText(s, moto.currentOdometer));
    return r.dueStatus == MaintenanceStatus.overdue ? 'Overdue' : 'Due soon';
  }

  group('Summary', () {
    testWidgets('counts the unread reminders by status', (tester) async {
      await pumpReminders(tester);
      expect(summary(tester), '2 new · 1 overdue, 1 due soon');

      await pumpReminders(tester, garage: RemindersGarage.twoUnread);
      expect(summary(tester), '2 new · 1 overdue, 1 due soon');
    });

    testWidgets('after "Mark all read" everything is read, the summary says so and the sheet stays open',
        (tester) async {
      final app = await pumpReminders(tester);
      expect(find.byKey(const ValueKey('mark-all-read')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('mark-all-read')));
      await settle(tester, rounds: 2);

      expect(summary(tester), 'All read');
      expect(find.byKey(const ValueKey('mark-all-read')), findsNothing,
          reason: 'the link hides when nothing is unread');
      expect(find.text('Reminders'), findsOneWidget, reason: 'the sheet is still open');
      expect(app.remindersFor(app.selected!).every((r) => r.isRead), isTrue);
      expect(
        find.byWidgetPredicate(
            (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('reminder-dot-')),
        findsNothing,
        reason: 'no dots once everything is read',
      );
    });

    testWidgets('an empty garage shows only the banner', (tester) async {
      await pumpReminders(tester, garage: RemindersGarage.empty);
      expect(find.text('No reminders. All components are on track.'), findsOneWidget);
      expect(find.byKey(const ValueKey('reminders-summary')), findsNothing);
      expect(find.byKey(const ValueKey('reminders-footnote')), findsNothing);
      expect(find.byKey(const ValueKey('mark-all-read')), findsNothing);
    });
  });

  group('Cards', () {
    testWidgets('each card shows its name, its status, the stored message and when it was sent', (tester) async {
      final app = await pumpReminders(tester);
      final moto = app.selected!;
      final list = app.remindersFor(moto);
      expect(list, hasLength(3));

      for (final r in list) {
        final card = reminderCard(r);
        expect(find.descendant(of: card, matching: find.text(app.ruleById(r.ruleId)!.componentName)), findsOneWidget);
        expect(find.descendant(of: card, matching: find.text(r.message)), findsOneWidget, reason: 'the stored message');
        expect(tester.widget<Text>(reminderRight(r)).data, rightText(app, r));
        final sent = dateOnly(r.createdAt) == today() ? 'Sent today' : 'Sent ${fmtDate(r.createdAt)}';
        expect(find.descendant(of: card, matching: find.text(sent)), findsOneWidget);
        // no "new"/"read" words: the dot and the grey bar say it
        expect(find.descendant(of: card, matching: find.textContaining(' · new')), findsNothing);
        expect(find.descendant(of: card, matching: find.textContaining(' · read')), findsNothing);
      }

      // the demo data: an overdue card with its live distance in red, a due-soon card in amber, the read card grey
      final gear = reminderFor(app, 'gear');
      final engine = reminderFor(app, 'engine');
      final air = reminderFor(app, 'air');
      expect(tester.widget<Text>(reminderRight(gear)).data, keepTogether('250 km overdue'));
      expect(tester.widget<Text>(reminderRight(gear)).style!.color, DashColors.overdue);
      expect(tester.widget<Text>(reminderRight(engine)).data, keepTogether('250 km left'));
      expect(tester.widget<Text>(reminderRight(engine)).style!.color, DashColors.dueSoon);
      expect(tester.widget<Text>(reminderRight(air)).data, 'Due soon');
      expect(tester.widget<Text>(reminderRight(air)).style!.color, DashColors.secondary);
      expect(find.text('Sent today'), findsNWidgets(2));
      expect(find.text('Sent ${fmtDate(air.createdAt)}'), findsOneWidget);

      // the dot marks the unread ones only
      expect(find.byKey(ValueKey('reminder-dot-${gear.reminderId}')), findsOneWidget);
      expect(find.byKey(ValueKey('reminder-dot-${engine.reminderId}')), findsOneWidget);
      expect(find.byKey(ValueKey('reminder-dot-${air.reminderId}')), findsNothing);
    });

    testWidgets('a card marks its reminder read, closes the sheet and opens the component', (tester) async {
      final log = RouteLog();
      final app = await pumpReminders(tester, observers: [log]);
      final moto = app.selected!;
      final gear = reminderFor(app, 'gear');

      await tester.tap(reminderCard(gear));
      await settle(tester, rounds: 3);

      expect(find.text('Reminders'), findsNothing, reason: 'the sheet closed');
      expect(find.byType(ComponentDetailScreen), findsOneWidget);
      expect(log.pushed.last, '/component/gear');
      expect(app.remindersFor(moto).firstWhere((r) => r.reminderId == gear.reminderId).isRead, isTrue);
    });

    testWidgets('the close button closes the sheet', (tester) async {
      await pumpReminders(tester);
      await tester.tap(find.byTooltip('Close'));
      await settle(tester, rounds: 3);
      expect(find.text('Reminders'), findsNothing);
      expect(find.byType(DashboardScreen), findsOneWidget);
    });
  });
}
