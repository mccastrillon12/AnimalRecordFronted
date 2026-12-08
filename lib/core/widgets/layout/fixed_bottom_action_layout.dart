import 'package:flutter/material.dart';

class FixedBottomActionLayout extends StatelessWidget {
  final Widget child;

  final Widget bottomChild;

  final EdgeInsetsGeometry? padding;

  final double bottomSpacing;
  final bool showBottomActionWhenUnobstructed;
  final bool keepBottomActionAboveKeyboard;

  const FixedBottomActionLayout({
    super.key,
    required this.child,
    required this.bottomChild,
    this.padding,
    this.bottomSpacing = 20.0,
    this.showBottomActionWhenUnobstructed = false,
    this.keepBottomActionAboveKeyboard = false,
  });

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    // The action can return while the remaining keyboard inset fits in its gap.
    final showBottomAction =
        keepBottomActionAboveKeyboard ||
        bottomInset == 0 ||
        (showBottomActionWhenUnobstructed &&
            bottomInset <=
                bottomSpacing + MediaQuery.paddingOf(context).bottom);

    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: showBottomAction ? 0 : bottomInset,
            ),
            child: child,
          ),
        ),
        if (showBottomAction) ...[
          Padding(
            padding:
                padding ??
                const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
            child: bottomChild,
          ),
          SizedBox(height: bottomSpacing),
          if (keepBottomActionAboveKeyboard) SizedBox(height: bottomInset),
        ],
      ],
    );
  }
}
