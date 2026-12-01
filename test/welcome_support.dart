import 'dart:io';

import 'package:flutter/material.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_camera.dart';
import 'package:motorcyclecare/screens/auth/welcome/figure_manifest.dart';
import 'package:motorcyclecare/screens/auth/welcome/focus_director.dart';
import 'package:motorcyclecare/screens/auth/welcome/stage_composer.dart';
import 'package:motorcyclecare/screens/auth/welcome/welcome_layout.dart';

/// Shared setup of the welcome tests: the real manifest and the page's own layout for a screen.

final man = FigureManifest.parse(File('assets/welcome/manifest.json').readAsStringSync());

/// Screens the welcome page is checked on (the owner's phone, 360 x 732, among them).
const screens = [Size(360, 640), Size(360, 732), Size(360, 780), Size(393, 852), Size(412, 915)];

/// The page layout for a screen with a 24 dp status bar.
WelcomeLayout pageLayout(Size s, {double textScale = 1}) => WelcomeLayout.of(
    MediaQueryData(size: s, padding: const EdgeInsets.only(top: 24), textScaler: TextScaler.linear(textScale)));

/// Stage of the real page layout for a screen and text scale.
StageGeometry pageGeometry(Size s, {double textScale = 1}) {
  final l = pageLayout(s, textScale: textScale);
  return StageGeometry.of(
    Size(s.width, l.hero),
    top: 24 + WelcomeLayout.wordmarkHeight,
    lane: l.lane,
    side: WelcomeLayout.side,
    frameAspect: man.aspect,
    bike: man.standing,
  );
}

FocusDirector directorOn(StageGeometry g, {bool reducedMotion = false, bool autoAdvance = true}) => FocusDirector(
      rig: CameraRig.of(g, man, focusSpecs),
      reducedMotion: reducedMotion,
      autoAdvance: autoAdvance,
    );

StageComposer composerOn(StageGeometry g) => StageComposer(manifest: man, geometry: g, specs: focusSpecs);
