import 'dart:async';

import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

class SideTooltip extends StatefulWidget {
  const SideTooltip({
    super.key,
    required this.message,
    required this.child,
    this.anchorOnRight = false,
    this.fitContent = false,
    this.manual = false,
  });

  final String message;
  final Widget child;
  final bool anchorOnRight;
  final bool fitContent;
  final bool manual;

  @override
  State<SideTooltip> createState() => SideTooltipState();
}

class SideTooltipState extends State<SideTooltip> {
  static const _displayDuration = Duration(seconds: 4);
  var _tooltipKey = GlobalKey<TooltipState>();
  Timer? _dismissTimer;

  void show() {
    final tooltip = _tooltipKey.currentState;
    if (tooltip == null) return;
    tooltip.ensureTooltipVisible();
    _dismissTimer?.cancel();
    // Flutter's programmatic show has no timeout. Reset only this tooltip.
    _dismissTimer = Timer(_displayDuration, () {
      setState(() => _tooltipKey = GlobalKey<TooltipState>());
    });
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const margin = AppSpacing.l;
    final anchorOnRight = widget.anchorOnRight;
    final reservedWidth = anchorOnRight ? 84.0 : 124.0;
    final maxWidth = (MediaQuery.sizeOf(context).width - reservedWidth).clamp(
      0.0,
      256.0,
    );
    return Tooltip(
      key: _tooltipKey,
      message: widget.message,
      triggerMode: widget.manual
          ? TooltipTriggerMode.manual
          : TooltipTriggerMode.tap,
      showDuration: _displayDuration,
      constraints: BoxConstraints(
        minWidth: widget.fitContent ? 0 : maxWidth,
        maxWidth: maxWidth,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: widget.fitContent ? AppSpacing.s : AppSpacing.m,
        vertical: 10,
      ),
      textStyle: AppTypography.body6.copyWith(
        color: AppColors.white,
        height: 20 / 12,
      ),
      decoration: ShapeDecoration(
        color: const Color(0xFF3A3A3A),
        shape: _SideTooltipBorder(anchorOnRight: anchorOnRight),
        shadows: const [
          BoxShadow(
            color: Color(0x29000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      positionDelegate: (box) {
        final width = box.tooltipSize.width;
        final left = anchorOnRight
            ? box.target.dx - 20 - width
            : box.target.dx + 20;
        final leftMargin = anchorOnRight ? margin : margin + 6;
        final rightMargin = anchorOnRight ? margin + 6 : margin;
        final maxLeft = box.overlaySize.width - rightMargin - width;
        return Offset(
          left.clamp(leftMargin, maxLeft < leftMargin ? leftMargin : maxLeft),
          box.target.dy - _SideTooltipBorder.arrowOffset,
        );
      },
      child: widget.child,
    );
  }
}

class _SideTooltipBorder extends RoundedRectangleBorder {
  const _SideTooltipBorder({required this.anchorOnRight})
    : super(borderRadius: const BorderRadius.all(Radius.circular(6)));

  static const arrowOffset = 30.0;
  final bool anchorOnRight;

  // Include the arrow in the painted fill and in the shadow.
  @override
  bool get preferPaintInterior => false;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final y = rect.top + arrowOffset;
    final edge = anchorOnRight ? rect.right : rect.left;
    final direction = anchorOnRight ? 1.0 : -1.0;
    final arrow = Path()
      ..moveTo(edge - direction, y + 5)
      ..lineTo(edge + direction * 6, y)
      ..lineTo(edge - direction, y - 5)
      ..close();
    return Path.combine(
      PathOperation.union,
      super.getOuterPath(rect, textDirection: textDirection),
      arrow,
    );
  }
}
