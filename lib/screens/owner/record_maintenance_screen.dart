import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/maintenance_defaults.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/motion.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import 'dashboard_screen.dart' show attentionRows, dueText, keepTogether, statusFade;
import 'dashboard_theme.dart';
import 'maintenance_saved_screen.dart';

// Record maintenance: the form for a service the owner logs, in the family of the dashboard, My motorcycles and
// Components (dark band, white cards, a sticky bottom bar). The reference
// (.review/reference/record_maintenance_mockup.html) is drawn 360 dp wide; sizes follow the width ([DashType],
// with [DashType.listReferenceWidth]). Presentation only: the logic below the widgets is unchanged.

/// The reference's regular text (400 in its HTML) is drawn a step heavier in its picture, as heavy as Medium
/// (as on My motorcycles and Components); its 600 to 800 match.
const _regular = FontWeight.w500;

/// The components in the order of the card: those that need attention as on the dashboard (overdue first, then
/// due soon), then those on track, the soonest due first, one row each (never merged, unlike the dashboard's
/// service schedule).
List<ComponentStatus> recordRows(List<ComponentStatus> statuses) {
  final onTrack = statuses.indexed.where((e) => e.$2.status == MaintenanceStatus.onTrack).toList()
    ..sort((a, b) {
      final byKm = a.$2.nextKm.compareTo(b.$2.nextKm);
      return byKm != 0 ? byKm : a.$1.compareTo(b.$1);
    });
  return [...attentionRows(statuses), for (final (_, s) in onTrack) s];
}

/// Form for a maintenance record logged by the owner, with an optional receipt.
class RecordMaintenanceScreen extends StatefulWidget {
  const RecordMaintenanceScreen({super.key, this.preselected = const {}});

  final Set<String> preselected;

  static Route<void> route(Set<String> preselected) => MaterialPageRoute(
        builder: (_) => RecordMaintenanceScreen(preselected: preselected),
        settings: const RouteSettings(name: '/record'),
      );

  static const title = 'Record maintenance';
  static const closeLabel = 'Close';
  static const saveLabel = 'Save maintenance record';

  @override
  State<RecordMaintenanceScreen> createState() => _RecordMaintenanceScreenState();
}

class _RecordMaintenanceScreenState extends State<RecordMaintenanceScreen> {
  late final Set<String> _items = {...widget.preselected};
  DateTime _date = today();
  late final TextEditingController _km;
  final _workshop = TextEditingController();
  late final TextEditingController _desc;
  bool _descEdited = false;
  bool _byMechanic = true;
  ServiceReceipt? _receipt;
  bool _busy = false;
  String? _itemsError, _kmError, _workshopError, _fileError, _saveError;

  /// The cards that can hold a validation error, to bring the first one into view after Save.
  final _card1 = GlobalKey(), _card2 = GlobalKey(), _card3 = GlobalKey();

  @override
  void initState() {
    super.initState();
    final moto = AppScope.read(context).selected!;
    _km = TextEditingController(text: '${moto.currentOdometer}');
    _desc = TextEditingController(text: _autoDescription());
  }

  @override
  void dispose() {
    _km.dispose();
    _workshop.dispose();
    _desc.dispose();
    super.dispose();
  }

  String _autoDescription() => _items.length == 1 ? (defaultWorkDescription[_items.first] ?? '') : '';

  void _toggle(String key) => setState(() {
        _items.contains(key) ? _items.remove(key) : _items.add(key);
        _itemsError = null;
        if (!_descEdited) _desc.text = _autoDescription();
      });

  Future<void> _pickDate(Motorcycle moto) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: dateOnly(AppScope.read(context).firstReadingOf(moto).recordedAt),
      lastDate: today(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickReceipt() async {
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (file == null) return;
      final size = await file.length();
      final error = ServiceReceipt.validateFile(fileName: file.name, sizeBytes: size);
      if (error != null) {
        setState(() => _fileError = error);
        return;
      }
      setState(() {
        _fileError = null;
        _receipt = ServiceReceipt(fileName: file.name, localPath: file.path, sizeBytes: size);
      });
    } catch (_) {
      setState(() => _fileError = 'Could not open the gallery. Check the app permission.');
    }
  }

