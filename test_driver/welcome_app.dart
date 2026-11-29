// App entry for performance measurement of the welcome screen with flutter_driver:
// flutter drive --profile --target=test_driver/welcome_app.dart --driver=test_driver/welcome_app_test.dart -d <device>
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_driver/driver_extension.dart';
import 'package:motorcyclecare/screens/auth/welcome_screen.dart';
import 'package:motorcyclecare/state/app_state.dart';
import 'package:motorcyclecare/theme/app_theme.dart';

void main() {
  Duration? firstFrame;
  final start = DateTime.now();
  enableFlutterDriverExtension(handler: (message) async {
    if (message == 'metrics') {
      final view = WidgetsBinding.instance.platformDispatcher.views.first;
      return jsonEncode({
        'first_frame_ms': firstFrame?.inMilliseconds,
        'asset_load_ms': WelcomeScreen.debugAssetLoadTime?.inMilliseconds,
        'decoded_image_bytes': WelcomeScreen.debugDecodedBytes,
        'device_pixel_ratio': view.devicePixelRatio,
        'logical_size': '${view.physicalSize.width / view.devicePixelRatio}x${view.physicalSize.height / view.devicePixelRatio}',
      });
    }
    return '';
  });
  WelcomeScreen.autoplayedThisSession = false;
  runApp(AppScope(
    state: AppState.seeded(),
    child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildAppTheme(), home: const WelcomeScreen()),
  ));
  SchedulerBinding.instance.addPostFrameCallback((_) => firstFrame = DateTime.now().difference(start));
}
