import 'package:clock/clock.dart';

/// The day the date-dependent goldens and numbers of the demo data were made: 8 Dec 2026 (10:00).
/// On that day the demo Vario's Gear Oil is 5.8 of 6 months old and the reminders are "sent 8 Dec 2026".
final demoDay = DateTime(2026, 12, 8, 10);

/// Runs a test body with "now" fixed at [demoDay]: `clock.now()`, and so `today()`, `timeAgo`, new reminders
/// and new motorcycles, give that day whatever the computer's date is. Wrap the whole body, so the login inside
/// `tester.runAsync` and every pump see the same day.
Future<void> onDemoDay(Future<void> Function() body) => withClock(Clock.fixed(demoDay), body);
