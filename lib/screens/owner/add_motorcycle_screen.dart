import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import 'bike_art.dart';
import 'dashboard_screen.dart';
import 'dashboard_theme.dart';

// Add motorcycle: the owner registers a motorcycle (use case Register Motorcycle), in the family of the dashboard,
// My motorcycles and Record maintenance (dark band, white cards, a sticky bottom bar). The reference
// (.review/reference/add_motorcycle_mockup.html) is drawn 360 dp wide; sizes follow the width ([DashType], with
// [DashType.listReferenceWidth]). Presentation only: the logic ([_save], [_reset]) is unchanged.

const _regular = FontWeight.w400;

/// Adds a motorcycle and opens its dashboard.
class AddMotorcycleScreen extends StatefulWidget {
  const AddMotorcycleScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
        builder: (_) => const AddMotorcycleScreen(),
        settings: const RouteSettings(name: '/add-motorcycle'),
      );

  @override
  State<AddMotorcycleScreen> createState() => _AddMotorcycleScreenState();
}

class _AddMotorcycleScreenState extends State<AddMotorcycleScreen> {
  final _plate = TextEditingController();
  final _odo = TextEditingController(text: '0');
  String? _catalogId;
  bool _busy = false;
  String? _modelError, _plateError, _odoError, _error;
  Motorcycle? _saved;