  Future<void> _save(AppState app, Motorcycle moto, List<MaintenanceRule> rules) async {
    if (_busy) return;
    final km = int.tryParse(_km.text);
    final minKm = app.minServiceOdometer(moto, _items);
    setState(() {
      _saveError = null;
      _itemsError = _items.isEmpty ? 'Pick at least one component.' : null;
      _kmError = km == null
          ? 'Enter the odometer at the time of service.'
          : km < minKm
              ? 'Must be at least ${fmtKm(minKm)} (${_minReason(app, moto, rules, minKm)}).'
              : km > moto.currentOdometer + AppState.maxOdometerJump
                  ? 'That number looks too high.'
                  : null;
      _workshopError = _byMechanic && _workshop.text.trim().isEmpty ? 'Enter the workshop name.' : null;
    });
    if (_itemsError != null || _kmError != null || _workshopError != null) {
      return;
    }

    final typed = _desc.text.trim();
    final items = {
      for (final r in rules)
        if (_items.contains(r.componentKey))
          r.componentKey: (_descEdited && typed.isNotEmpty)
              ? typed
              : (_items.length == 1 && typed.isNotEmpty
                  ? typed
                  : (defaultWorkDescription[r.componentKey] ?? 'Serviced')),
    };
    setState(() => _busy = true);
    final (record, err) = await app.saveRecord(
      motorcycle: moto,
      serviceDate: _date,
      odometerKm: km!,
      items: items,
      workshopName: _byMechanic ? _workshop.text : null,
      receipt: _receipt,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (record == null) {
      setState(() => _saveError = err);
      return;
    }
    Navigator.of(context).pushReplacement(MaintenanceSavedScreen.route(record));
  }

  String _minReason(AppState app, Motorcycle moto, List<MaintenanceRule> rules, int minKm) {
    // no ticked part was serviced above the first reading: the limit is that reading, not a service
    final fromService = _items.any((k) => app.lastServiceOf(moto, k)?.odometerKm == minKm);
    if (!fromService) return 'first odometer reading';
    if (_items.length == 1) {
      final name = rules.firstWhere((r) => r.componentKey == _items.first).componentName.toLowerCase();
      return 'last $name service';
    }
    return 'last service of the selected parts';
  }

  /// Save, then bring the first card that holds a validation error into view.
  Future<void> _saveAndReveal(AppState app, Motorcycle moto, List<MaintenanceRule> rules) async {
    await _save(app, moto, rules);
    if (!mounted) return;
    // after the frame that shows the errors: the context is taken in the callback, not across the await above
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _reveal(_itemsError != null
          ? _card1
          : _kmError != null
              ? _card2
              : _workshopError != null
                  ? _card3
                  : null);
    });
  }

  /// Scrolls [card] into view if it is not already visible, without moving a card that is in view.
  void _reveal(GlobalKey? card) {
    final context = card?.currentContext;
    if (context == null) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    final position = Scrollable.maybeOf(context)?.position;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (position == null || viewport == null) return;
    final top = viewport.getOffsetToReveal(box, 0).offset;
    final bottom = viewport.getOffsetToReveal(box, 1).offset;
    final pixels = position.pixels;
    final double? target;
    if (pixels > top && pixels < bottom) {
      return; // the card already spans the viewport
    } else if (pixels > top) {
      target = top;
    } else if (pixels < bottom) {
      target = bottom;
    } else {
      target = null;
    }
    if (target == null) return;
    final clamped = target.clamp(position.minScrollExtent, position.maxScrollExtent).toDouble();
    if ((clamped - pixels).abs() < 1) return;
    position.animateTo(clamped, duration: Motion.short, curve: Motion.decelerate);
  }

  /// "Gear Oil · 4 Dec 2026 · 8,450 km" (1–2 parts), "3 components · …" (3 or more), or the prompt to pick one.
  String _summary(List<ComponentStatus> rows) {
    final names = [
      for (final s in rows)
        if (_items.contains(s.rule.componentKey)) s.rule.componentName,
    ];
    if (names.isEmpty) return 'Pick at least one component';
    final km = int.tryParse(_km.text);
    return [
      if (names.length <= 2) names.join(', ') else '${names.length} components',
      fmtDate(_date),
      if (km != null) fmtKm(km),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final moto = app.selected!;
    final rules = app.rulesFor(moto);
    final minKm = app.minServiceOdometer(moto, _items);
    final t = DashType.of(context, reference: DashType.listReferenceWidth);
    final insets = MediaQuery.paddingOf(context);
    final ordered = recordRows(app.statusesFor(moto));
    final scaler = MediaQuery.textScalerOf(context);
    // the two fields of "When?" go under each other on a narrow screen or with large text
    final stacked = MediaQuery.sizeOf(context).width < 340 || scaler.scale(10) / 10 >= 1.3;
    final side = t.gap(dashPageSide);
    final selected = _items.length;

    final card1 = _Card(t: t, key: _card1, children: [
      _CardHeading(
        t: t,
        number: '1',
        title: 'What was serviced?',
        right: selected == 0 ? null : '$selected selected',
      ),
      for (final (i, s) in ordered.indexed) ...[
        if (i > 0) SizedBox(height: t.gap(8)),
        _ComponentRow(
          key: ValueKey('component-row-${s.rule.componentKey}'),
          t: t,
          status: s,
          odometer: moto.currentOdometer,
          checked: _items.contains(s.rule.componentKey),
          onTap: () => _toggle(s.rule.componentKey),
        ),
      ],
      if (_itemsError != null) ...[
        SizedBox(height: t.gap(8)),
        Text(_itemsError!, key: const ValueKey('items-error'), style: t.style(13, FontWeight.w500, DashColors.overdue)),
      ],
    ]);

    final dateField = _DateField(t: t, date: _date, onTap: () => _pickDate(moto));
    final kmField = _KmField(
      t: t,
      controller: _km,
      error: _kmError,
      onChanged: (_) => setState(() => _kmError = null),
    );
    final hint = _kmError ??
        (_items.isEmpty
            ? 'Pick a component to see the minimum km.'
            : 'At least ${fmtKm(minKm)} (${_minReason(app, moto, rules, minKm)}).');
    final card2 = _Card(t: t, key: _card2, children: [
      _CardHeading(t: t, number: '2', title: 'When?'),
      if (stacked) ...[
        _FieldLabel(t: t, text: 'Service date'),
        SizedBox(height: t.gap(6)),
        dateField,
        SizedBox(height: t.gap(14)),
        _FieldLabel(t: t, text: 'Odometer'),
        SizedBox(height: t.gap(6)),
        kmField,
      ] else
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _FieldLabel(t: t, text: 'Service date'),
              SizedBox(height: t.gap(6)),
              dateField,
            ]),
          ),
          SizedBox(width: t.gap(10)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _FieldLabel(t: t, text: 'Odometer'),
              SizedBox(height: t.gap(6)),
              kmField,
            ]),
          ),
        ]),
      SizedBox(height: t.gap(7)),
      Text(
        hint,
        key: const ValueKey('km-hint'),
        style: t.style(13, _regular, _kmError != null ? DashColors.overdue : DashColors.secondary),
      ),
    ]);

    final card3 = _Card(t: t, key: _card3, children: [
      _CardHeading(t: t, number: '3', title: 'Who did the work?'),
      _ByWhom(t: t, byMechanic: _byMechanic, onChanged: (v) => setState(() => _byMechanic = v)),
      if (_byMechanic) ...[
        SizedBox(height: t.gap(14)),
        _FieldLabel(t: t, text: 'Workshop name'),
        SizedBox(height: t.gap(6)),
        _IconField(
          key: const ValueKey('workshop'),
          t: t,
          icon: 'wrench',
          hint: 'AHASS Sudirman',
          controller: _workshop,
          error: _workshopError,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() => _workshopError = null),
        ),
        if (_workshopError != null) ...[
          SizedBox(height: t.gap(6)),
          Text(_workshopError!,
              key: const ValueKey('workshop-error'), style: t.style(13, FontWeight.w500, DashColors.overdue)),
        ],
      ] else ...[
        SizedBox(height: t.gap(10)),
        Text('Logged as self-service. No workshop needed.',
            key: const ValueKey('self-service'), style: t.style(13, _regular, DashColors.secondary)),
      ],
    ]);

    final card4 = _Card(t: t, children: [
      _CardHeading(t: t, number: '4', title: 'Details', right: 'optional'),
      _FieldLabel(t: t, text: 'Work description'),
      SizedBox(height: t.gap(6)),
      _DescriptionField(
        t: t,
        controller: _desc,
        onChanged: (_) => _descEdited = true,
      ),
      SizedBox(height: t.gap(14)),
      _FieldLabel(t: t, text: 'Service receipt'),
      SizedBox(height: t.gap(6)),
      if (_receipt != null)
        _ReceiptRow(t: t, receipt: _receipt!, onRemove: () => setState(() => _receipt = null))
      else
        _AttachBox(t: t, onTap: _pickReceipt),
      if (_fileError != null) ...[
        SizedBox(height: t.gap(6)),
        Text(_fileError!, key: const ValueKey('file-error'), style: t.style(13, FontWeight.w500, DashColors.overdue)),
      ],
    ]);

    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Band(
        t: t,
        subtitle: '${app.catalogOf(moto).name} · ${moto.plateNumber} · ${fmtKm(moto.currentOdometer)}',
        onClose: () => Navigator.of(context).maybePop(),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(side, t.gap(16), side, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          card1,
          SizedBox(height: t.gap(dashGap)),
          card2,
          SizedBox(height: t.gap(dashGap)),
          card3,
          SizedBox(height: t.gap(dashGap)),
          card4,
        ]),
      ),
      SizedBox(height: t.gap(16) + insets.bottom),
    ]);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // light status bar icons over the dark band, as on the dashboard
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: DashColors.card,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: DashColors.page,
        resizeToAvoidBottomInset: true,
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
          _BottomBar(
            t: t,
            summary: _summary(ordered),
            error: _saveError,
            busy: _busy,
            bottomInset: insets.bottom,
            onSave: () => _saveAndReveal(app, moto, rules),
          ),
        ]),
      ),
    );
  }
}

