import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/data/mock_backend.dart';
import 'package:motorcyclecare/data/mock_data.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/dashboard_theme.dart';
import 'package:motorcyclecare/screens/owner/receipt_viewer.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/utils/format.dart';

import 'receipt_viewer_support.dart';

double _contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final la = lum(a), lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// [fg] with its alpha laid over [bg].
Color _over(Color fg, Color bg) => Color.lerp(bg, fg.withValues(alpha: 1), fg.a)!;

Finder _key(String k) => find.byKey(ValueKey(k));

String _text(WidgetTester tester, Finder f) => tester.widget<Text>(f).data!;

ServiceRecord _photo(AppState app, {String id = 'r2'}) => demoRecord(app, id,
    receipt: ServiceReceipt(recordId: id, fileName: 'nota_ahass_140626.jpg', localPath: receiptPhoto));

ServiceRecord _online(AppState app) => demoRecord(app, 'r2',
    receipt: const ServiceReceipt(recordId: 'r2', fileName: 'nota.jpg', storagePath: 'r2/nota.jpg'));

ZoomableReceiptState _zoom(WidgetTester tester) => tester.state<ZoomableReceiptState>(find.byType(ZoomableReceipt));

double _hintOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(find.ancestor(of: _key('zoom-hint'), matching: find.byType(AnimatedOpacity)))
    .opacity;