  @override
  void dispose() {
    _plate.dispose();
    _odo.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final odo = int.tryParse(_odo.text);
    setState(() {
      _error = null;
      _modelError = _catalogId == null ? 'Choose your motorcycle from the catalog.' : null;
      _plateError = AppState.validatePlate(_plate.text);
      _odoError =
          odo == null ? 'Enter the odometer reading in km.' : (odo > 500000 ? 'That number looks too high.' : null);
    });
    if (_modelError != null || _plateError != null || _odoError != null) return;
    setState(() => _busy = true);
    final app = AppScope.read(context);
    final err = await app.addMotorcycle(catalogId: _catalogId!, plateNumber: _plate.text, odometerKm: odo!);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() {
        if (err.contains('already registered')) {
          _plateError = err;
        } else {
          _error = err;
        }
      });
      return;
    }
    setState(() => _saved = app.selected);
  }

  void _reset() => setState(() {
        _saved = null;
        _catalogId = null;
        _plate.clear();
        _odo.text = '0';
      });

  /// Opens the catalog in a bottom sheet; a model tapped there is chosen.
  Future<void> _pickModel(DashType t) async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: DashColors.page,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(t.gap(24)))),
      clipBehavior: Clip.antiAlias,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      builder: (_) => _CatalogSheet(t: t, catalog: AppScope.read(context).catalog, chosen: _catalogId),
    );
    if (!mounted || id == null) return;
    setState(() {
      _catalogId = id;
      _modelError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = DashType.forWidth(MediaQuery.sizeOf(context).width, reference: DashType.listReferenceWidth);
    final insets = MediaQuery.paddingOf(context);
    final side = t.gap(dashPageSide);

    if (_saved != null) {
      final m = _saved!;
      final cat = app.catalogOf(m);
      final n = app.rulesForCatalog(m.catalogId).length;
      final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Band(
          t: t,
          bottom: 26,
          child: Column(children: [
            Container(
              width: t.gap(56),
              height: t.gap(56),
              decoration: const BoxDecoration(color: DashColors.onTrack, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: AppIcon('check', color: DashColors.onHero, size: t.gap(26)),
            ),
            SizedBox(height: t.gap(14)),
            Semantics(
              header: true,
              child: Text('${cat.name} saved',
                  key: const ValueKey('saved-title'),
                  textAlign: TextAlign.center,
                  style: t.style(24, FontWeight.w800, DashColors.onHero, height: 1.2)),
            ),
            SizedBox(height: t.gap(4)),
            Text('${m.plateNumber} · ${fmtKm(m.currentOdometer)}',
                key: const ValueKey('saved-line'),
                textAlign: TextAlign.center,
                style: t.style(14, _regular, DashColors.onHero72)),
          ]),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(side, t.gap(16), side, t.gap(24) + insets.bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Card(t: t, children: [
              Text(
                n == 0
                    ? 'This model has no service rules yet. Admin can add them in Maintenance Rules.'
                    : '$n parts are now tracked, using the Admin service rules for the ${cat.model} '
                        '(${cat.motorcycleType.label}).',
                key: const ValueKey('saved-rules'),
                style: t.style(14, _regular, DashColors.muted, height: 1.5),
              ),
            ]),
            SizedBox(height: t.gap(16)),
            _OrangeButton(
              key: const ValueKey('go-to-dashboard'),
              t: t,
              label: 'Go to dashboard',
              onPressed: () => Navigator.of(context).pushReplacement(DashboardScreen.route()),
            ),
            SizedBox(height: t.gap(6)),
            TextButton(
              key: const ValueKey('add-another'),
              onPressed: _reset,
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: DashColors.link,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.gap(8))),
              ),
              child: Text('Add another motorcycle',
                  textAlign: TextAlign.center, style: t.style(15, FontWeight.w600, DashColors.link)),
            ),
          ]),
        ),
      ]);
      return _Page(scroll: content, bottomBar: null, top: insets.top);
    }

    final selected = app.catalog.where((c) => c.catalogId == _catalogId).firstOrNull;
    final plateError = _plateError == null
        ? null
        : (_plateError!.contains('already registered')
            ? _plateError!
            : 'Use a valid plate format, for example B 4521 KXR.');

    final card1 = _Card(t: t, children: [
      _CardHeading(t: t, number: '1', title: 'Which motorcycle?'),
      if (selected == null)
        _ChooseRow(t: t, error: _modelError != null, onTap: () => _pickModel(t))
      else
        _ChosenRow(t: t, model: selected, onTap: () => _pickModel(t)),
      SizedBox(height: t.gap(8)),
      _Note(t: t, key: const ValueKey('model-note'), error: _modelError, text: 'From the catalog managed by Admin.'),
    ]);

    final card2 = _Card(t: t, children: [
      _CardHeading(t: t, number: '2', title: 'Plate and odometer', bottom: 14),
      _FieldLabel(t: t, text: 'Plate number'),
      SizedBox(height: t.gap(6)),
      _IconField(
        key: const ValueKey('plate'),
        t: t,
        icon: 'plate',
        hint: 'B 4521 KXR',
        label: 'Plate number',
        controller: _plate,
        error: plateError != null,
        textCapitalization: TextCapitalization.characters,
        onChanged: (_) => setState(() => _plateError = null),
      ),
      SizedBox(height: t.gap(7)),
      _Note(t: t, key: const ValueKey('plate-note'), error: plateError, text: 'Write it as shown on the plate.'),
      SizedBox(height: t.gap(14)),
      _FieldLabel(t: t, text: 'Current odometer'),
      SizedBox(height: t.gap(6)),
      _IconField(
        key: const ValueKey('odometer'),
        t: t,
        icon: 'gauge',
        label: 'Current odometer',
        suffix: 'km',
        controller: _odo,
        error: _odoError != null,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        onChanged: (_) => setState(() => _odoError = null),
      ),
      SizedBox(height: t.gap(7)),
      _Note(t: t, key: const ValueKey('odometer-note'), error: _odoError, text: 'The reading shown today.'),
    ]);

    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Band(
        t: t,
        bottom: 22,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
            header: true,
            child: Text('Add motorcycle',
                style: t.style(28, FontWeight.w800, DashColors.onHero, spacing: -0.5, height: 1.2)),
          ),
          SizedBox(height: t.gap(4)),
          Text('Register it to start tracking its maintenance.', style: t.style(14, _regular, DashColors.onHero72)),
        ]),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(side, 0, side, t.gap(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_error != null) ...[
            SizedBox(height: t.gap(16)),
            _ErrorBanner(t: t, text: _error!),
          ],
          SizedBox(height: t.gap(16)),
          card1,
          SizedBox(height: t.gap(14)),
          card2,
        ]),
      ),
    ]);

    return _Page(
      scroll: content,
      top: insets.top,
      bottomBar: _BottomBar(t: t, busy: _busy, bottomInset: insets.bottom, onSave: _save),
    );
  }
}

