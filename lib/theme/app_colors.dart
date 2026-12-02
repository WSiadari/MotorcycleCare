import 'package:flutter/material.dart';

/// App theme colors.
class AppColors {
  AppColors._();

  static const bg = Color(0xFFFCF8F4);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFEFE6DC);
  static const borderStrong = Color(0xFF968878);

  /// Border of the auth pages' input fields (clearly visible on white and on the studio background).
  static const fieldBorder = Color(0xFFCFC3B5);

  /// Border of the owner dashboard's cards.
  static const cardBorder = Color(0xFFE5DACE);
  static const text = Color(0xFF1E1A17);
  static const muted = Color(0xFF6F6862);

  static const accent = Color(0xFFE2622B);
  static const accentStrong = Color(0xFFB84A1A);
  static const accentSoft = Color(0xFFFCEFE6);

  /// The flat disc behind the auth hero drawings: [accent] at 28 % over the studio background.
  static const heroDisc = Color(0xFFEEC7B3);
  static const track = Color(0xFFFBEBDD);

  static const danger = Color(0xFFB02E25);
  static const dangerSoft = Color(0xFFF8E1DF);
  static const dangerIcon = Color(0xFFC8372D);

  static const warn = Color(0xFFA86A16);
  static const warnText = Color(0xFFA4521C);
  static const warnSoft = Color(0xFFFBF0CC);

  /// Due soon on the owner dashboard, for the status line and its text alike: amber, apart from the orange
  /// of the links (5.9:1 on white).
  static const warnStrong = Color(0xFF8A5A00);

  static const success = Color(0xFF2F8A40);
  static const successText = Color(0xFF2A7337);
  static const successSoft = Color(0xFFE2F5E5);
  static const successIcon = Color(0xFF3E9F4E);

  // Admin app colors
  static const neutralSoft = Color(0xFFF1ECE7);
  static const accentDeep = Color(0xFFC9561F);
}
