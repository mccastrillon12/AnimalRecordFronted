import 'package:animal_record/core/constants/app_icons.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_shadows.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class GenealogyPageLayout extends StatelessWidget {
  const GenealogyPageLayout({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.titleStyle,
    this.headerBottomSpacing = AppSpacing.m,
    this.showHeaderShadow = false,
    this.useBackButton = false,
    this.onClose,
    this.bottomChild,
    this.bottomPadding,
    this.scrollBody = true,
    this.scrollController,
  });

  final String title;
  final Widget child;
  final Widget? subtitle;
  final TextStyle? titleStyle;
  final double headerBottomSpacing;
  final bool showHeaderShadow;
  final bool useBackButton;
  final VoidCallback? onClose;
  final Widget? bottomChild;
  final EdgeInsetsGeometry? bottomPadding;
  final bool scrollBody;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) => TooltipVisibility(
    visible: false,
    child: ModalPageLayout(
      title: '',
      titleStyle: const TextStyle(fontSize: 0),
      trailingIcon: useBackButton
          ? const SizedBox.shrink()
          : IconButton(
              onPressed: onClose ?? () => Navigator.pop(context),
              icon: const Icon(Icons.close, semanticLabel: 'Cerrar'),
              color: AppColors.greyMedio,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
      headerChildren: useBackButton
          ? [
              Positioned(
                top: AppSpacing.l,
                left: AppSpacing.l,
                child: TextButton.icon(
                  onPressed: onClose ?? () => Navigator.pop(context),
                  icon: SvgPicture.asset(
                    AppIcons.arrowLeft,
                    width: AppSpacing.m,
                    height: AppSpacing.m,
                    colorFilter: const ColorFilter.mode(
                      AppColors.greyMedio,
                      BlendMode.srcIn,
                    ),
                  ),
                  label: const Text('Atrás'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.greyMedio,
                    textStyle: AppTypography.body4,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, AppSpacing.iconSizeMedium),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
            ]
          : null,
      scrollBody: scrollBody,
      scrollController: scrollController,
      bottomChild: bottomChild,
      bottomPadding: bottomPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.greyBlanco,
              boxShadow: showHeaderShadow ? const [AppShadows.card] : null,
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.l,
                80,
                AppSpacing.l,
                headerBottomSpacing,
              ),
              child: Column(
                children: [
                  Text(
                    title,
                    style:
                        titleStyle ??
                        AppTypography.heading1.copyWith(
                          fontSize: 16,
                          color: AppColors.greyTextos,
                        ),
                    textAlign: TextAlign.center,
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    subtitle!,
                  ],
                ],
              ),
            ),
          ),
          if (scrollBody) child else Expanded(child: child),
        ],
      ),
    ),
  );
}
