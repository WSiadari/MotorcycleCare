import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Runs before every test file (Flutter picks this file up by its name).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await _preloadAppFonts();
  if (goldenFileComparator case final LocalFileComparator local) {
    goldenFileComparator = _TolerantComparator(local.basedir.resolve('_'));
  }
  await testMain();
}

/// The app's fonts come from assets/fonts through google_fonts, which loads
/// them on first use. When a load finishes the engine sends "fontsChange",
/// and if that lands while a test is ending, Flutter reports "An animation is
/// still running even after the widget tree was disposed". Loading every
/// weight once here, before any test, means it never lands mid-test.
Future<void> _preloadAppFonts() async {
  final changed = Completer<void>();
  void onChange() {
    if (!changed.isCompleted) changed.complete();
  }

  PaintingBinding.instance.systemFonts.addListener(onChange);
  // only the weights shipped in assets/fonts (others would be downloaded)
  for (final w in [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700, FontWeight.w800]) {
    GoogleFonts.plusJakartaSans(fontWeight: w);
  }
  for (final w in [FontWeight.w400, FontWeight.w500]) {
    GoogleFonts.jetBrainsMono(fontWeight: w);
  }
  await GoogleFonts.pendingFonts();
  await changed.future.timeout(const Duration(seconds: 2), onTimeout: () {});
  // let the scheduled relayout frame run now, outside any test
  await Future<void>.delayed(const Duration(milliseconds: 50));
  PaintingBinding.instance.systemFonts.removeListener(onChange);
}

/// Goldens are drawn on whichever computer runs the tests. Different machines
/// and Flutter builds smooth rounded corners slightly differently (about
/// 0.1-0.3 % of pixels), which is not a change in the app. Allow up to 0.5 %;
/// a real layout or text change differs by far more.
class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(super.testFile);

  static const _tolerance = 0.005;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(imageBytes, await getGoldenBytes(golden));
    if (result.passed || result.diffPercent <= _tolerance) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}
