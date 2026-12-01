import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/common.dart';
import 'auth_kit.dart';
import 'login_screen.dart';
import 'welcome/mascot.dart';
import 'welcome/welcome_route.dart';

/// Create account, in two steps on one page: how the app will be used (owner or mechanic; staff with a
/// code register as admin), then the account itself. Opens Log in once the account is created.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  /// What the guide says.
  static const pickOne = "Pick one, I'll set things up.";
  static const almostThere = 'Almost there!';

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _workshop = TextEditingController();
  final _staffCode = TextEditingController();
  final _passwordFocus = FocusNode();
  int _step = 1;

  /// The row chosen on step 1; [_admin] when the staff link was used instead.
  UserRole _picked = UserRole.owner;
  bool _admin = false;
  bool _hide = true;
  bool _busy = false;

  /// The server refused the account (email taken, staff code not valid, ...): the guide is worried.
  bool _rejected = false;
  String? _nameError, _emailError, _passwordError, _extraError, _error;

  UserRole get _role => _admin ? UserRole.admin : _picked;

  @override
  void initState() {
    super.initState();
    _passwordFocus.addListener(() => setState(() {}));
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _workshop, _staffCode]) {
      c.dispose();
    }
    _passwordFocus.dispose();
    super.dispose();
  }

  void _toAccount({bool admin = false}) {
    setState(() {
      _admin = admin;
      _step = 2;
      _extraError = null;
      _error = null;
      _rejected = false;
    });
  }

  /// Back to step 1; everything typed stays.
  void _toRole() {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = 1;
      _admin = false;
      _error = null;
      _rejected = false;
    });
  }

  String? _checkPassword(String s) => s.length < PasswordMeter.minLength ? 'Use at least 8 characters.' : null;

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _rejected = false;
      _nameError = _name.text.trim().length < 3 ? 'Enter your full name.' : null;
      _emailError = AppState.validateEmail(_email.text);
      _passwordError = _checkPassword(_password.text);
      _extraError = switch (_role) {
        UserRole.mechanic when _workshop.text.trim().isEmpty => 'Enter the workshop where you work.',
        UserRole.admin when _staffCode.text.trim().isEmpty => 'Enter the staff code from the head admin.',
        _ => null,
      };
    });
    if ([_nameError, _emailError, _passwordError, _extraError].any((e) => e != null)) return;
    setState(() => _busy = true);
    final (err, needsConfirmation) = await AppScope.read(context).register(
      fullName: _name.text,
      email: _email.text,
      password: _password.text,
      role: _role,
      workshopName: _role == UserRole.mechanic ? _workshop.text : null,
      staffCode: _role == UserRole.admin ? _staffCode.text : null,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() {
        _rejected = true;
        if (err.contains('already exists') || err.contains('already registered')) {
          _emailError = 'This email is already registered. Log in or use another email.';
        } else if (err.contains('Staff code') || err.contains('workshop')) {
          _extraError = err;
        } else {
          _error = err;
        }
      });
      return;
    }
    TextInput.finishAutofillContext();
    Navigator.of(context).pushReplacement(WelcomeRoute(
      builder: (_) => LoginScreen(
        prefillEmail: _email.text.trim(),
        justRegistered: true,
        needsConfirmation: needsConfirmation,
      ),
    ));
  }

  List<Widget> _roleStep() => [
        const AuthStep('Step 1 of 2'),
        const AuthTitle('How will you use MotorcycleCare?', null),
        const SizedBox(height: 24),
        _RoleRow(
          icon: 'bike',
          title: 'Motorcycle owner',
          sentence: 'Track service for my bikes',
          selected: !_admin && _picked == UserRole.owner,
          onTap: () => setState(() => _picked = UserRole.owner),
        ),
        const SizedBox(height: 12),
        _RoleRow(
          icon: 'wrench',
          title: 'Mechanic',
          sentence: 'Record services at my workshop',
          selected: !_admin && _picked == UserRole.mechanic,
          onTap: () => setState(() => _picked = UserRole.mechanic),
        ),
        const SizedBox(height: 8),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Staff with a code?', style: AuthText.body),
          AuthLink('Register as admin', onTap: () => _toAccount(admin: true)),
        ]),
      ];

  List<Widget> _accountStep() {
    final role = _role;
    return [
      const AuthStep('Step 2 of 2'),
      AuthTitle(
        role == UserRole.admin ? 'Create your admin account' : 'Create your account',
        switch (role) {
          UserRole.owner => 'Signing up as a motorcycle owner.',
          UserRole.mechanic => 'Signing up as a mechanic.',
          UserRole.admin => 'Signing up as an admin, with a staff code.',
        },
      ),
      const SizedBox(height: 24),
      if (_error != null) authBanner(_error!, error: true),
      AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AuthField(
            label: 'Full name',
            controller: _name,
            icon: 'user',
            hint: 'e.g. Rizky Yudha',
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            error: _nameError,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
            onBlur: () {
              final n = _name.text.trim();
              if (n.isNotEmpty && n.length < 3) setState(() => _nameError = 'Enter your full name.');
            },
          ),
          const SizedBox(height: 16),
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
          if (role == UserRole.mechanic) ...[
            const SizedBox(height: 16),
            AuthField(
              label: 'Workshop name',
              controller: _workshop,
              icon: 'wrench',
              hint: 'e.g. Maju Jaya Motor',
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              error: _extraError,
              helper: const AuthHelper('Owners see this name on the services you record.'),
              onChanged: (_) {
                if (_extraError != null) setState(() => _extraError = null);
              },
            ),
          ],
          if (role == UserRole.admin) ...[
            const SizedBox(height: 16),
            AuthField(
              label: 'Staff code',
              controller: _staffCode,
              icon: 'shield',
              hint: 'e.g. ADM-2026',
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.next,
              error: _extraError,
              helper: const AuthHelper('Admin accounts need a staff code from the head admin.'),
              onChanged: (_) {
                if (_extraError != null) setState(() => _extraError = null);
              },
            ),
          ],
          const SizedBox(height: 16),
          AuthField(
            label: 'Password',
            controller: _password,
            focusNode: _passwordFocus,
            icon: 'lock',
            hint: 'Create a password',
            obscure: _hide,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            error: _passwordError,
            helper: PasswordMeter(length: _password.text.length),
            trailing: PasswordToggle(hidden: _hide, onTap: () => setState(() => _hide = !_hide)),
            onChanged: (_) {
              if (_passwordError != null) setState(() => _passwordError = null);
            },
            onSubmitted: (_) => _submit(),
          ),
        ]),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final (MascotMood mood, String line) = _step == 1
        ? (MascotMood.thinking, RegisterScreen.pickOne)
        : _rejected
            ? (MascotMood.worried, LoginScreen.failed)
            : (MascotMood.greet, RegisterScreen.almostThere);
    return PopScope(
      canPop: _step == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _toRole();
      },
      child: AuthScaffold(
        onBack: _step == 2 ? _toRole : null,
        guide: AuthGuide(
          mood: mood,
          line: line,
          visor: _passwordFocus.hasFocus,
          lines: const [RegisterScreen.pickOne, RegisterScreen.almostThere, LoginScreen.failed],
        ),
        content: [
          AuthSteps(
            step: _step,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _step == 1 ? _roleStep() : _accountStep(),
            ),
          ),
        ],
        primary: _step == 1
            ? AppButton('Continue', height: 52, onPressed: () => _toAccount())
            : AppButton('Create account', height: 52, busy: _busy, onPressed: _submit),
        footer: [
          AuthSwitch('Already have an account?', 'Log in',
              onTap: () =>
                  Navigator.of(context).pushReplacement(WelcomeRoute(builder: (_) => const LoginScreen()))),
        ],
      ),
    );
  }
}

/// A role on step 1: a bordered row (not a floating card) with an icon, a title and one sentence, and a
/// radio ring on the right; 2 dp accent border when chosen. At least 56 dp tall.
class _RoleRow extends StatelessWidget {
  const _RoleRow({
    required this.icon,
    required this.title,
    required this.sentence,
    required this.selected,
    required this.onTap,
  });

  final String icon;
  final String title;
  final String sentence;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: '$title. $sentence',
      excludeSemantics: true,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? AppColors.accent : AppColors.border, width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(children: [
                AppIcon(icon, size: 24, color: AppColors.accentStrong),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(title, style: AuthText.label.copyWith(fontSize: 15, height: 20 / 15)),
                    const SizedBox(height: 2),
                    Text(sentence, style: AuthText.body.copyWith(fontSize: 13, height: 18 / 13)),
                  ]),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: selected ? AppColors.accent : AppColors.borderStrong, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: selected
                      ? Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                        )
                      : null,
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
