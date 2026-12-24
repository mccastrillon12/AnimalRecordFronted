import 'dart:async';

import 'package:flutter/material.dart';

/// Lets a downward drag on fixed content use the list's refresh indicator.
class AnimalRefreshHeader extends StatefulWidget {
  const AnimalRefreshHeader({
    super.key,
    required this.indicator,
    required this.child,
  });

  final GlobalKey<RefreshIndicatorState> indicator;
  final Widget child;

  @override
  State<AnimalRefreshHeader> createState() => _AnimalRefreshHeaderState();
}

class _AnimalRefreshHeaderState extends State<AnimalRefreshHeader> {
  static const _triggerDistance = 64.0;
  double _distance = 0;

  @override
  Widget build(BuildContext context) {
    final nested =
        context.findAncestorWidgetOfExactType<NestedScrollView>() != null &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: nested ? null : (_) => _distance = 0,
      onVerticalDragUpdate: nested
          ? null
          : (details) => _distance += details.delta.dy,
      onVerticalDragEnd: nested
          ? null
          : (_) {
              if (_distance >= _triggerDistance) {
                unawaited(widget.indicator.currentState?.show());
              }
            },
      child: widget.child,
    );
  }
}
