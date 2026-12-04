import 'dart:ui' as ui show FontFeature;

import 'package:flutter/material.dart';

import '../auth/welcome/figure_labels.dart' show sans;

/// Colours of the owner dashboard only (the rest of the app keeps [AppColors]).
class DashColors {
  DashColors._();

  /// The hero band, edge to edge and behind the status bar, and the soft glow behind the bike.
  static const hero = Color(0xFF1D1E1C);
  static const glow = Color(0xFF2C2D2A);

  /// Update odometer and the reminder badge. The reference's #E95216 gives white text 3.7:1; this is the
  /// smallest step darker that reaches 4.5:1 (4.55:1).
  static const accent = Color(0xFFCF4914);

  /// Under the hero, and the cards on it.
  static const page = Color(0xFFF0EFED);
  static const card = Color(0xFFFFFFFF);
  static const cardBorder = Color(0xFFE6E4E0);
  static const cardShadow = Color(0x0A000000);

  static const ink = Color(0xFF171716);
  static const muted = Color(0xFF4F4E4B);

  /// Status words (text) and the bars in front of the rows, as measured in the reference (solid shapes where
  /// there are some: the bars, the check circle). They are darker than the spec's #A4110D, #C8650A and #2F6B1F;
  /// the reference wins.
  static const overdue = Color(0xFF880404);
  static const overdueBar = Color(0xFF981310);

  /// Due soon is amber, not orange: orange is kept for what can be tapped (the buttons, the links, the badge).
  /// The text is 5.9:1 on white.
  static const dueSoon = Color(0xFF8A5A00);
  static const dueSoonBar = Color(0xFFC08A1E);
  static const onTrack = Color(0xFF2E4D18);
  static const link = Color(0xFFB04100);

  /// The statuses on the dark band (the health bar of Components).
  static const onHeroOverdue = Color(0xFFE0483B);
  static const onHeroDueSoon = Color(0xFFE0A23B);
  static const onHeroOnTrack = Color(0xFF4CAF62);

  /// The empty part of a progress track.
  static const track = Color(0xFFECE9E4);

  /// White with alpha on the hero (plate and year, Switch, the Odometer label, the date of the reading).
  static const onHero = Colors.white;
  static final onHero90 = Colors.white.withValues(alpha: 0.9);
  static final onHero85 = Colors.white.withValues(alpha: 0.85);
  static final onHero70 = Colors.white.withValues(alpha: 0.7);

  /// The Odometer label and the date of the reading, as light as in the reference (the spec's 85 % and 70 %
  /// read dimmer than the reference).
  static final onHeroLabel = Colors.white.withValues(alpha: 0.9);
  static final onHeroDate = Colors.white.withValues(alpha: 0.82);

  // My motorcycles (the list before a dashboard), from its reference (.review/reference/motorcycles_mockup.html)

  /// The subtitle on the band ("2 motorcycles · 1 needs service"), the profile button's ring, and the type
  /// written large on a photo panel without a photo (decoration: the type is also in the line under the name).
  static final onHero72 = Colors.white.withValues(alpha: 0.72);
  static final onHeroRing = Colors.white.withValues(alpha: 0.22);
  static final typeMark = Colors.white.withValues(alpha: 0.07);

  /// The dots of the status pill and the bar of an on-track motorcycle (the overdue and due-soon ones use
  /// [overdueBar] and [dueSoonBar]).
  static const overdueDot = Color(0xFFB02E25);
  static const onTrackDot = Color(0xFF2F8A40);

  /// Secondary text on the cards ("Matic · 2023", "1 more due soon"), and the chevron.
  static const secondary = Color(0xFF6F6862);

  /// The line above a card's status line, and the outline of Add motorcycle.
  static const hairline = Color(0xFFEEECE8);
  static const outline = Color(0xFFCFCBC4);

  /// The plate chip: white letters on black, as on an Indonesian plate.
  static const plate = Color(0xFF111111);
  static const plateBorder = Color(0xFF444444);

  // Service history, from its reference (.review/reference/history_mockup.html)

  /// The summary's labels on the band, its lines.
  static final onHero65 = Colors.white.withValues(alpha: 0.65);
  static final onHeroLine = Colors.white.withValues(alpha: 0.12);

  /// The outline of an unselected filter chip.
  static const chipBorder = Color(0xFFDAD6D0);