/// The dark band: the close ring, "Record maintenance" and the motorcycle's line.
class _Band extends StatelessWidget {
  const _Band({required this.t, required this.subtitle, required this.onClose});

  final DashType t;
  final String subtitle;
  final VoidCallback onClose;

  /// Space between the status bar and the close ring (the reference's status bar is taller than a phone's).
  static const top = 16.0;

  @override
  Widget build(BuildContext context) {
    final ring = t.gap(42);
    // the button takes 48 dp: 3 dp beyond its 42 dp ring on each side
    final slop = math.max(0.0, (48 - ring) / 2);
    return ColoredBox(
      color: DashColors.hero,
      child: Padding(
        padding: EdgeInsets.fromLTRB(dashHeroSide, t.gap(top) - slop, dashHeroSide, t.gap(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Transform.translate(
              offset: Offset(-slop, 0),
              child: _RingButton(
                key: const ValueKey('close'),
                icon: 'x',
                label: RecordMaintenanceScreen.closeLabel,
                size: ring,
                iconSize: t.gap(18),
                onTap: onClose,
              ),
            ),
          ]),
          SizedBox(height: t.gap(16) - slop),
          Semantics(
            header: true,
            child: Text(RecordMaintenanceScreen.title,
                style: t.style(28, FontWeight.w800, DashColors.onHero, spacing: -0.5, height: 1.2)),
          ),
          SizedBox(height: t.gap(4)),
          Text(subtitle, key: const ValueKey('motorcycle-line'), style: t.style(14, _regular, DashColors.onHero72)),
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

/// A white card: radius 16, a 1 dp border, 16 dp inside (17 from the edge with the border, as in the reference).
class _Card extends StatelessWidget {
  const _Card({super.key, required this.t, required this.children});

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

/// A card's heading: the number in its dark circle, the title, and an optional word on the right.
class _CardHeading extends StatelessWidget {
  const _CardHeading({required this.t, required this.number, required this.title, this.right});

  final DashType t;
  final String number, title;
  final String? right;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Padding(
          padding: EdgeInsets.only(bottom: t.gap(12)),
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
            if (right != null) ...[
              SizedBox(width: t.gap(8)),
              Text(right!, key: const ValueKey('heading-right'), style: t.style(13, _regular, DashColors.secondary)),
            ],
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
  Widget build(BuildContext context) => Text(text, style: t.style(13, _regular, DashColors.secondary));
}

/// One component of the first card: its checkbox, its name and how far off it is; the whole row toggles it.
class _ComponentRow extends StatelessWidget {
  const _ComponentRow({
    super.key,
    required this.t,
    required this.status,
    required this.odometer,
    required this.checked,
    required this.onTap,
  });

  final DashType t;
  final ComponentStatus status;
  final int odometer;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final due = dueText(status, odometer);
    return Semantics(
      checked: checked,
      label: '${status.rule.componentName}, $due',
      excludeSemantics: true,
      child: Material(
        color: checked ? DashColors.accentSoft : DashColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.gap(12)),
          side: BorderSide(
            color: checked ? DashColors.accent : DashColors.cardBorder,
            width: checked ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: t.gap(48)),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: t.gap(12), vertical: t.gap(6)),
              child: Row(children: [
                _Checkbox(t: t, checked: checked),
                SizedBox(width: t.gap(12)),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: t.gap(6)),
                    child: Text(status.rule.componentName, style: t.style(15, _regular, DashColors.ink)),
                  ),
                ),
                SizedBox(width: t.gap(12)),
                _RowStatus(t: t, status: status.status, due: due),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The 20 dp checkbox of a component row: empty with a grey outline, or filled with a white check.
class _Checkbox extends StatelessWidget {
  const _Checkbox({required this.t, required this.checked});

  final DashType t;
  final bool checked;

  @override
  Widget build(BuildContext context) => Container(
        width: t.gap(20),
        height: t.gap(20),
        decoration: BoxDecoration(
          color: checked ? DashColors.accent : null,
          borderRadius: BorderRadius.circular(t.gap(6)),
          border: Border.all(color: checked ? DashColors.accent : DashColors.checkboxBorder, width: 1.5),
        ),
        alignment: Alignment.center,
        child: checked ? AppIcon('check', color: DashColors.onHero, size: t.gap(13)) : null,
      );
}

/// How far off a component is: a coloured pill when it is overdue or due soon, plain grey text when on track.
class _RowStatus extends StatelessWidget {
  const _RowStatus({required this.t, required this.status, required this.due});

  final DashType t;
  final MaintenanceStatus status;
  final String due;

  @override
  Widget build(BuildContext context) {
    final (colour, pill) = switch (status) {
      MaintenanceStatus.overdue => (DashColors.overdue, DashColors.overduePill),
      MaintenanceStatus.dueSoon => (DashColors.dueSoon, DashColors.dueSoonPill),
      MaintenanceStatus.onTrack => (DashColors.secondary, null),
    };
    final text = Text(
      keepTogether(due),
      maxLines: 1,
      softWrap: false,
      style: t.style(12, FontWeight.w600, colour),
    );
    if (pill == null) return text;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: t.gap(9), vertical: t.gap(3)),
      decoration: BoxDecoration(color: pill, borderRadius: BorderRadius.circular(999)),
      child: text,
    );
  }
}

/// The service date: a 48 dp field with the calendar icon; a tap opens the date picker.
class _DateField extends StatelessWidget {
  const _DateField({required this.t, required this.date, required this.onTap});

  final DashType t;
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(t.gap(12)),
      side: const BorderSide(color: DashColors.chipBorder),
    );
    return Semantics(
      button: true,
      label: 'Service date, ${fmtDate(date)}',
      excludeSemantics: true,
      child: Material(
        color: DashColors.card,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('service-date'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: t.gap(48)),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: t.gap(14)),
              child: Row(children: [
                AppIcon('cal', color: DashColors.secondary, size: t.gap(18)),
                SizedBox(width: t.gap(10)),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      fmtDate(date),
                      maxLines: 1,
                      softWrap: false,
                      style: t.style(16, _regular, DashColors.ink),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The odometer field of "When?": a 48 dp box with the number and "km", bordered by its state.
class _KmField extends StatefulWidget {
  const _KmField({required this.t, required this.controller, required this.error, required this.onChanged});

  final DashType t;
  final TextEditingController controller;
  final String? error;
  final ValueChanged<String> onChanged;

  @override
  State<_KmField> createState() => _KmFieldState();
}

class _KmFieldState extends State<_KmField> {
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
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(t.gap(12)),
      borderSide: side,
    );
    return TextField(
      key: const ValueKey('odometer'),
      controller: widget.controller,
      focusNode: _focus,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
      style: t.style(16, _regular, DashColors.ink),
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: t.gap(14), vertical: vertical),
        border: border,
        enabledBorder: border,
        focusedBorder: border,
        disabledBorder: border,
        errorBorder: border,
        focusedErrorBorder: border,
        suffixText: 'km',
        suffixStyle: t.style(14, _regular, DashColors.secondary),
      ),
    );
  }
}

/// The workshop name field of "Who did the work?": its icon inside, bordered by its state.
class _IconField extends StatefulWidget {
  const _IconField({
    super.key,
    required this.t,
    required this.icon,
    required this.hint,
    required this.controller,
    required this.error,
    required this.textCapitalization,
    required this.onChanged,
  });

  final DashType t;
  final String icon, hint;
  final TextEditingController controller;
  final String? error;
  final TextCapitalization textCapitalization;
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
              key: const ValueKey('workshop-input'),
              controller: widget.controller,
              focusNode: _focus,
              style: t.style(16, _regular, DashColors.ink),
              textCapitalization: widget.textCapitalization,
              textInputAction: TextInputAction.next,
              onChanged: widget.onChanged,
              decoration: InputDecoration.collapsed(
                hintText: widget.hint,
                hintStyle: t.style(16, _regular, DashColors.fieldHint),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The segmented "Myself / Mechanic / workshop" choice: two radio buttons in a grey track, the chosen one white.
class _ByWhom extends StatelessWidget {
  const _ByWhom({required this.t, required this.byMechanic, required this.onChanged});

  final DashType t;
  final bool byMechanic;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: DashColors.tag, borderRadius: BorderRadius.circular(t.gap(12))),
        child: Row(children: [
          Expanded(
            child: _Segment(
              t: t,
              label: 'Myself',
              on: !byMechanic,
              onTap: () => onChanged(false),
            ),
          ),
          Expanded(
            child: _Segment(
              t: t,
              label: 'Mechanic / workshop',
              on: byMechanic,
              onTap: () => onChanged(true),
            ),
          ),
        ]),
      );
}

/// One half of [_ByWhom]: white with a thin outline when chosen, the track's grey when not.
class _Segment extends StatelessWidget {
  const _Segment({required this.t, required this.label, required this.on, required this.onTap});

  final DashType t;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(t.gap(9));
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: on ? DashColors.card : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: on ? const BorderSide(color: DashColors.cardBorder) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: t.gap(11), horizontal: t.gap(4)),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: t.style(14, FontWeight.w500, on ? DashColors.ink : DashColors.secondary),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The work description: the form's only free text, multi-line, with the dashed receipt box under it.
class _DescriptionField extends StatefulWidget {
  const _DescriptionField({required this.t, required this.controller, required this.onChanged});

  final DashType t;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  State<_DescriptionField> createState() => _DescriptionFieldState();
}

class _DescriptionFieldState extends State<_DescriptionField> {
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
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(t.gap(12)),
      borderSide: _focus.hasFocus
          ? const BorderSide(color: DashColors.accent, width: 1.5)
          : const BorderSide(color: DashColors.chipBorder),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: t.gap(48)),
      child: TextField(
        key: const ValueKey('description'),
        controller: widget.controller,
        focusNode: _focus,
        minLines: 1,
        maxLines: 4,
        style: t.style(16, _regular, DashColors.ink),
        textCapitalization: TextCapitalization.sentences,
        onChanged: widget.onChanged,
        decoration: InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: t.gap(14), vertical: t.gap(12)),
          border: border,
          enabledBorder: border,
          focusedBorder: border,
          hintText: 'e.g. Replaced gear oil (120 ml)',
          hintStyle: t.style(16, _regular, DashColors.fieldHint),
        ),
      ),
    );
  }
}

