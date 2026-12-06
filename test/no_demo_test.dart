import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/screens/auth/forgot_password_screen.dart';
import 'package:motorcyclecare/screens/auth/login_screen.dart';
import 'package:motorcyclecare/screens/mechanic/mech_flow.dart';
import 'package:motorcyclecare/screens/setup_required_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

import 'auth_support.dart';
import 'receipt_viewer_support.dart' show demoRecord, pumpReceipt;

/// Nothing demo is visible in the app: no demo accounts on Log in, no demo reset code, no invented prices on the
/// mechanic's Receipt Detail, no sample receipt for the owner; without the Supabase settings the app only shows
/// the setup screen. (The tests themselves still run on the in-memory test data.)
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('Log in: no "Try a demo account" and no Owner, Mechanic or Admin chips', (tester) async {
    await pumpAuth(tester, const LoginScreen(), app: AppState.seeded());
    expect(find.text('Try a demo account'), findsNothing);
    for (final chip in ['Owner', 'Mechanic', 'Admin']) {
      expect(find.text(chip), findsNothing, reason: chip);
    }
    expect(find.textContaining('demo'), findsNothing);
    expect(find.textContaining('Demo'), findsNothing);
  });

  testWidgets('Reset password, code step: no "Demo code"', (tester) async {
    await pumpAuth(tester, const ForgotPasswordScreen(email: 'rizky@mail.com'), app: AppState.seeded());
    await tapPrimary(tester, 'Send code');
    expect(find.text(ForgotPasswordScreen.sent), findsOneWidget);
    expect(find.textContaining('Demo code'), findsNothing);
    expect(find.textContaining('123456'), findsNothing);
  });

  testWidgets('mechanic Receipt Detail: no Total, no Labor, no receipt number; the record rows stay', (tester) async {
    tester.view.physicalSize = const Size(360, 780) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final app = AppState.seeded();
    await tester.runAsync(() => app.login('budi@mail.com', 'budi123'));
    final record = app.myServices.firstWhere((r) => r.receipt != null && r.byMechanic);
    await tester.pumpWidget(AppScope(
      state: app,
      child: MaterialApp(theme: buildAppTheme(), home: ReceiptDetailScreen(record: record)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Receipt Detail'), findsOneWidget);
    expect(find.text('Total'), findsNothing);
    expect(find.text('Labor'), findsNothing);
    expect(find.textContaining('Rp'), findsNothing);
    expect(find.textContaining('Receipt #'), findsNothing);
    for (final row in ['Date', 'Odometer', 'Recorded by']) {
      expect(find.text(row), findsOneWidget, reason: row);
    }
    expect(find.text('Back to History'), findsOneWidget);
  });

  testWidgets('owner receipt viewer, record without a photo: not available, no sample receipt', (tester) async {
    await pumpReceipt(tester, build: (app) => demoRecord(app, 'r2'));
    expect(find.text('This receipt photo is not available.'), findsOneWidget);
    expect(find.textContaining('Sample receipt'), findsNothing);
    expect(find.text('Total'), findsNothing);
  });

  testWidgets('SetupRequiredScreen: its title and the command line, no buttons', (tester) async {
    await tester.pumpWidget(const SetupRequiredApp());
    await tester.pump();
    expect(find.text('MotorcycleCare is not set up'), findsOneWidget);
    expect(
        find.text('This build has no database connection. Build it again with the Supabase settings:'), findsOneWidget);
    expect(find.text('flutter run --dart-define-from-file=supabase.json'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is ButtonStyleButton || w is IconButton || w is InkWell), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('lib/main.dart never builds the in-memory backend', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, isNot(contains('MockBackend')));
    expect(main, isNot(contains('mock_backend')));
    expect(main, isNot(contains('AppState.seeded')));
  });
}
