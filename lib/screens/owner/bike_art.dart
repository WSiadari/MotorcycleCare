import 'dart:ui' show Rect;

import '../../models/models.dart';

/// One image of a motorcycle for the dashboard's dark hero, and where the bike sits in it.
class BikeShot {
  const BikeShot(this.asset, {required this.aspect, required this.bike, this.backdrop = false});

  final String asset;

  /// Width / height of the image.
  final double aspect;

  /// The bike inside the image, as shares of its width and height: its left and right ends, its top, and
  /// (bottom) the floor under the front tyre. The hero stands the bike on the line of the reading's date.
  final Rect bike;

  /// The image brings a dark backdrop of its own (and its own light on the floor), so the hero's glow is not
  /// drawn behind it: it would show as a darker patch around the picture. Laid over the picture instead, it
  /// would grey the bike's blacks.
  final bool backdrop;
}

/// The [Hero] tag of a motorcycle's photo: it flies from its card in My motorcycles into its dashboard.
String bikeHeroTag(String motorcycleId) => 'bike-$motorcycleId';

/// The dashboard's bike images, one per motorcycle type (never per make or model), from `assets/bikes/`.
/// See docs/ASSETS.md for where each comes from. A type without an image gets the hero's glow alone.
class BikeArt {
  BikeArt._();

  static const shots = {
    // the owner's own picture, used as it is: a dark backdrop that fades out at its edges
    MotorcycleType.matic: BikeShot(
      'assets/bikes/matic.webp',
      aspect: 384 / 378,
      bike: Rect.fromLTRB(0.03, 0.04, 0.92, 0.92),
      backdrop: true,
    ),
    // rendered by tools/auth_render/render_heroes.py (shot dash_sport), transparent with a contact shadow
    MotorcycleType.sport: BikeShot(
      'assets/bikes/sport.webp',
      aspect: 208 / 216,
      bike: Rect.fromLTRB(0.03, 0.03, 0.92, 0.92),
    ),
  };

  /// Types that have an image. Underbone and trail have none yet.
  static Set<MotorcycleType> get available => shots.keys.toSet();

  /// The image of [type], or null when there is none.
  static BikeShot? of(MotorcycleType type) => shots[type];
}
