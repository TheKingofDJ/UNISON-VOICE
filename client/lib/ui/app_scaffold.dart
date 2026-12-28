import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';

import '../theme/brand.dart';

/// One navigation destination in the desktop top bar (approved Step 3
/// desktop mockups: a top navbar, not a left rail).
class AppNavItem {
  const AppNavItem(this.label, this.route);

  final String label;
  final String route;
}

/// Desktop top navigation bar: brand tile + wordmark left, text links right,
/// active link in brand teal. Rendered from 1024 px width only.
class AppNavBar extends StatelessWidget {
  const AppNavBar({
    required this.items,
    required this.selected,
    required this.onSelect,
    super.key,
  });

  final List<AppNavItem> items;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: theme.dividerColor.withOpacity(0.4)),
          ),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/brand/icon.png',
                width: 36,
                height: 36,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'UNISON VOICE',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
              ),
            ),
            const Spacer(),
            for (final item in items) ...[
              const SizedBox(width: 12),
              _NavLink(
                label: item.label,
                active: item.label == selected,
                onTap: () => onSelect(item.label),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NavLink extends StatelessWidget {
  const _NavLink({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          color: active ? Brand.eis : Colors.transparent,
        ),
        child: Text(
          label,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: active ? Brand.petrol : Brand.nachtblau,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// Responsive app chrome: from 1024 px the approved desktop nav bar sits
/// above the screen content; below that (and on mobile) the phone layout
/// renders unchanged.
class AppScaffold extends StatelessWidget {
  const AppScaffold({required this.child, this.selected, super.key});

  static const desktopBreakpoint = 1024.0;

  /// Signed-in and guest app destinations (approved desktop mockup order);
  /// labels resolve through l10n at build time.
  static List<AppNavItem> items(AppLocalizations l10n) => [
        AppNavItem(l10n.talkTitle, '/'),
        AppNavItem(l10n.navGlossary, '/words'),
        AppNavItem(l10n.navSettings, '/settings'),
      ];

  final Widget child;

  /// Overrides the route-derived selection (tests, embedded shells).
  final String? selected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < desktopBreakpoint) return child;
        final routeSelected = selected ?? _selectedFromRoute(context, l10n);
        if (routeSelected == _subpageNoNav) return child;
        return Column(
          children: [
            AppNavBar(
              items: items(l10n),
              selected: routeSelected,
              onSelect: (label) {
                final item =
                    items(l10n).firstWhere((i) => i.label == label);
                // Top-level nav switches destinations; it must not stack.
                context.go(item.route);
              },
            ),
            Expanded(child: child),
          ],
        );
      },
    );
  }

  String? _selectedFromRoute(BuildContext context, AppLocalizations l10n) {
    try {
      final location = GoRouterState.of(context).matchedLocation;
      if (location != '/') {
        // Subpages keep their own BrandAppBar (approved desktop mockups:
        // navbar on home, back-arrow header on subpages — no double bar).
        return _subpageNoNav;
      }
      for (final item in items(l10n)) {
        if (location == item.route ||
            (item.route != '/' && location.startsWith(item.route))) {
          return item.label;
        }
      }
    } on GoError {
      // Outside a router (plain MaterialApp hosts): no selection highlight.
    }
    return null;
  }

  static const _subpageNoNav = '‹no-nav›';
}
