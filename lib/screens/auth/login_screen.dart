import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../state/app_state.dart';
import '../../theme/motion.dart';
import '../../widgets/common.dart';
import '../home_router.dart';
import 'auth_kit.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';
import 'welcome/mascot.dart';

/// Log in. Also shown right after registration, and after a password reset (with that email filled in).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.prefillEmail, this.justRegistered = false, this.needsConfirmation = false});

  final String? prefillEmail;
  final bool justRegistered;
  final bool needsConfirmation;

  /// What the guide says.
  static const hello = 'Welcome back! Ready to ride?';
  static const allSet = 'All set!';
  static const failed = "Hmm, that didn't work. Try again?";

  static const passwordUpdated = 'Password updated. Log in with your new password.';

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final _email = TextEditingController(text: widget.prefillEmail ?? '');
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  final _errorKey = GlobalKey();
  final _guideKey = GlobalKey<AuthGuideState>();
  bool _hide = true;
  bool _busy = false;
  bool _passwordUpdated = false;
  late bool _justRegistered = widget.justRegistered;
  String? _error, _emailError, _passwordError;

  @override
  void initState() {
    super.initState();
    _passwordFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  (MascotMood, String) get _guide {
    if (_error != null) return (MascotMood.worried, LoginScreen.failed);
    if (_justRegistered || _passwordUpdated) return (MascotMood.happy, LoginScreen.allSet);
    return (MascotMood.greet, LoginScreen.hello);
  }

  Future<void> _submit() async {
    if (_busy) return;
    // the keyboard goes down: the visor comes up and the guide reacts to the answer
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _emailError = AppState.validateEmail(_email.text);
      _passwordError = _password.text.isEmpty ? 'Enter your password.' : null;
    });
    if (_emailError != null || _passwordError != null) return;
    setState(() => _busy = true);
    final err = await AppScope.read(context).login(_email.text, _password.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() {
        _error = err;
        // "Password updated" or "Account created" next to the error would say the opposite
        _passwordUpdated = false;
        _justRegistered = false;
      });
      _showError();
      return;
    }
    TextInput.finishAutofillContext();
    final user = AppScope.read(context).currentUser!;
    Navigator.of(context).pushAndRemoveUntil(homeRouteFor(user), (_) => false);
  }

  /// Scrolls back up to the error banner when the page was scrolled past it.
  void _showError() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final banner = _errorKey.currentContext;
      if (!mounted || banner == null) return;
      Scrollable.ensureVisible(
        banner,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.medium,
        curve: Motion.standard,
      );
    });
  }

  Future<void> _forgot() async {
    final email = await Navigator.of(context)
        .push<String>(AuthRoute(builder: (_) => ForgotPasswordScreen(email: _email.text.trim())));
    if (!mounted || email == null) return;
    setState(() {
      _email.text = email;
      _password.clear();
      _passwordUpdated = true;
      _error = null;
      _emailError = null;
      _passwordError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final failed = _error != null;
    final (mood, line) = _guide;
    final guide = AuthGuide(
      key: _guideKey,
      mood: mood,
      line: line,
      visor: _passwordFocus.hasFocus,
      lines: const [LoginScreen.hello, LoginScreen.allSet, LoginScreen.failed],
    );
    return AuthScaffold(
      hero: AuthHero(widget.justRegistered
          ? AuthHeroText.loginRegistered
          : (_passwordUpdated ? AuthHeroText.loginReset : AuthHeroText.login)),
      content: [
        guide,
        const SizedBox(height: 16),
        if (_justRegistered)
          authBanner(widget.needsConfirmation
              ? 'Account created. Open the confirmation link in your email, then log in.'
              : 'Account created. Log in to add your first motorcycle.')
        else if (_passwordUpdated)
          authBanner(LoginScreen.passwordUpdated),
        if (failed) authBanner(_error!, error: true, key: _errorKey),
        AutofillGroup(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AuthField(
              label: 'Email',
              controller: _email,
              icon: 'mail',
              hint: 'name@mail.com',
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              error: _emailError,
              onChanged: (_) {
                if (_emailError != null) setState(() => _emailError = null);
              },
              onBlur: () {
                if (_email.text.trim().isNotEmpty) setState(() => _emailError = AppState.validateEmail(_email.text));
              },
            ),
            AuthField(
              label: 'Password',
              controller: _password,
              focusNode: _passwordFocus,
              icon: 'lock',
              hint: 'Your password',
              obscure: _hide,
              gapAbove: authFieldGap,
              action: AuthFieldAction('Forgot password?', onTap: _forgot),
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              error: _passwordError,
              trailing: PasswordToggle(hidden: _hide, onTap: () => setState(() => _hide = !_hide)),
              onChanged: (_) {
                if (_passwordError != null) setState(() => _passwordError = null);
              },
              onSubmitted: (_) => _submit(),
            ),
          ]),
        ),
      ],
      primary: AppButton('Log in', height: 56, busy: _busy, onPressed: _submit),
      footer: [
        AuthSwitch('New here?', 'Create account',
            onTap: () => Navigator.of(context).pushReplacement(AuthRoute(builder: (_) => const RegisterScreen()))),
      ],
    );
  }
}
