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
  /// **'Verarbeitung in der Cloud'**
  String get consentCloudTitle;

  /// No description provided for @consentCloudBody.
  ///
  /// In de, this message translates to:
  /// **'Deine Sprache wird auf einem Server ausgewertet. Das passiert nur, wenn du es hier erlaubst.'**
  String get consentCloudBody;

  /// No description provided for @consentStoreTitle.
  ///
  /// In de, this message translates to:
  /// **'Aufnahmen und Korrekturen speichern'**
  String get consentStoreTitle;

  /// No description provided for @consentStoreBody.
  ///
  /// In de, this message translates to:
  /// **'Die App darf deine Aufnahmen und Korrekturen speichern, um dein Sprachprofil zu verbessern.'**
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
