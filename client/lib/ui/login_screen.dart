import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import 'brand_app_bar.dart';

/// Login and signup (invite-only, 18+). Errors map to plain German; the
/// session persists by default ("Angemeldet bleiben" is informational — the
/// client always stays signed in unless the user logs out). An expired or
/// missing session never blocks offline use (Phase 3 design §2).
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    required this.authService,
    this.initialMode = LoginMode.login,
    this.onContinueWithoutAccount,
    this.onAccountDone,
    super.key,
  });

  final AuthService authService;
  final LoginMode initialMode;

  /// Web flow: "Ohne Konto fortfahren" follows the same flow (About →
  /// Consent → App) without creating an account.
  final VoidCallback? onContinueWithoutAccount;
  final VoidCallback? onAccountDone;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

enum LoginMode { login, signup }

class _LoginScreenState extends State<LoginScreen> {
  late LoginMode _mode = widget.initialMode;
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _invite = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _invite.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final l10n = AppLocalizations.of(context)!;
    final result = _mode == LoginMode.login
        ? await widget.authService.login(_username.text.trim(), _password.text)
        : await widget.authService.signup(
            _username.text.trim(), _password.text, _invite.text.trim());
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.isOk) {
      widget.onAccountDone?.call();
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _error = switch (result.error) {
      'invalid_credentials' => l10n.authErrorInvalid,
      'rate_limited' => l10n.authErrorRate,
      'offline' => l10n.authErrorOffline,
      'invalid_invite' => l10n.authErrorInvite,
      _ => l10n.authErrorGeneric,
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: BrandAppBar(
        title: _mode == LoginMode.login ? l10n.loginTitle : l10n.signupTitle,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                TextField(
                  controller: _username,
                  decoration: InputDecoration(labelText: l10n.usernameLabel),
                  autofillHints: const [AutofillHints.username],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: true,
                  decoration: InputDecoration(labelText: l10n.passwordLabel),
                  autofillHints: const [AutofillHints.password],
                ),
                if (_mode == LoginMode.signup) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _invite,
                    decoration: InputDecoration(labelText: l10n.inviteCodeLabel),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    const Icon(Icons.check_circle_outline, size: 18, color: Brand.petrol),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(l10n.adultConfirm,
                          style: Theme.of(context).textTheme.bodySmall),
                    ),
                  ]),
                ],
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: true,
                  onChanged: null, // always on: the client stays signed in
                  title: Text(l10n.staySignedIn, style: Theme.of(context).textTheme.bodyMedium),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error!,
                        style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 64)),
                  child: Text(
                    _mode == LoginMode.login ? l10n.loginButton : l10n.signupButton,
                    style: const TextStyle(fontSize: 18),
                  ),
                ),
                const SizedBox(height: 12),
                if (widget.onContinueWithoutAccount != null)
                  OutlinedButton(
                    onPressed: _busy ? null : widget.onContinueWithoutAccount,
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 64)),
                    child: Text(l10n.continueWithoutAccount,
                        style: const TextStyle(fontSize: 16), textAlign: TextAlign.center),
                  ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => setState(() {
                    _mode = _mode == LoginMode.login ? LoginMode.signup : LoginMode.login;
                    _error = null;
                  }),
                  child: Text(_mode == LoginMode.login ? l10n.noAccount : l10n.haveAccount),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
