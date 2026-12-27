import 'dart:typed_data';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/output_mode.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/wav_player.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/ui/result_screen.dart';

Widget _wrap(Widget child) => MaterialApp(
      locale: const Locale('de'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('de'), Locale('en')],
      home: child,
    );

void _tallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(420, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

TranscriptResult _result() => const TranscriptResult(
      raw: 'zwei brötchen bitte',
      normalized: 'Zwei Brötchen bitte.',
      candidates: ['Zwei Brötchen bitte.', 'Zwei Brötchen?'],
      confidence: 0.8,
    );

void main() {
  testWidgets('mode 2: audio plays only after Speak, Stop cancels', (tester) async {
    _tallViewport(tester);
    final player = RecordingWavPlayer();
    final wav = Uint8List.fromList(List.generate(16, (i) => i));
    var speakCalls = 0;
    // Playback "in progress" so the button stays in the Stopp state.
    final playback = Completer<void>();

    await tester.pumpWidget(_wrap(ResultScreen(
      result: _result(),
      mode: OutputMode.review,
      player: RecordingWavPlayer(),
      onSpeak: (_) async {
        speakCalls++;
        await player.playWav(wav);
        await playback.future;
      return null;
      },
      onCancel: () async {
        await player.stop();
        playback.complete();
      },
      onBack: () {},
    )));

    // Nothing played before the user confirms (Z-06).
    expect(player.played, isEmpty);
    expect(speakCalls, 0);

    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    expect(speakCalls, 1);
    expect(player.played.length, 1);

    // Tap again while "speaking": the button shows Stopp and cancels (Z-20).
    await tester.tap(find.text('Stopp'));
    await tester.pumpAndSettle();
    expect(player.stopCalls, 1);
  });

  testWidgets('mode 3: never plays, no audio actions at all', (tester) async {
    _tallViewport(tester);
    final player = RecordingWavPlayer();
    final wav = Uint8List.fromList(List.generate(16, (i) => i));
    var speakCalls = 0;

    await tester.pumpWidget(_wrap(ResultScreen(
      result: _result(),
      mode: OutputMode.displayOnly,
      player: RecordingWavPlayer(),
      onSpeak: (_) async {
        speakCalls++;
        await player.playWav(wav);
      return null;
      },
      onCancel: () async {},
      onBack: () {},
    )));

    expect(find.byIcon(Icons.play_arrow), findsNothing);
    expect(find.text('Sprechen'), findsNothing);
    expect(player.played, isEmpty);
    expect(speakCalls, 0);
  });

  test('RecordingWavPlayer tracks playing state', () async {
    final player = RecordingWavPlayer();
    expect(player.isPlaying, isFalse);
    await player.playWav(Uint8List.fromList([1, 2, 3]));
    expect(player.isPlaying, isTrue);
    await player.stop();
    expect(player.isPlaying, isFalse);
    expect(player.played.single.length, 3);
  });
}
