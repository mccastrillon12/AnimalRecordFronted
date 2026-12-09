import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:animal_record/features/home/data/services/animal_weight_service.dart';
import 'package:flutter/material.dart';

class AnimalWeightPreferencesScreen extends StatelessWidget {
  final WeightPreferences preferences;
  final bool saving;
  final bool downloading;
  final ValueChanged<WeightPreferences> onChanged;
  final VoidCallback onDownload;

  const AnimalWeightPreferencesScreen({
    super.key,
    required this.preferences,
    required this.saving,
    required this.downloading,
    required this.onChanged,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) => ModalPageLayout(
    title: '',
    titleStyle: const TextStyle(fontSize: 0),
    backgroundColor: AppColors.white,
    bottomSafeAreaColor: AppColors.white,
    panelTopRadius: 16,
    trailingTop: 23,
    trailingIcon: IconButton(
      tooltip: 'Cerrar',
      onPressed: () => Navigator.pop(context),
      icon: const Icon(Icons.close, size: 22, color: AppColors.greyIconos),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 72),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.settings,
              size: 20,
              color: AppColors.primaryFrances,
            ),
            const SizedBox(width: 8),
            Text('Preferencias de Peso', style: AppTypography.body3),
          ],
        ),
        const SizedBox(height: 24),
        _section('Visualización'),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Unidades de peso', style: AppTypography.body5),
              _choice(
                'Kilogramos (kg)',
                !preferences.usePounds,
                () => onChanged(
                  WeightPreferences(favorGain: preferences.favorGain),
                ),
              ),
              _choice(
                'Libras (lb)',
                preferences.usePounds,
                () => onChanged(
                  WeightPreferences(
                    usePounds: true,
                    favorGain: preferences.favorGain,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text('Resaltar como favorable', style: AppTypography.body5),
              _choice(
                'Pérdida',
                !preferences.favorGain,
                () => onChanged(
                  WeightPreferences(
                    usePounds: preferences.usePounds,
                    favorGain: false,
                  ),
                ),
              ),
              _choice(
                'Aumento',
                preferences.favorGain,
                () => onChanged(
                  WeightPreferences(usePounds: preferences.usePounds),
                ),
              ),
            ],
          ),
        ),
        _section('Datos'),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Text('Descargar como XLSX', style: AppTypography.body5),
              ),
              TextButton.icon(
                onPressed: downloading ? null : onDownload,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryFrances,
                ),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.download_for_offline, size: 17),
                label: Text(downloading ? 'Descargando…' : 'Descargar'),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _section(String label) => ColoredBox(
    color: AppColors.bgBlancoAntiFlash,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
      child: Text(label, style: AppTypography.body5),
    ),
  );

  Widget _choice(String label, bool selected, VoidCallback action) => Semantics(
    checked: selected,
    inMutuallyExclusiveGroup: true,
    child: InkWell(
      onTap: selected || saving ? null : action,
      child: SizedBox(
        height: 35,
        child: Row(
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? AppColors.primaryFrances
                      : AppColors.greyBordes,
                  width: selected ? 5 : 1,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(label, style: AppTypography.body6),
          ],
        ),
      ),
    ),
  );
}