/// The page: the dark status bar, the content scrolling under it, and the sticky bottom bar (above the keyboard).
class _Page extends StatelessWidget {
  const _Page({required this.scroll, required this.bottomBar, required this.top});

  final Widget scroll;
  final Widget? bottomBar;
  final double top;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        // light status bar icons over the dark band, as on the dashboard
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: const Color(0x00000000),
          systemNavigationBarColor: bottomBar != null ? DashColors.card : DashColors.page,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: DashColors.page,
          resizeToAvoidBottomInset: true,
          body: DefaultTextStyle.merge(
            // the reference's text has no letter spacing (the theme's body text has some)
            style: const TextStyle(letterSpacing: 0),
            child: Column(children: [
              // the status bar keeps the band's colour while the page scrolls under it
              SizedBox(height: top, width: double.infinity, child: const ColoredBox(color: DashColors.hero)),
              Expanded(
                child: Stack(fit: StackFit.expand, children: [
                  // a focus group of its own: with the keyboard up, the bottom bar sits between the plate and the
                  // odometer on the screen, and the keyboard's Next would go from the plate to Save
                  FocusTraversalGroup(child: SingleChildScrollView(child: scroll)),
                  // the page fades out under the status bar instead of being cut at its edge
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: statusFade,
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
              // in the body, not in bottomNavigationBar: a Scaffold keeps its bottom bar under the keyboard, a
              // Column with the scroll view Expanded (resizeToAvoidBottomInset) lifts it above it
              if (bottomBar != null) bottomBar!,
            ]),
          ),
        ),
      );
}

/// The dark band: the back ring, then [child] ("Add motorcycle" and its line, or the saved message).
class _Band extends StatelessWidget {
  const _Band({required this.t, required this.bottom, required this.child});

  final DashType t;
  final double bottom;
  final Widget child;

  /// Space between the status bar and the back ring (the reference's status bar is taller than a phone's).
  static const top = 16.0;

  @override
  Widget build(BuildContext context) {
    final ring = t.gap(42);
    // the button takes 48 dp: 3 dp beyond its 42 dp ring on each side
    final slop = math.max(0.0, (48 - ring) / 2);
    return ColoredBox(
      color: DashColors.hero,
      child: Padding(
        padding: EdgeInsets.fromLTRB(dashHeroSide, t.gap(top) - slop, dashHeroSide, t.gap(bottom)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Transform.translate(
              offset: Offset(-slop, 0),
              child: _RingButton(
                key: const ValueKey('back'),
                icon: 'chevL',
                label: 'Back',
                size: ring,
                iconSize: t.gap(18),
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
          ]),
          SizedBox(height: t.gap(16) - slop),
          child,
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

/// An error that belongs to no field ([_AddMotorcycleScreenState._error]), under the band.
class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.t, required this.text});

  final DashType t;
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          key: const ValueKey('error-banner'),
          padding: EdgeInsets.symmetric(horizontal: t.gap(16), vertical: t.gap(12)),
          decoration: BoxDecoration(
            color: DashColors.card,
            border: Border.all(color: DashColors.cardBorder),
            borderRadius: BorderRadius.circular(t.gap(12)),
          ),
          child: Text(text, style: t.style(13, FontWeight.w500, DashColors.overdue)),
        ),
      );
}

/// A white card: radius 16, a 1 dp border, 16 dp inside (17 from the edge with the border, as in the reference).
class _Card extends StatelessWidget {
  const _Card({required this.t, required this.children});

