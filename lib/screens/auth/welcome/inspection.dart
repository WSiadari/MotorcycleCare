import 'dart:ui';

import '../../../theme/motion.dart';
import 'figure_manifest.dart';
import 'figure_timeline.dart';

/// The Inspection act, in the intro and in every loop cycle: the body panels come off one after another
/// to their full exploded offset, the brake caliper and the oil parts lift fully, the air box a third and
/// the cylinder head is lit; the bike holds fully apart, then goes back together in reverse order
/// (healthy parts seat, the ones needing work stay partly out).
class Inspection {
  Inspection._();

  /// Order in which the panels come off.
  static const panelOrder = ['fairing', 'front_fender', 'tank', 'side_cover', 'belly', 'seat', 'tail'];

  /// Lift of each component at the height of the act.
  static const parts = {'brake_pads': 1.0, 'engine_oil': 1.0, 'air_filter': 0.3};

  static double get openMs => Motion.inspectOpen.inMilliseconds.toDouble();
  static double get holdMs => Motion.inspectHold.inMilliseconds.toDouble();
  static double get closeMs => Motion.inspectClose.inMilliseconds.toDouble();
  static double get quickMs => Motion.inspectQuickClose.inMilliseconds.toDouble();
  static double get _panelMs => Motion.inspectPanel.inMilliseconds.toDouble();

  static double _clamp(double x) => x.clamp(0.0, 1.0);

  /// Component-spring step that settles in one panel duration (700 ms).
  static double _step(double ms) => ms <= 0 ? 0 : (ms >= _panelMs ? 1 : FigureTimeline.spring(ms / 1000));

  /// Panels of [man] in the order they come off (those the manifest has).
  static List<String> panels(FigureManifest man) {
    final ids = {for (final p in man.panels) p.id};
    return [
      for (final id in panelOrder)
        if (ids.contains(id)) id,
      for (final p in man.panels)
        if (!panelOrder.contains(p.id)) p.id,
    ];
  }

  /// Opening of every panel [t] ms into the opening (stagger 80 ms).
  static Map<String, double> opening(List<String> ids, double t) => {
        for (var i = 0; i < ids.length; i++) ids[i]: _step(t - i * Motion.inspectStagger.inMilliseconds),
      };

  /// Opening of every panel [t] ms into the closing (reverse order, stagger 50 ms).
  static Map<String, double> closing(List<String> ids, double t) => {
        for (var i = 0; i < ids.length; i++)
          ids[i]: 1 - _step(t - (ids.length - 1 - i) * Motion.inspectCloseStagger.inMilliseconds),
      };

  /// Components and cylinder head light while opening (they follow the first panels).
  static double partsOpening(double t) => _step(t - 200);

  /// ... and while closing (they settle before the last panels close).
  static double partsClosing(double t) => 1 - _step(t - 150);

  /// Camera blend toward the inspection framing while opening, and back while closing.
  static double cameraOpening(double t) => Motion.standard.transform(_clamp(t / 1200));
  static double cameraClosing(double t) => 1 - Motion.standard.transform(_clamp((t - 100) / 900));

  /// Quick close when a tap or a scrub interrupts the act (300 ms).
  static double quick(double t) => 1 - Motion.standard.transform(_clamp(t / quickMs));

  /// Everything of the bike when fully apart, in frame coordinates: base, panels at their full offset,
  /// the components at their inspection lift (their silhouettes, or their image boxes without them).
  static Rect explodedBounds(FigureManifest man) {
    Rect extent(FigureImage img) {
      if (img.cells.isEmpty) return img.box;
      return img.cells.reduce((a, b) => a.expandToInclude(b));
    }

    var r = extent(man.baseShadowed);
    for (final l in man.layers) {
      final lift = l.isPanel ? 1.0 : _layerPart(l.id);
      r = r.expandToInclude(FigureGeometry.mapRect(extent(l.isolated), l.exploded, lift));
    }
    return r;
  }

  static double _layerPart(String layerId) {
    for (final e in componentLayers.entries) {
      if (e.value.contains(layerId)) return parts[e.key] ?? 0;
    }
    return 0;
  }
}
