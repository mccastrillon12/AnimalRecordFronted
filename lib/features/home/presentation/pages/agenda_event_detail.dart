import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/string_formatters.dart';
import 'package:animal_record/core/widgets/feedback/app_loading_overlay.dart';
import 'package:animal_record/core/widgets/feedback/confirm_dialog.dart';
import 'package:animal_record/core/widgets/inputs/reminder_days_field.dart';
import 'package:animal_record/core/widgets/layout/base_modal_card.dart';
import 'package:animal_record/features/home/domain/entities/agenda_event.dart';
import 'package:animal_record/features/home/domain/repositories/agenda_repository.dart';
import 'package:animal_record/features/home/domain/services/agenda_dates.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class AgendaEventDetail extends StatefulWidget {
  const AgendaEventDetail({
    super.key,
    required this.event,
    required this.repository,
    required this.edit,
    required this.openAnimal,
    required this.onChanged,
  });

  final AgendaEvent event;
  final AgendaRepository repository;
  final Future<AgendaEvent?> Function(AgendaEvent) edit;
  final void Function(BuildContext context, String id) openAnimal;
  final void Function(String id, AgendaEvent? event) onChanged;

  @override
  State<AgendaEventDetail> createState() => _AgendaEventDetailState();
}

class _AgendaEventDetailState extends State<AgendaEventDetail> {
  final _deleteLoading = AppLoadingOverlay();
  late AgendaEvent _event = widget.event;
  bool _working = false;
  bool _notesExpanded = false;
  String? _error;

  @override
  void dispose() {
    _deleteLoading.hide();
    super.dispose();
  }

