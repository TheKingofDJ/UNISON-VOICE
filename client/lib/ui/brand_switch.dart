import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/brand.dart';

/// Consent switch with a live state label: OFF = grey track, knob left,
/// "Nicht erlaubt"; ON = Petrol track, knob right, "Erlaubt". The label always
/// matches the stored value (tested both directions).
class BrandSwitch extends StatelessWidget {
  const BrandSwitch({required this.value, required this.onChanged, this.enabled = true, super.key});

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Switch(
          value: value,
          onChanged: enabled ? onChanged : null,
          activeTrackColor: Brand.petrol,
        ),
        const SizedBox(width: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 120),
          child: Text(
            value ? l10n.consentAllowed : l10n.consentNotAllowed,
            key: ValueKey(value),
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: value ? Brand.petrol : Brand.nachtblau,
                ),
          ),
        ),
      ],
    );
  }
}
