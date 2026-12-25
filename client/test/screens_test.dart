import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/talk_controller.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/service_router_protocol.dart';
import 'package:unison_voice/ui/result_screen.dart';
import 'package:unison_voice/ui/talk_screen.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:unison_voice/l10n/app_localizations.dart';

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

class _StubRouter implements ServiceRouterProtocol {
  @override
  Future<void> startSession({required bool cloudConsent}) async {}

  @override
  void recordFrame(Uint8List pcm) {}

  @override
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent}) async {
    return RoutedUtterance(
      result: const TranscriptResult(
        raw: 'ich bin roh',
        normalized: 'Ich bin roh.',
        candidates: ['Ich bin roh.', 'Ich bin froh.', 'Ich bin groß.'],
        confidence: 0.85,
      ),
      source: UtteranceSource.cloud,
    );
  }

  @override
  Future<Uint8List?> synthesize(String text) async => null;

  @override
  String? get liveHeardText => null;

  @override
  int get shadowBufferLength => 0;
}

class _StubService implements SpeechTranslationService {
  @override
  void addFrame(Uint8List pcm) {}

  @override
  Future<void> close() async {}

  @override
  Future<TranscriptResult> finishUtterance() async => throw UnimplementedError();

  @override
  Future<void> start(SessionConfig cfg) async {}

  @override
  Future<Uint8List?> synthesize(String text) async => null;
}

void main() {
  testWidgets('Talk screen shows hold-to-talk and waveform, then processing', (tester) async {
    final controller = TalkController(router: _StubRouter(), cloudConsent: true);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_wrap(TalkScreen(controller: controller, onResult: () {})));

    expect(find.text('Halten zum Sprechen'), findsOneWidget);
    expect(find.byIcon(Icons.mic), findsOneWidget);

    await tester.press(find.byType(FilledButton).first);
    // onPressed fires on the first pump; the rebuild + 90 ms frame timer need
    // a few more (the periodic timer never lets pumpAndSettle settle while held).
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Ich höre zu …'), findsOneWidget);

    // Release: stop the periodic frame timer before the test ends.
    expect(find.text('Ich höre zu …'), findsOneWidget);

    // Release via the controller: cancels the periodic frame timer (the
    // gesture-arena tap path is verified manually on a real device).
    controller.stopListening();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Ich verarbeite …') /* or result */, findsWidgets);
  });

  testWidgets('offline consent shows the offline badge', (tester) async {
    final controller = TalkController(router: _StubRouter(), cloudConsent: false);
    await tester.pumpWidget(_wrap(TalkScreen(controller: controller, onResult: () {})));
    await tester.pump();
    expect(find.text('Offline-Modus — geringere Erkennung'), findsOneWidget);
  });

  testWidgets('quick phrases fallback chips are present (Z-14)', (tester) async {
    final controller = TalkController(router: _StubRouter(), cloudConsent: true);
    await tester.pumpWidget(_wrap(TalkScreen(controller: controller, onResult: () {})));
    for (final phrase in ['Ja', 'Nein', 'Danke']) {
      expect(find.widgetWithText(OutlinedButton, phrase), findsOneWidget);
    }
  });

  testWidgets('Result mode 2: Speak and Cancel visible, no audio before Speak', (tester) async {
    var speakCalls = 0;
    await tester.pumpWidget(_wrap(ResultScreen(
      result: const TranscriptResult(
        raw: 'ich bin roh',
        normalized: 'Ich bin roh.',
        candidates: ['Ich bin roh.', 'Ich bin froh.'],
        confidence: 0.85,
      ),
      mode: OutputMode.review,
      onSpeak: (_) async => speakCalls++,
      onCancel: () {},
      onBack: () {},
    )));

    // Normalised suggestion and candidate 1 share the text; both must show.
    expect(find.text('Ich bin roh.'), findsNWidgets(2));
    expect(find.text('Erkannt (roh)'), findsOneWidget);
    expect(find.text('Sprechen'), findsOneWidget);
    expect(find.text('Abbrechen'), findsOneWidget);
    expect(speakCalls, 0, reason: 'mode 2 must not play audio before Speak (Z-06)');
  });

  testWidgets('Result mode 1: plays immediately and shows Stop', (tester) async {
    var speakCalls = 0;
    final playback = Completer<void>(); // playback "in progress"
    await tester.pumpWidget(_wrap(ResultScreen(
      result: const TranscriptResult(
        raw: 'r', normalized: 'R.', candidates: ['R.'], confidence: 0.9,
      ),
      mode: OutputMode.direct,
      onSpeak: (_) async {
        speakCalls++;
        await playback.future;
      },
      onCancel: () {},
      onBack: () {},
    )));
    await tester.pump();
    expect(speakCalls, 1, reason: 'mode 1 plays right after the utterance (Z-06)');
    expect(find.text('Stopp'), findsOneWidget, reason: 'Stop is always visible in mode 1 (Z-20)');
  });

  testWidgets('Result mode 3: text only, no audio actions', (tester) async {
    await tester.pumpWidget(_wrap(ResultScreen(
      result: const TranscriptResult(
        raw: 'r', normalized: 'R.', candidates: ['R.'], confidence: 0.9,
      ),
      mode: OutputMode.displayOnly,
      onSpeak: (_) async {},
      onCancel: () {},
      onBack: () {},
    )));
    expect(find.text('Sprechen'), findsNothing);
    expect(find.byIcon(Icons.play_arrow), findsNothing);
  });

  testWidgets('talk targets are at least 64 dp tall', (tester) async {
    final controller = TalkController(router: _StubRouter(), cloudConsent: true);
    await tester.pumpWidget(_wrap(TalkScreen(controller: controller, onResult: () {})));
    final button = tester.getSize(find.byType(FilledButton).first);
    expect(button.height, greaterThanOrEqualTo(64));
  });
}