  final DashType t;
  final List<Widget> children;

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
          child: Padding(
            padding: EdgeInsets.all(t.gap(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      );
}

/// A card's heading: the number in its dark circle and the title.
class _CardHeading extends StatelessWidget {
  const _CardHeading({required this.t, required this.number, required this.title, this.bottom = 12});

  final DashType t;
  final String number, title;
  final double bottom;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Padding(
          padding: EdgeInsets.only(bottom: t.gap(bottom)),
          child: Row(children: [
            Container(
              width: t.gap(22),
              height: t.gap(22),
              decoration: const BoxDecoration(color: DashColors.hero, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(number,
                  style: t.style(12, FontWeight.w700, DashColors.onHero), textScaler: TextScaler.noScaling),
            ),
            SizedBox(width: t.gap(10)),
            Expanded(child: Text(title, style: t.style(15, FontWeight.w700, DashColors.ink))),
          ]),
        ),
      );
}

/// A small label above a field.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.t, required this.text});

  final DashType t;
  final String text;

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: Text(text, style: t.style(13, _regular, DashColors.secondary)));
}

/// The line under a field: its error when there is one, otherwise its help.
class _Note extends StatelessWidget {
  const _Note({super.key, required this.t, required this.error, required this.text});

  final DashType t;
  final String? error;
  final String text;

  @override
  Widget build(BuildContext context) => error != null
      ? Semantics(
          liveRegion: true,
          child: Text(error!, style: t.style(13, FontWeight.w500, DashColors.overdue)),
        )
      : Text(text, style: t.style(13, _regular, DashColors.secondary));
}

/// Card 1 before a model is chosen: "Choose from the catalog", opening the catalog sheet.
class _ChooseRow extends StatelessWidget {
  const _ChooseRow({required this.t, required this.error, required this.onTap});

