import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class DashedFilePicker extends StatelessWidget {
  final bool hasSelectedFile;
  final VoidCallback? onTap;
  final String title;
  final String formats;
  final String sizeLimit;
  final String semanticsLabel;
  final Widget? icon;
  final double horizontalPadding;
  final TextStyle? titleStyle;
  final bool singleLineMetadata;

  const DashedFilePicker({
    super.key,
    required this.hasSelectedFile,
    required this.onTap,
    this.title = 'Pulsa aquí para subir un archivo o imagen',
    this.formats = 'PNG, JPG, JPEG o TIFF',
    this.sizeLimit = 'Archivos de hasta 10 MB',
    this.semanticsLabel = 'Seleccionar archivo o imagen',
    this.icon,
    this.horizontalPadding = 28,
    this.titleStyle,
    this.singleLineMetadata = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel,
      enabled: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: CustomPaint(
          foregroundPainter: _DashedRoundedBorderPainter(
            color: hasSelectedFile
                ? AppColors.greyBordes
                : AppColors.primaryAzulClaro,
          ),
          child: Container(
            width: double.infinity,
            height: 169,
            decoration: BoxDecoration(
              color: AppColors.bgBlancoAntiFlash,
              borderRadius: BorderRadius.circular(4),
            ),
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                icon ??
                    SvgPicture.asset(
                      'assets/icons/document-upload.svg',
                      width: AppSpacing.iconSizeSmall,
                      height: AppSpacing.iconSizeSmall,
                      colorFilter: ColorFilter.mode(
                        hasSelectedFile
                            ? AppColors.greyBordes
                            : AppColors.primaryAzulClaro,
                        BlendMode.srcIn,
                      ),
                    ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: titleStyle ?? AppTypography.body3,
                ),
                if (singleLineMetadata)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _metadata('$formats · $sizeLimit'),
                  )
                else ...[
                  _metadata(formats),
                  _metadata(sizeLimit),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _metadata(String text) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: TextAlign.center,
    style: AppTypography.body6.copyWith(color: AppColors.greyBordes),
  );
}

class _DashedRoundedBorderPainter extends CustomPainter {
  final Color color;

  const _DashedRoundedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1),
          const Radius.circular(4),
        ),
      );

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = distance + 7 < metric.length ? distance + 7 : metric.length;
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += 14;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedBorderPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
