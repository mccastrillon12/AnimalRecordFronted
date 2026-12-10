import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../constants/app_icons.dart';

class AppBackButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Color color;
  final AlignmentGeometry alignment;
  final String? label;

  const AppBackButton({
    super.key,
    this.onPressed,
    this.color = Colors.white,
    this.alignment = Alignment.center,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    final onTap = onPressed ?? () => Navigator.pop(context);
    final icon = SvgPicture.asset(
      AppIcons.arrowLeft,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      width: 24,
      height: 24,
    );
    if (label case final text?) {
      return TextButton.icon(
        onPressed: onTap,
        icon: icon,
        label: Text(text),
        style: TextButton.styleFrom(foregroundColor: color),
      );
    }
    return IconButton(
      padding: EdgeInsets.zero,
      alignment: alignment,
      constraints: const BoxConstraints(),
      icon: icon,
      onPressed: onTap,
    );
  }
}
