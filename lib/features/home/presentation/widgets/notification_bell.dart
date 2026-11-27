import 'package:animal_record/core/constants/app_icons.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class NotificationBell extends StatelessWidget {
  const NotificationBell({
    super.key,
    required this.unread,
    this.color = AppColors.white,
  });

  final int unread;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: unread > 0 ? '$unread notificaciones sin leer' : 'Notificaciones',
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        SvgPicture.asset(
          AppIcons.notification,
          width: 24,
          height: 24,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        ),
        if (unread > 0)
          Positioned(
            top: 0,
            right: 4.5,
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.secondaryCoral,
              ),
            ),
          ),
      ],
    ),
  );
}
