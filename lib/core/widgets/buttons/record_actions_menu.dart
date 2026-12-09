import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class RecordActionsMenu extends StatefulWidget {
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const RecordActionsMenu({
    super.key,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<RecordActionsMenu> createState() => _RecordActionsMenuState();
}

class _RecordActionsMenuState extends State<RecordActionsMenu> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      onOpened: () => setState(() => _isOpen = true),
      onCanceled: () => setState(() => _isOpen = false),
      padding: EdgeInsets.zero,
      color: AppColors.white,
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 210),
      shape: RoundedRectangleBorder(borderRadius: AppBorders.medium()),
      elevation: 4,
      menuPadding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      onSelected: (value) {
        setState(() => _isOpen = false);
        if (value == 'edit') {
          widget.onEdit();
        } else {
          widget.onDelete();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'edit',
          padding: const EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: 7,
          ),
          child: Row(
            children: [
              SvgPicture.asset(
                'assets/icons/icon_edit 1.svg',
                width: 24,
                height: 24,
                colorFilter: const ColorFilter.mode(
                  AppColors.greyMedio,
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 11),
              Flexible(child: Text('Editar', style: AppTypography.body4)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          padding: const EdgeInsets.only(
            left: 24,
            right: 24,
            top: 7,
            bottom: 24,
          ),
          child: Row(
            children: [
              SvgPicture.asset(
                'assets/icons/icon_trash.svg',
                width: 24,
                height: 24,
                colorFilter: const ColorFilter.mode(
                  AppColors.errorRojo,
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 11),
              Flexible(
                child: Text(
                  'Eliminar registro',
                  style: AppTypography.body4.copyWith(
                    color: AppColors.errorRojo,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: _isOpen ? AppColors.bgBlancoAntiFlash : Colors.transparent,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Icon(
            Icons.more_horiz,
            size: 24,
            color: _isOpen ? AppColors.primaryFrances : const Color(0xFF59667A),
          ),
        ),
      ),
    );
  }
}