/// The receipt before it is attached: a dashed box that opens the gallery.
class _AttachBox extends StatelessWidget {
  const _AttachBox({required this.t, required this.onTap});

  final DashType t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Attach receipt photo',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: CustomPaint(
            painter: _DashedBorderPainter(
              color: DashColors.chipBorder,
              radius: t.gap(12),
            ),
            child: Padding(
              padding: EdgeInsets.all(t.gap(14)),
              child: Row(children: [
                Container(
                  width: t.gap(40),
                  height: t.gap(40),
                  decoration: BoxDecoration(
                    color: DashColors.accentSoft,
                    borderRadius: BorderRadius.circular(t.gap(10)),
                  ),
                  alignment: Alignment.center,
                  child: AppIcon('camera', color: DashColors.accent, size: t.gap(20)),
                ),
                SizedBox(width: t.gap(12)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Attach receipt photo',
                        style: t.style(15, FontWeight.w600, DashColors.link), maxLines: 1, softWrap: false),
                    SizedBox(height: t.gap(2)),
                    Text('JPG, PNG, WEBP or HEIC, up to 5 MB', style: t.style(13, _regular, DashColors.secondary)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// The receipt once attached: its picture, the file name and "Attached", and a button to remove it.
class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({required this.t, required this.receipt, required this.onRemove});

  final DashType t;
  final ServiceReceipt receipt;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final path = receipt.localPath;
    final placeholder = Container(
      color: DashColors.accentSoft,
      alignment: Alignment.center,
      child: AppIcon('receipt', color: DashColors.accent, size: t.gap(18)),
    );
    return Container(
      padding: EdgeInsets.all(t.gap(12)),
      decoration: BoxDecoration(
        color: DashColors.card,
        borderRadius: BorderRadius.circular(t.gap(12)),
        border: Border.all(color: DashColors.cardBorder),
      ),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(t.gap(8)),
          child: SizedBox(
            width: t.gap(40),
            height: t.gap(40),
            child: path == null
                ? placeholder
                : Image.file(
                    File(path),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => placeholder,
                  ),
          ),
        ),
        SizedBox(width: t.gap(12)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(receipt.fileName,
                key: const ValueKey('receipt-name'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.style(14, FontWeight.w500, DashColors.ink)),
            SizedBox(height: t.gap(2)),
            Text('Attached', style: t.style(12, _regular, DashColors.secondary)),
          ]),
        ),
        SizedBox(
          width: 48,
          height: 48,
          child: IconButton(
            key: const ValueKey('remove-receipt'),
            tooltip: 'Remove receipt',
            onPressed: onRemove,
            icon: AppIcon('x', color: DashColors.secondary, size: t.gap(18)),
          ),
        ),
      ]),
    );
  }
}

