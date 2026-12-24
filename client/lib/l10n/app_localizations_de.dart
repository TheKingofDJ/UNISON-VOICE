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
  String get consentCloudTitle => 'Verarbeitung in der Cloud';

  @override
  String get consentCloudBody =>
      'Deine Sprache wird auf einem Server ausgewertet. Das passiert nur, wenn du es hier erlaubst.';

  @override
  String get consentStoreTitle => 'Aufnahmen und Korrekturen speichern';

  @override
  String get consentStoreBody =>
      'Die App darf deine Aufnahmen und Korrekturen speichern, um dein Sprachprofil zu verbessern.';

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
}
