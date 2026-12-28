// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'Unison Voice';

  @override
  String get coreLine => 'Jede Stimme verdient es, verstanden zu werden.';

  @override
  String get homePlaceholder => 'Platzhalter — Bildschirme folgen';

  @override
  String get consentCloudTitle => '1. Verarbeitung im Internet (Cloud)';

  @override
  String get consentCloudBody =>
      'Wenn du dies erlaubst, wird deine Sprache auf einen Server gesendet und dort ausgewertet. Die Sprache wird nur im Arbeitsspeicher verarbeitet und nicht gespeichert. Ohne diese Erlaubnis arbeitet die App nur auf dem Gerät, und die Erkennung ist schlechter.';

  @override
  String get consentStoreTitle => '2. Aufnahmen und Korrekturen speichern';

  @override
  String get consentStoreBody =>
      'Wenn du dies erlaubst, speichert die App deine Aufnahmen und deine Korrekturen auf dem Gerät, um dein Sprachprofil zu verbessern. Die App lernt nur mit Daten, die du freigibst.';

  @override
  String get consentDraftNotice =>
      'Entwurf — Text noch nicht rechtlich geprüft';

  @override
  String get consentAllow => 'Erlauben';

  @override
  String get consentDecline => 'Nicht erlauben';

  @override
  String get talkTitle => 'Sprechen';

  @override
  String get holdToTalk => 'Halten zum Sprechen';

  @override
  String get waitingForMic => 'Mikrofon startet …';

  @override
  String get listening => 'Ich höre zu …';

  @override
  String get processing => 'Ich verarbeite …';

  @override
  String get offlineBadge => 'Offline-Modus — geringere Erkennung';

  @override
  String get errorState =>
      'Das hat nicht funktioniert. Bitte noch einmal versuchen.';

  @override
  String get resultTitle => 'Prüfen';

  @override
  String get rawTranscriptLabel => 'Erkannt (roh)';

  @override
  String get normalizedLabel => 'Vorschlag';

  @override
  String get candidatesLabel => 'Alternativen';

  @override
  String get confidenceLabel => 'Sicherheit';

  @override
  String get speak => 'Sprechen';

  @override
  String get stop => 'Stopp';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get modeDirect => 'Direkt';

  @override
  String get modeReview => 'Mit Prüfung';

  @override
  String get modeDisplay => 'Nur Anzeige';

  @override
  String get modeChooserTitle => 'Ausgabemodus wählen';

  @override
  String get modeDirectWarning =>
      'Im direkten Modus kann ein falscher Satz ausgegeben werden, bevor du ihn siehst.';

  @override
  String get glossaryTitle => 'Meine Wörter';

  @override
  String get settingsTitle => 'Einstellungen';

  @override
  String get withdrawConsent => 'Einwilligung widerrufen';

  @override
  String get deleteAllData => 'Alle meine Daten löschen';

  @override
  String get syntheticVoiceNotice => 'Diese Stimme ist künstlich erzeugt.';

  @override
  String get reduceMotion => 'Bewegung reduzieren';

  @override
  String get textSize => 'Textgröße';

  @override
  String get onboardingTitle => 'Willkommen bei Unison Voice';

  @override
  String get onboardingIntro =>
      'Diese App hilft dir, verstanden zu werden. Bitte entscheide unten, was die App tun darf. Du kannst jede Erlaubnis später jederzeit widerrufen.';

  @override
  String get draftNotice =>
      'Entwurf — dieser Text ist noch nicht rechtlich geprüft.';

  @override
  String get glossaryTerms => 'Wörter';

  @override
  String get glossaryPhrases => 'Phrasen';

  @override
  String get glossaryCorrections => 'Korrekturen';

  @override
  String get add => 'Hinzufügen';

  @override
  String get edit => 'Bearbeiten';

  @override
  String get delete => 'Löschen';

  @override
  String get save => 'Speichern';

  @override
  String get termLabel => 'Wort';

  @override
  String get noteLabel => 'Notiz (optional)';

  @override
  String get phraseLabel => 'Phrase';

  @override
  String get rawLabel => 'Erkannt (falsch)';

  @override
  String get intendedLabel => 'Gemeint (richtig)';

  @override
  String get releasedLabel => 'Zum Lernen freigegeben';

  @override
  String get emptyGlossary => 'Noch keine Einträge.';

  @override
  String get outputModeLabel => 'Ausgabemodus';

  @override
  String get pauseLengthLabel => 'Pausenlänge (Sekunden)';

  @override
  String get uiLanguageLabel => 'App-Sprache';

  @override
  String get languageSystem => 'System';

  @override
  String get reduceMotionLabel => 'Bewegung reduzieren';

  @override
  String get textSizeLabel => 'Textgröße';

  @override
  String get privacySection => 'Datenschutz';

  @override
  String get syntheticNoticeLabel => 'Hinweis für Gesprächspartner zeigen';

  @override
  String get deleteAllConfirm =>
      'Wirklich alle Daten löschen? Das kann nicht zurückgenommen werden.';

  @override
  String get yesDelete => 'Ja, löschen';

  @override
  String get noKeep => 'Nein, behalten';

  @override
  String get consentWithdrawn =>
      'Einwilligung widerrufen. Die App arbeitet jetzt nur auf dem Gerät.';

  @override
  String get consentGranted => 'Erlaubnis gespeichert.';

  @override
  String get navGlossary => 'Wörter';

  @override
  String get navSettings => 'Einstellungen';

  @override
  String get outputModeExplainer =>
      'Modus 1 spricht sofort. Dabei kann ein falscher Satz ausgegeben werden, bevor du ihn siehst. Modus 2 zeigt dir den Satz zuerst. Modus 3 zeigt nur Text.';

  @override
  String get continueLabel => 'Weiter';

  @override
  String get consentAllowed => 'Erlaubt';

  @override
  String get consentNotAllowed => 'Nicht erlaubt';

  @override
  String get skip => 'Später — nur offline nutzen';

  @override
  String get offlineOnlyHint =>
      'Beide Schalter aus = Offline-Modus. Du kannst so starten.';

  @override
  String get idleHint => 'Tippe und halte, um zu sprechen';

  @override
  String get retry => 'Erneut versuchen';

  @override
  String get confidenceValue => 'Sicherheit';

  @override
  String get outputSection => 'AUSGABE';

  @override
  String get controlSection => 'BEDIENUNG';

  @override
  String get languageValue => 'Deutsch ▾';

  @override
  String get consentStateActive =>
      'Aktuell erlaubt: Cloud-Verarbeitung, Speichern';

  @override
  String get myData => 'Meine Daten ansehen, exportieren, löschen';

  @override
  String get offlineCenterHint =>
      'Offline: Tippen und halten funktioniert weiterhin.';

  @override
  String get loginTitle => 'Anmelden';

  @override
  String get signupTitle => 'Konto erstellen';

  @override
  String get usernameLabel => 'Nutzername';

  @override
  String get passwordLabel => 'Passwort';

  @override
  String get inviteCodeLabel => 'Einladungscode';

  @override
  String get staySignedIn => 'Angemeldet bleiben';

  @override
  String get loginButton => 'Anmelden';

  @override
  String get signupButton => 'Konto erstellen';

  @override
  String get noAccount => 'Noch kein Konto? Mit Einladungscode registrieren';

  @override
  String get haveAccount => 'Schon ein Konto? Anmelden';

  @override
  String get adultConfirm => 'Ich bin 18 Jahre oder älter.';

  @override
  String get accountSection => 'KONTO';

  @override
  String get login => 'Anmelden';

  @override
  String get logout => 'Abmelden';

  @override
  String get deleteAccount => 'Konto löschen';

  @override
  String get deleteAccountConfirm =>
      'Wirklich das Konto löschen? Alle Daten auf dem Gerät und dem Server werden gelöscht. Das kann nicht zurückgenommen werden.';

  @override
  String get legalSection => 'RECHTLICHES';

  @override
  String get impressum => 'Impressum';

  @override
  String get privacyPolicy => 'Datenschutzerklärung';

  @override
  String get terms => 'Nutzungsbedingungen';

  @override
  String get consents => 'Einwilligungen';

  @override
  String get draftWatermark => 'ENTWURF — NICHT RECHTSGEPRÜFT';

  @override
  String get authErrorInvalid => 'Ungültige Anmeldedaten.';

  @override
  String get authErrorRate => 'Zu viele Versuche. Bitte später noch einmal.';

  @override
  String get authErrorOffline =>
      'Keine Verbindung. Die App funktioniert auch offline.';

  @override
  String get authErrorInvite =>
      'Der Einladungscode ist ungültig oder schon benutzt.';

  @override
  String get authErrorGeneric =>
      'Das hat nicht funktioniert. Bitte noch einmal versuchen.';

  @override
  String termsVersionRecorded(Object date, Object version) {
    return 'Nutzungsbedingungen (Version $version) bestätigt am $date.';
  }

  @override
  String get consentRecordingsTitle =>
      '3. Aufnahmen für mein persönliches Modell speichern';

  @override
  String get consentRecordingsBody =>
      'Wenn du dies erlaubst, speichert die App deine Sprachaufnahmen auf dem Gerät, um dein persönliches Sprachmodell zu trainieren. Ohne diese Erlaubnis bleiben Aufnahmen im Arbeitspeicher und werden gelöscht.';

  @override
  String get consentSharedTitle =>
      '4. Meine Daten für das gemeinsame Modell verwenden';

  @override
  String get consentSharedBody =>
      'Diese Funktion ist zurzeit deaktiviert. Sie wird erst aktiviert, wenn das Team sie freigibt. Es werden jetzt keine Daten gesammelt.';

  @override
  String get myDataTitle => 'Meine Daten';

  @override
  String get myDataEmpty =>
      'Es ist nichts gespeichert. Die App lernt nur mit deiner Erlaubnis.';

  @override
  String get myDataExportNote =>
      'Der Export enthält Text (erkannt, korrigiert, Datum). Audio-Dateien sind nicht im Export.';

  @override
  String get myDataExport => 'Exportieren';

  @override
  String get myDataDeleteOne => 'Diesen Eintrag löschen';

  @override
  String get myDataDeleteAll => 'Alle löschen';

  @override
  String get consentRecordingsLabel => 'Aufnahmen speichern';

  @override
  String get aboutTitle => 'Über Unison Voice';

  @override
  String get aboutBody =>
      'Unison Voice ist ein Forschungsprototyp des DHBW-Studienprojekts INDIS. Die App hilft Erwachsenen mit Dysarthrie oder Sprechapraxie, im Alltag auf Deutsch verstanden zu werden: sprechen, prüfen, absenden. Sie gibt wieder, was gesagt wurde — nicht was gemeint war.';

  @override
  String get aboutBody2 =>
      'Sie ist kein Medizinprodukt, stellt keine Diagnose und ersetzt keine Therapie. Die Erkennung kann falsch sein — deshalb prüfst du jeden Satz vor der Ausgabe.';

  @override
  String get teamLabel => 'Das Team';

  @override
  String get aboutNext => 'Weiter';

  @override
  String get continueWithoutAccount => 'Ohne Konto fortfahren';

  @override
  String get weiterOffline => 'Weiter — nur offline starten';

  @override
  String get researchNote =>
      'Forschungsprototyp — keine medizinischen Aussagen.';

  @override
  String get consentReminderTitle =>
      'Cloud-Verarbeitung aus — Einwilligung prüfen';

  @override
  String get consentReminderAction => 'Einwilligung prüfen';
}
