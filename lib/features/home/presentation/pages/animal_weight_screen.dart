import 'package:animal_record/core/widgets/buttons/app_close_button.dart';
import 'package:animal_record/core/widgets/buttons/record_actions_menu.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/utils/error_display.dart';
import 'package:animal_record/features/home/data/services/animal_weight_service.dart';
import 'package:animal_record/features/home/domain/services/historical_file_save_service.dart';
import 'package:animal_record/features/home/presentation/pages/animal_weight_preferences_screen.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/string_formatters.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_family_icon_box.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_weight_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:animal_record/core/widgets/feedback/side_tooltip.dart';
import 'package:flutter/services.dart';

/// Weight tracking and record management.
class AnimalWeightScreen extends StatefulWidget {
  final AnimalModel animal;

  const AnimalWeightScreen({super.key, required this.animal});

  @override
  State<AnimalWeightScreen> createState() => _AnimalWeightScreenState();
}

class _AnimalWeightScreenState extends State<AnimalWeightScreen> {
  bool _showForm = false;
  bool _showAll = false;
  bool _loading = true;
  bool _loadingPreferences = true;
  bool _historyLoadFailed = false;
  bool _saving = false;
  WeightPreferences _preferences = const WeightPreferences();
  bool _savingPreferences = false;
  bool _downloading = false;
  List<AnimalWeightRecord> _records = [];
  AnimalWeightRecord? _editing;
  String _unit = 'KG';
  String _intentKey = AnimalWeightService.newKey();
  late final AnimalWeightService _service = di.sl<AnimalWeightService>();
  String? get _periodId => widget.animal.ownershipHistory?.periodId;
  DateTime _date = _bogotaToday();
  final _kgController = TextEditingController();
  final _lbController = TextEditingController();
  bool _syncing = false;
  String _initialKg = '';
  String _initialLb = '';
  bool get _weightChanged {
    double? parse(String text) => double.tryParse(text.replaceAll(',', '.'));
    return _unit == 'KG'
        ? parse(_kgController.text) != parse(_initialKg)
        : parse(_lbController.text) != parse(_initialLb);
  }

  double? get _weight {
    if (_editing != null && !_weightChanged) return _editing!.weightKg;
    final controller = _unit == 'KG' ? _kgController : _lbController;
    return double.tryParse(controller.text.replaceAll(',', '.'));
  }

  bool get _canSave {
    final date = _date;
    final weight = _weight;
    return !_saving &&
        widget.animal.canWrite &&
        !date.isAfter(_bogotaToday()) &&
        weight != null &&
        weight > 0 &&
        (_editing == null ||
            _weightChanged ||
            !DateUtils.isSameDay(date, _editing!.date));
  }

  String? _weightError;

  @override
  void initState() {
    super.initState();
    _kgController.addListener(_syncFromKg);
    _lbController.addListener(_syncFromLb);
    final cached = _service.cachedHistory(
      widget.animal.id,
      periodId: _periodId,
    );
    if (cached == null) {
      _load();
    } else {
      _records = cached;
      _loading = false;
    }
    final preferences = _service.cachedPreferences;
    if (preferences == null) {
      _loadPreferences();
    } else {
      _preferences = preferences;
      _loadingPreferences = false;
    }
  }

  Future<void> _loadPreferences() async {
    try {
      final preferences = await _service.getPreferences();
      if (mounted && !_savingPreferences) {
        setState(() => _preferences = preferences);
      }
    } catch (_) {
      // The history remains available with the default display settings.
    } finally {
      if (mounted) setState(() => _loadingPreferences = false);
    }
  }

