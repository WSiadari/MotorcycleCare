import 'dart:ui' show Offset;

import '../../models/models.dart';

/// Rendered bike images for the owner dashboard, one per motorcycle type (never per make or model):
/// `assets/bikes/<type>.webp`, rendered by tools/auth_render/render_heroes.py from a licensed 3D model that
/// belongs to the project (see docs/ASSETS.md). A type without such a model has no image; the dashboard
/// hero then keeps only its disc.
class BikeArt {
  BikeArt._();

  /// Types that have a render. Matic, underbone and trail still need a licensed 3D model.
  static const available = {MotorcycleType.sport};

  /// The image of [type], or null when there is none.
  static String? of(MotorcycleType type) => available.contains(type) ? 'assets/bikes/${type.name}.webp' : null;

  // How the image is framed (the auth image's camera, see tools/auth_render/render_heroes.py):
  /// Width / height (270 x 259 dp).
  static const aspect = 270 / 259;

  /// Share of the image width in view; the rest runs off the right edge of the screen.
  static const visibleShare = 0.67;

  /// Where the front tyre meets the floor, as a share of the image height from its top (the shot's
  /// `place.bottom` is 0.09). The contact shadow lies just below.
  static const groundLine = 0.91;

  /// The peach disc behind the bike, as on the auth pages: diameter as a share of the image height, and its
  /// centre in the image.
  static const discDiameter = 190 / 232;
  static const discCentre = Offset(90 / 240, 100 / 230);
}
