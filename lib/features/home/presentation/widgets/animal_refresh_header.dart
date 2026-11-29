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
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onVerticalDragStart: (_) => _distance = 0,
    onVerticalDragUpdate: (details) => _distance += details.delta.dy,
    onVerticalDragEnd: (_) {
      if (_distance >= _triggerDistance) {
        unawaited(widget.indicator.currentState?.show());
      }
    },
    child: widget.child,
  );
}