  /// The timeline's line, and the border of the newest record's card.
  static const rail = Color(0xFFE3D5CB);
  static const latestBorder = Color(0xFFEBC9B5);

  /// A record's tags, the Latest tag and a mechanic's initials (on [accentSoft], in [link]), and the owner's
  /// avatar.
  static const tag = Color(0xFFF3F1EE);
  static const accentSoft = Color(0xFFFCEFE6);
  static const selfAvatar = Color(0xFFECE9E4);

  // Component detail, from its reference (.review/reference/component_detail_mockup.html)

  /// The headline on the band ("250 km overdue"), by status: lighter than [onHeroOverdue] and the others so
  /// that text reaches 4.5:1 on [hero].
  static const onHeroOverdueText = Color(0xFFFF8A7A);
  static const onHeroDueSoonText = Color(0xFFF2B652);
  static const onHeroOnTrackText = Color(0xFF7FD18F);

  /// The empty part of a progress track on the band.
  static final onHeroTrack = Colors.white.withValues(alpha: 0.14);

  /// The reminder line: overdue and due soon (text and icon in [overdue] and [dueSoon]).
  static const overdueSoft = Color(0xFFFFF4F2);
  static const overdueSoftBorder = Color(0xFFF3D3CE);
  static const dueSoonSoft = Color(0xFFFFF8EC);
  static const dueSoonSoftBorder = Color(0xFFF0DDB5);

  // Record maintenance, from its reference (.review/reference/record_maintenance_mockup.html)

  /// The border of an unselected checkbox, and the status pills of a component's row (the pill's text is
  /// [overdue] / [dueSoon]).
  static const checkboxBorder = Color(0xFFBDB8B0);
  static const overduePill = Color(0xFFFDECEA);
  static const dueSoonPill = Color(0xFFFBF1DC);

  /// The hints inside the form fields ("AHASS Sudirman", "e.g. Replaced gear oil (120 ml)").
  static const fieldHint = Color(0xFF9A948C);

  // Reminders sheet, from its reference (.review/reference/reminders_mockup.html)

  /// The background of a reminder card that has been read.
  static const readCard = Color(0xFFFAF9F7);

  // Profile & Settings, from its reference (.review/reference/profile_mockup.html)

  /// The avatar's circle while the user has no photo, and the off state of the notifications switch.
  static const avatarEmpty = Color(0xFF3A3B38);
  static const switchTrackOff = Color(0xFFD6D2CC);

  /// The line under the email on the band ("Owner · 1 motorcycle · since …").
  static final onHero60 = Colors.white.withValues(alpha: 0.60);
}

/// Text styles and spacing of the owner dashboard. The reference is laid out for a screen about
/// [referenceWidth] dp wide; on a narrower phone the dashboard follows the width: the sizes from 17 sp up, the
/// spacing and the icons down to 75 % ([display], [gap]), the smaller text only down to 80 % ([text]) so none
/// of it goes under 12 sp. Touch targets stay 48 dp. The system text size applies on top.
class DashType {
  DashType._(this.display, this.text);

  /// [reference]: the width the reference of the screen is drawn at (the dashboard's [referenceWidth]; My
  /// motorcycles is drawn at [listReferenceWidth]).
  factory DashType.forWidth(double width, {double reference = referenceWidth}) {
    final f = width / reference;
    return DashType._(f.clamp(0.75, 1.0), f.clamp(0.8, 1.0));
  }

  factory DashType.of(BuildContext context, {double reference = referenceWidth}) =>
      DashType.forWidth(MediaQuery.sizeOf(context).width, reference: reference);

  static const referenceWidth = 480.0;
  static const listReferenceWidth = 360.0;

  /// Factors for the large sizes (and the spacing), and for the other text.
  final double display, text;

  /// A distance or an icon size of the reference, on this screen.
  double gap(double dp) => dp * display;

  static const _tabular = [ui.FontFeature.tabularFigures()];

  /// Line height of the font's own metrics (ascender + descender), as CSS's "normal".
  static const normal = 1.26;

  double size(double sp) => sp * (sp >= 17 ? display : text);

  TextStyle _t(double sp, FontWeight weight, Color color, double height, {double spacing = 0, bool tabular = false}) =>
      style(sp, weight, color, height: height, spacing: spacing, tabular: tabular);

