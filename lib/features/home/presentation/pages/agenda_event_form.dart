import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_shadows.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/string_formatters.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/dropdowns/app_multi_search_dropdown.dart';
import 'package:animal_record/core/widgets/feedback/process_cancellation_dialog.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:animal_record/core/widgets/inputs/app_time_picker.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:animal_record/core/widgets/inputs/labeled_toggle.dart';
import 'package:animal_record/core/widgets/inputs/picker_field.dart';
import 'package:animal_record/core/widgets/inputs/reminder_days_field.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:animal_record/features/home/domain/entities/agenda_event.dart';
import 'package:animal_record/features/home/domain/entities/animal_entity.dart';
import 'package:animal_record/features/home/domain/repositories/agenda_repository.dart';
import 'package:animal_record/features/home/domain/services/agenda_dates.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:uuid/uuid.dart';

DateTime _atTime(DateTime date, TimeOfDay time) =>
    DateTime.utc(date.year, date.month, date.day, time.hour, time.minute);

class AgendaEventForm extends StatefulWidget {
  const AgendaEventForm({
    super.key,
    required this.day,
    required this.animals,
    required this.repository,
    this.initialEvent,
    this.refreshAnimals,
  });

  final DateTime day;
  final List<AnimalEntity> animals;
  final AgendaRepository repository;
  final AgendaEvent? initialEvent;
  final Future<List<AnimalEntity>> Function()? refreshAnimals;

  @override
  State<AgendaEventForm> createState() => _AgendaEventFormState();
}

class _AgendaEventFormState extends State<AgendaEventForm> {
  late AgendaEvent? _editing = widget.initialEvent;
  AgendaEventDraft? get _initial => widget.initialEvent?.draft;
  late String _title = _initial?.name ?? '';
  late String _notes = _initial?.notes ?? '';
  final FocusNode _notesFocusNode = FocusNode();
  late bool _allDay = _initial?.allDay ?? false;
  late DateTime _startsAt =
      _initial?.start ??
      _atTime(widget.day, const TimeOfDay(hour: 9, minute: 0));
  late DateTime _endsAt = _initial?.allDay == true
      ? AgendaDates.day(_initial!.end, -1)
      : _initial?.end ??
            _atTime(widget.day, const TimeOfDay(hour: 10, minute: 0));
  late List<String> _animalIds = List.of(_initial?.animalIds ?? const []);
  late bool _associateAnimal = _animalIds.isNotEmpty;
  late bool _remind = _initial?.reminderEnabled ?? false;
  late List<int> _daysBefore = List.of(_initial?.daysBefore ?? const []);
  late Map<String, String> _animals = {
    for (final animal in widget.initialEvent?.animals ?? const <AgendaAnimal>[])
      animal.id: animal.name,
    ..._animalLabels(widget.animals),
  };
  bool _saving = false;
  bool _confirmingCancel = false;
  late AgendaEventDraft _baseline;
  String? _error;
  String? _field;
  AgendaEventDraft? _lastCreate;
  String? _idempotencyKey;
  AgendaEvent? _reviewEvent;

  @override
  void initState() {
    super.initState();
    _baseline = _draft;
  }

  String get _zone => _initial?.timeZone ?? agendaDefaultZone;
  DateTime get _start => _allDay ? AgendaDates.day(_startsAt) : _startsAt;
  DateTime get _end => _allDay ? AgendaDates.day(_endsAt, 1) : _endsAt;
  bool get _validRange => _allDay
      ? _end.isAfter(_start)
      : AgendaDates.instant(
          _end,
          _zone,
        ).isAfter(AgendaDates.instant(_start, _zone));
  bool get _canSave =>
      !_saving &&
      _hasChanges &&
      _reviewEvent == null &&
      _title.isNotEmpty &&
      _validRange &&
      (!_remind || _daysBefore.isNotEmpty);

  bool get _hasChanges => _draft != _baseline;

