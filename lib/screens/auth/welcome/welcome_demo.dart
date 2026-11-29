import '../../../data/mock_data.dart';
import '../../../models/models.dart';

/// One component annotated on the welcome figure.
class DemoComponent {
  const DemoComponent({
    required this.anchor,
    required this.index,
    required this.label,
    required this.location,
    required this.ruleKey,
    required this.lastServiceKm,
    required this.lastServiceDate,
  });

  /// Anchor key in the figure manifest.
  final String anchor;

  /// Callout index, e.g. '01'.
  final String index;
  final String label;

  /// Where the part sits on the bike; the spark plug itself is not visible, only its cylinder head.
  final String location;

  /// componentKey of the maintenance rule.
  final String ruleKey;
  final int lastServiceKm;
  final DateTime lastServiceDate;
}

/// The component whose service comes next.
class NextService {
  const NextService(this.component, this.kmLeft);

  final DemoComponent component;
  final int kmLeft;
}

/// Sample data of the welcome figure: a sport bike at 12,750 km. Statuses are computed with
/// [ComponentStatus.calculate] and the sport rules of the demo catalog, on a frozen date.
class WelcomeDemo {
  WelcomeDemo._();

  static final DateTime today = DateTime(2026, 11, 21);
  static const int odometerKm = 12750;
  static const int maxKm = 20000;

  /// Callout order: by urgency, which on the left side view is also left to right (front to rear).
  static final List<DemoComponent> components = List.unmodifiable([
    DemoComponent(
      anchor: 'brake_pads',
      index: '01',
      label: 'Brake pads',
      location: 'front caliper',
      ruleKey: 'brake',
      lastServiceKm: 2500,
      lastServiceDate: DateTime(2026, 3, 10),
    ),
    DemoComponent(
      anchor: 'engine_oil',
      index: '02',
      label: 'Engine oil',
      location: 'filler cap',
      ruleKey: 'engine',
      lastServiceKm: 10000,
      lastServiceDate: DateTime(2026, 9, 2),
    ),
    DemoComponent(
      anchor: 'air_filter',
      index: '03',
      label: 'Air filter',
      location: 'air box',
      ruleKey: 'air',
      lastServiceKm: 5000,
      lastServiceDate: DateTime(2026, 6, 15),
    ),
    DemoComponent(
      anchor: 'spark_plug',
      index: '04',
      label: 'Spark plug',
      location: 'cylinder head',
      ruleKey: 'spark',
      lastServiceKm: 6000,
      lastServiceDate: DateTime(2026, 5, 20),
    ),
  ]);

  static final Map<String, MaintenanceRule> _rules = () {
    final sport = MockData.catalog.firstWhere((m) => m.motorcycleType == MotorcycleType.sport);
    return {
      for (final r in MockData.buildRules().where((r) => r.catalogId == sport.catalogId)) r.componentKey: r,
    };
  }();

  static MaintenanceRule ruleFor(String componentKey) => _rules[componentKey]!;

  static ComponentStatus statusAt(DemoComponent c, int km) => ComponentStatus.calculate(
        rule: ruleFor(c.ruleKey),
        currentKm: km,
        baseKm: c.lastServiceKm,
        baseDate: c.lastServiceDate,
        today: today,
      );

  /// Share of the interval used (km or months, whichever is higher), in percent.
  static double wearPercent(DemoComponent c, int km) {
    final s = statusAt(c, km);
    return s.kmPercent > s.timePercent ? s.kmPercent : s.timePercent;
  }

  static DemoComponent byAnchor(String anchor) => components.firstWhere((c) => c.anchor == anchor);

  /// All components by service priority at [km]: fewest km left first (overdue ones lead).
  static List<DemoComponent> byPriority(int km) =>
      [...components]..sort((a, b) => statusAt(a, km).kmLeft(km).compareTo(statusAt(b, km).kmLeft(km)));

  /// Upcoming service with the fewest km left (overdue components are not "next").
  static NextService nextService(int km) {
    NextService? best;
    for (final c in components) {
      final left = statusAt(c, km).kmLeft(km);
      if (left > 0 && (best == null || left < best.kmLeft)) best = NextService(c, left);
    }
    return best ?? NextService(components.first, statusAt(components.first, km).kmLeft(km));
  }
}
