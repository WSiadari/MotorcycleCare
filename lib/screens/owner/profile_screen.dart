import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/common.dart' show SquareButton;
import 'dashboard_theme.dart';
import 'sheets.dart';

// Owner profile: the dark band (photo, name, email, role), Personal information, Maintenance reminders and Log
// out, in the family of the dashboard, My motorcycles and Components. The reference
// (.review/reference/profile_mockup.html) is drawn 360 dp wide; sizes follow the width ([DashType], with
// [DashType.listReferenceWidth]).

/// The photo picker. Tests replace it: the test environment has no camera or gallery.
@visibleForTesting
Future<XFile?> Function(ImageSource source) profilePhotoPicker = _pickWithImagePicker;

Future<XFile?> _pickWithImagePicker(ImageSource source) =>
    ImagePicker().pickImage(source: source, imageQuality: 85, maxWidth: 800, maxHeight: 800);

/// What the profile photo sheet returns.
enum _PhotoAction { camera, gallery, remove }

/// Owner profile and settings: the photo, name, phone, reminder notifications and log out.
class OwnerProfileScreen extends StatefulWidget {
  const OwnerProfileScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
        builder: (_) => const OwnerProfileScreen(),
        settings: const RouteSettings(name: '/profile'),
      );

  @override
  State<OwnerProfileScreen> createState() => _OwnerProfileScreenState();
}

class _OwnerProfileScreenState extends State<OwnerProfileScreen> {
  late final MotorcycleOwner _me = AppScope.read(context).currentUser! as MotorcycleOwner;
  late final _name = TextEditingController(text: _me.fullName);
  late final _phone = TextEditingController(text: _me.phone ?? '');
  bool _busy = false, _switching = false, _uploading = false;
  String? _error, _nameError;

  /// The avatarPath the cached [_photoUrl] belongs to, and that url (null while it loads or when there is none).
  String? _photoPath, _photoUrl;
  bool _photoLoaded = false;