/// The dashed 1.5 dp border of the attach box.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const width = 1.5, dash = 5, gap = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => color != old.color || radius != old.radius;
}

/// The sticky bottom bar: the summary line and Save maintenance record, safe from the bottom inset.
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.t,
    required this.summary,
    required this.error,
    required this.busy,
    required this.bottomInset,
    required this.onSave,
  });

  final DashType t;
  final String summary;
  final String? error;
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
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (error != null) ...[
            Text(error!,
                key: const ValueKey('save-error'),
                textAlign: TextAlign.center,
                style: t.style(13, FontWeight.w500, DashColors.overdue)),
            SizedBox(height: t.gap(8)),
          ],
          Text(
            summary,
            key: const ValueKey('summary'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: t.style(13, _regular, DashColors.secondary),
          ),
          SizedBox(height: t.gap(10)),
          SizedBox(
            height: t.gap(50),
            child: FilledButton(
              key: const ValueKey('save'),
              onPressed: onSave,
              style: FilledButton.styleFrom(
                backgroundColor: DashColors.accent,
                foregroundColor: DashColors.onHero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.gap(8))),
                elevation: 0,
              ),
              child: busy
                  ? SizedBox(
                      width: t.gap(20),
                      height: t.gap(20),
                      child: const CircularProgressIndicator(strokeWidth: 2, color: DashColors.onHero),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        RecordMaintenanceScreen.saveLabel,
                        maxLines: 1,
                        softWrap: false,
                        style: t.style(16, FontWeight.w600, DashColors.onHero),
                      ),
                    ),
            ),
          ),
        ]),
      );
}
