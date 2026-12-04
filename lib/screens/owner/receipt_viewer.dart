import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/mock_data.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/motion.dart';
import '../../utils/format.dart';
import '../../widgets/app_icon.dart';
import 'dashboard_screen.dart' show keepTogether;
import 'dashboard_theme.dart';

// The service receipt of a record, full screen (Read Service Receipts, store D8 Service Receipts): the photo the
// workshop's receipt was saved as (a file on this device, or the file in Supabase Storage through its signed
// link), which can be zoomed; or, for the demo records that have no file, the sample receipt. Only shows the
// receipt: nothing is shared, saved or exported. The reference (.review/reference/receipt_viewer_mockup.html) is
// drawn 360 dp wide; sizes follow the width as on the other owner screens ([DashType]).

/// The reference's regular text (400 in its HTML) is drawn a step heavier in its picture, as heavy as Medium (as
/// on the other owner screens); its 500 to 700 match.
const _regular = FontWeight.w500;

/// The viewer's background, behind the status and navigation bars.
const _background = Color(0xFF111211);

/// The sample pill's and Try again's amber.
const _amber = Color(0xFFF2B652);

final _white85 = Colors.white.withValues(alpha: 0.85);
final _white70 = Colors.white.withValues(alpha: 0.7);
final _white60 = Colors.white.withValues(alpha: 0.6);
final _white12 = Colors.white.withValues(alpha: 0.12);

const _fullMonths = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// Where the service was done: the workshop, or "Self-service".
String _where(ServiceRecord r) => r.atWorkshop ? r.workshopName!.trim() : 'Self-service';

/// "14 Jun 2026 · AHASS Sudirman · 4,200 km": the record's date, workshop (or "Self-service") and odometer.
String receiptSubtitle(ServiceRecord r) =>
    [keepTogether(fmtDate(r.serviceDate)), _where(r), keepTogether(fmtKm(r.odometerKm))].join(' · ');

/// "Receipt photo, 14 June 2026, AHASS Sudirman".
String receiptPhotoLabel(ServiceRecord r) {
  final d = r.serviceDate;
  return 'Receipt photo, ${d.day} ${_fullMonths[d.month - 1]} ${d.year}, ${_where(r)}';
}

/// Opens the receipt of [record] full screen, fading in; the close button and back close it.
Future<void> showReceipt(BuildContext context, ServiceRecord record) {
  final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return Navigator.of(context).push(PageRouteBuilder<void>(
    settings: const RouteSettings(name: '/receipt'),
    fullscreenDialog: true,
    transitionDuration: reduced ? Duration.zero : Motion.medium,
    reverseTransitionDuration: reduced ? Duration.zero : Motion.short,
    pageBuilder: (_, __, ___) => ReceiptViewer(record: record),
    transitionsBuilder: (_, animation, __, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Motion.decelerate, reverseCurve: Motion.accelerate),
      child: child,
    ),
  ));
}

/// The receipt of [record]: the top bar (close, "Service receipt", the record), then the photo (local file, or
/// online through the signed link) or, without a file, the sample receipt.
class ReceiptViewer extends StatelessWidget {
  const ReceiptViewer({super.key, required this.record});

  final ServiceRecord record;

  static const title = 'Service receipt';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final receipt = record.receipt!;
    final t = DashType.of(context, reference: DashType.listReferenceWidth);
    final insets = MediaQuery.paddingOf(context);
    final local = receipt.localPath;
    final Widget body;
    if (local != null && File(local).existsSync()) {
      body = _PhotoFrame(
        t: t,
        fileName: receipt.fileName,
        child: ZoomableReceipt(image: FileImage(File(local)), label: receiptPhotoLabel(record), t: t),
      );
    } else if (receipt.storagePath != null) {
      body = _OnlineReceipt(t: t, app: app, record: record);
    } else {
      body = _SampleReceipt(t: t, app: app, record: record);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // light icons on the dark viewer; the page under it sets its own bars again when this one closes
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: _background,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: _background,
        body: DefaultTextStyle.merge(
          // the reference's text has no extra letter spacing (the theme adds 0.3)
          style: const TextStyle(letterSpacing: 0),
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(height: insets.top),
              _TopBar(t: t, subtitle: receiptSubtitle(record)),
              Expanded(child: body),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Close, then "Service receipt" and the record under it (wrapping, never cut).
class _TopBar extends StatelessWidget {
  const _TopBar({required this.t, required this.subtitle});

  final DashType t;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final ring = t.gap(42);
    // the button takes 48 dp: beyond its ring on each side
    final slop = math.max(0.0, (48 - ring) / 2);
    return Padding(
      // 20 dp above the ring and 14 below it, as the reference draws them; the 48 dp target reaches into both
      padding: EdgeInsets.fromLTRB(t.gap(20) - slop, t.gap(20) - slop, t.gap(20), math.max(0.0, t.gap(14) - slop)),
      child: Row(children: [
        _CloseButton(t: t, size: ring),
        SizedBox(width: math.max(0.0, t.gap(14) - slop)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(
              header: true,
              child: Text(ReceiptViewer.title, style: t.style(17, FontWeight.w700, Colors.white, height: 1.25)),
            ),
            SizedBox(height: t.gap(2)),
            Text(subtitle, key: const ValueKey('receipt-subtitle'), style: t.style(13, _regular, _white70)),
          ]),
        ),
      ]),
    );
  }
}

