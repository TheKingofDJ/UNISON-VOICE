/// LocalStore setting keys and their defaults — one source so the writer
/// (settings screen) and the readers (app shell, talk wiring) cannot drift.
const keyOutputMode = 'output_mode';
const keyPauseSeconds = 'pause_seconds';
const keyTextScale = 'text_scale';
const keyReduceMotion = 'reduce_motion';
const keyProfileDbKey = 'profile_db_key';
const keyDeviceToken = 'device_token';

const defaultOutputMode = 'review';
const defaultPauseSeconds = 1.2;

/// Consent text version recorded with every choice (server + local).
const consentVersion = 'consents_v0.1-draft';
