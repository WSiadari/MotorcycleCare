import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/screens/auth/auth_kit.dart';
import 'package:motorcyclecare/screens/auth/forgot_password_screen.dart';
import 'package:motorcyclecare/screens/auth/login_screen.dart';
import 'package:motorcyclecare/screens/auth/register_screen.dart';

import 'auth_support.dart';

/// Log in, Create account (both steps, owner) and Reset password (three steps) at 360 x 780, opened over
/// a first page as from the welcome screen.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final shots = <String, (Widget, Future<void> Function(WidgetTester)?)>{
    'login': (const LoginScreen(), null),
    'register_1': (const RegisterScreen(), null),
    'register_2_owner': (const RegisterScreen(), (t) => tapPrimary(t, 'Continue')),
    'forgot_1': (const ForgotPasswordScreen(email: 'rizky@mail.com'), null),
    'forgot_2': (const ForgotPasswordScreen(email: 'rizky@mail.com'), (t) => tapPrimary(t, 'Send code')),
    'forgot_3': (
      const ForgotPasswordScreen(email: 'rizky@mail.com'),
      (t) async {
        await tapPrimary(t, 'Send code');
        await t.enterText(find.descendant(of: find.byType(CodeBoxes), matching: find.byType(TextField)), '123456');
        await tapPrimary(t, 'Verify');
        await t.enterText(input('New password'), 'ride-safe');
        await settle(t, rounds: 2);
      }
    ),
  };
  for (final MapEntry(key: name, value: (page, act)) in shots.entries) {
    testWidgets('auth_360x780_$name', (tester) async {
      await pumpAuth(tester, page);
      if (act != null) await act(tester);
      await settle(tester, rounds: 2);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/auth_360x780_$name.png'));
    });
  }
}
