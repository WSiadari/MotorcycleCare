import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/data/backend.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/auth/auth_kit.dart';
import 'package:motorcyclecare/screens/auth/forgot_password_screen.dart';
import 'package:motorcyclecare/screens/auth/login_screen.dart';
import 'package:motorcyclecare/screens/auth/register_screen.dart';
import 'package:motorcyclecare/screens/auth/welcome/guide_hero.dart';
import 'package:motorcyclecare/screens/auth/welcome/mascot.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/widgets/app_icon.dart';
import 'package:motorcyclecare/widgets/common.dart';

import 'auth_support.dart';

/// Walks Reset password to its third step for [email] (the demo code).
Future<void> toNewPassword(WidgetTester tester, {String email = 'rizky@mail.com'}) async {
  await tester.enterText(input('Email'), email);
  await tapPrimary(tester, 'Send code');
  await tester.enterText(find.descendant(of: find.byType(CodeBoxes), matching: find.byType(TextField)), '123456');
  await tapPrimary(tester, 'Verify');
}

List<String> boxDigits(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: find.byType(CodeBoxes), matching: find.byType(Text)))
    .map((t) => t.data ?? '')
    .toList();

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Log in', () {
    testWidgets('checks the fields on submit and when leaving the email field', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      await tapPrimary(tester, 'Log in');
      expect(fieldError(tester, 'Email'), 'Enter your email.');
      expect(fieldError(tester, 'Password'), 'Enter your password.');
      expect(find.text('Enter your email.'), findsOneWidget); // words, not colour alone

      await tester.enterText(input('Email'), 'rizky@');
      await scrollsDone(tester); // the field scrolls into view first (taps wait for the scroll)
      await tester.tap(input('Password'));
      await tester.pump();
      expect(fieldError(tester, 'Email'), 'Enter a valid email, e.g. name@email.com.');
    });

    testWidgets('a wrong password: the message, the fields, a worried guide', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      await tester.enterText(input('Email'), 'rizky@mail.com');
      await tester.enterText(input('Password'), 'wrong');
      await tapPrimary(tester, 'Log in');
      expect(find.text('Email or password is incorrect. Please try again.'), findsOneWidget);
      // the banner says it; the fields keep what was typed, without a second message
      expect(fieldError(tester, 'Email'), isNull);
      expect(fieldError(tester, 'Password'), isNull);
      expect(tester.widget<TextField>(input('Password')).controller!.text, 'wrong');
      expect(guideFigure(tester).mood, MascotMood.worried);
      expect(guideState(tester).shownLine, LoginScreen.failed);
    });

    testWidgets('a failed log in scrolls back up to the error', (tester) async {
      await pumpAuth(tester, const LoginScreen(), size: const Size(360, 640));
      await tester.enterText(input('Email'), 'rizky@mail.com');
      await tester.enterText(input('Password'), 'wrong');
      await settle(tester, rounds: 2);
      final page = find.descendant(of: find.byType(AuthScaffold), matching: find.byType(Scrollable)).first;
      final scroll = tester.state<ScrollableState>(page).position;
      await tester.ensureVisible(find.text('Create account'));
      await tester.pump();
      expect(scroll.pixels, greaterThan(0));
      await tapPrimary(tester, 'Log in');
      final view = tester.getRect(page);
      final banner = tester.getRect(find.text('Email or password is incorrect. Please try again.'));
      expect(banner.top, greaterThanOrEqualTo(view.top - 0.5));
      expect(banner.bottom, lessThanOrEqualTo(view.bottom));
      expect(guideFigure(tester).mood, MascotMood.worried);
    });

    testWidgets('Forgot password? sits on the Password label row, on the margin; its target is 48 dp', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      final words = tester.getRect(find.text('Forgot password?'));
      final label = tester.getRect(find.descendant(of: field('Password'), matching: find.text('Password')));
      expect(words.center.dy, moreOrLessEquals(label.center.dy, epsilon: 1));
      expect(words.right, moreOrLessEquals(tester.getRect(field('Password')).right, epsilon: 0.5));
      final input = tester.getRect(find.descendant(of: field('Password'), matching: find.byType(TextField)));
      expect(words.bottom, lessThan(input.top), reason: 'above the input, not on a row of its own below it');
      final target = tester.getSize(find.ancestor(of: find.text('Forgot password?'), matching: find.byType(InkWell)));
      expect(target.height, greaterThanOrEqualTo(48));
      expect(target.width, greaterThanOrEqualTo(48));
      await tester.tap(find.text('Forgot password?'));
      await settle(tester);
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    });

    testWidgets('each role lands on its home', (tester) async {
      for (final (email, password) in [
        ('rizky@mail.com', 'rizky123'),
        ('budi@mail.com', 'budi123'),
        ('dina@mail.com', 'dina123')
      ]) {
        final app = await pumpAuth(tester, const LoginScreen());
        await tester.enterText(input('Email'), email);
        await tester.enterText(input('Password'), password);
        await tester.testTextInput.receiveAction(TextInputAction.done); // Done submits
        await tester.pump();
        await settle(tester);
        expect(app.currentUser?.email, email);
        expect(find.byType(LoginScreen), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a demo segment fills the form, says so, and does not log in', (tester) async {
      final app = await pumpAuth(tester, const LoginScreen());
      expect(find.text('Try a demo account'), findsOneWidget);
      await tester.tap(find.text('Mechanic'));
      await tester.pump();
      await settle(tester, rounds: 2);
      expect(tester.widget<TextField>(input('Email')).controller!.text, 'budi@mail.com');
      expect(tester.widget<TextField>(input('Password')).controller!.text, 'budi123');
      expect(app.currentUser, isNull);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Mechanic demo loaded.'), findsOneWidget);
      expect(find.textContaining('Demo accounts ·'), findsNothing); // the old long note is gone
    });

    testWidgets('the demo panel: guide 64 dp, its status follows the segment, one segment checked', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAuth(tester, const LoginScreen());
      final panelGuide = tester.widget<AuthGuide>(find.byType(AuthGuide));
      expect(panelGuide.size, 64);
      expect(panelGuide.balloon, isFalse);
      expect(find.text(LoginScreen.pickRole), findsOneWidget);
      expect(guideFigure(tester).mood, MascotMood.greet);
      expect(find.byType(AuthSegments<UserRole>), findsOneWidget);
      expect(tester.getSize(find.byType(AuthSegments<UserRole>)).height, AuthSegments.height);
      for (final (role, line) in [
        ('Owner', 'Owner demo loaded.'),
        ('Admin', 'Admin demo loaded.'),
        ('Mechanic', 'Mechanic demo loaded.'),
      ]) {
        await tester.tap(find.text(role));
        await tester.pump();
        await settle(tester, rounds: 2);
        expect(find.text(line), findsOneWidget, reason: role);
        expect(guideFigure(tester).mood, MascotMood.happy);
        final checked = tester.getSemantics(find.bySemanticsLabel('Fill in the demo $role account'));
        expect(checked.flagsCollection.isSelected, Tristate.isTrue);
        // the check mark is in the chosen segment only
        expect(
            find.descendant(of: find.byType(AuthSegments<UserRole>), matching: find.byType(AppIcon)), findsOneWidget);
      }
      handle.dispose();
    });

    testWidgets('no demo panel with Supabase: the guide is a small row above the form', (tester) async {
      await pumpAuth(tester, const LoginScreen(), app: AppState(RemoteLikeBackend()));
      expect(find.text('Try a demo account'), findsNothing);
      expect(find.text('Owner'), findsNothing);
      final row = tester.widget<AuthGuide>(find.byType(AuthGuide));
      expect(row.balloon, isTrue);
      expect(row.size, AuthGuide.mascotWidth);
      expect(guideState(tester).shownLine, LoginScreen.hello);
      expect(tester.getRect(find.byType(AuthGuide)).bottom, lessThan(tester.getRect(field('Email')).top));
    });

    testWidgets('after Create account: email filled in and the banner (also with email confirmation)', (tester) async {
      await pumpAuth(
          tester, const LoginScreen(prefillEmail: 'ana@mail.com', justRegistered: true, needsConfirmation: true));
      expect(find.text('Account created. Open the confirmation link in your email, then log in.'), findsOneWidget);
      expect(tester.widget<TextField>(input('Email')).controller!.text, 'ana@mail.com');
      expect(guideState(tester).shownLine, LoginScreen.allSet);
      expect(guideFigure(tester).mood, MascotMood.happy);
    });

    testWidgets('New here? Create account opens Create account', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      await tester.ensureVisible(find.text('Create account'));
      await tester.pump();
      await tester.tap(find.text('Create account'));
      await settle(tester);
      expect(find.byType(RegisterScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    });
  });

  group('Create account', () {
    testWidgets('step 1 to step 2 and back: nothing typed is lost', (tester) async {
      await pumpAuth(tester, const RegisterScreen());
      expect(find.text('Step 1 of 2'), findsOneWidget);
      expect(find.text('How will you use MotorcycleCare?'), findsOneWidget);
      expect(guideFigure(tester).mood, MascotMood.thinking);
      await tapPrimary(tester, 'Continue');
      expect(find.text('Step 2 of 2'), findsOneWidget);
      expect(find.text('Create your account'), findsOneWidget);
      expect(guideState(tester).shownLine, 'Signing up as a motorcycle owner.');
      expect(guideFigure(tester).mood, MascotMood.happy);
      expect(find.text('Confirm password'), findsNothing);

      await tester.enterText(input('Full name'), 'Ana Putri');
      await tester.enterText(input('Email'), 'ana@mail.com');
      // the system back goes to step 1, not off the page
      await tester.binding.handlePopRoute();
      await settle(tester, rounds: 2);
      expect(find.text('Step 1 of 2'), findsOneWidget);
      expect(find.byType(RegisterScreen), findsOneWidget);
      await tapPrimary(tester, 'Continue');
      expect(tester.widget<TextField>(input('Full name')).controller!.text, 'Ana Putri');
      expect(tester.widget<TextField>(input('Email')).controller!.text, 'ana@mail.com');
      // and the back arrow too
      await tester.tap(find.bySemanticsLabel('Back'));
      await settle(tester, rounds: 2);
      expect(find.text('Step 1 of 2'), findsOneWidget);
    });

    testWidgets('mechanic adds the workshop; the staff link goes straight to an admin account', (tester) async {
      await pumpAuth(tester, const RegisterScreen());
      await tester.tap(find.text('Mechanic'));
      await tester.pump();
      await tapPrimary(tester, 'Continue');
      expect(field('Workshop name'), findsOneWidget);
      expect(field('Staff code'), findsNothing);
      expect(find.text('Owners see this name on the services you record.'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Back'));
      await settle(tester, rounds: 2);
      await tester.tap(find.text('Register as admin'));
      await settle(tester, rounds: 2);
      expect(find.text('Create your account'), findsOneWidget);
      expect(guideState(tester).shownLine, 'Signing up as an admin.');
      expect(field('Staff code'), findsOneWidget);
      expect(field('Workshop name'), findsNothing);
    });

    testWidgets('the steps: Choose your role, then Create your account; the full name hint has no "e.g."',
        (tester) async {
      await pumpAuth(tester, const RegisterScreen());
      expect(find.text('Choose your role'), findsOneWidget);
      expect(find.text('How will you use MotorcycleCare?'), findsOneWidget);
      expect(guideState(tester).shownLine, RegisterScreen.pickOne);
      await tester.tap(find.text('Mechanic'));
      await tapPrimary(tester, 'Continue');
      expect(guideState(tester).shownLine, 'Signing up as a mechanic.');
      final hint = tester.widget<TextField>(input('Full name')).decoration!.hintText;
      expect(hint, 'Rizky Yudha');
      expect(hint, isNot(contains('e.g.')));
    });

    testWidgets('the password meter counts up to 8, the only rule', (tester) async {
      await pumpAuth(tester, const RegisterScreen());
      await tapPrimary(tester, 'Continue');
      expect(find.text('At least 8 characters.'), findsOneWidget);
      await tester.enterText(input('Password'), 'abcdefg');
      await tester.pump();
      expect(find.text('Almost there: 1 more character'), findsOneWidget);
      expect(PasswordMeter.filled(7), 2);
      await tester.enterText(input('Password'), 'abcde');
      await tester.pump();
      expect(find.text('Almost there: 3 more characters'), findsOneWidget);
      await tester.enterText(input('Password'), 'abcdefgh');
      await tester.pump();
      expect(find.text('Looks good'), findsOneWidget);
      expect(PasswordMeter.filled(8), 3);
    });

    testWidgets('errors stay on their fields: email taken, staff code refused', (tester) async {
      await pumpAuth(tester, const RegisterScreen());
      await tapPrimary(tester, 'Continue');
      await tapPrimary(tester, 'Create account');
      expect(fieldError(tester, 'Full name'), 'Enter your full name.');
      expect(fieldError(tester, 'Password'), 'Use at least 8 characters.');

      await tester.enterText(input('Full name'), 'Rizky Lain');
      await tester.enterText(input('Email'), 'rizky@mail.com');
      await tester.enterText(input('Password'), 'rizky12345');
      await tapPrimary(tester, 'Create account');
      expect(fieldError(tester, 'Email'), 'This email is already registered. Log in or use another email.');
      expect(guideFigure(tester).mood, MascotMood.worried);

      await tester.tap(find.bySemanticsLabel('Back'));
      await settle(tester, rounds: 2);
      await tester.tap(find.text('Register as admin'));
      await settle(tester, rounds: 2);
      await tester.enterText(input('Email'), 'rina@mail.com');
      await tester.enterText(input('Staff code'), 'NOPE');
      await tapPrimary(tester, 'Create account');
      expect(fieldError(tester, 'Staff code'), 'Staff code is not valid. Ask the head admin for your code.');
    });

    testWidgets('created: Log in with the email and the banner', (tester) async {
      final app = await pumpAuth(tester, const RegisterScreen());
      await tester.tap(find.text('Mechanic'));
      await tapPrimary(tester, 'Continue');
      await tester.enterText(input('Full name'), 'Joko Susilo');
      await tester.enterText(input('Email'), 'joko@mail.com');
      await tester.enterText(input('Workshop name'), 'Joko Motor');
      await tester.enterText(input('Password'), 'joko12345');
      await tapPrimary(tester, 'Create account');
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Account created. Log in to add your first motorcycle.'), findsOneWidget);
      expect(tester.widget<TextField>(input('Email')).controller!.text, 'joko@mail.com');
      expect(await app.login('joko@mail.com', 'joko12345'), isNull);
      expect(app.currentUser, isA<Mechanic>());
    });
  });

  group('Reset password (demo)', () {
    testWidgets('the email is filled in from Log in; the answer never tells if it has an account', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      await tester.enterText(input('Email'), 'nobody@mail.com');
      await tester.tap(find.text('Forgot password?'));
      await settle(tester);
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      expect(tester.widget<TextField>(input('Email')).controller!.text, 'nobody@mail.com');
      await tapPrimary(tester, 'Send code');
      expect(find.text(ForgotPasswordScreen.sent), findsOneWidget);
      expect(guideState(tester).shownLine, ForgotPasswordScreen.checkEmail);
      expect(find.text('Demo code: 123456'), findsOneWidget);
      // the code is refused for an email without an account
      await tester.enterText(find.descendant(of: find.byType(CodeBoxes), matching: find.byType(TextField)), '123456');
      await tapPrimary(tester, 'Verify');
      expect(find.text(resetCodeError), findsOneWidget);
      expect(guideFigure(tester).mood, MascotMood.worried);
    });

    testWidgets('a wrong code, then 123456, a new password: Log in says so; only the new password works',
        (tester) async {
      final app = await pumpAuth(tester, const LoginScreen());
      await tester.enterText(input('Email'), 'rizky@mail.com');
      await tester.tap(find.text('Forgot password?'));
      await settle(tester);
      await tapPrimary(tester, 'Send code');
      final code = find.descendant(of: find.byType(CodeBoxes), matching: find.byType(TextField));
      await tester.enterText(code, '654321');
      await tapPrimary(tester, 'Verify');
      expect(find.text(resetCodeError), findsOneWidget);
      expect(guideState(tester).shownLine, LoginScreen.failed);

      await tester.enterText(code, '123456');
      await tapPrimary(tester, 'Verify');
      expect(find.text('Set a new password'), findsOneWidget);
      await tester.enterText(input('New password'), 'short');
      await tapPrimary(tester, 'Update password');
      expect(fieldError(tester, 'New password'), 'Use at least 8 characters.');
      await tester.enterText(input('New password'), 'rizky-new-2026');
      await tapPrimary(tester, 'Update password');

      expect(find.byType(ForgotPasswordScreen), findsNothing);
      expect(find.text(LoginScreen.passwordUpdated), findsOneWidget);
      expect(tester.widget<TextField>(input('Email')).controller!.text, 'rizky@mail.com');
      expect(tester.widget<TextField>(input('Password')).controller!.text, isEmpty);
      expect(guideState(tester).shownLine, LoginScreen.allSet);
      // the old password is refused; "Password updated" goes, so it never sits next to the error
      await tester.enterText(input('Password'), 'rizky123');
      await tapPrimary(tester, 'Log in');
      expect(find.text('Email or password is incorrect. Please try again.'), findsOneWidget);
      expect(find.text(LoginScreen.passwordUpdated), findsNothing);
      expect(app.currentUser, isNull); // signed out: log in again
      expect(await app.login('rizky@mail.com', 'rizky123'), isNotNull);
      expect(await app.login('rizky@mail.com', 'rizky-new-2026'), isNull);
    });

    testWidgets('after a wrong code the field keeps the focus (and the keyboard) for another try', (tester) async {
      await pumpAuth(tester, const ForgotPasswordScreen(email: 'rizky@mail.com'));
      await tapPrimary(tester, 'Send code');
      final code = find.descendant(of: find.byType(CodeBoxes), matching: find.byType(TextField));
      await tester.enterText(code, '111111');
      final focus = tester.widget<TextField>(code).focusNode!;
      expect(focus.hasFocus, isTrue);
      await tester.tap(find.text('Verify').last); // a finger
      await tester.pump();
      await settle(tester, rounds: 2);
      expect(find.text(resetCodeError), findsOneWidget);
      expect(focus.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('Resend code waits 60 seconds', (tester) async {
      await pumpAuth(tester, const ForgotPasswordScreen(email: 'rizky@mail.com'));
      await tapPrimary(tester, 'Send code');
      expect(find.text('Resend code in 1:00'), findsOneWidget);
      expect(find.text('Resend code'), findsNothing);
      // 0.8 s have gone by in tapPrimary
      await tester.pump(const Duration(milliseconds: 58200));
      expect(find.text('Resend code in 0:01'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Resend code'), findsOneWidget);
      await tester.tap(find.text('Resend code'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Resend code in 1:00'), findsOneWidget);
    });

    testWidgets('a pasted or autofilled code fills all six boxes', (tester) async {
      await pumpAuth(tester, const ForgotPasswordScreen(email: 'rizky@mail.com'));
      await tapPrimary(tester, 'Send code');
      final code = find.descendant(of: find.byType(CodeBoxes), matching: find.byType(TextField));
      expect(tester.widget<TextField>(code).autofillHints, contains(AutofillHints.oneTimeCode));
      // the keyboard's autofill delivers the code at once
      await tester.enterText(code, '12 34-56');
      await tester.pump();
      expect(boxDigits(tester), ['1', '2', '3', '4', '5', '6']);
      // paste from the clipboard
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') return {'text': 'Your code: 654 321'};
        if (call.method == 'Clipboard.hasStrings') return {'value': true};
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await tester.enterText(code, '');
      await tester.tap(code);
      await tester.pump();
      await tester
          .state<EditableTextState>(find.descendant(of: code, matching: find.byType(EditableText)))
          .pasteText(SelectionChangedCause.toolbar);
      await tester.pump();
      expect(boxDigits(tester), ['6', '5', '4', '3', '2', '1']);
    });

    testWidgets('no demo code with Supabase', (tester) async {
      await pumpAuth(tester, const ForgotPasswordScreen(email: 'rizky@mail.com'), app: AppState(RemoteLikeBackend()));
      await tapPrimary(tester, 'Send code');
      expect(find.text(ForgotPasswordScreen.sent), findsOneWidget);
      expect(find.textContaining('Demo code'), findsNothing);
    });

    testWidgets('back from the new password ends the reset and returns to the email', (tester) async {
      await pumpAuth(tester, const ForgotPasswordScreen());
      await toNewPassword(tester);
      expect(find.text('Set a new password'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Back'));
      await settle(tester, rounds: 2);
      expect(find.text('Reset your password'), findsOneWidget);
      // the code was used up: a new password needs a new code
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Guide', () {
    testWidgets('the visor comes down while a password field has the focus, and goes up after', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      expect(guideFigure(tester).visor, 0);
      await tester.tap(input('Password'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(guideFigure(tester).visor, inExclusiveRange(0, 1)); // 220 ms on its way
      await settle(tester, rounds: 2);
      expect(guideFigure(tester).visor, 1);
      expect(guideState(tester).shownLine, AuthGuide.visorLine);
      expect(find.text(AuthGuide.visorLine), findsOneWidget); // the demo panel's status line says it
      await tester.tap(input('Email'));
      await settle(tester, rounds: 2);
      expect(guideFigure(tester).visor, 0);
      expect(guideState(tester).shownLine, LoginScreen.pickRole);
    });

    testWidgets('the visor on Create account and on the new password too', (tester) async {
      await pumpAuth(tester, const RegisterScreen());
      await tapPrimary(tester, 'Continue');
      await tester.tap(input('Password'));
      await settle(tester, rounds: 2);
      expect(guideFigure(tester).visor, 1);
      await tester.pumpWidget(const SizedBox());

      await pumpAuth(tester, const ForgotPasswordScreen());
      await toNewPassword(tester);
      await settle(tester, rounds: 2);
      expect(guideFigure(tester).visor, 1); // the new password field has the focus
    });

    testWidgets('one Hero tag for the welcome screen and the auth pages', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      final hero = tester.widget<Hero>(find.descendant(of: find.byType(AuthGuide), matching: find.byType(Hero)));
      expect(hero.tag, GuideHero.tag);
      expect(
          tester.widget<HeroMode>(find.descendant(of: find.byType(AuthGuide), matching: find.byType(HeroMode))).enabled,
          isTrue);
    });

    testWidgets('reduced motion: no flight, no slide; the visor fades in', (tester) async {
      await pumpAuth(tester, const LoginScreen(), reducedMotion: true);
      expect(
          tester.widget<HeroMode>(find.descendant(of: find.byType(AuthGuide), matching: find.byType(HeroMode))).enabled,
          isFalse);
      await tester.tap(input('Password'));
      await settle(tester, rounds: 2);
      expect(guideFigure(tester).visorFade, isTrue);
      expect(guideFigure(tester).visor, 1);
      // the page change is a crossfade: no offset
      await tester.tap(find.text('Forgot password?'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      final moves = tester
          .widgetList<Transform>(find.ancestor(of: find.byType(ForgotPasswordScreen), matching: find.byType(Transform)))
          .where((t) => t.transform.getTranslation().y.abs() > 0.01);
      expect(moves, isEmpty);
    });

    testWidgets('the guide is decorative for screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAuth(tester, const LoginScreen());
      expect(find.bySemanticsLabel(LoginScreen.hello), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Visor|Ready to ride')), findsNothing);
      expect(tester.getSemantics(input('Email')).label, contains('Email'));
      // each control is announced once, with its role; icons inside fields are not separate images
      final back = tester.getSemantics(find.bySemanticsLabel('Back'));
      expect(back.tooltip, isEmpty);
      expect(back.flagsCollection.isButton, isTrue);
      expect(tester.getSemantics(find.bySemanticsLabel('Show password')).tooltip, isEmpty);
      expect(tester.getSemantics(find.text('Log in').last).flagsCollection.isButton, isTrue);
      final images = <SemanticsNode>[];
      void walk(SemanticsNode n) {
        if (n.flagsCollection.isImage && n.label.isEmpty) images.add(n);
        n.visitChildren((c) {
          walk(c);
          return true;
        });
      }

      var root = tester.getSemantics(find.byType(LoginScreen));
      while (root.parent != null) {
        root = root.parent!;
      }
      walk(root);
      expect(images, isEmpty, reason: 'unlabelled images');
      handle.dispose();
    });
  });

  group('Hero band', () {
    testWidgets('it folds while the keyboard is up and opens again', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      final hero = find.byType(AuthHero);
      expect(tester.getSize(hero).height, AuthHero.fullHeight);
      expect(find.text(AuthHeroText.login.subtitle!), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(tester.state<AuthHeroState>(hero).foldValue, inExclusiveRange(0, 1)); // 220 ms on its way
      await settle(tester, rounds: 2);
      expect(tester.state<AuthHeroState>(hero).foldValue, 1);
      expect(tester.getSize(hero).height, AuthHero.foldedHeight);
      expect(find.text(AuthHeroText.login.subtitle!), findsNothing);
      expect(bike, findsNothing, reason: 'the bike has slid away and faded');
      tester.view.resetViewInsets();
      await tester.pump();
      await settle(tester, rounds: 2);
      expect(tester.getSize(hero).height, AuthHero.fullHeight);
      expect(bike, findsOneWidget);
    });

    testWidgets('the bike and the disc stay still from page to page and step to step', (tester) async {
      await pumpAuth(tester, const LoginScreen());
      final rest = tester.getRect(bike);
      expect(tester.widget<Hero>(find.ancestor(of: bike, matching: find.byType(Hero))).tag, AuthHero.heroTag);

      Future<void> stillThrough(Future<void> Function() go, String what) async {
        await go();
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 40));
          expect(bike, findsOneWidget, reason: '$what, frame $i');
          expect(tester.getRect(bike), rest, reason: '$what, frame $i');
        }
        await settle(tester, rounds: 2);
        expect(tester.getRect(bike), rest, reason: what);
      }

      await tester.ensureVisible(find.text('Create account'));
      await tester.pump();
      expect(tester.getRect(bike), rest, reason: 'scrolling the form does not move the band');
      await stillThrough(() => tester.tap(find.text('Create account')), 'Log in to Create account');
      expect(find.byType(RegisterScreen), findsOneWidget);
      await stillThrough(() async {
        await tester.ensureVisible(find.text('Continue').last);
        await tester.pump();
        await tester.tap(find.text('Continue').last);
      }, 'step 1 to step 2');
      expect(find.text('Create your account'), findsOneWidget);
      await stillThrough(() async {
        await tester.ensureVisible(find.text('Log in').last);
        await tester.pump();
        await tester.tap(find.text('Log in').last);
      }, 'Create account to Log in');
      expect(find.byType(LoginScreen), findsOneWidget);
      await tester.enterText(input('Email'), 'rizky@mail.com');
      await settle(tester, rounds: 2);
      await stillThrough(() => tester.tap(find.text('Forgot password?')), 'Log in to Reset password');
      await stillThrough(() => tapPrimary(tester, 'Send code'), 'step 1 to step 2 of the reset');
      await stillThrough(() => tester.binding.handlePopRoute(), 'back to step 1');
      await stillThrough(() => tester.binding.handlePopRoute(), 'back to Log in');
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('the entrance plays only when coming from the welcome screen', (tester) async {
      await pumpAuth(tester, const LoginScreen(), settled: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final arriving = tester.getRect(bike);
      await settle(tester);
      final rest = tester.getRect(bike);
      expect(arriving.left, greaterThan(rest.left + 2), reason: 'the bike slides in from the right');
      expect(AuthEntrance.of(tester.element(find.byType(AuthHero))), isNotNull);

      // between auth pages: no entrance, the words and the form simply crossfade
      await tester.ensureVisible(find.text('Create account'));
      await tester.pump();
      await tester.tap(find.text('Create account'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final next = find.descendant(of: find.byType(RegisterScreen), matching: find.byType(AuthHero));
      expect(AuthEntrance.of(tester.element(next)), isNull);
      expect(find.byWidgetPredicate((w) => w is AuthReveal), findsWidgets); // the blocks are there, not staged
      final reveals =
          tester.widgetList<Opacity>(find.descendant(of: find.byType(RegisterScreen), matching: find.byType(Opacity)));
      expect(reveals.where((o) => o.opacity < 1 && o.opacity > 0), isEmpty, reason: 'no staggered fade on the page');
      await settle(tester);
    });

    testWidgets('reduced motion: the entrance only fades, nothing moves', (tester) async {
      await pumpAuth(tester, const LoginScreen(), reducedMotion: true, settled: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final arriving = tester.getRect(bike);
      await settle(tester);
      expect(tester.getRect(bike), arriving);
    });

    testWidgets('the title is a heading; the bike and the disc are decoration', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAuth(tester, const LoginScreen());
      expect(tester.getSemantics(find.text('Welcome back.')).flagsCollection.isHeader, isTrue);
      expect(find.ancestor(of: bike, matching: find.byType(ExcludeSemantics)), findsWidgets);
      handle.dispose();
    });
  });

  group('Layout', () {
    Future<void> eachPage(WidgetTester tester, Size size, double scale, void Function(String page) check) async {
      final pages = <String, (Widget, Future<void> Function()?)>{
        'login': (const LoginScreen(), null),
        'register 1': (const RegisterScreen(), null),
        'register 2 mechanic': (
          const RegisterScreen(),
          () async {
            await tester.tap(find.text('Mechanic'));
            await tapPrimary(tester, 'Continue');
          }
        ),
        'register 2 admin': (
          const RegisterScreen(),
          () async {
            await tester.tap(find.text('Register as admin'));
            await settle(tester, rounds: 2);
          }
        ),
        'forgot 1': (const ForgotPasswordScreen(), null),
        'forgot 2': (
          const ForgotPasswordScreen(email: 'rizky@mail.com'),
          () => tapPrimary(tester, 'Send code'),
        ),
        'forgot 3': (const ForgotPasswordScreen(), () => toNewPassword(tester)),
      };
      for (final MapEntry(key: name, value: (page, act)) in pages.entries) {
        await pumpAuth(tester, page, size: size, textScale: scale);
        if (act != null) await act();
        expect(tester.takeException(), isNull, reason: '$name at $size x$scale');
        check(name);
        await tester.pumpWidget(const SizedBox());
      }
    }

    for (final size in authScreens) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets(
            'no overflow at ${size.width.toInt()}x${size.height.toInt()} x$scale; fields 56 dp, targets 48 dp; '
            'the words never on the bike, the bike in one place', (tester) async {
          Rect? bikeAt;
          await eachPage(tester, size, scale, (name) {
            for (final e in find.byType(AuthField).evaluate()) {
              final f = find.descendant(of: find.byWidget(e.widget), matching: find.byType(TextField));
              expect(tester.getSize(f).height, scale == 1 ? 56 : greaterThanOrEqualTo(56), reason: name);
            }
            if (bike.evaluate().isNotEmpty) {
              final b = tester.getRect(bike);
              expect(b.left, greaterThanOrEqualTo(size.width * 0.5 - 0.5),
                  reason: '$name: the bike stays right of the middle');
              for (final t in find.descendant(of: find.byType(AuthHero), matching: find.byType(Text)).evaluate()) {
                final r = tester.getRect(find.byWidget(t.widget));
                expect(r.right, lessThanOrEqualTo(b.left + 0.5),
                    reason: '$name: "${(t.widget as Text).data}" on the bike');
              }
              expect(b, bikeAt ?? b, reason: '$name: the bike sits where it sat on the page before');
              bikeAt = b;
            } else {
              expect(scale, greaterThan(1), reason: '$name: the bike only goes with large text');
            }
            for (final b in find.byType(AuthLink).evaluate()) {
              final s = tester.getSize(find.byWidget(b.widget));
              expect(s.height, greaterThanOrEqualTo(48), reason: '$name link');
            }
            // the guide's balloon stays on screen
            final balloon = find.descendant(
                of: find.byType(AuthGuide),
                matching: find
                    .byWidgetPredicate((w) => w is CustomPaint && w.painter != null && w.painter is! MascotPainter));
            for (final r in balloon.evaluate().map((e) => tester.getRect(find.byWidget(e.widget)))) {
              expect(r.right, lessThanOrEqualTo(size.width - authSide + 0.5), reason: '$name balloon');
            }
          });
        });
      }
    }

    for (final size in authScreens) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets(
            'keyboard up at ${size.width.toInt()}x${size.height.toInt()} x$scale: the main button stays in view',
            (tester) async {
          final code = find.descendant(of: find.byType(CodeBoxes), matching: find.byType(TextField));
          for (final (page, label, target, act) in <(Widget, String, Finder, Future<void> Function()?)>[
            (const LoginScreen(), 'Log in', input('Email'), null),
            (const RegisterScreen(), 'Create account', input('Full name'), () => tapPrimary(tester, 'Continue')),
            (const ForgotPasswordScreen(), 'Send code', input('Email'), null),
            (
              const ForgotPasswordScreen(email: 'rizky@mail.com'),
              'Verify',
              code,
              () => tapPrimary(tester, 'Send code'),
            ),
          ]) {
            await pumpAuth(tester, page, size: size, textScale: scale);
            if (act != null) await act();
            await tester.tap(target);
            final keyboard = size.height * 0.42;
            tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
            await tester.pump();
            await settle(tester, rounds: 2);
            expect(tester.state<AuthHeroState>(find.byType(AuthHero)).foldValue, 1, reason: 'the band folds');
            final button = find.widgetWithText(AppButton, label).last;
            final r = tester.getRect(button);
            expect(r.bottom, lessThanOrEqualTo(size.height - keyboard + 0.5), reason: '$label above the keyboard');
            expect(r.top, greaterThan(0), reason: label);
            final f = tester.getRect(target);
            expect(f.bottom, lessThanOrEqualTo(r.top), reason: 'the field in use is not under the button');
            expect(f.top, greaterThanOrEqualTo(24), reason: 'the field in use is in view');
            expect(tester.takeException(), isNull);
            tester.view.resetViewInsets();
            await tester.pumpWidget(const SizedBox());
          }
        });
      }
    }
  });
}