Future<void> _doubleTap(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tapAt(at);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('route', () {
    testWidgets('opens full screen (not a bottom sheet); the close button closes it', (tester) async {
      final log = RouteLog();
      await pumpReceipt(tester, build: (app) => demoRecord(app, 'r2'), observers: [log]);
      expect(log.pushed.last, '/receipt');
      final route = ModalRoute.of(tester.element(find.byType(ReceiptViewer)))!;
      expect(route, isA<PageRoute<void>>());
      expect((route as PageRoute).fullscreenDialog, isTrue);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.getSize(_key('close-receipt')), const Size(48, 48));
      expect(find.byTooltip('Close receipt'), findsOneWidget);
      await tester.tap(_key('close-receipt'));
      await settle(tester, rounds: 2);
      expect(find.byType(ReceiptViewer), findsNothing);
    });

    testWidgets('back closes it', (tester) async {
      await pumpReceipt(tester, build: (app) => demoRecord(app, 'r2'));
      // Android back
      await tester.binding.handlePopRoute();
      await settle(tester, rounds: 2);
      expect(find.byType(ReceiptViewer), findsNothing);
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets('title and the record: workshop, or "Self-service"', (tester) async {
      await pumpReceipt(tester, build: (app) => demoRecord(app, 'r2'));
      expect(find.text(ReceiptViewer.title), findsOneWidget);
      expect(_text(tester, _key('receipt-subtitle')), '14 Jun 2026 · AHASS Sudirman · 4,200 km');

      await pumpReceipt(tester, build: (app) => demoRecord(app, 'r3'));
      expect(_text(tester, _key('receipt-subtitle')), '5 Aug 2026 · Self-service · 4,700 km');
    });
  });

  group('photo', () {
    testWidgets('the local image in an InteractiveViewer, 1 to 5 times, labelled; the file name under it',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpReceipt(tester, build: _photo);
      final viewer = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      expect(viewer.minScale, 1);
      expect(viewer.maxScale, 5);
      expect(tester.widget<Image>(_key('receipt-image')).fit, BoxFit.contain);
      expect(find.bySemanticsLabel('Receipt photo, 14 June 2026, AHASS Sudirman'), findsOneWidget);
      expect(_text(tester, _key('receipt-file')), 'nota_ahass_140626.jpg');
      // 20 dp at the sides at 1 time
      expect(tester.getRect(_key('receipt-image')).left, closeTo(20, 0.5));
      handle.dispose();
    });

    testWidgets('a double tap zooms to 2.5 on the tapped point and back to 1', (tester) async {
      await pumpReceipt(tester, build: _photo);
      expect(_zoom(tester).scale, 1);
      final at = tester.getCenter(_key('receipt-image')) + const Offset(40, -60);
      await _doubleTap(tester, at);
      expect(_zoom(tester).scale, closeTo(2.5, 0.01));
      // the tapped point stays where it was
      final m = _zoom(tester).transform.value;
      final viewport = tester.getTopLeft(find.byType(InteractiveViewer));
      final local = at - viewport;
      final scene = _zoom(tester).transform.toScene(local);
      expect(MatrixUtils.transformPoint(m, scene).dx, closeTo(local.dx, 0.5));
      await _doubleTap(tester, at);
      expect(_zoom(tester).scale, closeTo(1, 0.01));
    });

    testWidgets('the hint shows on opening and goes when the photo is zoomed', (tester) async {
      await pumpReceipt(tester, build: _photo);
      expect(find.text(ZoomableReceipt.hint), findsOneWidget);
      expect(_hintOpacity(tester), 1);
      await _doubleTap(tester, tester.getCenter(_key('receipt-image')));
      expect(_hintOpacity(tester), 0);
    });

    testWidgets('the hint goes by itself after 2.5 s; after 1 s with reduced motion', (tester) async {
      await pumpReceipt(tester, build: _photo);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(_hintOpacity(tester), 1);
      await tester.pump(const Duration(milliseconds: 1000));
      expect(_hintOpacity(tester), 0);

      await pumpReceipt(tester, build: _photo, reducedMotion: true);
      await tester.pump(const Duration(milliseconds: 700));
      expect(_hintOpacity(tester), 0);
    });

    testWidgets('online: loading, then the error with Try again, which asks for the link again', (tester) async {
      final backend = _SlowLinks();
      await pumpReceipt(tester, build: _online, backend: backend);
      expect(find.text('Loading receipt…'), findsOneWidget);
      expect(backend.links, hasLength(1));
      // no signed link: the receipt can't be loaded
      backend.links.last.complete(null);
      await tester.pump();
      expect(find.text("Couldn't load the receipt. Check your connection."), findsOneWidget);
      expect(_text(tester, _key('receipt-file')), 'nota.jpg');
      expect(tester.getSize(_key('receipt-retry')).height, greaterThanOrEqualTo(48));
      await tester.tap(_key('receipt-retry'));
      await tester.pump();
      expect(find.text('Loading receipt…'), findsOneWidget);
      expect(backend.links, hasLength(2));
      backend.links.last.completeError(Exception('offline'));
      await tester.pump();
      expect(_key('receipt-error'), findsOneWidget);
    });

    testWidgets('a local file that is gone falls back to the sample receipt', (tester) async {
      await pumpReceipt(tester,
          build: (app) => demoRecord(app, 'r2',
              receipt:
                  const ServiceReceipt(recordId: 'r2', fileName: 'gone.jpg', localPath: 'test/fixtures/gone.jpg')));
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(_key('sample-card'), findsOneWidget);
    });
  });

  group('sample receipt', () {
    testWidgets('pill, lines with the example prices, total, note; no zoom', (tester) async {
      final app = await pumpReceipt(tester, build: (app) => demoRecord(app, 'r2'));
      final r = demoRecord(app, 'r2');
      expect(find.text('Sample receipt · demo data'), findsOneWidget);
      expect(find.text('AHASS Sudirman'), findsOneWidget);
      final type = app.catalogOf(app.selected!).motorcycleType;
      var total = 0;
      for (final k in r.componentKeys) {
        final price = MockData.samplePrice(type, k);
        total += price;
        expect(find.text(MockData.receiptLabels[k] ?? k), findsOneWidget);
        expect(find.text(fmtRupiah(price)), findsWidgets);
      }
      expect(find.text('Labour'), findsOneWidget);
      total += MockData.labourFee;
      expect(_text(tester, _key('sample-total')), fmtRupiah(total));
      expect(tester.widget<Text>(_key('sample-total')).style!.color, DashColors.link);
      expect(find.text('Example prices for the demo. A real receipt is the photo attached to the service.'),
          findsOneWidget);
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(_key('receipt-file'), findsNothing);
    });

    testWidgets('self-service: "Self service", no labour', (tester) async {
      await pumpReceipt(tester, build: (app) => demoRecord(app, 'r3'));
      expect(find.text('Self service'), findsOneWidget);
      expect(find.text('Labour'), findsNothing);
    });
  });

  testWidgets('no share, save, download, export or print anywhere in the viewer', (tester) async {
    for (final build in [_photo, (AppState app) => demoRecord(app, 'r2'), _online]) {
      await pumpReceipt(tester, build: build);
      final viewer = find.byType(ReceiptViewer);
      for (final word in ['Share', 'Save', 'Download', 'Export', 'Print', 'PDF']) {
        expect(find.descendant(of: viewer, matching: find.textContaining(word)), findsNothing, reason: word);
      }
      // the only button is close (and Try again on the error)
      final buttons = find.descendant(of: viewer, matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
      expect(tester.widgetList(buttons).every((w) => w.key == const ValueKey('receipt-retry')), isTrue);
      expect(find.descendant(of: viewer, matching: find.byType(IconButton)), findsNothing);
    }
  });

  group('layout', () {
    for (final size in const [Size(320, 640), Size(360, 780), Size(412, 915)]) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets('${size.width.round()}x${size.height.round()} text $scale: no overflow, nothing cut',
            (tester) async {
          for (final build in [(AppState app) => demoRecord(app, 'r2'), _photo]) {
            await pumpReceipt(tester, size: size, textScale: scale, build: build);
            expect(tester.takeException(), isNull);
            for (final p in tester.renderObjectList<RenderParagraph>(
                find.descendant(of: find.byType(ReceiptViewer), matching: find.byType(RichText)))) {
              expect(p.didExceedMaxLines, isFalse);
              expect(p.overflow, isNot(TextOverflow.ellipsis));
            }
          }
        });
      }
    }
  });

  testWidgets('focus order: close, title, then the receipt', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpReceipt(tester, build: _photo);
    final close = tester.getRect(_key('close-receipt'));
    final title = tester.getRect(find.text(ReceiptViewer.title));
    final image = tester.getRect(_key('receipt-image'));
    expect(close.left, lessThan(title.left));
    expect(title.bottom, lessThan(image.top));
    handle.dispose();
  });

  test('text contrast on the viewer reaches AA (4.5:1)', () {
    const bg = Color(0xFF111211);
    final hintBg = _over(Colors.white.withValues(alpha: 0.12), bg);
    const amber = Color(0xFFF2B652);
    final pillBg = _over(amber.withValues(alpha: 0.16), bg);
    final pairs = {
      'title': (Colors.white, bg),
      'subtitle (70 %)': (_over(Colors.white.withValues(alpha: 0.7), bg), bg),
      'file name and note (60 %)': (_over(Colors.white.withValues(alpha: 0.6), bg), bg),
      'hint (85 % on 12 %)': (_over(Colors.white.withValues(alpha: 0.85), hintBg), hintBg),
      'sample pill': (amber, pillBg),
      'Try again': (amber, bg),
      'error and loading text': (_over(Colors.white.withValues(alpha: 0.85), bg), bg),
      'card labels': (DashColors.secondary, DashColors.card),
      'card total': (DashColors.link, DashColors.card),
    };
    for (final MapEntry(key: what, value: (fg, bg)) in pairs.entries) {
      expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: what);
    }
  });
}

/// The demo backend whose signed links come when the test completes them.
class _SlowLinks extends MockBackend {
  final links = <Completer<String?>>[];

  @override
  Future<String?> receiptUrl(ServiceReceipt receipt) {
    final c = Completer<String?>();
    links.add(c);
    return c.future;
  }
}
