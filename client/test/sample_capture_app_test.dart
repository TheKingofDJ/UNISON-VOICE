/// Real-app capture flow: the actual AppScope records, the user confirms,
/// and the sample lands in the training store with its audio.
///
/// Covers: first session, a second talk session (turn IDs must be unique
/// across controllers), withdrawing the recordings consent, re-granting and
/// saving again, withdrawing the storage consent.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/app_router.dart';
import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/audio_capture.dart';
import 'package:unison_voice/services/local_store.dart' show InMemoryLocalStore;
import 'package:unison_voice/services/training_store.dart';

/// A fake microphone: emits four real PCM frames after start, stops with the
/// mic. The frames are what the router records — no mocked takeShadow.
class _FakeMic implements AudioCapture {
  final List<void Function(Uint8List pcm)> _listeners = [];
  Timer? _timer;
  int _frame = 0;
  int started = 0;
  int stopped = 0;

  @override
  Future<void> start(void Function(Uint8List pcm) onFrame) async {
    started++;
    _listeners.add(onFrame);
    _timer = Timer.periodic(const Duration(milliseconds: 60), (_) {
      _frame++;
      for (final listener in _listeners) {
        listener(
          Uint8List.fromList(
            List.generate(3200, (i) => (i + _frame * 7) % 256),
          ),
        );
      }
    });
  }

  @override
  Future<void> stop() async {
    stopped++;
    _timer?.cancel();
    _timer = null;
  }
}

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryLocalStore consentStore;
  late MemoryTrainingStore training;
  late _FakeMic mic;
  late ConsentController consent;

  setUp(() {
    // The device-token read must complete in the test binding (AppScope
    // loads the identity before it builds the capture service).
    FlutterSecureStorage.setMockInitialValues({});
    consentStore = InMemoryLocalStore();
    training = MemoryTrainingStore();
    mic = _FakeMic();
    consent = ConsentController(consentStore);
    // The fake mic's periodic frame timer must not outlive the test.
    addTearDown(mic.stop);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      AppScope(
        store: consentStore,
        consent: consent,
        training: training,
        capture: mic,
      ),
    );
    await tester.pumpAndSettle();
    // Re-assert: the async store init may rebuild the tree after the first
    // frame, and the view resets to the test default on some paths.
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle();
  }

  Future<void> grantConsent(WidgetTester tester) async {
    // Grant via the controller: the app's consent controller IS this
    // instance, and the listeners update the UI.
    await consent.setStoreAllowed(true);
    await consent.setRecordingsAllowed(true);
    await tester.pumpAndSettle();
    // The CTA: the cloud switch stays off → offline start.
    await tester.tap(find.text('Weiter — nur offline starten'));
    await tester.pumpAndSettle();
  }

  Future<void> recordAndRelease(WidgetTester tester) async {
    final micButton = find.byIcon(Icons.mic);
    final center = tester.getCenter(micButton);
    final gesture = await tester.startGesture(center);
    // Hold: the fake mic emits frames while the button is down.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await gesture.up();
    // Processing (minimum display) → result.
    await tester.pumpAndSettle();
    // The fake mic's periodic timer must not outlive the test: the app
    // stops it with the button release, but a stray second turn (the
    // gesture can re-fire) would leave it running.
    await mic.stop();
  }

  testWidgets('record → confirm → the sample and its audio are stored', (
    tester,
  ) async {
    await pumpApp(tester);
    await grantConsent(tester);

    // Home → Talk.
    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    await recordAndRelease(tester);

    // Result screen: Speak confirms the sentence.
    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();

    expect(await training.sampleCount(), 1);
    final sample = (await training.samples()).single;
    expect(sample.transcript, isNotEmpty);
    final audio = await training.loadAudio(sample.id);
    expect(audio, isNotNull);
    expect(
      audio!.length,
      greaterThan(0),
      reason: 'the recorded audio is stored with the sample',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('a second talk session saves a second sample '
      '(turn IDs unique across controllers)', (tester) async {
    await pumpApp(tester);
    await grantConsent(tester);

    // Home → Talk once; the loop records, confirms, and returns via Cancel.
    await tester.tap(find.text('Sprechen').first);
    await tester.pumpAndSettle();
    for (var session = 0; session < 2; session++) {
      await recordAndRelease(tester);
      await tester.tap(find.text('Sprechen')); // confirm on the result
      await tester.pumpAndSettle();
      if (session < 1) {
        await tester.tap(find.text('Abbrechen')); // back to the talk screen
        await tester.pumpAndSettle();
      }
    }

    expect(
      await training.sampleCount(),
      2,
      reason:
          'the second session must not be swallowed by the '
          'once-per-turn guard (turn IDs are unique across controllers)',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('withdrawing the recordings consent purges the audio, '
      're-granting allows saving again', (tester) async {
    await pumpApp(tester);
    await grantConsent(tester);

    // First session: record + confirm.
    await tester.tap(find.text('Sprechen').first);
    await tester.pumpAndSettle();
    await recordAndRelease(tester);
    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    expect(await training.sampleCount(), 1);
    final id = (await training.samples()).single.id;
    expect(await training.loadAudio(id), isNotNull);

    // Withdraw the recordings consent: audio purged, samples stay,
    // the database stays open and usable.
    await consent.setRecordingsAllowed(false);
    await tester.pumpAndSettle();
    expect(await training.loadAudio(id), isNull);
    expect(await training.sampleCount(), 1);

    // Re-grant and save again: back to talk, record, confirm.
    await consent.setRecordingsAllowed(true);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    await recordAndRelease(tester);
    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    expect(await training.sampleCount(), 2);
    final second = (await training.samples()).last.id;
    expect(await training.loadAudio(second), isNotNull,
        reason: 'the re-granted session stored its audio');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('withdrawing the storage consent clears samples and audio', (
    tester,
  ) async {
    await pumpApp(tester);
    await grantConsent(tester);

    await tester.tap(find.text('Sprechen').first);
    await tester.pumpAndSettle();
    await recordAndRelease(tester);
    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    expect(await training.sampleCount(), 1);

    await consent.setStoreAllowed(false);
    await tester.pumpAndSettle();
    expect(await training.sampleCount(), 0);
    expect(
      training.audioLength,
      0,
      reason: 'the audio blobs are cleared with the samples',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
