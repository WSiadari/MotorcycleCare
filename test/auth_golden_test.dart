import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/screens/auth/auth_kit.dart';
import 'package:motorcyclecare/screens/auth/forgot_password_screen.dart';
import 'package:motorcyclecare/screens/auth/login_screen.dart';
import 'package:motorcyclecare/screens/auth/register_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';

import 'auth_support.dart';

/// Log in (with the test data, Supabase-like, and with the keyboard up), Create account (both steps, owner) and Reset
/// password (three steps) at 360 x 780, opened over a first page as from the welcome screen.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final shots = <String, (Widget, Future<void> Function(WidgetTester)?, AppState Function()?)>{
    'login': (const LoginScreen(), null, null),
    'login_supabase': (const LoginScreen(), null, () => AppState(RemoteLikeBackend())),
    'login_keyboard': (
      const LoginScreen(),
      (t) async {
        await t.tap(input('Email'));
        t.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
        await t.pump();
        await settle(t, rounds: 2);
      },
      null,
    ),
    'register_1': (const RegisterScreen(), null, null),
    'register_2_owner': (const RegisterScreen(), (t) => tapPrimary(t, 'Continue'), null),
    'forgot_1': (const ForgotPasswordScreen(email: 'rizky@mail.com'), null, null),
    'forgot_2': (const ForgotPasswordScreen(email: 'rizky@mail.com'), (t) => tapPrimary(t, 'Send code'), null),
    'forgot_3': (
      const ForgotPasswordScreen(email: 'rizky@mail.com'),
      (t) async {
        await tapPrimary(t, 'Send code');
        await t.enterText(find.descendant(of: find.byType(CodeBoxes), matching: find.byType(TextField)), '123456');
        await tapPrimary(t, 'Verify');
        await t.enterText(input('New password'), 'ride-safe');
        await settle(t, rounds: 2);
      },
      null,
    ),
  };
  for (final MapEntry(key: name, value: (page, act, app)) in shots.entries) {
    testWidgets('auth_360x780_$name', (tester) async {
      await pumpAuth(tester, page, app: app?.call());
      if (act != null) await act(tester);
      await settle(tester, rounds: 2);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/auth_360x780_$name.png'));
      tester.view.resetViewInsets();
    });
  }
}
