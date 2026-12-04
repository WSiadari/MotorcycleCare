import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motorcyclecare/data/backend.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/sheets.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'dashboard_support.dart' show demoOwner;

export 'auth_support.dart' show settle;
export 'dashboard_support.dart' show RouteLog;

/// The receipt photo used for the photo variant (a file on this device, as one just attached).
final receiptPhoto = File('test/fixtures/receipt_photo.png').absolute.path;

/// The demo record [id] of the demo owner's Honda Vario 160 ('r2': 14 Jun 2026, AHASS Sudirman, 4,200 km, four
/// parts by Eko Saputra; 'r3': 5 Aug 2026, self-service, 4,700 km), with [receipt] (by default the record's own,
/// or a sample one).
ServiceRecord demoRecord(AppState app, String id, {ServiceReceipt? receipt}) {
  final r = app.recordsFor(app.selected!).firstWhere((r) => r.recordId == id);
  return r.copyWith(receipt: receipt ?? r.receipt ?? ServiceReceipt(recordId: id, fileName: 'receipt_$id.jpg'));
}

/// Logs in with the demo data on a phone of [size] (3x, 24 dp status bar) and shows a page with an "Open" button
/// that calls [showReceipt] for the record [build] gives. With [open], taps it. [backend]: in place of the demo
/// backend (with the demo data). Returns the app state.
Future<AppState> pumpReceipt(
  WidgetTester tester, {
  required ServiceRecord Function(AppState app) build,
  Size size = const Size(360, 780),
  double textScale = 1,
  bool reducedMotion = false,
  bool open = true,
  Backend? backend,
  List<NavigatorObserver> observers = const [],
}) async {
  // a fresh app each time (a test may open several receipts)
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 24 * 3);
  addTearDown(tester.view.reset);
  final app = backend == null ? AppState.seeded() : AppState(backend);
  await tester.runAsync(() async {
    final (email, password, moto) = demoOwner;
    await app.login(email, password);
    app.selectMotorcycle(moto);
  });
  final record = build(app);
  await tester.pumpWidget(AppScope(
    state: app,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data:
            MediaQuery.of(context).copyWith(disableAnimations: reducedMotion, textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      navigatorObservers: observers,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(onPressed: () => showReceipt(context, record), child: const Text('Open')),
          ),
        ),
      ),
    ),
  ));
  final local = record.receipt?.localPath;
  if (local != null && File(local).existsSync()) {
    // the file is read and decoded outside the fake clock
    await tester.runAsync(() => precacheImage(FileImage(File(local)), tester.element(find.text('Open'))));
  }
  if (open) {
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
  return app;
}
