import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/l10n/app_localizations.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/controller/locale_controller.dart';
import 'package:unison_voice/controller/talk_controller.dart';
import 'package:unison_voice/app_router.dart';
import 'package:unison_voice/services/local_store.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/service_router_protocol.dart';
import 'package:unison_voice/ui/brand_app_bar.dart';
import 'package:unison_voice/ui/result_screen.dart';
import 'package:unison_voice/ui/talk_screen.dart';

class _StubRouter implements ServiceRouterProtocol {
  @override
  Future<void> startSession({required bool cloudConsent}) async {}

  @override
  void recordFrame(Uint8List pcm) {}

  @override
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent}) async {
    return RoutedUtterance(
      result: const TranscriptResult(
        raw: 'r', normalized: 'R.', candidates: ['R.'], confidence: 0.9,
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
  testWidgets('home shows the brand logo above the wordmark', (tester) async {
    await tester.pumpWidget(AppScope(store: InMemoryLocalStore()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final image = find.byType(Image).first;
    expect(image, findsOneWidget);
    expect(tester.widget<Image>(image).image, isNotNull);
  });

  testWidgets('Talk and Result app bars carry the mini logo', (tester) async {
    Widget wrap(Widget child) => MaterialApp(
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
    final controller = TalkController(router: _StubRouter(), cloudConsent: true);
    await tester.pumpWidget(wrap(TalkScreen(controller: controller, onResult: () {})));
    await tester.pumpAndSettle();
    expect(find.byType(BrandAppBar), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);

    await tester.pumpWidget(wrap(Builder(builder: (context) {
      return ResultScreen(
        result: const TranscriptResult(
          raw: 'r', normalized: 'R.', candidates: ['R.'], confidence: 0.9,
        ),
        mode: OutputMode.review,
        onSpeak: (_) async {},
        onCancel: () {},
        onBack: () {},
      );
    })));
    await tester.pump();
    expect(find.byType(Image), findsWidgets);
  });

  test('locale controller persists the UI language; default is German', () async {
    final store = InMemoryLocalStore();
    final controller = LocaleController(store);
    await controller.load();
    // German is the default UI language whatever the browser locale is.
    expect(controller.language, 'de');

    await controller.setLanguage('en');
    expect(controller.language, 'en');

    final reloaded = LocaleController(store);
    await reloaded.load();
    expect(reloaded.language, 'en');
  });

  test('locale controller rejects unknown languages', () async {
    final controller = LocaleController(InMemoryLocalStore());
    expect(() => controller.setLanguage('fr'), throwsA(isA<AssertionError>()));
  });
}

void _main2() {}


