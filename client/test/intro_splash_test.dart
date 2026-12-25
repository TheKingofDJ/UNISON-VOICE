import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

import 'package:unison_voice/ui/intro_splash.dart';

/// Failing factory: the video platform code is unavailable in widget tests —
/// the splash must fall through immediately (never blocks startup).
Future<VideoPlayerController?> _failingFactory() async {
  throw StateError('no video platform in tests');
}

Widget _wrap(Widget child) => MaterialApp(home: child);

void main() {
  testWidgets('failing video init falls through to the app immediately',
      (tester) async {
    await tester.pumpWidget(_wrap(IntroSplash(
      child: const Text('APP'),
      controllerFactory: _failingFactory,
    )));
    await tester.pump(); // post-frame callback fires
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('APP'), findsOneWidget,
        reason: 'a video failure must never block startup');
  });

  testWidgets('reduce-motion skips the video (static logo, then app)',
      (tester) async {
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: IntroSplash(child: const Text('APP')),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(VideoPlayer), findsNothing,
        reason: 'reduce-motion must not start the video');
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('APP'), findsOneWidget);
  });

  testWidgets('null controller factory skips the video', (tester) async {
    await tester.pumpWidget(_wrap(IntroSplash(
      child: const Text('APP'),
      controllerFactory: () async => null,
    )));
    await tester.pump(); // post-frame callback fires
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('APP'), findsOneWidget);
  });

  testWidgets('timeout fallback: app proceeds even if init never completes',
      (tester) async {
    await tester.pumpWidget(_wrap(IntroSplash(
      child: const Text('APP'),
      // A factory that hangs forever — the 6 s timeout must fire.
      controllerFactory: () => Completer<VideoPlayerController?>().future,
    )));
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('APP'), findsOneWidget,
        reason: 'the 6 s timeout must release the app');
  });

  testWidgets('reveal swaps to the app child', (tester) async {
    await tester.pumpWidget(_wrap(IntroSplash(
      child: const Text('APP'),
      controllerFactory: () async => null,
    )));
    await tester.pump(); // post-frame callback fires
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('APP'), findsOneWidget);
    expect(find.textContaining('UNISON'), findsNothing,
        reason: 'the splash layer is gone after reveal');
  });
}
