import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// App bar with the mini brand icon. Every screen except Talk shows a back
/// button next to the logo (approved design, 24.12.2026).
class BrandAppBar extends AppBar {
  BrandAppBar({required String title, super.key, super.bottom, List<Widget>? actions, bool showBack = true})
      : super(
          title: Text(title),
          actions: actions,
          automaticallyImplyLeading: false,
          leadingWidth: showBack ? 104 : kToolbarHeight,
          leading: showBack
              ? const _BackWithLogo()
              : const Padding(
                  padding: EdgeInsets.all(10),
                  child: _BrandIcon(),
                ),
        );
}

class _BackWithLogo extends StatelessWidget {
  const _BackWithLogo();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        BackButton(onPressed: () => context.canPop() ? context.pop() : context.go('/')),
        const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: _BrandIcon()),
      ],
    );
  }
}

class _BrandIcon extends StatelessWidget {
  const _BrandIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 34,
      child: Image.asset(
        'assets/brand/icon.png',
        fit: BoxFit.contain,
        semanticLabel: 'Unison Voice Logo',
      ),
    );
  }
}