  /// Space under the status bar where the page fades out as it scrolls.
  static const _statusFade = 8.0;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _error = null;
      _nameError = _name.text.trim().length < 3 ? 'Enter your full name.' : null;
    });
    if (_nameError != null) return;
    setState(() => _busy = true);
    final err = await AppScope.read(context).updateMyProfile(fullName: _name.text, phone: _phone.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
    if (err == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved.')));
    }
  }

  /// The switch is saved right away (motorcycle_owners.notification_enabled).
  Future<void> _setReminders(bool on) async {
    final app = AppScope.read(context);
    final me = app.currentUser!;
    setState(() => _switching = true);
    final err = await app.updateMyProfile(fullName: me.fullName, phone: me.phone, notificationEnabled: on);
    if (!mounted) return;
    setState(() {
      _switching = false;
      _error = err;
    });
  }

  /// Loads the url of the photo stored now (a signed https link, or the local path in the demo) into [_photoUrl].
  Future<void> _refreshPhoto() async {
    final app = AppScope.read(context);
    final path = app.currentUser?.avatarPath;
    final url = await app.myPhotoUrl();
    if (!mounted) return;
    setState(() {
      _photoLoaded = true;
      _photoPath = path;
      _photoUrl = url;
    });
  }

  Future<void> _openPhotoSheet(MotorcycleOwner me) async {
    if (_uploading) return;
    final t = DashType.of(context, reference: DashType.listReferenceWidth);
    final action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: DashColors.page,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _PhotoSheet(t: t, hasPhoto: me.avatarPath != null),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _PhotoAction.camera:
        await _pickPhoto(ImageSource.camera);
      case _PhotoAction.gallery:
        await _pickPhoto(ImageSource.gallery);
      case _PhotoAction.remove:
        await _removePhoto();
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final app = AppScope.read(context);
    XFile? file;
    try {
      file = await profilePhotoPicker(source);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not open the camera or gallery. Check the app permission.');
      return;
    }
    if (file == null) return; // the user cancelled
    final size = await file.length();
    final invalid = ServiceReceipt.validateFile(fileName: file.name, sizeBytes: size);
    if (!mounted) return;
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _error = null;
      _uploading = true;
    });
    final err = await app.updateMyPhoto(localPath: file.path, fileName: file.name);
    if (!mounted) return;
    setState(() => _uploading = false);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    await _refreshPhoto();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Photo updated.')));
  }

  Future<void> _removePhoto() async {
    final app = AppScope.read(context);
    setState(() {
      _error = null;
      _uploading = true;
    });
    final err = await app.removeMyPhoto();
    if (!mounted) return;
    setState(() => _uploading = false);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    await _refreshPhoto();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Photo removed.')));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final me = app.currentUser;
    if (me is! MotorcycleOwner) return const Scaffold(body: SizedBox.shrink()); // signed out
    final motos = app.myMotorcycles.length;
    final t = DashType.of(context, reference: DashType.listReferenceWidth);
    final insets = MediaQuery.paddingOf(context);
    final side = t.gap(dashPageSide);
    // the photo's url is (re)loaded when the stored path changes (null while loading or when it fails)
    if (!_photoLoaded || _photoPath != me.avatarPath) {
      _photoLoaded = true;
      _photoPath = me.avatarPath;
      _photoUrl = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshPhoto();
      });
    }

    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Band(t: t, me: me, motos: motos, photoUrl: _photoUrl, uploading: _uploading, onTap: () => _openPhotoSheet(me)),
      if (_error != null) _ErrorNote(t: t, text: _error!),
      Padding(
        padding: EdgeInsets.fromLTRB(side, t.gap(16), side, t.gap(24) + insets.bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _personalCard(t, me),
          SizedBox(height: t.gap(dashGap)),
          _remindersCard(t, me),
          SizedBox(height: t.gap(dashGap)),
          _logOutCard(t),
        ]),
      ),
    ]);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // light status bar icons over the dark band, as on the dashboard
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: DashColors.page,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: DashColors.page,
        body: Column(children: [
          // the status bar keeps the band's colour while the page scrolls under it
          SizedBox(height: insets.top, width: double.infinity, child: const ColoredBox(color: DashColors.hero)),
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              SingleChildScrollView(child: content),
              // the page fades out under the status bar instead of being cut at its edge
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: _statusFade,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [DashColors.hero, Color(0x001D1E1C)],
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _personalCard(DashType t, MotorcycleOwner me) => _Card(
      t: t,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Personal information', style: t.style(15, FontWeight.w700, DashColors.ink)),
          ),
          SizedBox(height: t.gap(14)),
          _Label(t: t, text: 'Full name'),
          SizedBox(height: t.gap(6)),
          _ProfileField(
            t: t,
            inputKey: const ValueKey('profile-name'),
            controller: _name,
            icon: 'user',
            error: _nameError,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() => _nameError = null),
          ),
          if (_nameError != null) ...[
            SizedBox(height: t.gap(6)),
            Text(_nameError!,
                key: const ValueKey('profile-name-error'), style: t.style(13, FontWeight.w500, DashColors.overdue)),
          ],
          SizedBox(height: t.gap(14)),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: 'Phone', style: t.style(13, FontWeight.w400, DashColors.secondary)),
              TextSpan(text: '  (optional)', style: t.style(13, FontWeight.w400, DashColors.fieldHint)),
            ]),
          ),
          SizedBox(height: t.gap(6)),
          _ProfileField(
            t: t,
            inputKey: const ValueKey('profile-phone'),
            controller: _phone,
            icon: 'phone',
            hint: '+62 812-3456-7890',
            keyboardType: TextInputType.phone,
          ),
          SizedBox(height: t.gap(10)),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: EdgeInsets.only(top: t.gap(2)),
              child: AppIcon('lock', color: DashColors.secondary, size: t.gap(14)),
            ),
            SizedBox(width: t.gap(6)),
            Expanded(
              child: Text('Email can only be changed by the admin.',
                  style: t.style(13, FontWeight.w400, DashColors.secondary, height: 1.4)),
            ),
          ]),
          SizedBox(height: t.gap(16)),
          SizedBox(
            height: t.gap(48),
            child: FilledButton(
              key: const ValueKey('profile-save'),
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: DashColors.accent,
                foregroundColor: DashColors.onHero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.gap(8))),
                elevation: 0,
              ),
              child: _busy
                  ? SizedBox(
                      width: t.gap(20),
                      height: t.gap(20),
                      child: const CircularProgressIndicator(strokeWidth: 2, color: DashColors.onHero),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Save changes', maxLines: 1, style: t.style(16, FontWeight.w600, DashColors.onHero)),
                    ),
            ),
          ),
        ],
      ));

  Widget _remindersCard(DashType t, MotorcycleOwner me) => _Card(
      t: t,
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Maintenance reminders', style: t.style(15, FontWeight.w600, DashColors.ink)),
            SizedBox(height: t.gap(2)),
            Text('Phone alerts when a part is due. Reminders always stay under the bell.',
                style: t.style(13, FontWeight.w400, DashColors.secondary, height: 1.4)),
          ]),
        ),
        SizedBox(width: t.gap(12)),
        Semantics(
          label: 'Maintenance reminders',
          child: Switch(
            key: const ValueKey('profile-switch'),
            value: me.notificationEnabled,
            onChanged: _switching ? null : _setReminders,
            activeTrackColor: DashColors.accent,
            activeThumbColor: Colors.white,
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: DashColors.switchTrackOff,
            trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
          ),
        ),
      ]));

  Widget _logOutCard(DashType t) => _Card(
        t: t,
        padded: false,
        child: Semantics(
          button: true,
          label: 'Log out',
          excludeSemantics: true,
          child: InkWell(
            key: const ValueKey('profile-logout'),
            onTap: () => showLogOut(context),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: t.gap(52)),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: t.gap(16)),
                child: Row(children: [
                  AppIcon('logout', color: DashColors.overdue, size: t.gap(18)),
                  SizedBox(width: t.gap(12)),
                  Text('Log out', style: t.style(15, FontWeight.w600, DashColors.overdue)),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// The dark band: back, the photo, the name, the email and the role line.
class _Band extends StatelessWidget {
  const _Band({
    required this.t,
    required this.me,
    required this.motos,
    required this.photoUrl,
    required this.uploading,
    required this.onTap,
  });

  final DashType t;
  final MotorcycleOwner me;
  final int motos;
  final String? photoUrl;
  final bool uploading;
  final VoidCallback onTap;

  /// Space between the status bar and the back ring (the reference's status bar is taller than a phone's).
  static const top = 16.0;

  @override
  Widget build(BuildContext context) {
    final ring = t.gap(42);
    // the button takes 48 dp: beyond its ring on each side
    final slop = math.max(0.0, (48 - ring) / 2);
    final line = '${UserRole.owner.label} · $motos motorcycle${motos == 1 ? '' : 's'}'
        '${me.createdAt == null ? '' : ' · since ${fmtMonthYear(me.createdAt!)}'}';
    return ColoredBox(
      color: DashColors.hero,
      child: Padding(
        padding: EdgeInsets.fromLTRB(dashHeroSide, t.gap(top) - slop, dashHeroSide, t.gap(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Transform.translate(
              offset: Offset(-slop, 0),
              child: _RingButton(
                key: const ValueKey('profile-back'),
                icon: 'chevL',
                label: 'Back',
                size: ring,
                iconSize: t.gap(18),
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
          ]),
          SizedBox(height: math.max(0.0, t.gap(4) - slop)),
          Center(child: _Avatar(t: t, me: me, photoUrl: photoUrl, uploading: uploading, onTap: onTap)),
          SizedBox(height: t.gap(14)),
          Text(me.fullName,
              textAlign: TextAlign.center, style: t.style(24, FontWeight.w800, DashColors.onHero, spacing: -0.3)),
          SizedBox(height: t.gap(2)),
          Text(me.email, textAlign: TextAlign.center, style: t.style(14, FontWeight.w400, DashColors.onHero72)),
          SizedBox(height: t.gap(6)),
          Text(line,
              key: const ValueKey('profile-role-line'),
              textAlign: TextAlign.center,
              style: t.style(13, FontWeight.w400, DashColors.onHero60)),
        ]),
      ),
    );
  }
}

/// A 42 dp ring with a white icon, taking the taps 48 dp wide.
class _RingButton extends StatelessWidget {
  const _RingButton({
    super.key,
    required this.icon,
    required this.label,
    required this.size,
    required this.iconSize,
    required this.onTap,
  });

  final String icon, label;
  final double size, iconSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final box = math.max(48.0, size);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: box / 2,
          highlightColor: Colors.white10,
          splashColor: Colors.white24,
          child: SizedBox(
            width: box,
            height: box,
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: DashColors.onHeroRing)),
                alignment: Alignment.center,
                child: AppIcon(icon, color: DashColors.onHero, size: iconSize),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The 96 dp photo with its orange camera badge: the picker for the profile photo.
class _Avatar extends StatelessWidget {
  const _Avatar(
      {required this.t, required this.me, required this.photoUrl, required this.uploading, required this.onTap});

  final DashType t;
  final MotorcycleOwner me;
  final String? photoUrl;
  final bool uploading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = me.avatarPath != null;
    final initialsText = initials(me.fullName);
    final photo = photoUrl == null
        ? _initials(initialsText)
        : photoUrl!.startsWith('http')
            ? Image.network(
                photoUrl!,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                errorBuilder: (_, __, ___) => _initials(initialsText),
                loadingBuilder: (context, child, progress) => progress == null ? child : _initials(initialsText),
              )
            : Image.file(
                File(photoUrl!),
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                errorBuilder: (_, __, ___) => _initials(initialsText),
                frameBuilder: (context, child, frame, sync) => sync || frame != null ? child : _initials(initialsText),
              );
    return Semantics(
      button: true,
      label: hasPhoto ? 'Change profile photo' : 'Add profile photo',
      excludeSemantics: true,
      child: GestureDetector(
        key: const ValueKey('profile-avatar'),
        onTap: uploading ? null : onTap,
        behavior: HitTestBehavior.opaque,
        child: Stack(clipBehavior: Clip.none, children: [
          Container(
            width: t.gap(96),
            height: t.gap(96),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: DashColors.avatarEmpty,
              boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: 0.9), spreadRadius: 2)],
            ),
            child: ClipOval(child: photo),
          ),
          if (uploading)
            Positioned.fill(
              child: Center(
                child: SizedBox(
                  width: t.gap(32),
                  height: t.gap(32),
                  child: const CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
                ),
              ),
            )
          else
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: t.gap(32),
                height: t.gap(32),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: DashColors.accent,
                  border: Border.all(color: DashColors.hero, width: 2),
                ),
                alignment: Alignment.center,
                child: AppIcon('camera', color: DashColors.onHero, size: t.gap(16)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _initials(String text) => ColoredBox(
        color: DashColors.avatarEmpty,
        child: Center(child: Text(text, style: t.style(30, FontWeight.w700, DashColors.onHero))),
      );
}

/// The error under the band: a white card with the message in the overdue colour.
class _ErrorNote extends StatelessWidget {
  const _ErrorNote({required this.t, required this.text});

  final DashType t;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(t.gap(dashPageSide), t.gap(14), t.gap(dashPageSide), 0),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: t.gap(14), vertical: t.gap(12)),
          decoration: BoxDecoration(
            color: DashColors.card,
            border: Border.all(color: DashColors.cardBorder),
            borderRadius: BorderRadius.circular(t.gap(12)),
          ),
          child:
              Text(text, key: const ValueKey('profile-error'), style: t.style(13, FontWeight.w500, DashColors.overdue)),
        ),
      );
}