  Future<void> _edit() async {
    final event = await widget.edit(_event);
    if (!mounted || event == null) return;
    setState(() {
      if (_event.draft.notes != event.draft.notes) _notesExpanded = false;
      _event = event;
      _error = null;
    });
    widget.onChanged(event.id, event);
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => ConfirmDialog(
        title: '¿Eliminar evento?',
        content: SizedBox(
          width: double.infinity,
          child: Text(
            '¿Seguro quieres eliminar el evento?\n'
            'Esta acción no se puede deshacer.',
            style: AppTypography.body4,
            textAlign: TextAlign.center,
          ),
        ),
        confirmLabel: 'Eliminar',
        showCloseButton: false,
        closeOnConfirm: false,
        onConfirm: () => Navigator.of(context).pop(true),
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      _working = true;
      _error = null;
    });
    _deleteLoading.show(context);
    try {
      try {
        await widget.repository.delete(_event.id, _event.version);
      } on ApiException catch (error) {
        if (error.statusCode != null) rethrow;
        await widget.repository.delete(_event.id, _event.version);
      }
      _closeAndRefresh();
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 404) {
        _closeAndRefresh();
      } else if (error.statusCode == 409) {
        await _reloadAfterConflict();
      } else {
        _showDeleteError();
      }
    } catch (_) {
      _showDeleteError();
    } finally {
      _deleteLoading.hide();
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _reloadAfterConflict() async {
    try {
      final latest = await widget.repository.get(_event.id);
      if (!mounted) return;
      setState(() {
        if (_event.draft.notes != latest.draft.notes) _notesExpanded = false;
        _event = latest;
        _error =
            'El evento cambió. Revisa los datos antes de volver a eliminarlo.';
      });
    } on ApiException catch (error) {
      if (error.statusCode == 404) {
        _closeAndRefresh();
      } else {
        _showDeleteError();
      }
    } catch (_) {
      _showDeleteError();
    }
  }

  void _showDeleteError() {
    if (mounted) {
      setState(
        () => _error = 'No se pudo confirmar la eliminación. Reintenta.',
      );
    }
  }

  void _closeAndRefresh() {
    if (!mounted) return;
    widget.onChanged(_event.id, null);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final draft = _event.draft;
    final lastDate = draft.allDay ? AgendaDates.day(draft.end, -1) : draft.end;
    final startDate = StringFormatters.formatSpanishDate(draft.start);
    final endDate = StringFormatters.formatSpanishDate(lastDate);
    final date = startDate == endDate ? startDate : '$startDate – $endDate';
    final time = draft.allDay
        ? 'Todo el día'
        : AgendaDates.clockRange(draft.start, draft.end);
    return PopScope(
      canPop: !_working,
      child: BaseModalCard(
        title: draft.name,
        titleStyle: AppTypography.body1,
        subtitle: Text(
          '$date.  $time',
          style: AppTypography.body6.copyWith(color: AppColors.greyMedio),
        ),
        headerColor: AppColors.bgHielo,
        alignHeaderStart: true,
        scrollable: true,
        onClose: () {
          if (!_working) Navigator.of(context).pop();
        },
        outsideBottomChild: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _action(
              'Editar',
              'assets/icons/icon_edit 1.svg',
              AppColors.greyMedio,
              AppColors.white,
              _working ? null : _edit,
            ),
            const SizedBox(width: AppSpacing.m),
            _action(
              'Eliminar',
              'assets/icons/icon_trash.svg',
              AppColors.errorRojo,
              AppColors.bgRosa,
              _working ? null : _delete,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_event.animals.isNotEmpty) ...[
              _sectionLabel(_event.animals.length == 1 ? 'Animal' : 'Animales'),
              for (final animal in _event.animals)
                InkWell(
                  onTap: _working
                      ? null
                      : () => widget.openAnimal(context, animal.id),
                  child: SizedBox(
                    width: double.infinity,
                    child: Text(
                      animal.code == null || animal.code!.isEmpty
                          ? animal.name
                          : '${animal.name} · ${animal.code}',
                      style: AppTypography.body4.copyWith(
                        color: AppColors.primaryFrances,
                      ),
                    ),
                  ),
                ),
            ],
            _sectionLabel('Recordatorio'),
            Text(
              !draft.reminderEnabled
                  ? 'Desactivado'
                  : draft.daysBefore.isEmpty
                  ? 'Activado'
                  : draft.daysBefore
                        .map(ReminderDaysField.formatDay)
                        .join(' · '),
              style: AppTypography.body4,
            ),
            if (draft.notes.trim().isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(
                  top: AppSpacing.l,
                  bottom: AppSpacing.xxs,
                ),
                child: Text(
                  'Notas',
                  style: AppTypography.body6.copyWith(
                    color: AppColors.greyBordes,
                  ),
                ),
              ),
              _buildNotes(draft.notes),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.l),
              Text(
                _error!,
                style: AppTypography.body4.copyWith(color: AppColors.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String label) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.m, bottom: AppSpacing.xxs),
    child: Text(
      label,
      style: AppTypography.body6.copyWith(color: AppColors.greyMedio),
    ),
  );

  Widget _buildNotes(String notes) => LayoutBuilder(
    builder: (context, constraints) {
      final style = AppTypography.body4.copyWith(height: 1.55);
      final preview = TextPainter(
        text: TextSpan(text: notes, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 3,
        ellipsis: '…',
      )..layout(maxWidth: constraints.maxWidth);
      final isTruncated = preview.didExceedMaxLines;
      preview.dispose();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            notes,
            style: style,
            maxLines: _notesExpanded ? null : 3,
            overflow: _notesExpanded
                ? TextOverflow.visible
                : TextOverflow.ellipsis,
          ),
          if (isTruncated)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                style: TextButton.styleFrom(
                  textStyle: AppTypography.body4,
                  foregroundColor: AppColors.primaryFrances,
                ),
                onPressed: () =>
                    setState(() => _notesExpanded = !_notesExpanded),
                child: Text(_notesExpanded ? 'Ver menos' : 'Ver más'),
              ),
            ),
        ],
      );
    },
  );

  Widget _action(
    String label,
    String asset,
    Color color,
    Color background,
    VoidCallback? onPressed,
  ) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: background,
      disabledBackgroundColor: AppColors.greyIconosBackground,
      minimumSize: const Size.square(48),
    ),
    icon: SvgPicture.asset(
      asset,
      width: AppSpacing.iconSizeSmall,
      height: AppSpacing.iconSizeSmall,
      colorFilter: ColorFilter.mode(
        onPressed == null ? AppColors.greyBordes : color,
        BlendMode.srcIn,
      ),
    ),
  );
}