  final DashType t;
  final bool error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(t.gap(12));
    return Semantics(
      button: true,
      label: 'Choose your motorcycle',
      excludeSemantics: true,
      child: Material(
        color: DashColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: error
              ? const BorderSide(color: DashColors.overdue, width: 1.5)
              : const BorderSide(color: DashColors.chipBorder),
        ),
        child: InkWell(
          key: const ValueKey('choose-model'),
          borderRadius: radius,
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: math.max(48, t.gap(56))),
            padding: EdgeInsets.symmetric(horizontal: t.gap(14), vertical: t.gap(8)),
            child: Row(children: [
              AppIcon('motorbike', color: DashColors.secondary, size: t.gap(18)),
              SizedBox(width: t.gap(12)),
              Expanded(child: Text('Choose from the catalog', style: t.style(16, _regular, DashColors.fieldHint))),
              SizedBox(width: t.gap(12)),
              AppIcon('chevR', color: DashColors.secondary, size: t.gap(16)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Card 1 once a model is chosen: its picture, name, type and year, and "Change".
class _ChosenRow extends StatelessWidget {
  const _ChosenRow({required this.t, required this.model, required this.onTap});

  final DashType t;
  final MotorcycleCatalog model;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(t.gap(12));
    final shot = BikeArt.of(model.motorcycleType);
    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(t.gap(10)),
      child: Container(
        key: const ValueKey('chosen-picture'),
        width: t.gap(72),
        height: t.gap(52),
        color: shot != null && shot.backdrop ? DashColors.hero : DashColors.tag,
        alignment: Alignment.center,
        child: shot != null
            ? Image.asset(
                shot.asset,
                key: const ValueKey('chosen-photo'),
                width: t.gap(72),
                height: t.gap(52),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
              )
            : AppIcon('motorbike', color: DashColors.secondary, size: t.gap(22)),
      ),
    );
    return Material(
      color: DashColors.card,
      shape: RoundedRectangleBorder(borderRadius: radius, side: const BorderSide(color: DashColors.cardBorder)),
      child: InkWell(
        key: const ValueKey('chosen-model'),
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(t.gap(12), t.gap(10), t.gap(4), t.gap(10)),
          child: Row(children: [
            ExcludeSemantics(child: picture),
            SizedBox(width: t.gap(12)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(model.name,
                    key: const ValueKey('chosen-name'), style: t.style(15, FontWeight.w600, DashColors.ink)),
                SizedBox(height: t.gap(2)),
                Text('${model.motorcycleType.label} · ${model.modelYear}',
                    key: const ValueKey('chosen-type'), style: t.style(13, _regular, DashColors.secondary)),
              ]),
            ),
            SizedBox(width: t.gap(4)),
            TextButton(
              key: const ValueKey('change-model'),
              onPressed: onTap,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: EdgeInsets.symmetric(horizontal: t.gap(8)),
                foregroundColor: DashColors.link,
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              child: Text('Change', style: t.style(14, FontWeight.w600, DashColors.link)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A text field 48 dp high with its icon inside (and a unit after it), bordered by its state.
class _IconField extends StatefulWidget {
  const _IconField({
    super.key,
    required this.t,
    required this.icon,
    required this.label,
    required this.controller,
    required this.error,
    required this.onChanged,
    this.hint,
    this.suffix,
    this.textCapitalization = TextCapitalization.none,
    this.keyboardType,
    this.inputFormatters,
  });

  final DashType t;
  final String icon, label;
  final String? hint, suffix;
  final TextEditingController controller;
  final bool error;
  final TextCapitalization textCapitalization;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String> onChanged;

  @override
  State<_IconField> createState() => _IconFieldState();
}

class _IconFieldState extends State<_IconField> {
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
    final side = widget.error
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
            child: Semantics(
              label: widget.label,
              child: TextField(
                key: const ValueKey('input'),
                controller: widget.controller,
                focusNode: _focus,
                style: t.style(16, _regular, DashColors.ink).copyWith(letterSpacing: 0),
                textCapitalization: widget.textCapitalization,
                keyboardType: widget.keyboardType,
                inputFormatters: widget.inputFormatters,
                textInputAction: TextInputAction.next,
                onChanged: widget.onChanged,
                decoration: InputDecoration.collapsed(
                  hintText: widget.hint,
                  hintStyle: t.style(16, _regular, DashColors.fieldHint).copyWith(letterSpacing: 0),
                ),
              ),
            ),
          ),
          if (widget.suffix != null) ...[
            SizedBox(width: t.gap(10)),
            ExcludeSemantics(child: Text(widget.suffix!, style: t.style(14, _regular, DashColors.secondary))),
          ],
        ]),
      ),
    );
  }
}

/// An orange button 50 dp high: Save motorcycle, Go to dashboard.
class _OrangeButton extends StatelessWidget {
  const _OrangeButton({super.key, required this.t, required this.label, required this.onPressed, this.busy = false});

  final DashType t;
  final String label;
  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: math.max(48, t.gap(50))),
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: DashColors.accent,
            foregroundColor: DashColors.onHero,
            minimumSize: Size.fromHeight(math.max(48, t.gap(50))),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.gap(8))),
            elevation: 0,
          ),
          child: busy
              ? SizedBox(
                  width: t.gap(20),
                  height: t.gap(20),
                  child: const CircularProgressIndicator(strokeWidth: 2, color: DashColors.onHero),
                )
              : Text(label, textAlign: TextAlign.center, style: t.style(16, FontWeight.w600, DashColors.onHero)),
        ),
      );
}

/// The sticky bar under the form: Save motorcycle.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.t, required this.busy, required this.bottomInset, required this.onSave});

  final DashType t;
  final bool busy;
  final double bottomInset;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          color: DashColors.card,
          border: Border(top: BorderSide(color: DashColors.cardBorder)),
        ),
        padding: EdgeInsets.fromLTRB(t.gap(14), t.gap(12), t.gap(14), t.gap(16) + bottomInset),
        child:
            _OrangeButton(key: const ValueKey('save'), t: t, label: 'Save motorcycle', busy: busy, onPressed: onSave),
      );
}

/// The catalog in a bottom sheet, by type (in the order of [MotorcycleType]); a tapped model is returned.
class _CatalogSheet extends StatelessWidget {
  const _CatalogSheet({required this.t, required this.catalog, required this.chosen});

  final DashType t;
  final List<MotorcycleCatalog> catalog;
  final String? chosen;

