import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/backend.dart';
import '../../data/mock_backend.dart';
import '../../state/app_state.dart';
import '../../widgets/common.dart';
import 'auth_kit.dart';
import 'login_screen.dart';
import 'welcome/mascot.dart';

/// Reset password with a 6-digit code, in three steps on one page: the email, the code from the email,
/// the new password. Pops with the email once the password is changed; Log in fills it in and says so.
/// Nothing here tells whether an email has an account.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});

  /// What Log in had in its email field.
  final String email;

  static const sent = "If an account exists for this email, we've sent a 6-digit code.";
  static const resendAfter = 60;

  /// What the guide says.
  static const reset = "No problem. Let's get you back in.";
  static const checkEmail = 'Check your email for a 6-digit code.';
  static const newOne = "Pick one you'll remember.";

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  final _codeFocus = FocusNode();
  int _step = 1;
  bool _busy = false;
  bool _hide = true;

  /// The code was accepted: on Supabase the account is signed in for the change until it is made.
  bool _verified = false;
  bool _done = false;

  /// The last request failed (wrong code, refused password): the guide is worried.
  bool _rejected = false;
  String? _emailError, _codeError, _passwordError, _error;
  int _resendLeft = 0;
  Timer? _resendTimer;
  AppState? _app;

  @override
  void initState() {
    super.initState();
    _passwordFocus.addListener(() => setState(() {}));
    _password.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app = AppScope.read(context);
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _endReset();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  /// Leaving after the code but before the new password ends that sign-in.
  void _endReset() {
    if (_verified && !_done) {
      _verified = false;
      _app?.logout();
    }
  }

  void _startCountdown() {
    _resendTimer?.cancel();
    _resendLeft = ForgotPasswordScreen.resendAfter;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _resendLeft--);
      if (_resendLeft <= 0) t.cancel();
    });
  }

  Future<void> _send() async {
    if (_busy) return;
    final invalid = AppState.validateEmail(_email.text);
    setState(() {
      _emailError = invalid;
      _error = null;
      _rejected = false;
    });
    if (invalid != null) return;
    setState(() => _busy = true);
    final err = await AppScope.read(context).requestPasswordReset(_email.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (err != null) {
        _error = err;
        _rejected = true;
        return;
      }
      _step = 2;
      _code.clear();
      _codeError = null;
      _startCountdown();
    });
    _focusNext(_codeFocus);
  }

  /// The next step's field takes the focus (the keyboard stays up).
  void _focusNext(FocusNode node) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) node.requestFocus();
    });
  }

  Future<void> _resend() async {
    if (_busy || _resendLeft > 0) return;
    setState(() => _busy = true);
    final err = await AppScope.read(context).requestPasswordReset(_email.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _code.clear();
      _codeError = err;
      _rejected = err != null;
      if (err == null) _startCountdown();
    });
  }

  Future<void> _verify() async {
    if (_busy) return;
    if (_code.text.length != 6) {
      setState(() => _codeError = 'Enter the 6-digit code from the email.');
      return;
    }
    setState(() {
      _busy = true;
      _codeError = null;
      _rejected = false;
    });
    final err = await AppScope.read(context).verifyResetCode(_email.text, _code.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (err != null) {
        _codeError = err;
        _rejected = true;
        return;
      }
      _verified = true;
      _resendTimer?.cancel();
      _step = 3;
    });
    if (_step == 3) _focusNext(_passwordFocus);
  }

  Future<void> _update() async {
    if (_busy) return;
    // the keyboard goes down: the visor comes up and the guide reacts to the answer
    FocusScope.of(context).unfocus();
    if (_password.text.length < PasswordMeter.minLength) {
      setState(() => _passwordError = 'Use at least 8 characters.');
      return;
    }
    setState(() {
      _busy = true;
      _passwordError = null;
      _rejected = false;
    });
    final err = await AppScope.read(context).updatePassword(_password.text);
    if (!mounted) return;
    if (err == null) {
      _done = true;
      _verified = false;
      TextInput.finishAutofillContext();
      Navigator.of(context).pop(_email.text.trim());
      return;
    }
    setState(() {
      _busy = false;
      _rejected = true;
      if (err == resetSessionError) {
        // the code ran out: start again from the email
        _verified = false;
        _step = 1;
        _error = err;
      } else {
        _passwordError = err;
      }
    });
  }

  /// Back goes one step at a time; from the new password it goes to the email (the code is used up).
  void _back() {
    FocusScope.of(context).unfocus();
    setState(() {
      if (_step == 3) _endReset();
      _step = 1;
      _rejected = false;
      _codeError = null;
      _passwordError = null;
    });
  }

  (MascotMood, String) get _guide {
    if (_rejected) return (MascotMood.worried, LoginScreen.failed);
    return switch (_step) {
      1 => (MascotMood.thinking, ForgotPasswordScreen.reset),
      2 => (MascotMood.happy, ForgotPasswordScreen.checkEmail),
      _ => (MascotMood.greet, ForgotPasswordScreen.newOne),
    };
  }

  List<Widget> _emailStep() => [
        const AuthStep('Step 1 of 3'),
        const AuthTitle('Reset your password', "Enter the email you log in with. We'll send you a 6-digit code."),
        const SizedBox(height: 24),
        if (_error != null) authBanner(_error!, error: true),
        AuthField(
          label: 'Email',
          controller: _email,
          icon: 'mail',
          hint: 'name@mail.com',
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.email],
          error: _emailError,
          onChanged: (_) {
            if (_emailError != null) setState(() => _emailError = null);
          },
          onBlur: () {
            if (_email.text.trim().isNotEmpty) setState(() => _emailError = AppState.validateEmail(_email.text));
          },
          onSubmitted: (_) => _send(),
        ),
      ];

  List<Widget> _codeStep(bool demo) {
    final left = _resendLeft;
    return [
      const AuthStep('Step 2 of 3'),
      const AuthTitle('Enter the code', ForgotPasswordScreen.sent),
      const SizedBox(height: 8),
      Row(children: [
        Flexible(
          child: Text(_email.text.trim(),
              style: AuthText.label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        AuthLink('Change', onTap: _back),
      ]),
      const SizedBox(height: 16),
      ExcludeSemantics(child: Text('Code', style: AuthText.label)),
      const SizedBox(height: 8),
      CodeBoxes(
        controller: _code,
        focusNode: _codeFocus,
        hasError: _codeError != null,
        onChanged: (_) {
          if (_codeError != null) setState(() => _codeError = null);
        },
        onSubmitted: (_) => _verify(),
      ),
      if (_codeError != null) AuthError(_codeError!),
      if (demo) const DemoCodeHint(MockBackend.resetCode),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: left > 0
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text('Resend code in ${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
                    style: AuthText.body.copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()])),
              )
            : AuthLink('Resend code', onTap: _busy ? null : _resend, edge: LinkEdge.start),
      ),
    ];
  }

  List<Widget> _passwordStep() => [
        const AuthStep('Step 3 of 3'),
        const AuthTitle('Set a new password', "You'll use it the next time you log in."),
        const SizedBox(height: 24),
        AutofillGroup(
          child: AuthField(
            label: 'New password',
            controller: _password,
            focusNode: _passwordFocus,
            icon: 'lock',
            hint: 'Choose a new password',
            obscure: _hide,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            error: _passwordError,
            helper: PasswordMeter(length: _password.text.length),
            trailing: PasswordToggle(hidden: _hide, onTap: () => setState(() => _hide = !_hide)),
            onChanged: (_) {
              if (_passwordError != null) setState(() => _passwordError = null);
            },
            onSubmitted: (_) => _update(),
          ),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final demo = AppScope.of(context).backend.isDemo;
    final (mood, line) = _guide;
    return PopScope(
      canPop: _step == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AuthScaffold(
        onBack: _step == 1 ? null : _back,
        guide: AuthGuide(
          mood: mood,
          line: line,
          visor: _passwordFocus.hasFocus,
          lines: const [
            ForgotPasswordScreen.reset,
            ForgotPasswordScreen.checkEmail,
            ForgotPasswordScreen.newOne,
            LoginScreen.failed,
          ],
        ),
        content: [
          AuthSteps(
            step: _step,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: switch (_step) {
                1 => _emailStep(),
                2 => _codeStep(demo),
                _ => _passwordStep(),
              },
            ),
          ),
        ],
        primary: switch (_step) {
          1 => AppButton('Send code', height: 52, busy: _busy, onPressed: _send),
          2 => AppButton('Verify', height: 52, busy: _busy, onPressed: _verify),
          _ => AppButton('Update password', height: 52, busy: _busy, onPressed: _update),
        },
        footer: [
          if (_step == 1)
            AuthSwitch('Remembered it?', 'Log in', onTap: () => Navigator.of(context).maybePop()),
        ],
      ),
    );
  }
}
