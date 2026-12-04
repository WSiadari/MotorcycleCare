import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:motorcyclecare/models/models.dart';
import 'package:motorcyclecare/screens/owner/profile_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/utils/format.dart';

import 'profile_support.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  /// Replaces the camera/gallery picker for one test, then restores it.
  void usePicker(Future<XFile?> Function(ImageSource source) picker) {
    final original = profilePhotoPicker;
    profilePhotoPicker = picker;
    addTearDown(() => profilePhotoPicker = original);
  }

  group('Band', () {
    testWidgets('shows the name, the email and "Owner · 1 motorcycle · since …"', (tester) async {
      final app = await pumpProfile(tester);
      final me = app.currentUser! as MotorcycleOwner;
      expect(find.text(me.fullName), findsWidgets, reason: 'the band and the name field');
      expect(find.text(me.email), findsOneWidget);
      expect(
        find.text('${UserRole.owner.label} · 1 motorcycle · since ${fmtMonthYear(me.createdAt!)}'),
        findsOneWidget,
      );
      expect(tester.widget<Text>(find.byKey(const ValueKey('profile-role-line'))).data,
          '${UserRole.owner.label} · 1 motorcycle · since Feb 2026');
    });

    testWidgets('without a photo: the initials, and the avatar says "Add profile photo"', (tester) async {
      await pumpProfile(tester);
      expect(find.text(initials('Rizky Yudha')), findsOneWidget);
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Add profile photo'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('Photo sheet', () {
    testWidgets('the avatar opens the sheet: take, choose, and no "Remove photo" without a photo', (tester) async {
      await pumpProfile(tester);
      await tester.tap(find.byKey(const ValueKey('profile-avatar')));
      await settle(tester, rounds: 2);
      expect(find.text('Profile photo'), findsOneWidget);
      expect(find.text('Take photo'), findsOneWidget);
      expect(find.text('Choose from gallery'), findsOneWidget);
      expect(find.text('Remove photo'), findsNothing);
    });

    testWidgets('after a photo is stored: the image, "Remove photo", and removing brings the initials back',
        (tester) async {
      final app = await pumpProfile(tester);
      final file = (await tester.runAsync(() => writeTestPhoto('avatar.png')))!;
      await tester.runAsync(() async {
        expect(await app.updateMyPhoto(localPath: file.path, fileName: 'avatar.png'), isNull);
      });
      await settle(tester, rounds: 3);
      expect(find.byType(Image), findsWidgets, reason: 'the avatar shows the photo');
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Change profile photo'), findsOneWidget);
      semantics.dispose();

      await tester.tap(find.byKey(const ValueKey('profile-avatar')));
      await settle(tester, rounds: 2);
      expect(find.text('Remove photo'), findsOneWidget);
      await tester.tap(find.text('Remove photo'));
      await settle(tester, rounds: 3);
      expect(app.currentUser!.avatarPath, isNull);
      expect(find.byType(Image), findsNothing);
      expect(find.text(initials('Rizky Yudha')), findsOneWidget);
      expect(find.text('Photo removed.'), findsOneWidget);
    });

    testWidgets('a wrong file type shows the validation message', (tester) async {
      await pumpProfile(tester);
      final gif = (await tester.runAsync(() => writeTestPhoto('avatar.gif')))!;
      usePicker((_) async => XFile(gif.path, name: 'avatar.gif'));
      await tester.tap(find.byKey(const ValueKey('profile-avatar')));
      await settle(tester, rounds: 2);
      await tester.tap(find.text('Take photo'));
      await settle(tester, rounds: 2);
      expect(find.text('Use a JPG, PNG, WEBP or HEIC photo.'), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-error')), findsOneWidget);
    });

    testWidgets('a picker that cannot open shows the permission message', (tester) async {
      await pumpProfile(tester);
      usePicker((_) async => throw PlatformException(code: 'no_camera'));
      await tester.tap(find.byKey(const ValueKey('profile-avatar')));
      await settle(tester, rounds: 2);
      await tester.tap(find.text('Take photo'));
      await settle(tester, rounds: 2);
      expect(find.text('Could not open the camera or gallery. Check the app permission.'), findsOneWidget);
    });

    testWidgets('cancelling the picker changes nothing', (tester) async {
      final app = await pumpProfile(tester);
      usePicker((_) async => null);
      await tester.tap(find.byKey(const ValueKey('profile-avatar')));
      await settle(tester, rounds: 2);
      await tester.tap(find.text('Choose from gallery'));
      await settle(tester, rounds: 2);
      expect(app.currentUser!.avatarPath, isNull);
      expect(find.byKey(const ValueKey('profile-error')), findsNothing);
    });
  });

  group('Personal information', () {
    testWidgets('a 2-letter name shows the error; a valid save shows "Profile saved."', (tester) async {
      final app = await pumpProfile(tester);
      await tester.enterText(find.byKey(const ValueKey('profile-name')), 'Ri');
      await tester.tap(find.byKey(const ValueKey('profile-save')));
      await settle(tester, rounds: 2);
      expect(find.text('Enter your full name.'), findsOneWidget);
      expect((app.currentUser! as MotorcycleOwner).fullName, 'Rizky Yudha');

      await tester.enterText(find.byKey(const ValueKey('profile-name')), 'Rizky Yudha Putra');
      await tester.tap(find.byKey(const ValueKey('profile-save')));
      await settle(tester, rounds: 2);
      expect(find.text('Profile saved.'), findsOneWidget);
      expect((app.currentUser! as MotorcycleOwner).fullName, 'Rizky Yudha Putra');
    });
  });

  group('Settings', () {
    testWidgets('the switch saves the reminder setting right away', (tester) async {
      final app = await pumpProfile(tester);
      expect((app.currentUser! as MotorcycleOwner).notificationEnabled, isTrue);
      await tester.tap(find.byKey(const ValueKey('profile-switch')));
      await settle(tester, rounds: 2);
      expect((app.currentUser! as MotorcycleOwner).notificationEnabled, isFalse);
    });

    testWidgets('"Log out" opens the log out sheet', (tester) async {
      await pumpProfile(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('profile-logout')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('profile-logout')));
      await tester.pumpAndSettle();
      expect(find.text('Log out?'), findsOneWidget);
      expect(find.text('Stay logged in'), findsOneWidget);
    });
  });

  group('AppState', () {
    test('updateMyPhoto and removeMyPhoto keep currentUser.avatarPath in step', () async {
      final app = AppState.seeded();
      await app.login('rizky@mail.com', 'rizky123');
      final dir = await Directory.systemTemp.createTemp('profile_state');
      final file = File('${dir.path}/me.png')..writeAsBytesSync([1, 2, 3]);
      expect(app.currentUser!.avatarPath, isNull);
      expect(await app.myPhotoUrl(), isNull);

      expect(await app.updateMyPhoto(localPath: file.path, fileName: 'me.png'), isNull);
      expect(app.currentUser!.avatarPath, file.path);
      expect(await app.myPhotoUrl(), file.path);

      expect(await app.removeMyPhoto(), isNull);
      expect(app.currentUser!.avatarPath, isNull);
      expect(await app.myPhotoUrl(), isNull);
    });
  });
}
