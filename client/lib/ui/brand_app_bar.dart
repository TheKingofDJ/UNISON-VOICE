import 'package:flutter/material.dart';

/// App bar with the mini brand icon in the top-left corner, used on every
/// screen after home.
class BrandAppBar extends AppBar {
  BrandAppBar({required String title, super.key, super.bottom, List<Widget>? actions})
      : super(
          title: Text(title),
          actions: actions,
          leading: const Padding(
            padding: EdgeInsets.all(10),
            child: _BrandIcon(),
          ),
        );
}

class _BrandIcon extends StatelessWidget {
  const _BrandIcon();

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/brand/icon.png',
      fit: BoxFit.contain,
    );
  }
}
