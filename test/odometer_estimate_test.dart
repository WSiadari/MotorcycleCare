import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/data/mock_backend.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/utils/format.dart';

OdometerReading reading(int km, DateTime at, [String moto = 'm1']) =>
    OdometerReading(readingId: '$moto-$km-${at.toIso8601String()}', motorcycleId: moto, valueKm: km, recordedAt: at);

/// The demo data, but the PCX (m5) rode 7,600 km in the 40 days before its last reading, 10 days ago.
class _FastRiderBackend extends MockBackend {
  @override
  Future<List<OdometerReading>> loadOdometerReadings(List<String> motorcycleIds) async {
    final day = today();
    return [
      for (final r in await super.loadOdometerReadings(motorcycleIds))
        if (r.motorcycleId != 'm5') r,
      if (motorcycleIds.contains('m5')) ...[
        reading(0, day.subtract(const Duration(days: 50)).add(const Duration(hours: 9)), 'm5'),
        reading(7600, day.subtract(const Duration(days: 10)).add(const Duration(hours: 9)), 'm5'),
      ],
    ];
  }
}

void main() {
  // 6,200 km on 1 Sep and 8,450 km on 15 Dec: 2,250 km in 105 days.
  final sep1 = reading(6200, DateTime(2026, 9, 1, 9, 30));
  final dec15 = reading(8450, DateTime(2026, 12, 15, 18, 5));

  group('OdometerEstimate.from', () {
    test('no estimate from zero or one reading', () {
      expect(OdometerEstimate.from(const [], today: DateTime(2026, 12, 25)), isNull);
      expect(OdometerEstimate.from([dec15], today: DateTime(2026, 12, 25)), isNull);
    });

    test('no estimate when the readings span less than 7 days', () {
      final readings = [reading(8000, DateTime(2026, 12, 12, 20)), dec15];
      expect(OdometerEstimate.from(readings, today: DateTime(2026, 12, 25)), isNull);
    });

    test('no estimate when the km did not go up', () {
      final readings = [reading(8450, DateTime(2026, 9, 1)), dec15];
      expect(OdometerEstimate.from(readings, today: DateTime(2026, 12, 25)), isNull);
    });

    test('average km per day and the estimate for today', () {
      final e = OdometerEstimate.from([sep1, dec15], today: DateTime(2026, 12, 25))!;
      expect(e.lastKm, 8450);
      expect(e.lastDate, DateTime(2026, 12, 15));
      expect(e.kmPerDay, closeTo(2250 / 105, 1e-9));
      expect(e.kmPerDay, closeTo(21.43, 0.01));
      expect(e.daysSinceLast, 10);
      expect(e.estimatedKm, 8664); // 8,450 + round(21.43 × 10)
    });

    test('today on or before the latest reading gives the latest km', () {
      for (final day in [DateTime(2026, 12, 15), DateTime(2026, 12, 15, 23, 59), DateTime(2026, 12, 1)]) {
        final e = OdometerEstimate.from([sep1, dec15], today: day)!;
        expect(e.daysSinceLast, 0, reason: '$day');
        expect(e.estimatedKm, e.lastKm, reason: '$day');
      }
    });

    test('readings older than 180 days are ignored when two or more are inside the window', () {
      final old = reading(0, DateTime(2026, 2, 2, 10)); // 316 days before 15 Dec
      final e = OdometerEstimate.from([old, sep1, dec15], today: DateTime(2026, 12, 25))!;
      expect(e.kmPerDay, closeTo(2250 / 105, 1e-9));
      expect(e.estimatedKm, 8664);

      // Only the latest reading is inside the window: all readings are used.
      final all = OdometerEstimate.from([old, dec15], today: DateTime(2026, 12, 25))!;
      expect(all.kmPerDay, closeTo(8450 / 316, 1e-9));
    });

    test('a reading exactly 180 days before the latest one is inside the window', () {
      final edge = reading(4850, DateTime(2026, 6, 18)); // 180 days before 15 Dec
      final e = OdometerEstimate.from([reading(0, DateTime(2026, 2, 2)), edge, dec15], today: DateTime(2026, 12, 25))!;
      expect(e.kmPerDay, closeTo(3600 / 180, 1e-9));
    });

    test('an absurd jump is capped by the km per day limit', () {
      final e = OdometerEstimate.from(
        [reading(1000, DateTime(2026, 12, 1)), reading(21000, DateTime(2026, 12, 11))], // 2,000 km/day
        today: DateTime(2026, 12, 14),
      )!;
      expect(e.kmPerDay, OdometerEstimate.maxKmPerDay);
      expect(e.kmPerDay, closeTo(666.67, 0.01));
      expect(e.estimatedKm, 21000 + (20000 / 30 * 3).round());
    });

    test('the order of the readings does not matter', () {
      final readings = [
        reading(0, DateTime(2026, 2, 2, 10)),
        reading(2700, DateTime(2026, 5, 20, 9, 10)),
        reading(4200, DateTime(2026, 6, 14, 8, 30)),
        reading(4700, DateTime(2026, 8, 5, 18)),
        reading(6700, DateTime(2026, 9, 28, 9)),
        reading(8450, DateTime(2026, 11, 21, 7, 45)),
      ];
      final expected = OdometerEstimate.from(readings, today: DateTime(2026, 12, 17))!;
      expect(expected.lastKm, 8450);
      final random = Random(7);
      for (var i = 0; i < 20; i++) {
        final e = OdometerEstimate.from([...readings]..shuffle(random), today: DateTime(2026, 12, 17))!;
        expect(e.lastKm, expected.lastKm);
        expect(e.lastDate, expected.lastDate);
        expect(e.kmPerDay, expected.kmPerDay);
        expect(e.estimatedKm, expected.estimatedKm);
        expect(e.daysSinceLast, expected.daysSinceLast);
      }
      expect(OdometerEstimate.from(readings.reversed.toList(), today: DateTime(2026, 12, 17))!.estimatedKm,
          expected.estimatedKm);
    });
  });

  group('AppState', () {
    test('no estimate and nothing due by estimate with a single reading', () async {
      final app = AppState.seeded();
      expect(await app.login('rizky@mail.com', 'rizky123'), isNull);
      expect(await app.addMotorcycle(catalogId: 'pcx', plateNumber: 'B 1234 XY', odometerKm: 3100), isNull);
      final m = app.selected!;
      expect(app.estimateFor(m), isNull);
      expect(app.dueByEstimate(m), isEmpty);
    });

    test('dueByEstimate lists components on track by the real odometer but due by the estimate', () async {
      final app = AppState(_FastRiderBackend());
      expect(await app.login('maya@mail.com', 'maya123'), isNull);
      final m = app.myMotorcycles.singleWhere((m) => m.motorcycleId == 'm5');

      final e = app.estimateFor(m)!;
      expect(e.lastKm, 7600);
      expect(e.kmPerDay, 190); // 7,600 km in 40 days
      expect(e.daysSinceLast, 10);
      expect(e.estimatedKm, 9500);

      // Engine oil was changed today at 7,600 km: on track for real, 1,900 of 2,000 km by the estimate.
      expect(app.statusOf(m, app.ruleFor(m, 'engine')).status, MaintenanceStatus.onTrack);
      final due = app.dueByEstimate(m);
      expect(due.map((s) => s.rule.componentKey), ['engine']);
      expect(due.single.status, MaintenanceStatus.dueSoon);
      expect(due.single.usedKm, 1900);
      expect(due.single.baseKm, 7600);

      // Brake pads stay on track (9,500 of 12,000 km); air filter is already due for real, so not listed.
      expect(app.statusOf(m, app.ruleFor(m, 'brake')).status, MaintenanceStatus.onTrack);
      expect(app.statusOf(m, app.ruleFor(m, 'air')).status, MaintenanceStatus.dueSoon);
    });
  });
}
