import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/mock_backend.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/motion.dart';
import '../../widgets/common.dart';
import '../home_router.dart';
import 'auth_kit.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';
import 'welcome/mascot.dart';
import 'welcome/welcome_route.dart';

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
  static String demoLoaded(UserRole role) => 'Demo ${demoRoleName(role)} loaded. Tap Log in.';
  static String demoRoleName(UserRole role) => switch (role) {
        UserRole.owner => 'Owner',
        UserRole.mechanic => 'Mechanic',
        UserRole.admin => 'Admin',
      };

  static const passwordUpdated = 'Password updated. Log in with your new password.';

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final _email = TextEditingController(text: widget.prefillEmail ?? '');
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  final _guideKey = GlobalKey();
  bool _hide = true;
  bool _busy = false;
  bool _passwordUpdated = false;
  UserRole? _demo;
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
    final demo = _demo;
    if (demo != null) return (MascotMood.happy, LoginScreen.demoLoaded(demo));
    if (widget.justRegistered || _passwordUpdated) return (MascotMood.happy, LoginScreen.allSet);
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
        // "Password updated" next to the error would say the opposite
        _passwordUpdated = false;
      });
      _showGuide();
      return;
    }
    TextInput.finishAutofillContext();
    final user = AppScope.read(context).currentUser!;
    Navigator.of(context).pushAndRemoveUntil(homeRouteFor(user), (_) => false);
  }

  /// Scrolls back up to the guide when the page was scrolled past it, so its reaction and the error
  /// banner below the title are in view.
  void _showGuide() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final guide = _guideKey.currentContext;
      if (!mounted || guide == null) return;
      Scrollable.ensureVisible(
        guide,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.medium,
        curve: Motion.standard,
      );
    });
  }

  void _loadDemo(MockBackend backend, UserRole role) {
    final login = backend.demoLogin(role);
    setState(() {
      _email.text = login.email;
      _password.text = login.password;
      _demo = role;
      _error = null;
      _emailError = null;
      _passwordError = null;
    });
  }

  Future<void> _forgot() async {
    final email = await Navigator.of(context)
        .push<String>(WelcomeRoute(builder: (_) => ForgotPasswordScreen(email: _email.text.trim())));
    if (!mounted || email == null) return;
    setState(() {
      _email.text = email;
      _password.clear();
      _passwordUpdated = true;
      _demo = null;
      _error = null;
      _emailError = null;
      _passwordError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final failed = _error != null;
    final backend = AppScope.of(context).backend;
    final demo = backend.isDemo && backend is MockBackend && !widget.justRegistered ? backend : null;
    final (mood, line) = _guide;
    return AuthScaffold(
      guide: AuthGuide(
        key: _guideKey,
        mood: mood,
        line: line,
        visor: _passwordFocus.hasFocus,
        lines: [
          LoginScreen.hello,
          LoginScreen.allSet,
          LoginScreen.failed,
          for (final r in UserRole.values) LoginScreen.demoLoaded(r),
        ],
      ),
      content: [
        if (widget.justRegistered)
          authBanner(widget.needsConfirmation
              ? 'Account created. Open the confirmation link in your email, then log in.'
              : 'Account created. Log in to add your first motorcycle.')
        else if (_passwordUpdated)
          authBanner(LoginScreen.passwordUpdated),
        widget.justRegistered
            ? const AuthTitle('Log in to continue', 'Use the email and password you just created.')
            : const AuthTitle('Log in', 'Track service for every bike you ride.'),
        const SizedBox(height: 24),
        if (failed) authBanner(_error!, error: true),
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
            const SizedBox(height: 16),
            AuthField(
              label: 'Password',
              controller: _password,
              focusNode: _passwordFocus,
              icon: 'lock',
              hint: 'Your password',
              obscure: _hide,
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
        Align(alignment: Alignment.centerRight, child: AuthLink('Forgot password?', onTap: _forgot, edge: LinkEdge.end)),
      ],
      primary: AppButton('Log in', height: 52, busy: _busy, onPressed: _submit),
      footer: [
        if (demo != null) ...[
          const SizedBox(height: 24),
          Text('Try a demo account', style: AuthText.label.copyWith(color: AppColors.muted)),
          const SizedBox(height: 8),
          Row(children: [
            for (final r in UserRole.values) ...[
              if (r != UserRole.values.first) const SizedBox(width: 8),
              Expanded(
                child: _DemoChip(
                  LoginScreen.demoRoleName(r),
                  selected: _demo == r,
                  onTap: () => _loadDemo(demo, r),
                ),
              ),
            ],
          ]),
        ],
        AuthSwitch('New here?', 'Create account',
            onTap: () => Navigator.of(context).pushReplacement(WelcomeRoute(builder: (_) => const RegisterScreen()))),
      ],
    );
  }
}

/// A demo account chip: fills the form, never logs in by itself.
class _DemoChip extends StatelessWidget {
  const _DemoChip(this.label, {required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Fill in the demo $label account',
      excludeSemantics: true,
      child: SizedBox(
        height: 48,
        child: Material(
          color: selected ? AppColors.accentSoft : AppColors.surface,
          shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.accent : AppColors.border)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: Text(label,
                  style: AuthText.label.copyWith(
                      fontSize: 14, color: selected ? AppColors.accentStrong : AppColors.text)),
            ),
          ),
        ),
      ),
    );
  }
}