  /// The app's font at [sp] on this screen ([size]); without [height], the font's own line height ([normal], as
  /// CSS's "normal" in an HTML reference; a style without a height would take the theme's 1.43).
  TextStyle style(double sp, FontWeight weight, Color color,
      {double? height, double spacing = 0, bool tabular = false}) {
    final style = sans(size(sp), weight, color, height ?? normal);
    return style.copyWith(
      letterSpacing: spacing == 0 ? null : spacing * (sp >= 17 ? display : text),
      fontFeatures: tabular ? _tabular : null,
    );
  }

  // hero. The model name and the odometer number are a little smaller than the spec's 30 and 64 sp: in this font
  // (wider figures than the reference's) that keeps the bike starting at 53 % of the width, as in the reference.
  TextStyle get title => _t(28, FontWeight.w800, DashColors.onHero, 1.2, spacing: -0.5);
  TextStyle get model => _t(27, FontWeight.w700, DashColors.onHero, 1.2, spacing: -0.3);
  TextStyle get plate => _t(18, FontWeight.w400, DashColors.onHero90, 1.3);
  TextStyle get switcher => _t(16, FontWeight.w500, DashColors.onHero90, 1.25);
  TextStyle get odometerLabel => _t(16, FontWeight.w400, DashColors.onHeroLabel, 1.25);
  TextStyle get odometer => _t(54, FontWeight.w800, DashColors.onHero, 1.0, spacing: -1.5, tabular: true);
  TextStyle get unit => _t(32, FontWeight.w700, DashColors.onHero, 1.0);
  TextStyle get updated => _t(15, FontWeight.w400, DashColors.onHeroDate, 1.3);
  TextStyle get primaryButton => _t(16, FontWeight.w600, Colors.white, 1.25);
  TextStyle get textButton => _t(16, FontWeight.w500, DashColors.onHero, 1.25);
  TextStyle get badge => sans(11, FontWeight.w700, Colors.white, 14 / 11).copyWith(fontFeatures: _tabular);

  // cards
  TextStyle get cardTitle => _t(18, FontWeight.w700, DashColors.ink, 1.15);
  // the count as in the reference (the spec's 44/26 sp come out larger in this font)
  TextStyle get count => _t(38, FontWeight.w800, DashColors.ink, 1.0, tabular: true);
  TextStyle get countUnit => _t(22, FontWeight.w500, DashColors.ink, 1.2);
  TextStyle get cardStatus => _t(18, FontWeight.w500, DashColors.ink, 1.2);
  TextStyle get banner => _t(16, FontWeight.w500, DashColors.ink, 1.35);

  // service schedule
  TextStyle get section => _t(26, FontWeight.w800, DashColors.ink, 1.2, spacing: -0.3);
  TextStyle get link => _t(18, FontWeight.w600, DashColors.link, 1.2);
  // the reference draws these a step heavier than the spec (Needs attention, the names on track)
  TextStyle get group => _t(18, FontWeight.w700, DashColors.ink, 1.2);
  TextStyle get groupCount => _t(18, FontWeight.w400, DashColors.muted, 1.2, tabular: true);
  TextStyle get onTrack => _t(22, FontWeight.w700, DashColors.onTrack, 1.2);
  TextStyle get rowName => _t(18, FontWeight.w700, DashColors.ink, 1.2);
  TextStyle get rowNameCalm => _t(18, FontWeight.w500, DashColors.ink, 1.2);
  TextStyle get rowDetail => _t(15, FontWeight.w400, DashColors.muted, 1.25, tabular: true);
  TextStyle get rowStatus => _t(18, FontWeight.w700, DashColors.ink, 1.2, tabular: true);
  TextStyle get rowKm => _t(18, FontWeight.w700, DashColors.ink, 1.2, tabular: true);
  TextStyle get rowDate => _t(16, FontWeight.w400, DashColors.muted, 1.2, tabular: true);
}

/// Side margin of the hero (as in the reference, it does not shrink with the screen).
const dashHeroSide = 20.0;

/// The reference's side margin of the page under the hero, space between the cards and inside them, and
/// their corners ([DashType.gap] gives them on the screen).
const dashPageSide = 14.0;
const dashGap = 14.0;
const dashCardPadding = 18.0;
const dashCardRadius = 16.0;
