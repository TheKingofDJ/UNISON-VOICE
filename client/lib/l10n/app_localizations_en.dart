// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Unison Voice';

  @override
  String get coreLine => 'Every voice deserves to be understood.';

  @override
  String get homePlaceholder => 'Placeholder — screens to follow';

  @override
  String get consentCloudTitle => '1. Processing on the internet (cloud)';

  @override
  String get consentCloudBody =>
      'If you allow this, your speech is sent to a server and processed there. The speech is processed in memory only and not stored. Without this permission the app works on the device only, and recognition is weaker.';

  @override
  String get consentStoreTitle => '2. Store recordings and corrections';

  @override
  String get consentStoreBody =>
      'If you allow this, the app stores your recordings and corrections on the device to improve your speech profile. The app only learns from data you release.';

  @override
  String get consentDraftNotice => 'Draft — wording not yet legally reviewed';

  @override
  String get consentAllow => 'Allow';

  @override
  String get consentDecline => 'Do not allow';

  @override
  String get talkTitle => 'Speak';

  @override
  String get holdToTalk => 'Hold to speak';

  @override
  String get waitingForMic => 'Microphone starting …';

  @override
  String get listening => 'I am listening …';

  @override
  String get processing => 'Processing …';

  @override
  String get offlineBadge => 'Offline mode — reduced recognition';

  @override
  String get errorState => 'That did not work. Please try again.';

  @override
  String get resultTitle => 'Review';

  @override
  String get rawTranscriptLabel => 'Recognised (raw)';

  @override
  String get normalizedLabel => 'Suggestion';

  @override
  String get candidatesLabel => 'Alternatives';

  @override
  String get confidenceLabel => 'Confidence';

  @override
  String get speak => 'Speak';

  @override
  String get stop => 'Stop';

  @override
  String get cancel => 'Cancel';

  @override
  String get modeDirect => 'Direct';

  @override
  String get modeReview => 'With review';

  @override
  String get modeDisplay => 'Display only';

  @override
  String get modeChooserTitle => 'Choose output mode';

  @override
  String get modeDirectWarning =>
      'In direct mode a wrong sentence can be spoken before you see it.';

  @override
  String get glossaryTitle => 'My words';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get withdrawConsent => 'Withdraw consent';

  @override
  String get deleteAllData => 'Delete all my data';

  @override
  String get syntheticVoiceNotice => 'This voice is artificially generated.';

  @override
  String get reduceMotion => 'Reduce motion';

  @override
  String get textSize => 'Text size';

  @override
  String get onboardingTitle => 'Welcome to Unison Voice';

  @override
  String get onboardingIntro =>
      'This app helps you be understood. Please decide below what the app may do. You can revoke each permission at any time.';

  @override
  String get draftNotice =>
      'Draft — this text has not been legally reviewed yet.';

  @override
  String get glossaryTerms => 'Words';

  @override
  String get glossaryPhrases => 'Phrases';

  @override
  String get glossaryCorrections => 'Corrections';

  @override
  String get add => 'Add';

  @override
  String get edit => 'Edit';

  @override
  String get delete => 'Delete';

  @override
  String get save => 'Save';

  @override
  String get termLabel => 'Word';

  @override
  String get noteLabel => 'Note (optional)';

  @override
  String get phraseLabel => 'Phrase';

  @override
  String get rawLabel => 'Recognised (wrong)';

  @override
  String get intendedLabel => 'Meant (right)';

  @override
  String get releasedLabel => 'Released for learning';

  @override
  String get emptyGlossary => 'No entries yet.';

  @override
  String get outputModeLabel => 'Output mode';

  @override
  String get pauseLengthLabel => 'Pause length (seconds)';

  @override
  String get uiLanguageLabel => 'App language';

  @override
  String get languageSystem => 'System';

  @override
  String get reduceMotionLabel => 'Reduce motion';

  @override
  String get textSizeLabel => 'Text size';

  @override
  String get privacySection => 'Privacy';

  @override
  String get syntheticNoticeLabel => 'Show notice for conversation partners';

  @override
  String get deleteAllConfirm =>
      'Really delete all data? This cannot be undone.';

  @override
  String get yesDelete => 'Yes, delete';

  @override
  String get noKeep => 'No, keep';

  @override
  String get consentWithdrawn =>
      'Consent withdrawn. The app now works on the device only.';

  @override
  String get consentGranted => 'Permission saved.';

  @override
  String get navGlossary => 'Words';

  @override
  String get navSettings => 'Settings';

  @override
  String get outputModeExplainer =>
      'Mode 1 speaks at once. A wrong sentence can be spoken before you see it. Mode 2 shows you the sentence first. Mode 3 shows text only.';

  @override
  String get continueLabel => 'Continue';

  @override
  String get consentAllowed => 'Allowed';

  @override
  String get consentNotAllowed => 'Not allowed';

  @override
  String get skip => 'Later — offline only';

  @override
  String get offlineOnlyHint =>
      'Both switches off = offline mode. You can start this way.';

  @override
  String get idleHint => 'Tap and hold to speak';

  @override
  String get retry => 'Try again';

  @override
  String get confidenceValue => 'Confidence';

  @override
  String get outputSection => 'OUTPUT';

  @override
  String get controlSection => 'CONTROL';

  @override
  String get languageValue => 'Deutsch ▾';

  @override
  String get consentStateActive =>
      'Currently allowed: cloud processing, storing';

  @override
  String get myData => 'View, export, delete my data';

  @override
  String get offlineCenterHint => 'Offline: Tap and hold still works.';

  @override
  String get loginTitle => 'Log in';

  @override
  String get signupTitle => 'Create account';

  @override
  String get usernameLabel => 'Username';

  @override
  String get passwordLabel => 'Password';

  @override
  String get inviteCodeLabel => 'Invitation code';

  @override
  String get staySignedIn => 'Stay signed in';

  @override
  String get loginButton => 'Log in';

  @override
  String get signupButton => 'Create account';

  @override
  String get noAccount => 'No account yet? Sign up with an invitation code';

  @override
  String get haveAccount => 'Already have an account? Log in';

  @override
  String get adultConfirm => 'I am 18 years or older.';

  @override
  String get accountSection => 'ACCOUNT';

  @override
  String get login => 'Log in';

  @override
  String get logout => 'Log out';

  @override
  String get deleteAccount => 'Delete account';

  @override
  String get deleteAccountConfirm =>
      'Really delete the account? All data on the device and the server will be deleted. This cannot be undone.';

  @override
  String get legalSection => 'LEGAL';

  @override
  String get impressum => 'Imprint';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get terms => 'Terms of use';

  @override
  String get consents => 'Consents';

  @override
  String get draftWatermark => 'DRAFT — NOT LEGALLY REVIEWED';

  @override
  String get authErrorInvalid => 'Invalid credentials.';

  @override
  String get authErrorRate => 'Too many attempts. Please try again later.';

  @override
  String get authErrorOffline => 'No connection. The app also works offline.';

  @override
  String get authErrorInvite =>
      'The invitation code is invalid or already used.';

  @override
  String get authErrorGeneric => 'That did not work. Please try again.';

  @override
  String termsVersionRecorded(Object date, Object version) {
    return 'Terms (version $version) accepted on $date.';
  }

  @override
  String get consentRecordingsTitle =>
      '3. Store my recordings for my personal model';

  @override
  String get consentRecordingsBody =>
      'If you allow this, the app stores your speech recordings on the device to train your personal speech model. Without this permission recordings stay in memory and are deleted.';

  @override
  String get consentSharedTitle => '4. Use my data for the shared model';

  @override
  String get consentSharedBody =>
      'This function is currently disabled. It will only be activated when the team approves it. No data is collected now.';

  @override
  String get myDataTitle => 'My data';

  @override
  String get myDataEmpty =>
      'Nothing is stored. The app only learns with your permission.';

  @override
  String get myDataExportNote =>
      'The export contains text (recognised, corrected, date). Audio files are not included.';

  @override
  String get myDataExport => 'Export';

  @override
  String get myDataDeleteOne => 'Delete this entry';

  @override
  String get myDataDeleteAll => 'Delete all';

  @override
  String get consentRecordingsLabel => 'Store recordings';

  @override
  String get aboutTitle => 'About Unison Voice';

  @override
  String get aboutBody =>
      'Unison Voice is a research prototype from the DHBW INDIS project. The app helps adults with dysarthria or apraxia of speech be understood in everyday German: speak, review, send. It repeats what was said — not what was meant.';

  @override
  String get aboutBody2 =>
      'It is not a medical device, makes no diagnosis and replaces no therapy. Recognition can be wrong — that is why you review every sentence.';

  @override
  String get teamLabel => 'The team';

  @override
  String get aboutNext => 'Continue';

  @override
  String get continueWithoutAccount => 'Continue without an account';

  @override
  String get weiterOffline => 'Continue — offline start';

  @override
  String get researchNote => 'Research prototype — no medical claims.';

  @override
  String get consentReminderTitle => 'Cloud processing off — review consent';

  @override
  String get consentReminderAction => 'Review consent';
}