  void _openPreferences() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => StatefulBuilder(
          builder: (pageContext, refresh) => AnimalWeightPreferencesScreen(
            preferences: _preferences,
            saving: _savingPreferences,
            downloading: _downloading,
            onChanged: (preferences) async {
              if (_savingPreferences) return;
              refresh(() => _savingPreferences = true);
              try {
                await _service.savePreferences(preferences);
                if (mounted) setState(() => _preferences = preferences);
              } catch (_) {
                if (pageContext.mounted) {
                  ScaffoldMessenger.of(pageContext).showSnackBar(
                    const SnackBar(
                      content: Text('No se pudieron guardar las preferencias.'),
                    ),
                  );
                }
              } finally {
                _savingPreferences = false;
                if (pageContext.mounted) refresh(() {});
              }
            },
            onDownload: () async {
              if (_downloading) return;
              refresh(() => _downloading = true);
              try {
                final file = await _service.export(
                  widget.animal.id,
                  periodId: _periodId,
                );
                if (pageContext.mounted) {
                  final saved = await di.sl<HistoricalFileSaveService>().save(
                    file.bytes,
                    file.name,
                    successNotificationTitle: 'Historial de peso descargado',
                  );
                  if (saved && pageContext.mounted) {
                    ErrorDisplay.showSuccess(
                      pageContext,
                      'Historial de peso descargado.',
                    );
                  }
                }
              } catch (error) {
                if (pageContext.mounted) {
                  final message = switch (error) {
                    ApiException(statusCode: 404) =>
                      'El servidor no encontró la exportación de este historial.',
                    ApiException(statusCode: 403) =>
                      'No tienes permiso para descargar este historial.',
                    FormatException() =>
                      'El servidor no devolvió un archivo XLSX válido.',
                    PlatformException() =>
                      'El dispositivo no pudo guardar el archivo.',
                    _ => 'No se pudo descargar el historial.',
                  };
                  ErrorDisplay.showError(pageContext, message);
                }
              } finally {
                _downloading = false;
                if (pageContext.mounted) refresh(() {});
              }
            },
          ),
        ),
      ),
    );
  }

  Future<void> _load() async {
    try {
      final records = await _service.getAll(
        widget.animal.id,
        periodId: _periodId,
      );
      if (mounted) {
        setState(() {
          _records = records;
          _loading = false;
          _historyLoadFailed = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _historyLoadFailed = _records.isEmpty;
        });
        final message = error is ApiException && error.statusCode == 403
            ? 'No tienes permiso para consultar este historial de peso.'
            : 'No se pudo cargar el historial de peso.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  static DateTime _bogotaToday() {
    final now = DateTime.now().toUtc().subtract(const Duration(hours: 5));
    return DateTime(now.year, now.month, now.day);
  }

  void _error(Object error) {
    final message = switch (error) {
      ApiException(statusCode: 400) => 'Revisa la fecha y el peso ingresados.',
      ApiException(statusCode: 409) =>
        'El registro cambió. Actualiza el historial y vuelve a intentarlo.',
      ApiException(statusCode: 403) =>
        'Ya no tienes permiso para modificar el peso de este animal.',
      ApiException(statusCode: 404) => 'No se encontró el registro de peso.',
      _ => 'No se pudo completar la operación de peso. Inténtalo de nuevo.',
    };
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _openForm([AnimalWeightRecord? record]) {
    if (record != null && !record.canModify) return;
    _editing = record;
    _unit = 'KG';
    _date = record?.date ?? _bogotaToday();
    _weightError = null;
    _intentKey = AnimalWeightService.newKey();
    _syncing = true;
    _kgController.text = record == null
        ? ''
        : record.weightKg.toStringAsFixed(1).replaceAll('.', ',');
    _lbController.text = record == null
        ? ''
        : (record.weightKg * 2.2046226218)
              .toStringAsFixed(1)
              .replaceAll('.', ',');
    _syncing = false;
    _initialKg = _kgController.text;
    _initialLb = _lbController.text;
    setState(() => _showForm = true);
  }

  Future<void> _save() async {
    if (!_canSave) return;
    final date = _date;
    final weight = _weight!;
    final dateOnly = _editing != null && !_weightChanged;
    setState(() => _saving = true);
    try {
      if (_editing == null) {
        await _service.create(
          widget.animal.id,
          date,
          weight,
          _unit,
          _intentKey,
        );
      } else {
        await _service.update(
          widget.animal.id,
          _editing!,
          date,
          weight,
          dateOnly ? 'KG' : _unit,
        );
      }
      if (!mounted) return;
      setState(() {
        _showForm = false;
        _editing = null;
      });
      await _load();
    } catch (error) {
      if (mounted) _error(error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove(AnimalWeightRecord record) async {
    if (!record.canModify) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar registro'),
        content: const Text(
          '¿Está seguro de que desea eliminar este registro de peso?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _service.delete(widget.animal.id, record);
      if (mounted) await _load();
    } catch (error) {
      if (mounted) _error(error);
    }
  }

  void _syncFromKg() => _convert(_kgController, _lbController, 2.2046226218);
  void _syncFromLb() =>
      _convert(_lbController, _kgController, 1 / 2.2046226218);

  void _convert(
    TextEditingController source,
    TextEditingController target,
    double factor,
  ) {
    if (_syncing) return;
    _syncing = true;
    final value = double.tryParse(source.text.replaceAll(',', '.'));
    _unit = identical(source, _kgController) ? 'KG' : 'LB';
    target.text = value == null
        ? ''
        : (value * factor).toStringAsFixed(1).replaceAll('.', ',');
    _syncing = false;
    if (_showForm) setState(() {});
  }

  @override
  void dispose() {
    _kgController.dispose();
    _lbController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = _loading || _loadingPreferences;
    final hideTitle = _loading && _records.isEmpty;
    final showSummary = !_showForm && !_showAll && _records.isNotEmpty;
    final showHistory = _showAll && !_showForm;
    return ModalPageLayout(
      title: hideTitle
          ? ''
          : _showForm
          ? (_editing == null
                ? 'Nuevo registro del peso'
                : 'Editar registro de peso')
          : (_showAll ? 'Historial de peso' : 'Peso'),
      backgroundColor: AppColors.white,
      bottomSafeAreaColor: AppColors.white,
      titleStyle: AppTypography.body1.copyWith(
        color: AppColors.greyTextos,
        fontSize: hideTitle ? 0 : (showSummary ? 14 : null),
      ),
      titlePadding: const EdgeInsets.only(top: 74),
      panelTopRadius: 16,
      trailingTop: 23,
      trailingRight: 22,
      fixedTitle: true,
      fixedHeaderHeight: hideTitle ? 0 : (showSummary ? 134 : 120),
      fixedHeaderChild: showSummary && widget.animal.ageDisplay.isNotEmpty
          ? Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 10),
              child: Text.rich(
                TextSpan(
                  text: widget.animal.ageDisplay,
                  children: const [
                    TextSpan(
                      text: ' - Edad actual',
                      style: TextStyle(color: AppColors.greyBordes),
                    ),
                  ],
                ),
                style: AppTypography.body6,
                textAlign: TextAlign.center,
              ),
            )
          : null,
      expandFixedBody: true,
      onClose: () => Navigator.of(context).pop(),
      headerChildren: [
        if (showSummary)
          Positioned(
            top: 23,
            left: 29,
            right: 22,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                InkWell(
                  onTap: _openPreferences,
                  child: SizedBox(
                    height: 24,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.settings,
                          size: 18,
                          color: AppColors.greyIconos,
                        ),
                        const SizedBox(width: 8),
                        Center(
                          child: Text(
                            'Preferencias',
                            style: AppTypography.body6.copyWith(
                              color: AppColors.greyIconos,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(
                    Icons.close,
                    size: AppSpacing.iconSizeSmall,
                    color: AppColors.greyIconos,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 24,
                    height: 24,
                  ),
                ),
              ],
            ),
          ),
        if (showHistory)
          Positioned(
            top: 24,
            left: AppSpacing.l - 3,
            child: TextButton.icon(
              onPressed: () => setState(() => _showAll = false),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Atrás'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.greyIconos,
                padding: const EdgeInsets.fromLTRB(0, 8, AppSpacing.m, 8),
              ),
            ),
          ),
      ],
      trailingIcon: showHistory || showSummary
          ? const SizedBox.shrink()
          : AppCloseButton(
              showText: _showForm,
              onClose: _showForm
                  ? () => setState(() => _showForm = false)
                  : null,
            ),
      showBottomActionWhenUnobstructed: _showForm,
      bottomPadding: const EdgeInsets.fromLTRB(22, AppSpacing.m, 22, 0),
      bottomChild:
          !widget.animal.canWrite ||
              showHistory ||
              isLoading ||
              _historyLoadFailed
          ? const SizedBox.shrink()
          : CustomButton(
              text: _showForm
                  ? (_editing == null ? 'Guardar' : 'Guardar cambios')
                  : (_records.isEmpty ? '+ Registrar peso' : 'Registrar peso'),
              isLoading: _saving,
              onPressed: _showForm
                  ? (_canSave ? _save : null)
                  : () => _openForm(),
            ),
      child: _showForm
          ? _form()
          : (isLoading
                ? const Center(child: CircularProgressIndicator())
                : _historyLoadFailed
                ? Center(
                    child: TextButton(
                      onPressed: () {
                        setState(() => _loading = true);
                        _load();
                      },
                      child: const Text('Reintentar carga de peso'),
                    ),
                  )
                : (_records.isEmpty ? _emptyState() : _history())),
    );
  }

  Widget _emptyState() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimalFamilyIconBox(
          family: widget.animal.family,
          species: widget.animal.species,
          code: widget.animal.code,
          size: 160,
        ),
        const SizedBox(height: 40),
        Text(
          'Mantén seguimiento del peso',
          style: AppTypography.body1.copyWith(color: AppColors.greyTextos),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Text(
          'Registra un primer dato para ver el\ngráfico y comienza a analizar el peso\ndel animal.',
          textAlign: TextAlign.center,
          style: AppTypography.body4.copyWith(color: AppColors.greyTextos),
        ),
      ],
    ),
  );

  Widget _history() {
    final visible = _showAll ? _records : _records.take(6);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_showAll) ...[
            AnimalWeightChart(records: _records, preferences: _preferences),
            const SizedBox(height: 24),
            Text(
              'Historial de peso',
              style: AppTypography.body3.copyWith(color: AppColors.greyTextos),
            ),
            const SizedBox(height: 22),
          ],
          ...visible.map((record) => _recordRow(record)),
          if (!_showAll)
            TextButton.icon(
              onPressed: () => setState(() => _showAll = true),
              iconAlignment: IconAlignment.end,
              style: TextButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
                foregroundColor: AppColors.primaryFrances,
              ),
              label: Text(
                'Ver todo',
                style: AppTypography.body5.copyWith(
                  color: AppColors.primaryFrances,
                ),
              ),
              icon: const Icon(Icons.chevron_right, size: 18),
            ),
        ],
      ),
    );
  }

  Widget _recordRow(AnimalWeightRecord record) {
    final delta = record.deltaKg;
    final trend = delta == null
        ? 'Peso inicial'
        : delta == 0
        ? 'Peso estable'
        : '${_displayWeight(delta.abs())} ${_preferences.unitLabel}';
    final date = StringFormatters.formatSpanishDate(record.date);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 7),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(date, style: AppTypography.body6),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        if (delta != null && delta != 0) ...[
                          Icon(
                            delta > 0
                                ? Icons.arrow_upward
                                : Icons.arrow_downward,
                            size: 17,
                            color: (delta > 0) == _preferences.favorGain
                                ? const Color(0xFF00C58A)
                                : AppColors.errorRojo,
                          ),
                          const SizedBox(width: 7),
                        ],
                        Text(
                          trend,
                          style: AppTypography.body6.copyWith(
                            color: AppColors.greyBordes,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_showAll)
                Expanded(
                  child: Center(
                    child: Text(
                      '${_displayWeight(record.weightKg)} ${_preferences.unitLabel}',
                      style: AppTypography.body5,
                    ),
                  ),
                )
              else
                Text(
                  '${_displayWeight(record.weightKg)} ${_preferences.unitLabel}',
                  style: AppTypography.body5,
                ),
              if (_showAll && (widget.animal.canWrite || !record.canModify))
                Padding(
                  padding: const EdgeInsets.only(left: 22),
                  child: record.canModify
                      ? RecordActionsMenu(
                          key: ValueKey(record.id),
                          onEdit: () => _openForm(record),
                          onDelete: () => _remove(record),
                        )
                      : SideTooltip(
                          key: ValueKey(record.id),
                          anchorOnRight: true,
                          message: switch (record.origin) {
                            WeightRecordOrigin.clinicalHistory =>
                              'Peso registrado desde Historia clínica.',
                            WeightRecordOrigin.deworming =>
                              'Peso registrado desde Desparasitación.',
                            _ => 'Origen del registro de peso no disponible.',
                          },
                          child: SizedBox.square(
                            dimension: 28,
                            child: Center(
                              child: SvgPicture.asset(
                                'assets/icons/weight.svg',
                                width: 20,
                                height: 20,
                              ),
                            ),
                          ),
                        ),
                ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1, color: Color(0xFFE7E9ED)),
      ],
    );
  }

  Widget _form() => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.l,
      vertical: AppSpacing.l,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CustomDateField(
          label: 'Fecha',
          value: _date,
          lastDate: _bogotaToday(),
          onChanged: (date) => setState(() => _date = date),
        ),
        const SizedBox(height: AppSpacing.m),
        Text('Peso', style: AppTypography.body6),
        const SizedBox(height: AppSpacing.inputTopPadding),
        Row(
          children: [
            Expanded(
              child: CustomTextField(
                label: '',
                hint: '- kg',
                suffixText: 'kg',
                suffixTextWhenNotEmpty: true,
                controller: _kgController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                maxLength: 7,
                inputFormatters: [_decimalCommaFormatter],
                strictValidation: true,
                allowPattern: RegExp(r'^[0-9,]+$'),
                patternErrorMessage: 'Solo se permiten números y comas.',
                hideErrorText: true,
                onErrorChanged: _onWeightErrorChanged,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: CustomTextField(
                label: '',
                hint: '- lb',
                suffixText: 'lb',
                suffixTextWhenNotEmpty: true,
                controller: _lbController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                maxLength: 7,
                inputFormatters: [_decimalCommaFormatter],
                strictValidation: true,
                allowPattern: RegExp(r'^[0-9,]+$'),
                patternErrorMessage: 'Solo se permiten números y comas.',
                hideErrorText: true,
                onErrorChanged: _onWeightErrorChanged,
              ),
            ),
          ],
        ),
        if (_weightError != null) ...[
          const SizedBox(height: 4),
          Text(
            _weightError!,
            style: AppTypography.body6.copyWith(color: Colors.red),
          ),
        ],
      ],
    ),
  );

  static final _decimalCommaFormatter = TextInputFormatter.withFunction(
    (oldValue, newValue) =>
        newValue.copyWith(text: newValue.text.replaceAll('.', ',')),
  );

  void _onWeightErrorChanged(String? error) {
    if (_weightError != error) setState(() => _weightError = error);
  }

  String _displayWeight(double weight) => _preferences
      .displayWeight(weight)
      .toStringAsFixed(1)
      .replaceFirst(RegExp(r'\.0$'), '')
      .replaceAll('.', ',');
}
