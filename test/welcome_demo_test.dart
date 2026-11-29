import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/auth/welcome/welcome_demo.dart';

void main() {
  group('welcome demo scenario', () {
    test('uses the sport rules of the catalog', () {
      expect(WelcomeDemo.ruleFor('engine').intervalKm, 3000);
      expect(WelcomeDemo.ruleFor('engine').intervalMonths, 4);
      expect(WelcomeDemo.ruleFor('brake').intervalKm, 10000);
      expect(WelcomeDemo.ruleFor('air').intervalKm, 10000);
      expect(WelcomeDemo.ruleFor('spark').intervalKm, 10000);
    });

    test('four tracked components in callout order', () {
      expect(WelcomeDemo.components.map((c) => c.index), ['01', '02', '03', '04']);
      expect(WelcomeDemo.components.map((c) => c.ruleKey), ['brake', 'engine', 'air', 'spark']);
    });

    test('statuses at 12,750 km match the scenario table', () {
      final s = {for (final c in WelcomeDemo.components) c.ruleKey: WelcomeDemo.statusAt(c, WelcomeDemo.odometerKm)};
      expect(s['engine']!.status, MaintenanceStatus.dueSoon);
      expect(s['engine']!.kmLeft(12750), 250);
      expect(s['engine']!.nextKm, 13000);
      expect(s['brake']!.status, MaintenanceStatus.overdue);
      expect(s['brake']!.kmLeft(12750), -250);
      expect(s['brake']!.nextKm, 12500);
      expect(s['air']!.status, MaintenanceStatus.onTrack);
      expect(s['air']!.kmLeft(12750), 2250);
      expect(s['spark']!.status, MaintenanceStatus.onTrack);
      expect(s['spark']!.kmLeft(12750), 3250);
    });

    test('statuses come from km, not from the months since the last service', () {
      for (final c in WelcomeDemo.components) {
        final st = WelcomeDemo.statusAt(c, WelcomeDemo.odometerKm);
        expect(st.timePercent, lessThan(MaintenanceStatus.dueSoonPercent), reason: c.ruleKey);
      }
    });

    test('the reference date is frozen', () {
      expect(WelcomeDemo.today, DateTime(2026, 11, 21));
      final oil = WelcomeDemo.components.firstWhere((c) => c.ruleKey == 'engine');
      final a = WelcomeDemo.statusAt(oil, 12750);
      final b = WelcomeDemo.statusAt(oil, 12750);
      expect(a.timePercent, b.timePercent);
    });

    test('below the last service the wear is zero', () {
      final oil = WelcomeDemo.components.firstWhere((c) => c.ruleKey == 'engine');
      expect(WelcomeDemo.wearPercent(oil, 9000), lessThan(MaintenanceStatus.dueSoonPercent));
      expect(WelcomeDemo.statusAt(oil, 9000).usedKm, 0);
    });

    test('next service is the component closest to its due km', () {
      final next = WelcomeDemo.nextService(12750);
      expect(next.component.ruleKey, 'engine');
      expect(next.kmLeft, 250);
    });
  });
}
