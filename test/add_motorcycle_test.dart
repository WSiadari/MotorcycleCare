import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motorcyclecare/data/backend.dart';
import 'package:motorcyclecare/data/mock_backend.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/add_motorcycle_screen.dart';
import 'package:motorcyclecare/screens/owner/dashboard_screen.dart';
import 'package:motorcyclecare/screens/owner/dashboard_theme.dart';
import 'package:motorcyclecare/screens/owner/motorcycles_screen.dart';
import 'package:motorcyclecare/utils/format.dart';

import 'add_motorcycle_support.dart';

const _plateRule = 'Use a valid plate format, for example B 4521 KXR.';

/// WCAG contrast ratio of two opaque colours.
double _contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final la = lum(a), lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// A backend whose saving fails with an error that is not about the plate.
class _Offline extends MockBackend {
  @override
  Future<(Motorcycle, OdometerReading)> addMotorcycle({
    required String ownerId,
    required String catalogId,
    required String plateNumber,
    required int odometerKm,
  }) async =>
      throw const BackendException('No connection. Try again.');
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Form', () {
    testWidgets('the empty form: the band, "Choose from the catalog", odometer 0, Save motorcycle', (tester) async {
      await pumpAdd(tester);
      expect(find.text('Add motorcycle'), findsOneWidget);
      expect(find.text('Register it to start tracking its maintenance.'), findsOneWidget);
      expect(find.text('Which motorcycle?'), findsOneWidget);
      expect(find.text('Choose from the catalog'), findsOneWidget);
      expect(note(tester, 'model-note'), 'From the catalog managed by Admin.');
      expect(find.text('Plate and odometer'), findsOneWidget);
      expect(tester.widget<TextField>(input('odometer')).controller!.text, '0');
      expect(note(tester, 'plate-note'), 'Write it as shown on the plate.');
      expect(note(tester, 'odometer-note'), 'The reading shown today.');
      expect(find.text('Save motorcycle'), findsOneWidget);
      // the old pieces are gone
      expect(find.text('Add Motorcycle'), findsNothing);
      expect(find.text('Filled from catalog'), findsNothing);
      expect(find.text('Motorcycle types come from the catalog managed by Admin.'), findsNothing);
      expect(find.text('Done'), findsNothing);
    });

    testWidgets('the plate takes capitals; the odometer digits only, 6 at most, on a number keyboard', (tester) async {
      await pumpAdd(tester);
      final plate = tester.widget<TextField>(input('plate'));
      expect(plate.textCapitalization, TextCapitalization.characters);
      final odo = tester.widget<TextField>(input('odometer'));
      expect(odo.keyboardType, TextInputType.number);
      await fill(tester, odometer: '12a3456789');
      expect(odo.controller!.text, '123456');
    });

    testWidgets("the keyboard's Next goes from the plate to the odometer, even with the bar between them",
        (tester) async {
      await pumpAdd(tester);
      await choose(tester, 'vario');
      await tester.showKeyboard(input('plate'));
      // the keyboard is up: the bar is lifted above it, between the two fields on the screen
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      await tester.pumpAndSettle();
      await tester.enterText(input('plate'), 'B 1234 ABC');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      final odometer = tester.widget<TextField>(input('odometer'));
      expect(odometer.focusNode!.hasFocus, isTrue);
      tester.view.resetViewInsets();
    });

    testWidgets('Save with nothing chosen: the model error, in red, on the row', (tester) async {
      await pumpAdd(tester);
      await save(tester);
      expect(note(tester, 'model-note'), 'Choose your motorcycle from the catalog.');
      final text = tester.widget<Text>(find.text('Choose your motorcycle from the catalog.'));
      expect(text.style!.color, DashColors.overdue);
      expect(find.text('From the catalog managed by Admin.'), findsNothing);
    });