  AgendaEventDraft get _draft => AgendaEventDraft(
    name: _title,
    notes: _notes,
    allDay: _allDay,
    start: _start,
    end: _end,
    timeZone: _zone,
    animalIds: _associateAnimal ? List.of(_animalIds) : const [],
    reminderEnabled: _remind,
    daysBefore: List.of(_daysBefore),
  );

  Map<String, String> _animalLabels(List<AnimalEntity> animals) => {
    for (final animal in animals)
      if (animal.isActive && !animal.isHistorical)
        animal.id: animal.code == null
            ? animal.name
            : '${animal.name} · ${animal.code}',
  };

  Future<void> _save() async {
    if (!_canSave) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final draft = _draft;
    setState(() {
      _saving = true;
      _error = null;
      _field = null;
    });
    try {
      final editing = _editing;
      final AgendaEvent saved;
      if (editing == null) {
        if (_lastCreate != draft) {
          _idempotencyKey = const Uuid().v4();
          _lastCreate = draft;
        }
        saved = await widget.repository.create(draft, _idempotencyKey!);
      } else {
        saved = await _update(editing, draft);
      }
      if (mounted) Navigator.of(context).pop(saved);
    } on ApiException catch (error) {
      if (!mounted) return;
      final code = error.statusCode;
      if (code == 403 || (code == 409 && _editing == null)) {
        await _refreshAvailableAnimals();
      }
      if (!mounted) return;
      final fields = (error.backendMessage ?? '').toLowerCase();
      setState(() {
        _field = code == 400
            ? [
                'name',
                'notes',
                'animalids',
                'reminder',
                'start',
                'end',
              ].where(fields.contains).firstOrNull
            : null;
        _error = switch (code) {
          400 => 'Revisa los datos del evento y vuelve a guardar.',
          403 =>
            'Revisa los animales seleccionados. Alguno ya no está disponible.',
          404 => 'Este evento ya no está disponible.',
          409 when _reviewEvent != null =>
            'El evento cambió en otra sesión. Revisa la versión actual antes de guardar.',
          409 =>
            'No se pudo guardar. Revisa los animales asociados y vuelve a intentarlo.',
          _ => 'No se pudo confirmar el guardado. Puedes reintentar.',
        };
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No se pudo confirmar el guardado. Puedes reintentar.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<AgendaEvent> _update(
    AgendaEvent editing,
    AgendaEventDraft draft,
  ) async {
    try {
      return await widget.repository.update(editing.id, editing.version, draft);
    } on ApiException catch (error) {
      if (!error.isTimeout && error.statusCode != 409) rethrow;
      final latest = await widget.repository.get(editing.id);
      if (latest.draft == draft) return latest;
      if (latest.version != editing.version && mounted) {
        setState(() => _reviewEvent = latest);
      } else if (error.statusCode == 409) {
        await _refreshAvailableAnimals();
      }
      rethrow;
    }
  }

  Future<void> _refreshAvailableAnimals() async {
    try {
      final refreshed = await widget.refreshAnimals?.call();
      if (!mounted || refreshed == null) return;
      setState(() {
        _animals = _animalLabels(refreshed);
        _animalIds = _animalIds.where(_animals.containsKey).toList();
      });
    } catch (_) {
      // Keep the draft if the animals could not be refreshed.
    }
  }

  Future<void> _reviewConflict() async {
    final latest = _reviewEvent;
    if (latest == null) return;
    final current = latest.draft;
    final accept = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Versión actual del evento'),
        scrollable: true,
        content: Text(
          [
            current.name,
            '${AgendaDates.dateKey(current.start)} · ${current.allDay ? 'Todo el día' : AgendaDates.clockRange(current.start, current.end)}',
            if (current.notes.isNotEmpty) current.notes,
            if (latest.animals.isNotEmpty)
              latest.animals.map((animal) => animal.name).join(', '),
            if (current.reminderEnabled)
              current.daysBefore.map(ReminderDaysField.formatDay).join(', '),
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Volver'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Usar mi borrador'),
          ),
        ],
      ),
    );
    if (!mounted || accept != true) return;
    setState(() {
      _editing = latest;
      _baseline = latest.draft;
      _reviewEvent = null;
      _error = null;
    });
  }

  Future<void> _cancel() async {
    if (_saving || _confirmingCancel) return;
    if (!_hasChanges) {
      Navigator.of(context).pop();
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    _confirmingCancel = true;
    try {
      final discard = await showProcessCancellationDialog(context);
      if (mounted && discard) Navigator.of(context).pop();
    } finally {
      _confirmingCancel = false;
    }
  }

  @override
  void dispose() {
    _notesFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving && !_hasChanges,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: ModalPageLayout(
        title: widget.initialEvent == null ? 'Nuevo evento' : 'Editar evento',
        onClose: _cancel,
        titleStyle: AppTypography.body1,
        titlePadding: const EdgeInsets.only(top: 80, bottom: AppSpacing.l),
        showBottomActionWhenUnobstructed: true,
        bottomPadding: const EdgeInsets.fromLTRB(
          AppSpacing.l,
          AppSpacing.m,
          AppSpacing.l,
          0,
        ),
        bottomChild: CustomButton(
          text: 'Guardar',
          isLoading: _saving,
          onPressed: _canSave ? _save : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.formPadding,
          ),
          child: AbsorbPointer(
            absorbing: _saving,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CustomTextField(
                  label: 'Nombre del evento',
                  maxLength: 200,
                  initialValue: _initial?.name,
                  errorText: _field == 'name' ? _error : null,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onChanged: (value) => setState(() => _title = value.trim()),
                ),
                const SizedBox(height: AppSpacing.l),
                LabeledToggle(
                  label: 'Todo el día',
                  value: _allDay,
                  trailing: true,
                  onChanged: (value) => setState(() => _allDay = value),
                ),
                const SizedBox(height: AppSpacing.l),
                _EventDateTimeFields(
                  label: 'Desde',
                  value: _startsAt,
                  showTime: !_allDay,
                  onChanged: (value) => setState(() {
                    if (!DateUtils.isSameDay(_startsAt, value)) {
                      _endsAt = _atTime(value, TimeOfDay.fromDateTime(_endsAt));
                    }
                    _startsAt = value;
                    if (!_allDay && !_validRange) {
                      _endsAt = _startsAt.add(const Duration(hours: 1));
                    }
                  }),
                ),
                const SizedBox(height: AppSpacing.m),
                _EventDateTimeFields(
                  label: 'Hasta',
                  value: _endsAt,
                  showTime: !_allDay,
                  onChanged: (value) => setState(() => _endsAt = value),
                ),
                if (!_validRange) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _allDay
                        ? 'La fecha final debe ser igual o posterior a la inicial.'
                        : 'El fin del evento debe ser posterior al inicio.',
                    style: AppTypography.body6.copyWith(color: AppColors.error),
                  ),
                ],
                if (_field == 'start' || _field == 'end')
                  Text(
                    _error!,
                    style: AppTypography.body6.copyWith(color: AppColors.error),
                  ),
                const SizedBox(height: AppSpacing.l),
                const Divider(height: 1, color: AppColors.border),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
                  child: LabeledToggle(
                    label: 'Asociar animal',
                    value: _associateAnimal,
                    trailing: true,
                    onChanged: (value) =>
                        setState(() => _associateAnimal = value),
                  ),
                ),
                if (_associateAnimal) ...[
                  if (_animals.isEmpty)
                    Text(
                      'No hay animales disponibles para asociar.',
                      style: AppTypography.body4,
                    )
                  else
                    AppMultiSearchDropdown<String>(
                      label: 'Animal',
                      hint: 'Seleccionar animal',
                      selectedItems: _animalIds,
                      items: _animals.keys.toList(),
                      itemAsString: (id) => _animals[id] ?? id,
                      errorText: _field == 'animalids' ? _error : null,
                      isInline: true,
                      closeOnSelection: true,
                      onChanged: (value) => setState(() => _animalIds = value),
                    ),
                  const SizedBox(height: AppSpacing.m),
                ],
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: AppSpacing.m),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 168),
                  padding: const EdgeInsets.only(top: 6, bottom: 20),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: const [AppShadows.card],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 20,
                              ),
                              child: Text(
                                'Notas',
                                style: AppTypography.body4.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.greyMedio,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Editar notas',
                            onPressed: _notesFocusNode.requestFocus,
                            icon: SvgPicture.asset(
                              'assets/icons/icon_edit 1.svg',
                              width: 20,
                              height: 20,
                              colorFilter: const ColorFilter.mode(
                                AppColors.greyMedio,
                                BlendMode.srcIn,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: TextFormField(
                          focusNode: _notesFocusNode,
                          initialValue: _initial?.notes,
                          maxLength: 5000,
                          maxLines: 4,
                          keyboardType: TextInputType.multiline,
                          textCapitalization: TextCapitalization.sentences,
                          style: AppTypography.body4.copyWith(height: 1.55),
                          decoration: InputDecoration(
                            hintText: 'Escribe algunos detalles para recordar',
                            hintStyle: AppTypography.body4.copyWith(
                              color: const Color(0xFFC3C8CF),
                            ),
                            hintMaxLines: 2,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            filled: false,
                            isDense: true,
                            counterText: '',
                            errorText: _field == 'notes' ? _error : null,
                          ),
                          onChanged: (value) =>
                              setState(() => _notes = value.trim()),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
                  child: LabeledToggle(
                    label: 'Recordatorio',
                    value: _remind,
                    trailing: true,
                    onChanged: (value) => setState(() => _remind = value),
                  ),
                ),
                if (_remind) ...[
                  ReminderDaysField(
                    label: 'Anticipación',
                    selectedDays: _daysBefore,
                    errorText: _field == 'reminder' ? _error : null,
                    onChanged: (value) => setState(() => _daysBefore = value),
                  ),
                  const SizedBox(height: AppSpacing.m),
                ],
                const Divider(height: 1, color: AppColors.border),
                if (_error != null && _field == null) ...[
                  const SizedBox(height: AppSpacing.m),
                  Text(
                    _error!,
                    style: AppTypography.body4.copyWith(color: AppColors.error),
                  ),
                ],
                if (_reviewEvent != null)
                  TextButton(
                    onPressed: _reviewConflict,
                    child: const Text('Revisar cambios'),
                  ),
                const SizedBox(height: AppSpacing.m),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EventDateTimeFields extends StatelessWidget {
  const _EventDateTimeFields({
    required this.label,
    required this.value,
    required this.showTime,
    required this.onChanged,
  });

  final String label;
  final DateTime value;
  final bool showTime;
  final ValueChanged<DateTime> onChanged;

  static String _compactDate(DateTime date) {
    final month = StringFormatters.spanishMonthName(date.month).substring(0, 3);
    return '$month ${date.day}, ${date.year}';
  }

  Future<void> _pickTime(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final time = await showDialog<TimeOfDay>(
      context: context,
      builder: (_) => AppTimePicker(initialTime: TimeOfDay.fromDateTime(value)),
    );
    if (context.mounted && time != null) {
      onChanged(_atTime(value, time));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lastYear = DateTime.now().year + 20;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: AppSpacing.labelHeight,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(label, style: AppTypography.body6),
          ),
        ),
        const SizedBox(height: AppSpacing.inputTopPadding),
        Row(
          children: [
            Expanded(
              child: Semantics(
                label: 'Fecha $label',
                child: CustomDateField(
                  label: '',
                  value: value,
                  fieldDateFormatter: _compactDate,
                  lastDate: DateTime(
                    value.year > lastYear ? value.year : lastYear,
                    12,
                    31,
                  ),
                  onChanged: (day) =>
                      onChanged(_atTime(day, TimeOfDay.fromDateTime(value))),
                ),
              ),
            ),
            if (showTime) ...[
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Semantics(
                  label: 'Hora $label',
                  child: PickerField(
                    label: '',
                    text: AgendaDates.clockTime(value),
                    ellipsize: true,
                    onTap: () => _pickTime(context),
                    icon: const Icon(
                      Icons.access_time,
                      color: AppColors.greyMedio,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
