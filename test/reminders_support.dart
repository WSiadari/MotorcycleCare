import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/data/mock_backend.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/utils/format.dart';

import 'auth_support.dart' show settle;
import 'dashboard_support.dart' show demoOwner, pumpDashboard;

export 'auth_support.dart' show settle;
export 'dashboard_support.dart' show RouteLog, demoOwner;

/// What the demo garage holds when the reminders sheet is opened.
enum RemindersGarage {
  /// The demo owner's two unread reminders (Gear Oil overdue, Engine Oil due soon) and, under them, an older
  /// read reminder about the Air Filter.
  mixed,

  /// Only the two unread reminders.
  twoUnread,

  /// A brand-new motorcycle at 0 km: no reminders at all.
  empty,
}

/// A reminder for the demo motorcycle with [message], [dueStatus] and [dueDate], created [ago] before now (and
/// read [readAgo] before now, when given).
Reminder _reminder(Motorcycle moto, String ruleId, String message, MaintenanceStatus dueStatus, DateTime dueDate,
        {required Duration ago, Duration? readAgo}) =>
    Reminder(
      motorcycleId: moto.motorcycleId,
      ruleId: ruleId,
      message: message,
      dueStatus: dueStatus,
      dueDate: dueDate,
      createdAt: DateTime.now().subtract(ago),
      readAt: readAgo == null ? null : DateTime.now().subtract(readAgo),
    );

/// Logs in with the demo data (or registers a fresh owner for [RemindersGarage.empty]) and stores the reminders
/// for [garage] with stable creation times, so the list order and the "Sent" lines do not depend on the login
/// sequence.
Future<AppState> _stateFor(RemindersGarage garage) async {
  if (garage == RemindersGarage.empty) {
    final app = AppState.seeded();
    await app.register(fullName: 'Nadia Putri', email: 'nadia@mail.com', password: 'nadia123');
    if (app.currentUser == null) await app.login('nadia@mail.com', 'nadia123');
    final err = await app.addMotorcycle(catalogId: 'vario', plateNumber: 'B 9900 RMN', odometerKm: 0);
    expect(err, isNull, reason: 'the fresh owner gets a new motorcycle');
    return app;
  }

  // what the app stores on login (Gear Oil overdue, Engine Oil due soon), from its own data
  final seed = AppState.seeded();
  await seed.login(demoOwner.$1, demoOwner.$2);
  seed.selectMotorcycle(demoOwner.$3);
  final moto = seed.selected!;
  final stored = seed.remindersFor(moto);
  expect(stored, hasLength(2), reason: 'the demo data has two components that need attention');

  final now = DateTime.now();
  final backend = MockBackend();
  await backend.addReminders([
    for (final r in stored)
      _reminder(moto, r.ruleId, r.message, r.dueStatus, r.dueDate,
          ago: Duration(minutes: r.dueStatus == MaintenanceStatus.overdue ? 1 : 2)),
    if (garage == RemindersGarage.mixed)
      _reminder(
        moto,
        seed.ruleFor(moto, 'air').ruleId,
        'Air Filter is due soon: 400 km left or by ${fmtDate(now.add(const Duration(days: 16)))}.',
        MaintenanceStatus.dueSoon,
        now.add(const Duration(days: 16)),
        ago: const Duration(days: 6),
        readAgo: const Duration(days: 5),
      ),
  ]);

  final app = AppState(backend);
  await app.login(demoOwner.$1, demoOwner.$2);
  return app;
}

/// Logs in and opens the dashboard, then the reminders sheet from the bell, on a phone of [size] (3x, 24 dp
/// status bar) with the app theme. Returns the app state.
Future<AppState> pumpReminders(
  WidgetTester tester, {
  RemindersGarage garage = RemindersGarage.mixed,
  Size size = const Size(360, 780),
  double textScale = 1,
  bool settled = true,
  List<NavigatorObserver> observers = const [],
}) async {
  final app = await _stateFor(garage);
  final account =
      garage == RemindersGarage.empty ? ('nadia@mail.com', 'nadia123', app.selected!.motorcycleId) : demoOwner;
  // a fresh tree each pump, so the sheet of an earlier call cannot stay open over this one
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpDashboard(tester,
      app: app, account: account, size: size, textScale: textScale, observers: observers, settled: settled);
  await tester.tap(find.byTooltip('Reminders'));
  if (settled) await settle(tester, rounds: 2);
  return app;
}

/// The card of [reminder] in the sheet.
Finder reminderCard(Reminder reminder) => find.byKey(ValueKey('reminder-card-${reminder.reminderId}'));

/// The right-hand status text of [reminder]'s card.
Finder reminderRight(Reminder reminder) =>
    find.descendant(of: reminderCard(reminder), matching: find.byKey(const ValueKey('reminder-right')));
