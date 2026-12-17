import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds the configured tooltip even below TooltipVisibility(visible: false).
/// Flutter 3.41's byTooltip searches RawTooltip, which hidden tooltips omit.
Finder configuredTooltip(String message) => find.byWidgetPredicate(
  (widget) => widget is Tooltip && widget.message == message,
  description: 'Tooltip configured with "$message"',
);