    testWidgets('card 1 opens the sheet by type; choosing a model closes it and shows it with Change', (tester) async {
      final app = await pumpAdd(tester);
      await save(tester); // the model error goes once a model is chosen
      await tapKey(tester, 'choose-model');
      expect(find.text('Choose your motorcycle'), findsOneWidget);
      // the groups in the order of the types, the empty one (Trail) left out
      final labels = [
        for (final type in MotorcycleType.values)
          if (app.catalog.any((c) => c.motorcycleType == type)) type.label,
      ];
      expect(labels, ['Matic', 'Underbone', 'Sport']);
      final tops = [for (final l in labels) tester.getTopLeft(find.byKey(ValueKey('group-${l.toLowerCase()}'))).dy];
      expect(tops, orderedEquals([...tops]..sort()));
      expect(find.byKey(const ValueKey('group-trail')), findsNothing);
      // inside a group, the catalog's order
      final matic = app.catalog.where((c) => c.motorcycleType == MotorcycleType.matic).toList();
      final rowTops = [for (final c in matic) tester.getTopLeft(byKey('catalog-${c.catalogId}')).dy];
      expect(rowTops, orderedEquals([...rowTops]..sort()));
      expect(find.text('Honda Vario 160'), findsOneWidget);
      expect(find.byKey(const ValueKey('catalog-check')), findsNothing);
      expect(tester.getSize(byKey('catalog-vario')).height, greaterThanOrEqualTo(48));

      await tester.tap(byKey('catalog-vario'));
      await settle(tester, rounds: 2);
      expect(find.text('Choose your motorcycle'), findsNothing);
      expect(find.text('Honda Vario 160'), findsOneWidget);
      expect(find.text('Matic · 2023'), findsOneWidget);
      expect(find.text('Change'), findsOneWidget);
      expect(note(tester, 'model-note'), 'From the catalog managed by Admin.');
      expect(find.byKey(const ValueKey('chosen-photo')), findsOneWidget); // matic has a picture
      expect(tester.getSize(byKey('change-model')).height, greaterThanOrEqualTo(48));

      // Change opens the sheet again, the chosen model ticked
      await tapKey(tester, 'change-model');
      expect(find.byKey(const ValueKey('catalog-check')), findsOneWidget);
      final handle = tester.ensureSemantics();
      expect(tester.getSemantics(byKey('catalog-vario')), isSemantics(isSelected: true, isButton: true));
      expect(tester.getSemantics(byKey('catalog-pcx')), isSemantics(isSelected: false, isButton: true));
      handle.dispose();
      await tester.tap(byKey('close-catalog'));
      await settle(tester, rounds: 2);
      expect(find.text('Choose your motorcycle'), findsNothing);
      expect(find.text('Honda Vario 160'), findsOneWidget);
    });

    testWidgets('a type without a picture shows the motorbike box', (tester) async {
      await pumpAdd(tester);
      await choose(tester, 'supra');
      expect(find.text('Underbone · 2022'), findsOneWidget);
      expect(find.byKey(const ValueKey('chosen-picture')), findsOneWidget);
      expect(find.byKey(const ValueKey('chosen-photo')), findsNothing);
    });

    testWidgets('an empty plate and a bad plate show the plate rule', (tester) async {
      await pumpAdd(tester);
      await choose(tester, 'vario');
      await save(tester);
      expect(note(tester, 'plate-note'), _plateRule);
      await fill(tester, plate: 'XX');
      expect(note(tester, 'plate-note'), 'Write it as shown on the plate.'); // typing clears it
      await save(tester);
      expect(note(tester, 'plate-note'), _plateRule);
    });

    testWidgets('a plate already registered shows that message on the plate', (tester) async {
      await pumpAdd(tester);
      await choose(tester, 'vario');
      await fill(tester, plate: 'B 4521 KXR', odometer: '1500');
      await save(tester);
      expect(note(tester, 'plate-note'), 'Plate B 4521 KXR is already registered in MotorcycleCare.');
      expect(find.byKey(const ValueKey('error-banner')), findsNothing);
    });

    testWidgets('an odometer over 500,000 is too high; an empty one asks for the reading', (tester) async {
      await pumpAdd(tester);
      await choose(tester, 'vario');
      await fill(tester, plate: 'B 1234 ABC', odometer: '500001');
      await save(tester);
      expect(note(tester, 'odometer-note'), 'That number looks too high.');
      await fill(tester, odometer: '');
      await save(tester);
      expect(note(tester, 'odometer-note'), 'Enter the odometer reading in km.');
    });

    testWidgets('another error shows in the banner under the band', (tester) async {
      await pumpAdd(tester, backend: _Offline());
      await choose(tester, 'vario');
      await fill(tester, plate: 'B 1234 ABC', odometer: '1500');
      await save(tester);
      expect(find.byKey(const ValueKey('error-banner')), findsOneWidget);
      expect(find.text('No connection. Try again.'), findsOneWidget);
      expect(note(tester, 'plate-note'), 'Write it as shown on the plate.');
    });

