import 'dart:convert';
import 'dart:ui';

/// A pass image of the figure: file name and its box in figure coordinates (0..1).
class FigureImage {
  const FigureImage(this.file, this.box, [this.cells = const []]);

  final String file;

  /// Left, top, width, height as fractions of the figure frame.
  final Rect box;

  /// Coarse silhouette: rectangles of solid cells in figure coordinates (empty for shadows and glows).
  final List<Rect> cells;

  /// [grid]: cells across the frame, and a cell's height as a fraction of the frame height.
  factory FigureImage.fromJson(Map<String, dynamic> j, [(int, double)? grid]) {
    final b = (j['bbox'] as List).cast<num>();
    final cells = <Rect>[];
    final raw = j['cells'] as List?;
    if (raw != null && grid != null) {
      final (cols, h) = grid;
      for (final c in raw.cast<List>()) {
        final q = c.cast<num>();
        cells.add(Rect.fromLTRB(q[0] / cols, q[1] * h, q[2] / cols, q[3] * h));
      }
    }
    return FigureImage(j['file'] as String,
        Rect.fromLTWH(b[0].toDouble(), b[1].toDouble(), b[2].toDouble(), b[3].toDouble()), cells);
  }
}

/// 2D transform of a layer at full explode (lift = 1), in figure coordinates.
class ExplodeTransform {
  const ExplodeTransform({required this.offset, required this.scale, required this.origin});

  /// Translation as a fraction of the frame width (dx) and height (dy).
  final Offset offset;

  /// Scale about [origin]; depth toward the camera becomes scale (at most 4 %).
  final double scale;
  final Offset origin;

  static const identity = ExplodeTransform(offset: Offset.zero, scale: 1, origin: Offset.zero);
}

/// A moving layer: body panel or tracked component.
class FigureLayer {
  const FigureLayer({
    required this.id,
    required this.isPanel,
    required this.context,
    required this.isolated,
    required this.zAssembled,
    required this.zExploded,
    required this.panelOrder,
    required this.exploded,
  });

  final String id;
  final bool isPanel;

  /// Rendered in place with the rest of the bike casting shadows; parts in front are cut out.
  final FigureImage context;

  /// Rendered alone: used once the layer has moved away from its seat.
  final FigureImage isolated;
  final int zAssembled;
  final int zExploded;

  /// Opening order of body panels (null for tracked components).
  final int? panelOrder;
  final ExplodeTransform exploded;
}

/// Callout anchor: a point on a layer (or on the static base) in figure coordinates.
class FigureAnchor {
  const FigureAnchor({required this.key, required this.layer, required this.position});

  final String key;

  /// Layer id the anchor moves with; 'base' for static anchors.
  final String layer;
  final Offset position;
}

/// Parsed assets/welcome/manifest.json.
class FigureManifest {
  const FigureManifest({
    required this.frameSize,
    required this.video,
    required this.poster,
    required this.revealDurationMs,
    required this.revealSize,
    required this.baseShadowed,
    required this.baseClean,
    required this.glow,
    required this.floorShadow,
    required this.floorShadowOpen,
    required this.layers,
    required this.anchors,
    required this.fallback,
  });

  /// Size of the rendered frame in pixels (3.0x).
  final Size frameSize;

  final String? video;
  final String? poster;
  final int revealDurationMs;
  final Size? revealSize;
  final FigureImage baseShadowed;
  final FigureImage baseClean;
  final FigureImage glow;
  final FigureImage floorShadow;
  final FigureImage floorShadowOpen;
  final List<FigureLayer> layers;
  final Map<String, FigureAnchor> anchors;
  final String fallback;

  double get aspect => frameSize.width / frameSize.height;

  /// Assembled bike (base and panels, without its shadow) from the coarse silhouettes, in frame
  /// coordinates.
  Rect get silhouette {
    Rect? r;
    for (final c in [...baseShadowed.cells, for (final l in layers) ...l.context.cells]) {
      r = r == null ? c : r.expandToInclude(c);
    }
    if (r != null) return r;
    // no silhouette data: the image boxes
    var b = baseShadowed.box;
    for (final l in layers) {
      b = b.expandToInclude(l.context.box);
    }
    return b;
  }

  /// The bike as it stands: its silhouette down to the end of the visible floor shadow.
  Rect get standing {
    final s = silhouette;
    var bottom = s.bottom;
    for (final c in floorShadow.cells) {
      bottom = bottom < c.bottom ? c.bottom : bottom;
    }
    return Rect.fromLTRB(s.left, s.top, s.right, bottom);
  }

  FigureLayer layer(String id) => layers.firstWhere((l) => l.id == id);

  List<FigureLayer> get panels =>
      layers.where((l) => l.isPanel).toList()..sort((a, b) => a.panelOrder!.compareTo(b.panelOrder!));

  /// Every image file the figure needs (without the video).
  List<FigureImage> get images => [
        floorShadow,
        floorShadowOpen,
        baseShadowed,
        baseClean,
        glow,
        for (final l in layers) ...[l.context, l.isolated],
      ];

  factory FigureManifest.parse(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    final frame = (j['figure']['frame'] as List).cast<num>();
    final cells = j['figure']['cells'] as Map<String, dynamic>?;
    final grid = cells == null ? null : (cells['cols'] as int, (cells['heightFraction'] as num).toDouble());
    FigureImage image(Object? e) => FigureImage.fromJson(e as Map<String, dynamic>, grid);
    final reveal = j['reveal'] as Map<String, dynamic>;
    final rs = (reveal['size'] as List?)?.cast<num>();
    final layers = [
      for (final l in (j['layers'] as List).cast<Map<String, dynamic>>())
        FigureLayer(
          id: l['id'] as String,
          isPanel: l['kind'] == 'panel',
          context: image(l['contextEntry']),
          isolated: image(l['isolatedEntry']),
          zAssembled: l['zAssembled'] as int,
          zExploded: l['zExploded'] as int,
          panelOrder: l['panelOrder'] as int?,
          exploded: ExplodeTransform(
            offset: Offset((l['exploded']['dx'] as num).toDouble(), (l['exploded']['dy'] as num).toDouble()),
            scale: (l['exploded']['scale'] as num).toDouble(),
            origin:
                Offset((l['exploded']['origin'][0] as num).toDouble(), (l['exploded']['origin'][1] as num).toDouble()),
          ),
        ),
    ];
    final anchors = {
      for (final e in (j['anchors'] as Map<String, dynamic>).entries)
        e.key: FigureAnchor(
          key: e.key,
          layer: e.value['layer'] as String,
          position: Offset((e.value['uv'][0] as num).toDouble(), (e.value['uv'][1] as num).toDouble()),
        ),
    };
    return FigureManifest(
      frameSize: Size(frame[0].toDouble(), frame[1].toDouble()),
      video: reveal.containsKey('frames') ? reveal['video'] as String : null,
      poster: reveal.containsKey('frames') ? reveal['poster'] as String : null,
      revealDurationMs: reveal['durationMs'] as int,
      revealSize: rs == null ? null : Size(rs[0].toDouble(), rs[1].toDouble()),
      baseShadowed: image(j['base']['shadowed']),
      baseClean: image(j['base']['clean']),
      glow: image(j['glow']),
      floorShadow: image(j['shadows']['floor']),
      floorShadowOpen: image(j['shadows']['floorOpen']),
      layers: layers,
      anchors: anchors,
      fallback: j['fallback'] as String,
    );
  }
}