/// A white card: radius 16, a 1 dp border and 16 dp inside (17 from the edge with the border, as in the reference).
class _Card extends StatelessWidget {
  const _Card({required this.t, required this.child, this.padded = true});

  final DashType t;
  final Widget child;
  final bool padded;

  @override
  Widget build(BuildContext context) => Material(
        color: DashColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.gap(dashCardRadius)),
          side: const BorderSide(color: DashColors.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: padded ? Padding(padding: EdgeInsets.all(t.gap(16)), child: child) : child,
        ),
      );
}

/// A field's label above it.
class _Label extends StatelessWidget {
  const _Label({required this.t, required this.text});

  final DashType t;
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: t.style(13, FontWeight.w400, DashColors.secondary));
}

/// A form field of the card: 48 dp, radius 12, an icon inside, bordered by its state (focus / error).
class _ProfileField extends StatefulWidget {
  const _ProfileField({
    required this.t,
    required this.inputKey,
    required this.controller,
    required this.icon,
    this.hint,
    this.error,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.onChanged,
  });

  final DashType t;
  final Key inputKey;
  final TextEditingController controller;
  final String icon;
  final String? hint, error;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onChanged;

  @override
  State<_ProfileField> createState() => _ProfileFieldState();
}

class _ProfileFieldState extends State<_ProfileField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final lineHeight = t.size(16) * DashType.normal;
    final vertical = math.max(t.gap(6), (t.gap(48) - lineHeight) / 2);
    final side = widget.error != null
        ? const BorderSide(color: DashColors.overdue, width: 1.5)
        : _focus.hasFocus
            ? const BorderSide(color: DashColors.accent, width: 1.5)
            : const BorderSide(color: DashColors.chipBorder);
    return GestureDetector(
      onTap: () => _focus.requestFocus(),
      child: Container(
        constraints: BoxConstraints(minHeight: t.gap(48)),
        padding: EdgeInsets.symmetric(horizontal: t.gap(14), vertical: vertical),
        decoration: BoxDecoration(
          color: DashColors.card,
          border: Border.fromBorderSide(side),
          borderRadius: BorderRadius.circular(t.gap(12)),
        ),
        child: Row(children: [
          AppIcon(widget.icon, color: DashColors.secondary, size: t.gap(18)),
          SizedBox(width: t.gap(10)),
          Expanded(
            child: TextField(
              key: widget.inputKey,
              controller: widget.controller,
              focusNode: _focus,
              style: t.style(16, FontWeight.w400, DashColors.ink),
              keyboardType: widget.keyboardType,
              textCapitalization: widget.textCapitalization,
              onChanged: widget.onChanged,
              decoration: InputDecoration.collapsed(
                hintText: widget.hint,
                hintStyle: t.style(16, FontWeight.w400, DashColors.fieldHint),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The bottom sheet that chooses what to do with the profile photo: take one, pick one, or remove it.
class _PhotoSheet extends StatelessWidget {
  const _PhotoSheet({required this.t, required this.hasPhoto});

  final DashType t;
  final bool hasPhoto;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(t.gap(14), t.gap(20), t.gap(14), t.gap(24)),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('Profile photo', style: t.style(20, FontWeight.w700, DashColors.ink))),
              SquareButton('x', tooltip: 'Close', onTap: () => Navigator.of(context).pop()),
            ]),
            SizedBox(height: t.gap(12)),
            Material(
              color: DashColors.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(t.gap(16)),
                side: const BorderSide(color: DashColors.cardBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                _PhotoRow(
                  t: t,
                  icon: 'camera',
                  label: 'Take photo',
                  onTap: () => Navigator.of(context).pop(_PhotoAction.camera),
                ),
                _hairline(t),
                _PhotoRow(
                  t: t,
                  icon: 'image',
                  label: 'Choose from gallery',
                  onTap: () => Navigator.of(context).pop(_PhotoAction.gallery),
                ),
                if (hasPhoto) ...[
                  _hairline(t),
                  _PhotoRow(
                    t: t,
                    icon: 'trash',
                    label: 'Remove photo',
                    colour: DashColors.overdue,
                    onTap: () => Navigator.of(context).pop(_PhotoAction.remove),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      );

  Widget _hairline(DashType t) => Container(height: 1, color: DashColors.hairline);
}

/// One row of the photo sheet: an icon, a label, 52 dp high.
class _PhotoRow extends StatelessWidget {
  const _PhotoRow({required this.t, required this.icon, required this.label, required this.onTap, this.colour});

  final DashType t;
  final String icon, label;
  final Color? colour;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = colour ?? DashColors.ink;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('photo-$label'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: t.gap(52)),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: t.gap(16)),
            child: Row(children: [
              AppIcon(icon, color: color, size: t.gap(18)),
              SizedBox(width: t.gap(12)),
              Expanded(child: Text(label, style: t.style(15, FontWeight.w400, color))),
            ]),
          ),
        ),
      ),
    );
  }
}