/// A 42 dp ring with the white close icon, taking the taps 48 dp wide.
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.t, required this.size});

  final DashType t;
  final double size;

  static const label = 'Close receipt';

  @override
  Widget build(BuildContext context) {
    final box = math.max(48.0, size);
    void close() => Navigator.of(context).maybePop();
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        onTap: close,
        excludeSemantics: true,
        child: InkResponse(
          key: const ValueKey('close-receipt'),
          onTap: close,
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
                child: AppIcon('x', color: Colors.white, size: t.gap(18)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The photo's area and, under it, the file name.
class _PhotoFrame extends StatelessWidget {
  const _PhotoFrame({required this.t, required this.fileName, required this.child});

  final DashType t;
  final String fileName;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: child),
      Padding(
        padding: EdgeInsets.fromLTRB(t.gap(20), t.gap(14), t.gap(20), t.gap(26) + bottom),
        child: Text(fileName, key: const ValueKey('receipt-file'), style: t.style(12, _regular, _white60)),
      ),
    ]);
  }
}

/// The receipt photo in an [InteractiveViewer] (1 to 5 times, panning only when zoomed, 20 dp at the sides at 1
/// time). A double tap zooms to 2.5 times on the tapped point, or back to 1. A hint shows for a moment when it
/// opens and goes as soon as the photo is zoomed.
class ZoomableReceipt extends StatefulWidget {
  const ZoomableReceipt({super.key, required this.image, required this.label, required this.t, this.onError});

  final ImageProvider image;
  final String label;
  final DashType t;

  /// The image could not be loaded.
  final VoidCallback? onError;

  static const minScale = 1.0, maxScale = 5.0, doubleTapScale = 2.5;
  static const hint = 'Pinch or double-tap to zoom';

  /// How long the hint shows (with reduced motion, only the first second, and it goes without a fade).
  static const hintTime = Duration(milliseconds: 2500), reducedHintTime = Duration(seconds: 1);

  @override
  State<ZoomableReceipt> createState() => ZoomableReceiptState();
}

class ZoomableReceiptState extends State<ZoomableReceipt> with SingleTickerProviderStateMixin {
  final transform = TransformationController();
  late final AnimationController _zoom = AnimationController(vsync: this, duration: Motion.short);
  Animation<Matrix4>? _to;
  Offset _tap = Offset.zero;
  bool _hint = true;
  Timer? _hintTimer;
  bool _started = false;

  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// The scale shown.
  double get scale => transform.value.getMaxScaleOnAxis();

