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

/// Log in. Also shown right after registration, and after a password reset (with that email filled in).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.prefillEmail, this.justRegistered = false, this.needsConfirmation = false});

  final String? prefillEmail;
  final bool justRegistered;
  final bool needsConfirmation;

  /// What the guide says (the mascot row, or the demo panel's status line).
  static const hello = 'Welcome back! Ready to ride?';
  static const pickRole = 'Pick a role to fill in the form.';
  static const allSet = 'All set!';
  static const failed = "Hmm, that didn't work. Try again?";
  static String demoLoaded(UserRole role) => '${demoRoleName(role)} demo loaded.';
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
  final _errorKey = GlobalKey();
  final _guideKey = GlobalKey<AuthGuideState>();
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

  (MascotMood, String) _guide(bool panel) {
    if (_error != null) return (MascotMood.worried, LoginScreen.failed);
    final demo = _demo;
    if (demo != null) return (MascotMood.happy, LoginScreen.demoLoaded(demo));
    if (widget.justRegistered || _passwordUpdated) return (MascotMood.happy, LoginScreen.allSet);
    return (MascotMood.greet, panel ? LoginScreen.pickRole : LoginScreen.hello);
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
        .push<String>(AuthRoute(builder: (_) => ForgotPasswordScreen(email: _email.text.trim())));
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
    final (mood, line) = _guide(demo != null);
    final visor = _passwordFocus.hasFocus;
    final guide = AuthGuide(
      key: _guideKey,
      mood: mood,
      line: line,
      visor: visor,
      size: demo != null ? 64 : AuthGuide.mascotWidth,
      balloon: demo == null,
      lines: [
        LoginScreen.hello,
        LoginScreen.allSet,
        LoginScreen.failed,
        for (final r in UserRole.values) LoginScreen.demoLoaded(r),
      ],
    );
    return AuthScaffold(
      hero: AuthHero(widget.justRegistered
          ? AuthHeroText.loginRegistered
          : (_passwordUpdated ? AuthHeroText.loginReset : AuthHeroText.login)),
      content: [
        if (demo == null) ...[guide, const SizedBox(height: 16)],
        if (widget.justRegistered)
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
        if (demo != null) ...[
          const SizedBox(height: 24),
          _DemoPanel(
            guide: guide,
            selected: _demo,
            onPick: (r) => _loadDemo(demo, r),
          ),
        ],
        AuthSwitch('New here?', 'Create account',
            onTap: () => Navigator.of(context).pushReplacement(AuthRoute(builder: (_) => const RegisterScreen()))),
      ],
    );
  }
}

/// Demo accounts (demo data only): the guide (64 dp) with "Try a demo account" and a status line, then one
/// segment per role. A segment fills the form; it never logs in by itself.
class _DemoPanel extends StatelessWidget {
  const _DemoPanel({required this.guide, required this.selected, required this.onPick});

  final AuthGuide guide;

  GlobalKey<AuthGuideState> get _key => guide.key! as GlobalKey<AuthGuideState>;
  final UserRole? selected;
  final ValueChanged<UserRole> onPick;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: AppColors.accentSoft, borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            guide,
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Try a demo account', style: AuthText.panelTitle),
                const SizedBox(height: 2),
                _GuideWords(guideKey: _key, fallback: guide.line),
              ]),
            ),
          ]),
          const SizedBox(height: 16),
          AuthSegments<UserRole>(
            values: UserRole.values,
            label: LoginScreen.demoRoleName,
            semanticLabel: (r) => 'Fill in the demo ${LoginScreen.demoRoleName(r)} account',
            selected: selected,
            onTap: onPick,
          ),
        ]),
      ),
    );
  }
}

/// The words of a balloon-less [AuthGuide], as a status line that fades like its balloon would.
class _GuideWords extends StatefulWidget {
  const _GuideWords({required this.guideKey, required this.fallback});

  final GlobalKey<AuthGuideState> guideKey;

  /// What to show before the guide is built.
  final String fallback;

  @override
  State<_GuideWords> createState() => _GuideWordsState();
}

class _GuideWordsState extends State<_GuideWords> {
  AuthGuideState? _guide;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _attach());
  }

  @override
  void didUpdateWidget(_GuideWords oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _attach());
  }

  void _attach() {
    final g = widget.guideKey.currentState;
    if (!mounted || g == _guide) return;
    _guide?.speech.removeListener(_changed);
    _guide = g;
    _guide?.speech.addListener(_changed);
    setState(() {});
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _guide?.speech.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = _guide?.mounted == true ? _guide : null;
    return Semantics(
      liveRegion: true,
      child: Opacity(
        opacity: g?.balloonValue ?? 1,
        child: Text(g?.shownLine ?? widget.fallback, style: AuthText.panelStatus),
      ),
    );
  }
}
