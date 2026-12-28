import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In de, this message translates to:
  /// **'Unison Voice'**
  String get appTitle;

  /// No description provided for @coreLine.
  ///
  /// In de, this message translates to:
  /// **'Jede Stimme verdient es, verstanden zu werden.'**
  String get coreLine;

  /// No description provided for @homePlaceholder.
  ///
  /// In de, this message translates to:
  /// **'Platzhalter — Bildschirme folgen'**
  String get homePlaceholder;

  /// No description provided for @consentCloudTitle.
  ///
  /// In de, this message translates to:
  /// **'1. Verarbeitung im Internet (Cloud)'**
  String get consentCloudTitle;

  /// No description provided for @consentCloudBody.
  ///
  /// In de, this message translates to:
  /// **'Wenn du dies erlaubst, wird deine Sprache auf einen Server gesendet und dort ausgewertet. Die Sprache wird nur im Arbeitsspeicher verarbeitet und nicht gespeichert. Ohne diese Erlaubnis arbeitet die App nur auf dem Gerät, und die Erkennung ist schlechter.'**
  String get consentCloudBody;

  /// No description provided for @consentStoreTitle.
  ///
  /// In de, this message translates to:
  /// **'2. Aufnahmen und Korrekturen speichern'**
  String get consentStoreTitle;

  /// No description provided for @consentStoreBody.
  ///
  /// In de, this message translates to:
  /// **'Wenn du dies erlaubst, speichert die App deine Aufnahmen und deine Korrekturen auf dem Gerät, um dein Sprachprofil zu verbessern. Die App lernt nur mit Daten, die du freigibst.'**
  String get consentStoreBody;

  /// No description provided for @consentDraftNotice.
  ///
  /// In de, this message translates to:
  /// **'Entwurf — Text noch nicht rechtlich geprüft'**
  String get consentDraftNotice;

  /// No description provided for @consentAllow.
  ///
  /// In de, this message translates to:
  /// **'Erlauben'**
  String get consentAllow;

  /// No description provided for @consentDecline.
  ///
  /// In de, this message translates to:
  /// **'Nicht erlauben'**
  String get consentDecline;

  /// No description provided for @talkTitle.
  ///
  /// In de, this message translates to:
  /// **'Sprechen'**
  String get talkTitle;

  /// No description provided for @holdToTalk.
  ///
  /// In de, this message translates to:
  /// **'Halten zum Sprechen'**
  String get holdToTalk;

  /// No description provided for @waitingForMic.
  ///
  /// In de, this message translates to:
  /// **'Mikrofon startet …'**
  String get waitingForMic;

  /// No description provided for @listening.
  ///
  /// In de, this message translates to:
  /// **'Ich höre zu …'**
  String get listening;

  /// No description provided for @processing.
  ///
  /// In de, this message translates to:
  /// **'Ich verarbeite …'**
  String get processing;

  /// No description provided for @offlineBadge.
  ///
  /// In de, this message translates to:
  /// **'Offline-Modus — geringere Erkennung'**
  String get offlineBadge;

  /// No description provided for @errorState.
  ///
  /// In de, this message translates to:
  /// **'Das hat nicht funktioniert. Bitte noch einmal versuchen.'**
  String get errorState;

  /// No description provided for @resultTitle.
  ///
  /// In de, this message translates to:
  /// **'Prüfen'**
  String get resultTitle;

  /// No description provided for @rawTranscriptLabel.
  ///
  /// In de, this message translates to:
  /// **'Erkannt (roh)'**
  String get rawTranscriptLabel;

  /// No description provided for @normalizedLabel.
  ///
  /// In de, this message translates to:
  /// **'Vorschlag'**
  String get normalizedLabel;

  /// No description provided for @candidatesLabel.
  ///
  /// In de, this message translates to:
  /// **'Alternativen'**
  String get candidatesLabel;

  /// No description provided for @confidenceLabel.
  ///
  /// In de, this message translates to:
  /// **'Sicherheit'**
  String get confidenceLabel;

  /// No description provided for @speak.
  ///
  /// In de, this message translates to:
  /// **'Sprechen'**
  String get speak;

  /// No description provided for @stop.
  ///
  /// In de, this message translates to:
  /// **'Stopp'**
  String get stop;

  /// No description provided for @cancel.
  ///
  /// In de, this message translates to:
  /// **'Abbrechen'**
  String get cancel;

  /// No description provided for @modeDirect.
  ///
  /// In de, this message translates to:
  /// **'Direkt'**
  String get modeDirect;

  /// No description provided for @modeReview.
  ///
  /// In de, this message translates to:
  /// **'Mit Prüfung'**
  String get modeReview;

  /// No description provided for @modeDisplay.
  ///
  /// In de, this message translates to:
  /// **'Nur Anzeige'**
  String get modeDisplay;

  /// No description provided for @modeChooserTitle.
  ///
  /// In de, this message translates to:
  /// **'Ausgabemodus wählen'**
  String get modeChooserTitle;

  /// No description provided for @modeDirectWarning.
  ///
  /// In de, this message translates to:
  /// **'Im direkten Modus kann ein falscher Satz ausgegeben werden, bevor du ihn siehst.'**
  String get modeDirectWarning;

  /// No description provided for @glossaryTitle.
  ///
  /// In de, this message translates to:
  /// **'Meine Wörter'**
  String get glossaryTitle;

  /// No description provided for @settingsTitle.
  ///
  /// In de, this message translates to:
  /// **'Einstellungen'**
  String get settingsTitle;

  /// No description provided for @withdrawConsent.
  ///
  /// In de, this message translates to:
  /// **'Einwilligung widerrufen'**
  String get withdrawConsent;

  /// No description provided for @deleteAllData.
  ///
  /// In de, this message translates to:
  /// **'Alle meine Daten löschen'**
  String get deleteAllData;

  /// No description provided for @syntheticVoiceNotice.
  ///
  /// In de, this message translates to:
  /// **'Diese Stimme ist künstlich erzeugt.'**
  String get syntheticVoiceNotice;

  /// No description provided for @reduceMotion.
  ///
  /// In de, this message translates to:
  /// **'Bewegung reduzieren'**
  String get reduceMotion;

  /// No description provided for @textSize.
  ///
  /// In de, this message translates to:
  /// **'Textgröße'**
  String get textSize;

  /// No description provided for @onboardingTitle.
  ///
  /// In de, this message translates to:
  /// **'Willkommen bei Unison Voice'**
  String get onboardingTitle;

  /// No description provided for @onboardingIntro.
  ///
  /// In de, this message translates to:
  /// **'Diese App hilft dir, verstanden zu werden. Bitte entscheide unten, was die App tun darf. Du kannst jede Erlaubnis später jederzeit widerrufen.'**
  String get onboardingIntro;

  /// No description provided for @draftNotice.
  ///
  /// In de, this message translates to:
  /// **'Entwurf — dieser Text ist noch nicht rechtlich geprüft.'**
  String get draftNotice;

  /// No description provided for @glossaryTerms.
  ///
  /// In de, this message translates to:
  /// **'Wörter'**
  String get glossaryTerms;

  /// No description provided for @glossaryPhrases.
  ///
  /// In de, this message translates to:
  /// **'Phrasen'**
  String get glossaryPhrases;

  /// No description provided for @glossaryCorrections.
  ///
  /// In de, this message translates to:
  /// **'Korrekturen'**
  String get glossaryCorrections;

  /// No description provided for @add.
  ///
  /// In de, this message translates to:
  /// **'Hinzufügen'**
  String get add;

  /// No description provided for @edit.
  ///
  /// In de, this message translates to:
  /// **'Bearbeiten'**
  String get edit;

  /// No description provided for @delete.
  ///
  /// In de, this message translates to:
  /// **'Löschen'**
  String get delete;

  /// No description provided for @save.
  ///
  /// In de, this message translates to:
  /// **'Speichern'**
  String get save;

  /// No description provided for @termLabel.
  ///
  /// In de, this message translates to:
  /// **'Wort'**
  String get termLabel;

  /// No description provided for @noteLabel.
  ///
  /// In de, this message translates to:
  /// **'Notiz (optional)'**
  String get noteLabel;

  /// No description provided for @phraseLabel.
  ///
  /// In de, this message translates to:
  /// **'Phrase'**
  String get phraseLabel;

  /// No description provided for @rawLabel.
  ///
  /// In de, this message translates to:
  /// **'Erkannt (falsch)'**
  String get rawLabel;

  /// No description provided for @intendedLabel.
  ///
  /// In de, this message translates to:
  /// **'Gemeint (richtig)'**
  String get intendedLabel;

  /// No description provided for @releasedLabel.
  ///
  /// In de, this message translates to:
  /// **'Zum Lernen freigegeben'**
  String get releasedLabel;

  /// No description provided for @emptyGlossary.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Einträge.'**
  String get emptyGlossary;

  /// No description provided for @outputModeLabel.
  ///
  /// In de, this message translates to:
  /// **'Ausgabemodus'**
  String get outputModeLabel;

  /// No description provided for @pauseLengthLabel.
  ///
  /// In de, this message translates to:
  /// **'Pausenlänge (Sekunden)'**
  String get pauseLengthLabel;

  /// No description provided for @uiLanguageLabel.
  ///
  /// In de, this message translates to:
  /// **'App-Sprache'**
  String get uiLanguageLabel;

  /// No description provided for @languageSystem.
  ///
  /// In de, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @reduceMotionLabel.
  ///
  /// In de, this message translates to:
  /// **'Bewegung reduzieren'**
  String get reduceMotionLabel;

  /// No description provided for @textSizeLabel.
  ///
  /// In de, this message translates to:
  /// **'Textgröße'**
  String get textSizeLabel;

  /// No description provided for @privacySection.
  ///
  /// In de, this message translates to:
  /// **'Datenschutz'**
  String get privacySection;

  /// No description provided for @syntheticNoticeLabel.
  ///
  /// In de, this message translates to:
  /// **'Hinweis für Gesprächspartner zeigen'**
  String get syntheticNoticeLabel;

  /// No description provided for @deleteAllConfirm.
  ///
  /// In de, this message translates to:
  /// **'Wirklich alle Daten löschen? Das kann nicht zurückgenommen werden.'**
  String get deleteAllConfirm;

  /// No description provided for @yesDelete.
  ///
  /// In de, this message translates to:
  /// **'Ja, löschen'**
  String get yesDelete;

  /// No description provided for @noKeep.
  ///
  /// In de, this message translates to:
  /// **'Nein, behalten'**
  String get noKeep;

  /// No description provided for @consentWithdrawn.
  ///
  /// In de, this message translates to:
  /// **'Einwilligung widerrufen. Die App arbeitet jetzt nur auf dem Gerät.'**
  String get consentWithdrawn;

  /// No description provided for @consentGranted.
  ///
  /// In de, this message translates to:
  /// **'Erlaubnis gespeichert.'**
  String get consentGranted;

  /// No description provided for @navGlossary.
  ///
  /// In de, this message translates to:
  /// **'Wörter'**
  String get navGlossary;

  /// No description provided for @navSettings.
  ///
  /// In de, this message translates to:
  /// **'Einstellungen'**
  String get navSettings;

  /// No description provided for @outputModeExplainer.
  ///
  /// In de, this message translates to:
  /// **'Modus 1 spricht sofort. Dabei kann ein falscher Satz ausgegeben werden, bevor du ihn siehst. Modus 2 zeigt dir den Satz zuerst. Modus 3 zeigt nur Text.'**
  String get outputModeExplainer;

  /// No description provided for @continueLabel.
  ///
  /// In de, this message translates to:
  /// **'Weiter'**
  String get continueLabel;

  /// No description provided for @consentAllowed.
  ///
  /// In de, this message translates to:
  /// **'Erlaubt'**
  String get consentAllowed;

  /// No description provided for @consentNotAllowed.
  ///
  /// In de, this message translates to:
  /// **'Nicht erlaubt'**
  String get consentNotAllowed;

  /// No description provided for @skip.
  ///
  /// In de, this message translates to:
  /// **'Später — nur offline nutzen'**
  String get skip;

  /// No description provided for @offlineOnlyHint.
  ///
  /// In de, this message translates to:
  /// **'Beide Schalter aus = Offline-Modus. Du kannst so starten.'**
  String get offlineOnlyHint;

  /// No description provided for @idleHint.
  ///
  /// In de, this message translates to:
  /// **'Tippe und halte, um zu sprechen'**
  String get idleHint;

  /// No description provided for @retry.
  ///
  /// In de, this message translates to:
  /// **'Erneut versuchen'**
  String get retry;

  /// No description provided for @confidenceValue.
  ///
  /// In de, this message translates to:
  /// **'Sicherheit'**
  String get confidenceValue;

  /// No description provided for @outputSection.
  ///
  /// In de, this message translates to:
  /// **'AUSGABE'**
  String get outputSection;

  /// No description provided for @controlSection.
  ///
  /// In de, this message translates to:
  /// **'BEDIENUNG'**
  String get controlSection;

  /// No description provided for @languageValue.
  ///
  /// In de, this message translates to:
  /// **'Deutsch ▾'**
  String get languageValue;

  /// No description provided for @consentStateActive.
  ///
  /// In de, this message translates to:
  /// **'Aktuell erlaubt: Cloud-Verarbeitung, Speichern'**
  String get consentStateActive;

  /// No description provided for @myData.
  ///
  /// In de, this message translates to:
  /// **'Meine Daten ansehen, exportieren, löschen'**
  String get myData;

  /// No description provided for @offlineCenterHint.
  ///
  /// In de, this message translates to:
  /// **'Offline: Tippen und halten funktioniert weiterhin.'**
  String get offlineCenterHint;

  /// No description provided for @loginTitle.
  ///
  /// In de, this message translates to:
  /// **'Anmelden'**
  String get loginTitle;

  /// No description provided for @signupTitle.
  ///
  /// In de, this message translates to:
  /// **'Konto erstellen'**
  String get signupTitle;

  /// No description provided for @usernameLabel.
  ///
  /// In de, this message translates to:
  /// **'Nutzername'**
  String get usernameLabel;

  /// No description provided for @passwordLabel.
  ///
  /// In de, this message translates to:
  /// **'Passwort'**
  String get passwordLabel;

  /// No description provided for @inviteCodeLabel.
  ///
  /// In de, this message translates to:
  /// **'Einladungscode'**
  String get inviteCodeLabel;

  /// No description provided for @staySignedIn.
  ///
  /// In de, this message translates to:
  /// **'Angemeldet bleiben'**
  String get staySignedIn;

  /// No description provided for @loginButton.
  ///
  /// In de, this message translates to:
  /// **'Anmelden'**
  String get loginButton;

  /// No description provided for @signupButton.
  ///
  /// In de, this message translates to:
  /// **'Konto erstellen'**
  String get signupButton;

  /// No description provided for @noAccount.
  ///
  /// In de, this message translates to:
  /// **'Noch kein Konto? Mit Einladungscode registrieren'**
  String get noAccount;

  /// No description provided for @haveAccount.
  ///
  /// In de, this message translates to:
  /// **'Schon ein Konto? Anmelden'**
  String get haveAccount;

  /// No description provided for @adultConfirm.
  ///
  /// In de, this message translates to:
  /// **'Ich bin 18 Jahre oder älter.'**
  String get adultConfirm;

  /// No description provided for @accountSection.
  ///
  /// In de, this message translates to:
  /// **'KONTO'**
  String get accountSection;

  /// No description provided for @login.
  ///
  /// In de, this message translates to:
  /// **'Anmelden'**
  String get login;

  /// No description provided for @logout.
  ///
  /// In de, this message translates to:
  /// **'Abmelden'**
  String get logout;

  /// No description provided for @deleteAccount.
  ///
  /// In de, this message translates to:
  /// **'Konto löschen'**
  String get deleteAccount;

  /// No description provided for @deleteAccountConfirm.
  ///
  /// In de, this message translates to:
  /// **'Wirklich das Konto löschen? Alle Daten auf dem Gerät und dem Server werden gelöscht. Das kann nicht zurückgenommen werden.'**
  String get deleteAccountConfirm;

  /// No description provided for @legalSection.
  ///
  /// In de, this message translates to:
  /// **'RECHTLICHES'**
  String get legalSection;

  /// No description provided for @impressum.
  ///
  /// In de, this message translates to:
  /// **'Impressum'**
  String get impressum;

  /// No description provided for @privacyPolicy.
  ///
  /// In de, this message translates to:
  /// **'Datenschutzerklärung'**
  String get privacyPolicy;

  /// No description provided for @terms.
  ///
  /// In de, this message translates to:
  /// **'Nutzungsbedingungen'**
  String get terms;

  /// No description provided for @consents.
  ///
  /// In de, this message translates to:
  /// **'Einwilligungen'**
  String get consents;

  /// No description provided for @draftWatermark.
  ///
  /// In de, this message translates to:
  /// **'ENTWURF — NICHT RECHTSGEPRÜFT'**
  String get draftWatermark;

  /// No description provided for @authErrorInvalid.
  ///
  /// In de, this message translates to:
  /// **'Ungültige Anmeldedaten.'**
  String get authErrorInvalid;

  /// No description provided for @authErrorRate.
  ///
  /// In de, this message translates to:
  /// **'Zu viele Versuche. Bitte später noch einmal.'**
  String get authErrorRate;

  /// No description provided for @authErrorOffline.
  ///
  /// In de, this message translates to:
  /// **'Keine Verbindung. Die App funktioniert auch offline.'**
  String get authErrorOffline;

  /// No description provided for @authErrorInvite.
  ///
  /// In de, this message translates to:
  /// **'Der Einladungscode ist ungültig oder schon benutzt.'**
  String get authErrorInvite;

  /// No description provided for @authErrorGeneric.
  ///
  /// In de, this message translates to:
  /// **'Das hat nicht funktioniert. Bitte noch einmal versuchen.'**
  String get authErrorGeneric;

  /// No description provided for @termsVersionRecorded.
  ///
  /// In de, this message translates to:
  /// **'Nutzungsbedingungen (Version {version}) bestätigt am {date}.'**
  String termsVersionRecorded(Object date, Object version);

  /// No description provided for @consentRecordingsTitle.
  ///
  /// In de, this message translates to:
  /// **'3. Aufnahmen für mein persönliches Modell speichern'**
  String get consentRecordingsTitle;

  /// No description provided for @consentRecordingsBody.
  ///
  /// In de, this message translates to:
  /// **'Wenn du dies erlaubst, speichert die App deine Sprachaufnahmen auf dem Gerät, um dein persönliches Sprachmodell zu trainieren. Ohne diese Erlaubnis bleiben Aufnahmen im Arbeitspeicher und werden gelöscht.'**
  String get consentRecordingsBody;

  /// No description provided for @consentSharedTitle.
  ///
  /// In de, this message translates to:
  /// **'4. Meine Daten für das gemeinsame Modell verwenden'**
  String get consentSharedTitle;

  /// No description provided for @consentSharedBody.
  ///
  /// In de, this message translates to:
  /// **'Diese Funktion ist zurzeit deaktiviert. Sie wird erst aktiviert, wenn das Team sie freigibt. Es werden jetzt keine Daten gesammelt.'**
  String get consentSharedBody;

  /// No description provided for @myDataTitle.
  ///
  /// In de, this message translates to:
  /// **'Meine Daten'**
  String get myDataTitle;

  /// No description provided for @myDataEmpty.
  ///
  /// In de, this message translates to:
  /// **'Es ist nichts gespeichert. Die App lernt nur mit deiner Erlaubnis.'**
  String get myDataEmpty;

  /// No description provided for @myDataExportNote.
  ///
  /// In de, this message translates to:
  /// **'Der Export enthält Text (erkannt, korrigiert, Datum). Audio-Dateien sind nicht im Export.'**
  String get myDataExportNote;

  /// No description provided for @myDataExport.
  ///
  /// In de, this message translates to:
  /// **'Exportieren'**
  String get myDataExport;

  /// No description provided for @myDataDeleteOne.
  ///
  /// In de, this message translates to:
  /// **'Diesen Eintrag löschen'**
  String get myDataDeleteOne;

  /// No description provided for @myDataDeleteAll.
  ///
  /// In de, this message translates to:
  /// **'Alle löschen'**
  String get myDataDeleteAll;

  /// No description provided for @consentRecordingsLabel.
  ///
  /// In de, this message translates to:
  /// **'Aufnahmen speichern'**
  String get consentRecordingsLabel;

  /// No description provided for @aboutTitle.
  ///
  /// In de, this message translates to:
  /// **'Über Unison Voice'**
  String get aboutTitle;

  /// No description provided for @aboutBody.
  ///
  /// In de, this message translates to:
  /// **'Unison Voice ist ein Forschungsprototyp des DHBW-Studienprojekts INDIS. Die App hilft Erwachsenen mit Dysarthrie oder Sprechapraxie, im Alltag auf Deutsch verstanden zu werden: sprechen, prüfen, absenden. Sie gibt wieder, was gesagt wurde — nicht was gemeint war.'**
  String get aboutBody;

  /// No description provided for @aboutBody2.
  ///
  /// In de, this message translates to:
  /// **'Sie ist kein Medizinprodukt, stellt keine Diagnose und ersetzt keine Therapie. Die Erkennung kann falsch sein — deshalb prüfst du jeden Satz vor der Ausgabe.'**
  String get aboutBody2;

  /// No description provided for @teamLabel.
  ///
  /// In de, this message translates to:
  /// **'Das Team'**
  String get teamLabel;

  /// No description provided for @aboutNext.
  ///
  /// In de, this message translates to:
  /// **'Weiter'**
  String get aboutNext;

  /// No description provided for @continueWithoutAccount.
  ///
  /// In de, this message translates to:
  /// **'Ohne Konto fortfahren'**
  String get continueWithoutAccount;

  /// No description provided for @weiterOffline.
  ///
  /// In de, this message translates to:
  /// **'Weiter — nur offline starten'**
  String get weiterOffline;

  /// No description provided for @researchNote.
  ///
  /// In de, this message translates to:
  /// **'Forschungsprototyp — keine medizinischen Aussagen.'**
  String get researchNote;

  /// No description provided for @consentReminderTitle.
  ///
  /// In de, this message translates to:
  /// **'Cloud-Verarbeitung aus — Einwilligung prüfen'**
  String get consentReminderTitle;

  /// No description provided for @consentReminderAction.
  ///
  /// In de, this message translates to:
  /// **'Einwilligung prüfen'**
  String get consentReminderAction;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
