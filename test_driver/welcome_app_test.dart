import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';

const _streams = [TimelineStream.dart, TimelineStream.embedder, TimelineStream.gc];

/// Traces the autoplay (two halves, so the timeline buffer never wraps), one cycle of the component
/// showcase (three parts) and a scrub session; writes build/welcome_*.timeline_summary.json and
/// build/welcome_perf.json.
Future<void> main() async {
  final driver = await FlutterDriver.connect();
  try {
    for (final part in ['a', 'b']) {
      final t = await driver.traceAction(() async {
        await Future<void>.delayed(const Duration(milliseconds: 5250));
      }, streams: _streams);
      await TimelineSummary.summarize(t).writeTimelineToFile('welcome_autoplay_$part', pretty: true);
    }

    // showcase: the tour starts after the intro; one cycle is 4 x 3.4 s + 1.2 s
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    for (final part in ['a', 'b', 'c']) {
      final t = await driver.traceAction(() async {
        await Future<void>.delayed(const Duration(milliseconds: 5200));
      }, streams: _streams);
      await TimelineSummary.summarize(t).writeTimelineToFile('welcome_showcase_$part', pretty: true);
    }

    final tape = find.byType('OdometerStrip');
    final scrub = await driver.traceAction(() async {
      for (var i = 0; i < 3; i++) {
        await driver.scroll(tape, -160, 0, const Duration(milliseconds: 900));
        await Future<void>.delayed(const Duration(milliseconds: 700));
        await driver.scroll(tape, 220, 0, const Duration(milliseconds: 900));
        await Future<void>.delayed(const Duration(milliseconds: 700));
      }
    }, streams: _streams);
    await TimelineSummary.summarize(scrub).writeTimelineToFile('welcome_scrub', pretty: true);

    final metrics = await driver.requestData('metrics');
    await File('build/welcome_perf.json').writeAsString(const JsonEncoder.withIndent(' ').convert(jsonDecode(metrics)));
    stdout.writeln('PERF metrics $metrics');
  } finally {
    await driver.close();
  }
}
