import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/output_mode.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/wav_player.dart';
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

const _result = TranscriptResult(
  raw: 'roh',
  normalized: 'Roher Satz.',
  candidates: ['Alternative eins.'],
  confidence: 0.9,
);

void main() {
  testWidgets('review: nothing plays before Speak; Speak plays the WAV',
      (tester) async {
    final player = RecordingWavPlayer();
    final wavs = <Uint8List?>[Uint8List.fromList([1, 2, 3])];
    await tester.pumpWidget(_wrap(ResultScreen(
      result: _result,
      mode: OutputMode.review,
      player: player,
      onSpeak: (text) async => wavs.removeAt(0),
      onCancel: () {},
      onBack: () {},
    )));
    await tester.pump();
    expect(player.played, isEmpty, reason: 'mode 2: no audio before Speak');

    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    expect(player.played, hasLength(1), reason: 'the WAV bytes are played');
  });

  testWidgets('direct: plays automatically once', (tester) async {
    final player = RecordingWavPlayer();
    await tester.pumpWidget(_wrap(ResultScreen(
      result: _result,
      mode: OutputMode.direct,
      player: player,
      onSpeak: (text) async => Uint8List.fromList([9]),
      onCancel: () {},
      onBack: () {},
    )));
    await tester.pumpAndSettle();
    expect(player.played, hasLength(1), reason: 'mode 1 plays at once (Z-06)');
  });

  testWidgets('display-only: never plays', (tester) async {
    final player = RecordingWavPlayer();
    var speakCalls = 0;
    await tester.pumpWidget(_wrap(ResultScreen(
      result: _result,
      mode: OutputMode.displayOnly,
      player: player,
      onSpeak: (text) async {
        speakCalls++;
        return Uint8List.fromList([9]);
      },
      onCancel: () {},
      onBack: () {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('Sprechen'), findsNothing);
    expect(player.played, isEmpty);
    expect(speakCalls, 0);
  });

  testWidgets('Stop stops the playback', (tester) async {
    final player = RecordingWavPlayer();
    final synthDone = Completer<void>();
    await tester.pumpWidget(_wrap(ResultScreen(
      result: _result,
      mode: OutputMode.review,
      player: player,
      onSpeak: (text) async {
        await synthDone.future; // synthesis still running → Stop is visible
        return Uint8List.fromList([9]);
      },
      onCancel: () {},
      onBack: () {},
    )));
    await tester.tap(find.text('Sprechen'));
    await tester.pump();
    await tester.tap(find.text('Stopp'));
    await tester.pump();
    expect(player.stopCalls, greaterThanOrEqualTo(1),
        reason: 'Stop must stop the WAV playback (Z-20)');
    synthDone.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('null WAV (system voice already spoke): no player call',
      (tester) async {
    final player = RecordingWavPlayer();
    await tester.pumpWidget(_wrap(ResultScreen(
      result: _result,
      mode: OutputMode.review,
      player: player,
      onSpeak: (text) async => null,
      onCancel: () {},
      onBack: () {},
    )));
    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    expect(player.played, isEmpty,
        reason: 'null means the platform voice spoke directly');
  });

  testWidgets('Stop halts the system voice (flutter_tts path), not only WAV',
      (tester) async {
    final player = RecordingWavPlayer();
    final voiceStops = <int>[];
    final synthDone = Completer<void>();
    await tester.pumpWidget(_wrap(ResultScreen(
      result: _result,
      mode: OutputMode.review,
      player: player,
      onSpeak: (text) async {
        await synthDone.future; // the platform voice is speaking
        return null; // system voice: no WAV bytes come back
      },
      onStopPlatformVoice: () async => voiceStops.add(1),
      onCancel: () {},
      onBack: () {},
    )));
    await tester.tap(find.text('Sprechen'));
    await tester.pump();
    await tester.tap(find.text('Stopp'));
    await tester.pump();
    expect(voiceStops, hasLength(1),
        reason: 'Stop must halt the platform voice too (Z-20)');
    synthDone.complete();
    await tester.pumpAndSettle();
  });
}
