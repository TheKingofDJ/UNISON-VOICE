import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/controller/locale_controller.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/auth_service.dart';
import 'package:unison_voice/services/device_identity.dart';
import 'package:unison_voice/services/local_store.dart';
import 'package:unison_voice/services/training_sample.dart';
import 'package:unison_voice/services/training_store.dart';
import 'package:unison_voice/ui/settings_screen.dart';

/// Account deletion leaves no local residue: database files go before their
/// key, and audio deletion reaches real files.
void main() {
  late Directory dir;
  String at(String name) => '${dir.path}${Platform.pathSeparator}$name';

  setUp(() => dir = Directory.systemTemp.createTempSync('unison_wipe'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('deleteProfileDatabase removes the file and its journals only', () async {
    const db = 'unison_profile_sqlcipher.db';
    for (final name in [db, '$db-journal', '$db-wal', '$db-shm', 'other.db']) {
      File(at(name)).writeAsBytesSync([1]);
    }
    await deleteProfileDatabase(databasesDirectory: dir.path);
    expect(dir.listSync().map((e) => e.uri.pathSegments.last), ['other.db']);
  });

  group('audio blobs', () {
    late MemoryTrainingStore store;

    Future<void> addWithAudio(String id, {String pseudonym = 'p1'}) async {
      await store.addSample(TrainingSample(
        id: id,
        pseudonym: pseudonym,
        transcript: 'roh',
        correction: 'Korrigiert.',
        consentVersion: 'v',
        capturedAt: DateTime(2026, 12, 28),
      ));
      await store.saveAudio(id, Uint8List.fromList([id.codeUnitAt(0), 2]));
    }

    setUp(() {
      store = MemoryTrainingStore(retentionLimit: 2);
    });

    test('deleteSample removes exactly its audio before it returns', () async {
      await addWithAudio('a');
      await addWithAudio('b');
      await store.deleteSample('a');
      expect(await store.loadAudio('a'), isNull);
      expect(await store.loadAudio('b'), isNotNull);
    });

    test('deleteAllForUser removes the audio of that pseudonym', () async {
      await addWithAudio('a');
      await addWithAudio('b', pseudonym: 'p2');
      await store.deleteAllForUser('p1');
      expect(await store.loadAudio('a'), isNull);
      expect(await store.loadAudio('b'), isNotNull);
    });

    test('the retention limit removes the audio with the oldest sample',
        () async {
      await addWithAudio('a');
      await addWithAudio('b');
      await addWithAudio('c');
      expect(await store.sampleCount(), 2);
      expect(await store.loadAudio('a'), isNull);
      expect(await store.loadAudio('c'), isNotNull);
    });

    test('deleteAllAudio removes every blob and keeps the samples', () async {
      await addWithAudio('a');
      await addWithAudio('b');
      await store.deleteAllAudio();
      expect(await store.loadAudio('a'), isNull);
      expect(await store.loadAudio('b'), isNull);
      expect(await store.sampleCount(), 2);
    });
  });

  testWidgets('account deletion wipes both databases before the key, '
      'then lets the shell reopen', (tester) async {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'profile_db_key': 'old'});
    final steps = <String>[];
    Future<void> step(String name) async {
      final key = await SecureKeyValueStore().read('profile_db_key');
      steps.add('$name, key ${key == null ? 'gone' : 'present'}');
    }

    final store = InMemoryLocalStore();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: SettingsScreen(
        store: store,
        consent: ConsentController(store),
        locale: LocaleController(store),
        authService: AuthService(
          baseUrl: 'http://localhost:8000',
          storage: InMemoryKeyValueStore()
            ..data['account_session_token'] = 'T',
          httpClient: MockClient((request) async => http.Response(
              jsonEncode({'username': 'pilot01', 'deleted': true}), 200)),
        ),
        profileStore: MemoryTrainingStore(),
        pseudonym: 'p1',
        wipeTrainingFiles: () => step('training files'),
        wipeProfileFiles: () => step('profile files'),
        onDataWiped: () => step('reopen'),
      ),
    ));
    await tester.pumpAndSettle();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
    await tester.tap(find.text(l10n.deleteAccount));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'GutesPasswort!23');
    await tester.tap(find.text(l10n.yesDelete));
    await tester.pumpAndSettle();

    expect(steps, [
      'training files, key present',
      'profile files, key present',
      'reopen, key gone',
    ]);
  });
}