  @override
  Widget build(BuildContext context) {
    final groups = [
      for (final type in MotorcycleType.values) (type, catalog.where((c) => c.motorcycleType == type).toList()),
    ].where((g) => g.$2.isNotEmpty).toList();
    return DefaultTextStyle.merge(
      style: const TextStyle(letterSpacing: 0),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(t.gap(14), t.gap(20), t.gap(14), 0),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Choose your motorcycle', style: t.style(20, FontWeight.w700, DashColors.ink)),
                ),
              ),
              SizedBox(width: t.gap(12)),
              _CloseButton(t: t),
            ]),
            SizedBox(height: t.gap(12)),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(bottom: t.gap(24)),
                child: groups.isEmpty
                    ? Padding(
                        padding: EdgeInsets.symmetric(vertical: t.gap(24)),
                        child: Text('No options in the catalog.',
                            textAlign: TextAlign.center, style: t.style(14, _regular, DashColors.secondary)),
                      )
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (final (i, (type, models)) in groups.indexed) ...[
                          Padding(
                            padding: EdgeInsets.fromLTRB(t.gap(2), t.gap(i == 0 ? 6 : 16), t.gap(2), t.gap(8)),
                            child: Semantics(
                              header: true,
                              child: Text(type.label,
                                  key: ValueKey('group-${type.name}'),
                                  style: t.style(13, FontWeight.w600, DashColors.secondary)),
                            ),
                          ),
                          Material(
                            color: DashColors.card,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(t.gap(16)),
                              side: const BorderSide(color: DashColors.cardBorder),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              for (final (j, c) in models.indexed) ...[
                                if (j > 0) Container(height: 1, color: DashColors.hairline),
                                _CatalogRow(t: t, model: c, chosen: c.catalogId == chosen),
                              ],
                            ]),
                          ),
                        ],
                      ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The sheet's close button: a white square of 42 dp with an x, taking the taps 48 dp wide.
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.t});

  final DashType t;

  @override
  Widget build(BuildContext context) {
    final size = t.gap(42);
    final radius = BorderRadius.circular(t.gap(12));
    return Tooltip(
      message: 'Close',
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: 'Close',
        excludeSemantics: true,
        child: SizedBox(
          width: math.max(48, size),
          height: math.max(48, size),
          child: Center(
            child: SizedBox(
              width: size,
              height: size,
              child: Material(
                color: DashColors.card,
                shape:
                    RoundedRectangleBorder(borderRadius: radius, side: const BorderSide(color: DashColors.cardBorder)),
                child: InkWell(
                  key: const ValueKey('close-catalog'),
                  borderRadius: radius,
                  onTap: () => Navigator.of(context).pop(),
                  child: Center(child: AppIcon('x', color: DashColors.ink, size: t.gap(18))),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One model of the sheet: make and model, the year under them; the chosen one tinted, with a check.
class _CatalogRow extends StatelessWidget {
  const _CatalogRow({required this.t, required this.model, required this.chosen});

  final DashType t;
  final MotorcycleCatalog model;
  final bool chosen;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: chosen,
        child: Material(
          color: chosen ? DashColors.accentSoft : DashColors.card,
          child: InkWell(
            key: ValueKey('catalog-${model.catalogId}'),
            onTap: () => Navigator.of(context).pop(model.catalogId),
            child: Container(
              constraints: BoxConstraints(minHeight: math.max(48, t.gap(56))),
              padding: EdgeInsets.symmetric(horizontal: t.gap(16), vertical: t.gap(8)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${model.make} ${model.model}',
                        style: t.style(15, chosen ? FontWeight.w600 : _regular, DashColors.ink)),
                    Text('${model.modelYear}', style: t.style(13, _regular, DashColors.secondary)),
                  ]),
                ),
                if (chosen) ...[
                  SizedBox(width: t.gap(12)),
                  AppIcon('check', key: const ValueKey('catalog-check'), color: DashColors.accent, size: t.gap(18)),
                ],
              ]),
            ),
          ),
        ),
      );
}