  @override
  void initState() {
    super.initState();
    transform.addListener(_zoomed);
    _zoom.addListener(() {
      if (_to != null) transform.value = _to!.value;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _zoom.duration = _reduced ? Duration.zero : Motion.short;
      _hintTimer = Timer(_reduced ? ZoomableReceipt.reducedHintTime : ZoomableReceipt.hintTime, _hideHint);
    }
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _zoom.dispose();
    transform.dispose();
    super.dispose();
  }

  void _hideHint() {
    _hintTimer?.cancel();
    if (mounted && _hint) setState(() => _hint = false);
  }

  void _zoomed() {
    if (scale > 1.01) _hideHint();
  }

  /// To 2.5 times on the tapped point (it stays under the finger), or back to 1.
  void _doubleTap() {
    final Matrix4 end;
    if (scale > 1.01) {
      end = Matrix4.identity();
    } else {
      const s = ZoomableReceipt.doubleTapScale;
      end = Matrix4.identity()
        ..translateByDouble(_tap.dx * (1 - s), _tap.dy * (1 - s), 0, 1)
        ..scaleByDouble(s, s, 1, 1);
    }
    _to = Matrix4Tween(begin: transform.value.clone(), end: end)
        .animate(CurvedAnimation(parent: _zoom, curve: Motion.standard));
    _zoom.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    // the hint sits 70 dp above the bottom of the screen; the file name's line (under this area) is part of that
    final fileLine = t.gap(14) + MediaQuery.textScalerOf(context).scale(t.size(12)) * DashType.normal + t.gap(26);
    return Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
      GestureDetector(
        onDoubleTapDown: (d) => _tap = d.localPosition,
        onDoubleTap: _doubleTap,
        child: InteractiveViewer(
          key: const ValueKey('receipt-zoom'),
          transformationController: transform,
          minScale: ZoomableReceipt.minScale,
          maxScale: ZoomableReceipt.maxScale,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: t.gap(20)),
            child: Center(
              child: Semantics(
                image: true,
                label: widget.label,
                child: Image(
                  key: const ValueKey('receipt-image'),
                  image: widget.image,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                  loadingBuilder: (_, child, progress) =>
                      progress == null ? child : _Loading(t: t, key: const ValueKey('receipt-loading')),
                  errorBuilder: (_, __, ___) {
                    if (widget.onError != null) WidgetsBinding.instance.addPostFrameCallback((_) => widget.onError!());
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: t.gap(20),
        right: t.gap(20),
        bottom: math.max(0.0, t.gap(70) - fileLine),
        child: IgnorePointer(
          child: Center(
            child: AnimatedOpacity(
              opacity: _hint ? 1 : 0,
              duration: _reduced ? Duration.zero : Motion.medium,
              curve: Motion.standard,
              child: ExcludeSemantics(
                excluding: !_hint,
                child: Container(
                  key: const ValueKey('zoom-hint'),
                  padding: EdgeInsets.symmetric(horizontal: t.gap(14), vertical: t.gap(6)),
                  decoration: BoxDecoration(color: _white12, borderRadius: BorderRadius.circular(999)),
                  child: Text(ZoomableReceipt.hint,
                      textAlign: TextAlign.center, style: t.style(12, FontWeight.w500, _white85)),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// A white spinner and "Loading receipt…".
class _Loading extends StatelessWidget {
  const _Loading({super.key, required this.t});

  final DashType t;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: t.gap(28),
            height: t.gap(28),
            child: const CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
          ),
          SizedBox(height: t.gap(14)),
          Text('Loading receipt…', style: t.style(13, _regular, _white70)),
        ]),
      );
}

/// The receipt in Supabase Storage, shown through a temporary signed link ([Backend.receiptUrl]); when the link
/// or the image cannot be loaded, Try again asks for the link again.
class _OnlineReceipt extends StatefulWidget {
  const _OnlineReceipt({required this.t, required this.app, required this.record});

  final DashType t;
  final AppState app;
  final ServiceRecord record;

  @override
  State<_OnlineReceipt> createState() => _OnlineReceiptState();
}

class _OnlineReceiptState extends State<_OnlineReceipt> {
  late Future<String?> _url = _link();
  bool _failed = false;

  Future<String?> _link() => widget.app.backend.receiptUrl(widget.record.receipt!);

  void _retry() => setState(() {
        _failed = false;
        _url = _link();
      });

  void _imageFailed() {
    if (mounted && !_failed) setState(() => _failed = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return _PhotoFrame(
      t: t,
      fileName: widget.record.receipt!.fileName,
      child: FutureBuilder<String?>(
        future: _url,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return _Loading(t: t, key: const ValueKey('receipt-loading'));
          }
          final url = snap.data;
          if (_failed || snap.hasError || url == null) return _Failed(t: t, onRetry: _retry);
          return ZoomableReceipt(
            key: ValueKey(url),
            image: NetworkImage(url),
            label: receiptPhotoLabel(widget.record),
            t: t,
            onError: _imageFailed,
          );
        },
      ),
    );
  }
}

/// "Couldn't load the receipt. Check your connection." and Try again.
class _Failed extends StatelessWidget {
  const _Failed({required this.t, required this.onRetry});

  final DashType t;
  final VoidCallback onRetry;

  static const message = "Couldn't load the receipt. Check your connection.";

  @override
  Widget build(BuildContext context) => Center(
        key: const ValueKey('receipt-error'),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: t.gap(32)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(message, textAlign: TextAlign.center, style: t.style(14, _regular, _white85, height: 1.4)),
            SizedBox(height: t.gap(6)),
            TextButton(
              key: const ValueKey('receipt-retry'),
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: _amber,
                minimumSize: const Size(48, 48),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              child: Text('Try again', style: t.style(14, FontWeight.w600, _amber)),
            ),
          ]),
        ),
      );
}

/// The demo's sample receipt (a record without a file): its lines with the example prices of
/// [MockData.samplePrice] (and the labour of a mechanic's service) and the total. Not zoomable.
class _SampleReceipt extends StatelessWidget {
  const _SampleReceipt({required this.t, required this.app, required this.record});

  final DashType t;
  final AppState app;
  final ServiceRecord record;

  static const pill = 'Sample receipt · demo data';
  static const note = 'Example prices for the demo. A real receipt is the photo attached to the service.';

  @override
  Widget build(BuildContext context) {
    final moto = app.selected!;
    final lines = <(String, int)>[
      for (final k in record.componentKeys)
        (MockData.receiptLabels[k] ?? k, MockData.samplePrice(app.catalogOf(moto).motorcycleType, k)),
      if (record.byMechanic) ('Labour', MockData.labourFee),
    ];
    final total = lines.fold<int>(0, (a, l) => a + l.$2);
    final bottom = MediaQuery.paddingOf(context).bottom;
    const hairline = BoxDecoration(border: Border(top: BorderSide(color: DashColors.hairline)));

    Widget row(String label, String value, {bool isTotal = false}) => Container(
          decoration: hairline,
          padding: EdgeInsets.symmetric(vertical: t.gap(10)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Text(label,
                  style: isTotal
                      ? t.style(14, FontWeight.w700, DashColors.ink)
                      : t.style(14, _regular, DashColors.secondary)),
            ),
            SizedBox(width: t.gap(12)),
            Text(value,
                key: isTotal ? const ValueKey('sample-total') : null,
                style: isTotal
                    ? t.style(14, FontWeight.w700, DashColors.link)
                    : t.style(14, FontWeight.w600, DashColors.ink)),
          ]),
        );

    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Center(
            child: Padding(
              // centred above the reference's empty bottom line (14 + 26 dp)
              padding: EdgeInsets.fromLTRB(t.gap(16), 0, t.gap(16), t.gap(40) + bottom),
              child: ConstrainedBox(
                // the card is 290 dp inside its 18 dp padding (CSS content-box), the note 290 dp
                constraints: BoxConstraints(maxWidth: t.gap(290 + 2 * 18)),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    key: const ValueKey('sample-pill'),
                    padding: EdgeInsets.symmetric(horizontal: t.gap(12), vertical: t.gap(5)),
                    decoration: BoxDecoration(
                      color: _amber.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(pill, textAlign: TextAlign.center, style: t.style(12, FontWeight.w600, _amber)),
                  ),
                  SizedBox(height: t.gap(14)),
                  Container(
                    key: const ValueKey('sample-card'),
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(t.gap(18), t.gap(18), t.gap(18), t.gap(8)),
                    decoration: BoxDecoration(
                      color: DashColors.card,
                      borderRadius: BorderRadius.circular(t.gap(dashCardRadius)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(record.workshopName ?? 'Self service', style: t.style(16, FontWeight.w700, DashColors.ink)),
                      SizedBox(height: t.gap(2)),
                      Text(
                        [
                          keepTogether(fmtDate(record.serviceDate)),
                          moto.plateNumber.replaceAll(' ', ' '),
                          keepTogether(fmtKm(record.odometerKm)),
                        ].join(' · '),
                        style: t.style(12, _regular, DashColors.secondary),
                      ),
                      SizedBox(height: t.gap(12)),
                      for (final l in lines) row(l.$1, fmtRupiah(l.$2)),
                      row('Total', fmtRupiah(total), isTotal: true),
                    ]),
                  ),
                  SizedBox(height: t.gap(14)),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: t.gap(290)),
                    child: Text(note,
                        key: const ValueKey('sample-note'),
                        textAlign: TextAlign.center,
                        style: t.style(12, _regular, _white60, height: 1.5)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