    testWidgets('the back button pops the screen', (tester) async {
      await pumpAdd(tester);
      expect(tester.getSize(byKey('back')).width, greaterThanOrEqualTo(48));
      await tester.tap(byKey('back'));
      await settle(tester, rounds: 3);
      expect(find.byType(AddMotorcycleScreen), findsNothing);
      expect(find.byType(MotorcyclesScreen), findsOneWidget);
    });
  });

  group('Saved', () {
    testWidgets('a valid save shows the saved state; Go to dashboard; Add another motorcycle', (tester) async {
      final app = await pumpAdd(tester);
      await choose(tester, 'vario');
      await fill(tester, plate: 'b 1234 abc', odometer: '1500');
      await save(tester);
      final n = app.rulesForCatalog('vario').length;
      expect(n, greaterThan(0));
      expect(find.text('Honda Vario 160 saved'), findsOneWidget);
      expect(find.text('B 1234 ABC · ${fmtKm(1500)}'), findsOneWidget);
      expect(find.text('$n parts are now tracked, using the Admin service rules for the Vario 160 (Matic).'),
          findsOneWidget);
      expect(app.selected!.plateNumber, 'B 1234 ABC');
      expect(find.text('Save motorcycle'), findsNothing);

      // Add another motorcycle: the empty form again
      await tapKey(tester, 'add-another');
      expect(find.text('Choose from the catalog'), findsOneWidget);
      expect(tester.widget<TextField>(input('plate')).controller!.text, '');
      expect(tester.widget<TextField>(input('odometer')).controller!.text, '0');

      // a second one, then Go to dashboard replaces this screen with the dashboard
      await choose(tester, 'r15');
      await fill(tester, plate: 'B 99 XY', odometer: '0');
      await save(tester);
      expect(find.text('Yamaha R15 saved'), findsOneWidget);
      await tapKey(tester, 'go-to-dashboard');
      await settle(tester, rounds: 3);
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(find.byType(AddMotorcycleScreen), findsNothing);
    });

    testWidgets('a model without service rules says so', (tester) async {
      final app = await pumpAdd(tester);
      final empty = app.catalog.where((c) => app.rulesForCatalog(c.catalogId).isEmpty).firstOrNull;
      if (empty == null) return; // every model of the demo catalog has rules
      await choose(tester, empty.catalogId);
      await fill(tester, plate: 'B 1234 ABC', odometer: '10');
      await save(tester);
      expect(
          find.text('This model has no service rules yet. Admin can add them in Maintenance Rules.'), findsOneWidget);
    });
  });

  group('Layout', () {
    for (final size in const [Size(320, 640), Size(360, 780), Size(412, 915)]) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets('${size.width.round()} x ${size.height.round()}, text ${(scale * 100).round()} %: no overflow',
            (tester) async {
          await pumpAdd(tester, size: size, textScale: scale);
          expect(tester.takeException(), isNull);
          await save(tester);
          expect(tester.takeException(), isNull);
          await choose(tester, 'vario');
          expect(tester.takeException(), isNull);
          // the picture and Change stay in the row; the name wraps if it must
          final row = tester.getRect(byKey('chosen-model'));
          expect(row.contains(tester.getRect(byKey('chosen-picture')).center), isTrue);
          expect(tester.getRect(byKey('change-model')).right, lessThanOrEqualTo(row.right + 0.5));
          expect(tester.getSize(byKey('save')).height, greaterThanOrEqualTo(48));
          await tapKey(tester, 'chosen-model');
          expect(tester.takeException(), isNull);
          await tester.tap(byKey('close-catalog'));
          await settle(tester, rounds: 2);
          await fill(tester, plate: 'B 1234 ABC', odometer: '1500');
          await save(tester);
          expect(find.text('Honda Vario 160 saved'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('the bottom bar stays above the keyboard', (tester) async {
      await pumpAdd(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      await tester.pump();
      expect(tester.getRect(byKey('save')).bottom, lessThanOrEqualTo(780 - 300));
      tester.view.resetViewInsets();
    });
  });

  test('contrast: the texts reach AA (4.5:1)', () {
    final pairs = {
      'title on the band': (Colors.white, DashColors.hero),
      'subtitle on the band (72 %)': (Color.alphaBlend(DashColors.onHero72, DashColors.hero), DashColors.hero),
      'help lines': (DashColors.secondary, DashColors.card),
      'errors': (DashColors.overdue, DashColors.card),
      'Change, Add another': (DashColors.link, DashColors.card),
      'Save button': (Colors.white, DashColors.accent),
      'model name in the sheet, chosen': (DashColors.ink, DashColors.accentSoft),
      'group label on the sheet': (DashColors.secondary, DashColors.page),
      'saved card text': (DashColors.muted, DashColors.card),
    };
    for (final MapEntry(key: name, value: (fg, bg)) in pairs.entries) {
      expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: name);
    }
  });
}
