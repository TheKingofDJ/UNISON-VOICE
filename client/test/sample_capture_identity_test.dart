/// Regression tests for the capture identity and the revocation
/// reconciliation (security review findings).
///
/// - The stored sample's pseudonym is the token-derived identity, never
///   "unknown" (GDPR data-subject rights: the pseudonym IS the identity).
/// - A consent revocation that arrives via a server sync (applyServerState)
///   is enforced at once, even though the edge-triggered listener only sees
///   live transitions.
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

/// A fake microphone: emits four real PCM frames after start.
class _FakeMic implements AudioCapture {
  final List<void Function(Uint8List pcm)> _listeners = [];
  Timer? _timer;
  int _frame = 0;

  @override
  Future<void> start(void Function(Uint8List pcm) onFrame) async {
    _listeners.add(onFrame);
    _timer = Timer.periodic(const Duration(milliseconds: 60), (_) {
      _frame++;
      for (final listener in _listeners) {
        listener(Uint8List.fromList(
            List.generate(3200, (i) => (i + _frame * 7) % 256)));
      }
    });
  }

  @override
  Future<void> stop() async {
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

const _token = 'a1b2c3d4e5f60718293a4b5c6d7e8f90'; // 32 hex chars

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryLocalStore consentStore;
  late MemoryTrainingStore training;
  late ConsentController consent;
  late _FakeMic mic;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'device_token': '$_token$_token', // 64 hex chars
    });
    consentStore = InMemoryLocalStore();
    training = MemoryTrainingStore();
    consent = ConsentController(consentStore);
    mic = _FakeMic();
    addTearDown(mic.stop);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(AppScope(
      store: consentStore,
      consent: consent,
      training: training,
      capture: mic,
    ));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle();
  }

  Future<void> recordAndConfirm(WidgetTester tester) async {
    final micButton = find.byIcon(Icons.mic);
    final gesture = await tester.startGesture(tester.getCenter(micButton));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    await mic.stop();
  }

  testWidgets('the stored sample carries the token-derived pseudonym',
      (tester) async {
    await pumpApp(tester);
    // Grant storage + recordings via the controller (the app's instance).
    await consent.setStoreAllowed(true);
    await consent.setRecordingsAllowed(true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weiter — nur offline starten'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    await recordAndConfirm(tester);

    expect(await training.sampleCount(), 1);
    final sample = (await training.samples()).single;
    expect(sample.pseudonym, _token.substring(0, 16),
        reason: 'the pseudonym is the device token identity, never '
            '"unknown" (GDPR: the pseudonym is the data-subject key)');
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('a server sync that says revoked purges at once',
      (tester) async {
    await pumpApp(tester);
    await consent.setStoreAllowed(true);
    await consent.setRecordingsAllowed(true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weiter — nur offline starten'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    await recordAndConfirm(tester);
    expect(await training.sampleCount(), 1);

    // A server sync that says revoked (the edge-triggered listener does not
    // fire on applyServerState — the reconciliation must).
    consent.applyServerState({
      'consent_cloud': false,
      'consent_store': false,
      'consent_recordings': false,
      'consent_shared_model': false,
    });
    await tester.pumpAndSettle();
    expect(await training.sampleCount(), 0,
        reason: 'a synced revocation is enforced at once');
    expect(training.audioLength, 0);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
