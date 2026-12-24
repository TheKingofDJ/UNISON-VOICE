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
  String get consentCloudTitle => 'Cloud processing';

  @override
  String get consentCloudBody =>
      'Your speech is processed on a server. This happens only if you allow it here.';

  @override
  String get consentStoreTitle => 'Store recordings and corrections';

  @override
  String get consentStoreBody =>
      'The app may store your recordings and corrections to improve your speech profile.';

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
}
