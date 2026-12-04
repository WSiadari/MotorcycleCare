import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/screens/owner/profile_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'auth_support.dart' show settle;
import 'dashboard_support.dart' show demoOwner;

export 'auth_support.dart' show settle;
export 'dashboard_support.dart' show RouteLog, demoOwner;

/// Logs in with the demo data and opens Profile & Settings over My motorcycles, on a phone of [size] (3x, 24 dp
/// status bar), with the app theme. [prepare] runs after the login (e.g. to store a photo). Returns the app state.
Future<AppState> pumpProfile(
  WidgetTester tester, {
  Size size = const Size(360, 780),
  double textScale = 1,
  bool settled = true,
  AppState? app,
  List<NavigatorObserver> observers = const [],
  Future<void> Function(AppState app)? prepare,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 24 * 3);
  addTearDown(tester.view.reset);
  final state = app ?? AppState.seeded();
  await tester.runAsync(() async {
    if (state.currentUser == null) await state.login(demoOwner.$1, demoOwner.$2);
    if (prepare != null) await prepare(state);
  });
  // a fresh tree each pump, so a sheet or page from an earlier call cannot stay on top of this one
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(AppScope(
    state: state,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      navigatorObservers: observers,
      home: const MotorcyclesScreen(),
    ),
  ));
  tester.state<NavigatorState>(find.byType(Navigator)).push(OwnerProfileScreen.route());
  if (settled) await settle(tester);
  return state;
}

/// A 1x1 transparent PNG: enough for the avatar tests (the file itself never leaves the device in the demo).
final _onePixelPng =
    base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=');

/// Writes a small PNG named [name] to a new temp file (a photo to attach in tests).
Future<File> writeTestPhoto(String name) async {
  final dir = await Directory.systemTemp.createTemp('profile_test');
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(_onePixelPng);
  return file;
}
