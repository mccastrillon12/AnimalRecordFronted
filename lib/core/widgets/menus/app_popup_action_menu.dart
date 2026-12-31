import 'dart:async';

import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class AppPopupMenuAction<T> {
  final T value;
  final String label;
  final String? iconAsset;
  final IconData? icon;
  final Key? key;
  final Color? iconColor;
  final Color? textColor;

  const AppPopupMenuAction({
    required this.value,
    required this.label,
    this.iconAsset,
    this.icon,
    this.key,
    this.iconColor,
    this.textColor,
  });
}

class AppPopupActionMenu<T> extends StatelessWidget {
  final Key? menuKey;
  final List<AppPopupMenuAction<T>> actions;
  final Offset offset;
  final PopupMenuPosition position;
  final EdgeInsetsGeometry? menuPadding;
  final double menuWidth;
  final double itemHeight;
  final bool enabled;
  final ShapeBorder shape;
  final Widget? trigger;
  final Widget? icon;
  final bool keepOpeningPosition;
  final FutureOr<void> Function(T value) onSelected;

  const AppPopupActionMenu({
    super.key,
    this.menuKey,
    required this.actions,
    required this.offset,
    this.position = PopupMenuPosition.over,
    this.menuPadding,
    this.menuWidth = 203,
    this.itemHeight = 47,
    this.enabled = true,
    this.shape = const RoundedRectangleBorder(),
    this.trigger,
    this.icon,
    this.keepOpeningPosition = false,
    required this.onSelected,
  }) : assert(
         (trigger == null) != (icon == null),
         'Provide either trigger or icon, but not both.',
       );

  @override
  Widget build(BuildContext context) {
    final items = actions
        .map(
          (action) => PopupMenuItem<T>(
            key: action.key,
            value: action.value,
            height: itemHeight,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
            child: Row(
              children: [
                if (action.icon case final icon?)
                  Icon(
                    icon,
                    size: AppSpacing.iconSizeSmall,
                    color: action.iconColor,
                  )
                else
                  SvgPicture.asset(
                    action.iconAsset!,
                    width: AppSpacing.iconSizeSmall,
                    height: AppSpacing.iconSizeSmall,
                    colorFilter: action.iconColor == null
                        ? null
                        : ColorFilter.mode(action.iconColor!, BlendMode.srcIn),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body4.copyWith(
                      color: action.textColor ?? AppColors.greyTextos,
                    ),
                  ),
                ),
              ],
            ),
          ),
        )
        .toList(growable: false);
    final constraints = BoxConstraints(
      minWidth: menuWidth,
      maxWidth: menuWidth,
    );
    if (keepOpeningPosition && trigger != null) {
      return InkWell(
        key: menuKey,
        onTap: !enabled || items.isEmpty
            ? null
            : () async {
                final button = context.findRenderObject() as RenderBox;
                final overlay =
                    Navigator.of(context).overlay!.context.findRenderObject()
                        as RenderBox;
                final anchorOffset =
                    offset +
                    (position == PopupMenuPosition.under
                        ? Offset(0, button.size.height)
                        : Offset.zero);
                final anchor = button.localToGlobal(
                  anchorOffset,
                  ancestor: overlay,
                );
                final selected = await showMenu<T>(
                  context: context,
                  position: RelativeRect.fromSize(
                    anchor & button.size,
                    overlay.size,
                  ),
                  items: items,
                  menuPadding: menuPadding,
                  shape: shape,
                  constraints: constraints,
                  color: AppColors.white,
                  elevation: 4,
                );
                if (context.mounted && selected != null)
                  await onSelected(selected);
              },
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: trigger,
      );
    }
    return Theme(
      data: Theme.of(context).copyWith(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
      ),
      child: PopupMenuButton<T>(
        key: menuKey,
        enabled: enabled,
        padding: EdgeInsets.zero,
        position: position,
        offset: offset,
        menuPadding: menuPadding,
        shape: shape,
        constraints: constraints,
        color: AppColors.white,
        elevation: 4,
        onSelected: onSelected,
        itemBuilder: (_) => items,
        icon: icon,
        child: icon == null ? trigger : null,
      ),
    );
  }
}
