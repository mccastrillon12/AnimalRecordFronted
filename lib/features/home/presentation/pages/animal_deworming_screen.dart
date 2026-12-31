import 'package:animal_record/core/widgets/feedback/confirm_dialog.dart';
import '../widgets/animal_weight_input.dart';
import 'package:animal_record/features/home/domain/entities/agenda_event.dart';
import 'package:animal_record/features/home/domain/services/agenda_dates.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'package:animal_record/core/widgets/feedback/side_tooltip.dart';
import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/theme/app_shadows.dart';
import 'package:animal_record/core/widgets/inputs/selected_file_tile.dart';
import 'package:animal_record/core/widgets/dropdowns/app_dropdown.dart';
import 'package:animal_record/core/widgets/menus/app_popup_action_menu.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/medical_documents/presentation/mappers/medical_document_app_profile_mapper.dart';
import 'package:animal_record/features/shared_files/domain/entities/shared_file_analysis_entity.dart';
import 'package:animal_record/features/shared_files/domain/usecases/export_shared_file_analysis_pdf_usecase.dart';
import 'package:animal_record/core/widgets/media/image_preview_dialog.dart';
import 'package:animal_record/core/widgets/inputs/dashed_file_picker.dart';
import 'package:animal_record/core/widgets/feedback/app_loading_indicator.dart';
import 'package:animal_record/core/widgets/buttons/custom_radio_button.dart';
import 'package:animal_record/core/utils/string_formatters.dart';
import 'package:animal_record/core/constants/app_icons.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:animal_record/core/utils/error_display.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/home/presentation/pages/vaccination_card_screen.dart';
import 'package:animal_record/features/medical_documents/presentation/widgets/medical_document_card.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:animal_record/features/medical_documents/presentation/widgets/vaccination_reminder_fields.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/inputs/labeled_toggle.dart';
import 'package:animal_record/features/home/data/services/animal_deworming_service.dart';
import 'package:animal_record/features/home/data/services/animal_weight_service.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_status_tag.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:convert';
import 'package:uuid/uuid.dart';

class AnimalDewormingScreen extends StatefulWidget {
  final AnimalModel animal;
  const AnimalDewormingScreen({super.key, required this.animal});
  @override
  State<AnimalDewormingScreen> createState() => _AnimalDewormingScreenState();
}

class _DewormingHeaderShadowClipper extends CustomClipper<Rect> {
  const _DewormingHeaderShadowClipper();

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width, size.height + 16);

  @override
  bool shouldReclip(_DewormingHeaderShadowClipper oldClipper) => false;
}

class _AnimalDewormingScreenState extends State<AnimalDewormingScreen> {
  String? get periodId => widget.animal.ownershipHistory?.periodId;
  late final AnimalDewormingService service = AnimalDewormingService(
    di.sl<ApiClient>(),
  );
  DewormingCurrent? current;
  final records = <DewormingRecord>[];
  String? cursor;
  bool loading = true, historyLoading = false, historical = false;
  String? error;

  @override
  void initState() {
    super.initState();
    historical = periodId != null;
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      loading = true;
      error = null;
      records.clear();
      cursor = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        if (periodId == null) service.current(widget.animal.id),
        service.history(widget.animal.id, periodId: periodId),
      ]);
      if (!mounted) return;
      setState(() {
        current = periodId == null ? results[0] as DewormingCurrent : null;
        final page = results.last as DewormingPage;
        records.addAll(page.items);
        cursor = page.nextCursor;
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          loading = false;
        });
      }
    }
  }

  Future<void> _more() async {
    if (cursor == null || historyLoading) return;
    setState(() => historyLoading = true);
    try {
      final page = await service.history(
        widget.animal.id,
        cursor: cursor,
        periodId: periodId,
      );
      if (mounted) {
        setState(() {
          records.addAll(page.items);
          cursor = page.nextCursor;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => historyLoading = false);
    }
  }

  Future<void> _detail(DewormingRecord record) async {
    try {
      final full = await service.detail(
        widget.animal.id,
        record.id,
        periodId: periodId,
      );
      if (!mounted) return;
      final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => DewormingCertificate(
            animal: widget.animal,
            record: full,
            service: service,
            periodId: periodId,
          ),
        ),
      );
      if (mounted && changed == true) await _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) => ModalPageLayout(
    title: 'Desparasitaciones',
    titleStyle: AppTypography.heading2.copyWith(color: AppColors.textPrimary),
    titlePadding: const EdgeInsets.fromLTRB(
      AppSpacing.l,
      80,
      AppSpacing.l,
      AppSpacing.l,
    ),
    trailingTop: AppSpacing.l,
    trailingRight: AppSpacing.l,
    trailingIcon: IconButton(
      tooltip: 'Cerrar',
      onPressed: () => Navigator.pop(context),
      icon: const Icon(Icons.close, color: AppColors.greyIconos),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
    ),
    scrollBody: false,
    bottomChild: !historical && widget.animal.canWrite && periodId == null
        ? CustomButton(
            text: '+ Nueva desparasitación',
            onPressed: loading || current == null ? null : _create,
          )
        : null,
    child: Column(
      children: [
        if (periodId == null)
          DefaultTabController(
            length: 2,
            initialIndex: historical ? 1 : 0,
            child: ClipRect(
              clipper: const _DewormingHeaderShadowClipper(),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: AppColors.white,
                  boxShadow: [AppShadows.card],
                  border: Border(
                    bottom: BorderSide(color: AppColors.greyDelineante),
                  ),
                ),
                child: TabBar(
                  onTap: (index) => setState(() => historical = index == 1),
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
                  labelColor: AppColors.primaryFrances,
                  unselectedLabelColor: AppColors.greyBordes,
                  labelStyle: AppTypography.body5,
                  unselectedLabelStyle: AppTypography.body5,
                  indicatorColor: AppColors.primaryFrances,
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerHeight: 0,
                  tabs: const [
                    Tab(text: 'Vigente', height: 40),
                    Tab(text: 'Historial', height: 40),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: loading
              ? const Center(child: AppLoadingIndicator())
              : error != null
              ? Center(
                  child: TextButton(
                    onPressed: _reload,
                    child: const Text('No se pudo cargar. Reintentar'),
                  ),
                )
              : (historical
                    ? records.isEmpty && cursor == null
                    : current?.internal == null &&
                          current?.external == null &&
                          current?.mixed == null)
              ? _emptyState(
                  inviteToCreate: !historical && widget.animal.canWrite,
                )
              : ListView(
                  padding: const EdgeInsets.all(AppSpacing.l),
                  children: historical
                      ? [
                          for (final record in records) _recordCard(record),
                          if (cursor != null)
                            TextButton(
                              onPressed: historyLoading ? null : _more,
                              child: const Text('Cargar más'),
                            ),
                        ]
                      : [
                          _currentCard(
                            'Desparasitación interna',
                            current?.internal,
                          ),
                          const SizedBox(height: AppSpacing.l),
                          _currentCard(
                            'Desparasitación externa',
                            current?.external,
                          ),
                          const SizedBox(height: AppSpacing.l),
                          _currentCard('Desparasitación mixta', current?.mixed),
                        ],
                ),
        ),
      ],
    ),
  );

  Widget _emptyState({required bool inviteToCreate}) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Aún no hay registros de desparasitación.',
            style: AppTypography.body3.copyWith(
              color: AppColors.greyTextos,
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          if (inviteToCreate) ...[
            const SizedBox(height: AppSpacing.m),
            Text(
              'Registra la primera desparasitación de tu animal.',
              style: AppTypography.body4.copyWith(color: AppColors.greyTextos),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    ),
  );

  Future<void> _create() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _DewormingForm(
          animal: widget.animal,
          service: service,
          current: current!,
        ),
      ),
    );
    if (mounted && saved == true) await _reload();
  }

  Widget _currentCard(String title, DewormingRecord? record) =>
      MedicalDocumentCard(
        onTap: record == null ? null : () => _detail(record),
        title: Text(title, style: AppTypography.body3),
        body: Column(
          children: [
            _row('Última aplicación:', _displayDate(record?.appliedOn)),
            const SizedBox(height: AppSpacing.xs),
            _row('Producto:', record?.brand ?? '—'),
            if (record == null) const SizedBox(height: AppSpacing.xs),
          ],
        ),
        footer: record == null
            ? null
            : Align(
                alignment: Alignment.centerRight,
                child: _certificateAction(record),
              ),
      );

  Widget _recordCard(DewormingRecord record) {
    const menuButtonWidth = 48.0;
    final isInternal = record.type == 'INTERNAL';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            AppSpacing.m,
            AppSpacing.xs,
            AppSpacing.s,
          ),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(
                      top: 16,
                      right: menuButtonWidth,
                    ),
                    child: Text(
                      _displayDate(record.appliedOn),
                      style: AppTypography.body6,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  _row('Producto:', record.brand),
                  if (record.authorName case final author?) ...[
                    const SizedBox(height: AppSpacing.xs),
                    _row('Por:', author),
                  ],
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      AnimalStatusTag(
                        label: _dewormingTypeLabel(record.type),
                        color: isInternal
                            ? AppColors.primaryFrances
                            : AppColors.greyTextos,
                        background: AppColors.bgHielo,
                      ),
                      const SizedBox(width: AppSpacing.s),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: _certificateAction(record),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Positioned(
                right: 0,
                top: 0,
                child: AppPopupActionMenu<String>(
                  keepOpeningPosition: true,
                  menuWidth: 128,
                  offset: const Offset(
                    -AppSpacing.xxs - AppSpacing.iconSizeSmall / 2,
                    0,
                  ),
                  position: PopupMenuPosition.under,
                  menuPadding: EdgeInsets.zero,
                  actions: [
                    if (record.canEdit &&
                        widget.animal.canWrite &&
                        periodId == null)
                      AppPopupMenuAction(
                        value: 'edit',
                        label: 'Editar',
                        iconAsset: AppIcons.edit,
                        iconColor: AppColors.greyMedio,
                      ),
                    if (record.canDelete &&
                        widget.animal.canWrite &&
                        periodId == null)
                      AppPopupMenuAction(
                        value: 'delete',
                        label: 'Eliminar',
                        iconAsset: 'assets/icons/icon_trash.svg',
                        iconColor: AppColors.errorRojo,
                        textColor: AppColors.errorRojo,
                      ),
                  ],
                  onSelected: (action) async {
                    if (action == 'edit') {
                      final full = await service.detail(
                        widget.animal.id,
                        record.id,
                      );
                      if (!mounted || !full.canEdit) return;
                      final changed = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _DewormingForm(
                            animal: widget.animal,
                            service: service,
                            editing: full,
                          ),
                        ),
                      );
                      if (mounted && changed != null) await _reload();
                    } else {
                      showDialog<void>(
                        context: context,
                        builder: (dialogContext) => ConfirmDialog(
                          title:
                              '¿Está seguro de eliminar esta desparasitación?',
                          description:
                              'Se eliminarán el certificado y sus recordatorios pendientes.',
                          confirmLabel: 'Eliminar',
                          onConfirm: () async {
                            try {
                              await service.delete(widget.animal.id, record);
                              if (mounted) await _reload();
                            } catch (_) {
                              if (mounted) {
                                ErrorDisplay.showError(
                                  context,
                                  'No se pudo eliminar. Actualiza el historial e inténtalo de nuevo.',
                                );
                                await _reload();
                              }
                            }
                          },
                        ),
                      );
                    }
                  },
                  trigger: const SizedBox(
                    width: menuButtonWidth,
                    height: menuButtonWidth,
                    child: Padding(
                      padding: EdgeInsets.only(right: AppSpacing.xxs),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Icon(
                          Icons.more_vert,
                          size: AppSpacing.iconSizeSmall,
                          color: AppColors.greyMedio,
                          semanticLabel: 'Opciones de desparasitación',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.greyDelineante),
      ],
    );
  }

  Widget _certificateAction(DewormingRecord record) => TextButton.icon(
    onPressed: () => _detail(record),
    iconAlignment: IconAlignment.end,
    icon: SvgPicture.asset(
      AppIcons.arrowRight,
      width: AppSpacing.iconSizeSmall,
      height: AppSpacing.iconSizeSmall,
    ),
    style: TextButton.styleFrom(
      foregroundColor: AppColors.greyMedio,
      textStyle: AppTypography.body3,
      shape: RoundedRectangleBorder(borderRadius: AppBorders.small()),
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    label: const Text('Ver certificado'),
  );
}

String _displayDate(String? value) {
  final parsed = DateTime.tryParse(value ?? '');
  if (parsed == null) return '—';
  return StringFormatters.formatSpanishDate(parsed);
}

Widget _row(String label, String value) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    SizedBox(
      width: 122,
      child: Text(
        label,
        style: AppTypography.body6.copyWith(color: AppColors.greyBordes),
      ),
    ),
    Expanded(child: Text(value, style: AppTypography.body6)),
  ],
);

class DewormingCertificate extends StatefulWidget {
  final AnimalModel animal;
  final DewormingRecord record;
  final AnimalDewormingService service;
  final String? periodId;
  const DewormingCertificate({
    super.key,
    required this.animal,
    required this.record,
    required this.service,
    this.periodId,
  });

  Widget agendaDestination() {
    if (periodId != null ||
        animal.ownershipHistory?.periodId != null ||
        !animal.canWrite ||
        record.editingDeadline == null ||
        !record.canEdit) {
      return this;
    }
    return _DewormingForm(animal: animal, service: service, editing: record);
  }

  @override
  State<DewormingCertificate> createState() => _DewormingCertificateState();
}

class _DewormingCertificateState extends State<DewormingCertificate> {
  final _menuAnchor = GlobalKey();
  late DewormingRecord record = widget.record;
  AnimalModel get animal => widget.animal;
  AnimalDewormingService get service => widget.service;
  String? get periodId => widget.periodId;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bgOxford,
    body: Stack(
      children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.backgroundDegrade),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SvgPicture.asset(
            AppIcons.vaccinationCertificateBackground,
            height: 296,
            fit: BoxFit.fill,
          ),
        ),
        SafeArea(
          child: Column(
            children: [
              CertificateHeader(
                title: 'Certificado de desparasitación',
                keyPrefix: 'deworming-certificate',
                trailing: _DewormingCertificateMenu(
                  key: _menuAnchor,
                  onSend: () => _export(context),
                  onEdit: periodId == null && animal.canWrite && record.canEdit
                      ? () => _edit(context)
                      : null,
                ),
              ),
              const SizedBox(
                key: Key('deworming-certificate-fixed-content-gap'),
                height: AppSpacing.xl,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, AppSpacing.xl),
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.m,
                        AppSpacing.m,
                        AppSpacing.m,
                        AppSpacing.xl,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.bgHielo,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          CertificateAnimalPhoto(animal: animal),
                          const SizedBox(height: 20),
                          CertificateProfileInformation(
                            animal: animal,
                            user: _currentTutor(context),
                            weightText: _recordWeight(),
                          ),
                          const SizedBox(height: 20),
                          _detailsCard(context),
                        ],
                      ),
                    ),
                    const CertificateFooter(
                      logoKey: Key('deworming-certificate-footer-logo'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Future<void> _edit(BuildContext context) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _DewormingForm(animal: animal, service: service, editing: record),
      ),
    );
    if (result == null || !mounted) return;
    if (result) {
      Navigator.pop(this.context, true);
      return;
    }
    try {
      final latest = await service.detail(animal.id, record.id);
      if (mounted) setState(() => record = latest);
    } catch (_) {
      if (mounted) {
        ErrorDisplay.showError(
          this.context,
          'No se pudo actualizar el certificado.',
        );
      }
    }
  }

  String _recordWeight() {
    final kg = record.data['weightKg'];
    final lb = record.data['weightLb'];
    final usePounds =
        lb is num && (record.data['weightUnit'] == 'LB' || kg is! num);
    final weight = usePounds ? lb : kg;
    if (weight is! num || !weight.isFinite) return '—';
    final formatted = weight
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '')
        .replaceAll('.', ',');
    return '$formatted ${usePounds ? 'lb' : 'kg'}';
  }

  UserEntity? _currentTutor(BuildContext context) =>
      switch (periodId == null ? context.read<AuthBloc?>()?.state : null) {
        AuthSuccess(:final user) => user,
        _ => null,
      };

  Future<void> _export(BuildContext context) async {
    final user = _currentTutor(context);
    try {
      final history = await service.allHistory(animal.id, periodId: periodId);
      if (!context.mounted) return;
      final records =
          [
            for (final application in history)
              if (application.id != record.id) application,
            record,
          ]..sort((first, second) {
            final typeOrder = second.type.compareTo(first.type);
            if (typeOrder != 0) return typeOrder;
            final dateOrder = second.appliedOn.compareTo(first.appliedOn);
            return dateOrder != 0 ? dateOrder : first.id.compareTo(second.id);
          });
      final applications = <SharedFileMedicationAnalysisEntity>[];
      const batchSize = 8;
      for (var start = 0; start < records.length; start += batchSize) {
        applications.addAll(
          await Future.wait(
            records.skip(start).take(batchSize).map(_pdfApplication),
          ),
        );
        if (!context.mounted) return;
      }
      final shared = await di.sl<ExportSharedFileAnalysisPdfUseCase>()(
        SharedFileAnalysisEntity(
          documentType: dewormingCardPdfTitle,
          documentNumber: '',
          date: null,
          originalFileName: '',
          patient: sharedFilePatientFromAnimal(
            animal,
            weightOverride: _recordWeight(),
          ),
          tutor: sharedFileTutorFromApp(user, animal),
          medications: applications,
        ),
      );
      if (shared && context.mounted) {
        ErrorDisplay.showSuccess(context, 'El archivo se compartió con éxito.');
      }
    } catch (_) {
      if (context.mounted) {
        ErrorDisplay.showError(
          context,
          'No se pudo preparar el PDF. Inténtalo nuevamente.',
        );
      }
    }
  }

  Future<SharedFileMedicationAnalysisEntity> _pdfApplication(
    DewormingRecord application,
  ) async {
    if (!const [
          'dose',
          'manufacturer',
          'hasLabel',
        ].every(application.data.containsKey) &&
        application.id != record.id) {
      application = await service.detail(
        animal.id,
        application.id,
        periodId: periodId,
      );
    }
    final label = application.hasLabel
        ? await service.labelUrl(animal.id, application.id, periodId: periodId)
        : null;
    if (label != null && label.trim().isEmpty) {
      throw const FormatException(
        'El registro no devolvió la URL de la etiqueta.',
      );
    }
    return SharedFileMedicationAnalysisEntity(
      name: _dewormingTypeLabel(application.type),
      instructions: '',
      details: [
        for (final (label, value) in _productDetails(application))
          SharedFileAnalysisDetailEntity(label: label, value: value),
      ],
      originalUrl: label?.trim(),
    );
  }

  List<(String, String)> _productDetails(DewormingRecord application) => [
    ('Fecha', _displayDate(application.appliedOn)),
    ('Tipo de producto', application.productTypeName ?? '—'),
    ('Marca', application.brand),
    ('Fabricante', application.data['manufacturer']?.toString() ?? '—'),
    ('Dosis', application.dose),
  ];

  Widget _detailsCard(BuildContext context) {
    final details = _productDetails(record);
    final notes = record.data['notes']?.toString().trim() ?? '';
    return CertificateInformationCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.m,
        AppSpacing.xl,
        AppSpacing.m,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            Icons.verified_user,
            size: 22,
            color: AppColors.primaryAzulClaro,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Certificado de desparasitación',
            style: AppTypography.body3,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            _dewormingTypeLabel(record.type),
            style: AppTypography.body6,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.l),
          CertificateDetailRow(
            label: 'Próxima dosis',
            value: Text(_displayDate(record.nextDoseDate)),
          ),
          const SizedBox(height: AppSpacing.l),
          Text('Detalles del desparasitante', style: AppTypography.body4Bold),
          const SizedBox(height: AppSpacing.m),
          for (final (label, value) in details) ...[
            CertificateDetailRow(label: label, value: Text(value)),
            const SizedBox(height: AppSpacing.xs),
          ],
          CertificateDetailRow(
            label: 'Etiqueta',
            value: record.hasLabel
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 24),
                        alignment: Alignment.centerLeft,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => _viewLabel(context),
                      child: const Text('Ver etiqueta'),
                    ),
                  )
                : const Text('—'),
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            CertificateDetailRow(label: 'Observaciones', value: Text(notes)),
          ],
        ],
      ),
    );
  }

  Future<void> _viewLabel(BuildContext context) async {
    try {
      final url = await service.labelUrl(
        animal.id,
        record.id,
        periodId: periodId,
      );
      if (!context.mounted) return;
      final menuBox = _menuAnchor.currentContext?.findRenderObject();
      final closeRect = menuBox is RenderBox && menuBox.hasSize
          ? Rect.fromCenter(
              center: menuBox.localToGlobal(menuBox.size.center(Offset.zero)),
              width: previewControlSize,
              height: previewControlSize,
            )
          : null;
      await showDialog<void>(
        context: context,
        barrierColor: AppColors.overlayBlack,
        useSafeArea: false,
        builder: (_) =>
            ImagePreviewDialog(imageUrl: url, closeIconRect: closeRect),
      );
    } catch (_) {
      if (context.mounted) {
        ErrorDisplay.showError(context, 'No se pudo abrir la etiqueta.');
      }
    }
  }
}

class _DewormingCertificateMenu extends StatefulWidget {
  const _DewormingCertificateMenu({
    super.key,
    required this.onSend,
    this.onEdit,
  });

  final Future<void> Function() onSend;
  final Future<void> Function()? onEdit;

  @override
  State<_DewormingCertificateMenu> createState() =>
      _DewormingCertificateMenuState();
}

class _DewormingCertificateMenuState extends State<_DewormingCertificateMenu> {
  bool _sending = false;

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await widget.onSend();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppPopupActionMenu<String>(
    menuKey: const Key('deworming-certificate-menu'),
    position: PopupMenuPosition.under,
    offset: const Offset(-24, 0),
    menuPadding: EdgeInsets.zero,
    menuWidth: 128,
    enabled: !_sending,
    actions: [
      if (widget.onEdit != null)
        const AppPopupMenuAction(
          value: 'edit',
          label: 'Editar',
          iconAsset: AppIcons.edit,
          iconColor: AppColors.greyMedio,
        ),
      const AppPopupMenuAction(
        value: 'send',
        label: 'Enviar',
        iconAsset: AppIcons.export,
        iconColor: AppColors.greyMedio,
      ),
    ],
    onSelected: (value) => value == 'edit' ? widget.onEdit?.call() : _send(),
    trigger: SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: _sending
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.white,
                  semanticsLabel: 'Preparando PDF',
                ),
              )
            : const Icon(
                Icons.more_vert,
                color: AppColors.white,
                size: AppSpacing.iconSizeSmall,
                semanticLabel: 'Opciones del certificado',
              ),
      ),
    ),
  );
}

Widget _paper(
  Widget child, {
  EdgeInsetsGeometry padding = const EdgeInsets.all(AppSpacing.m),
}) {
  final radius = AppBorders.medium();
  return Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned.fill(
        child: ClipRect(
          clipper: const _BottomCardShadowClipper(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: const [AppShadows.card],
            ),
          ),
        ),
      ),
      Container(
        padding: padding,
        decoration: BoxDecoration(color: AppColors.white, borderRadius: radius),
        child: child,
      ),
    ],
  );
}

class _BottomCardShadowClipper extends CustomClipper<Rect> {
  const _BottomCardShadowClipper();

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    0,
    size.height,
    size.width,
    AppShadows.card.offset.dy + 2 * AppShadows.card.blurRadius,
  );

  @override
  bool shouldReclip(covariant _BottomCardShadowClipper oldClipper) => false;
}

DateTime dewormingApplicationToday([DateTime? now]) => DateUtils.dateOnly(
  AgendaDates.wallTime(now ?? DateTime.now(), agendaDefaultZone),
);

class _DewormingForm extends StatefulWidget {
  final AnimalModel animal;
  final AnimalDewormingService service;
  final DewormingCurrent? current;
  final DewormingRecord? editing;
  const _DewormingForm({
    required this.animal,
    required this.service,
    this.current,
    this.editing,
  });
  @override
  State<_DewormingForm> createState() => _DewormingFormState();
}

class _DewormingFormState extends State<_DewormingForm> {
  static const _doseMaxLength = 160;
  static final _numericDose = RegExp(r'^\d+(?:[.,]\d*)?$');
  final key = GlobalKey<FormState>();
  final kg = TextEditingController(),
      lb = TextEditingController(),
      brand = TextEditingController(),
      dose = TextEditingController(),
      manufacturer = TextEditingController(),
      notes = TextEditingController();
  final notesFocus = FocusNode();
  String? intentKey;
  String? lastSubmission;
  bool showLabel = false;
  DateTime applied = dewormingApplicationToday();
  DateTime? next;
  String type = 'INTERNAL', unit = 'KG';
  String? productTypeId;
  String? productTypeName;
  String get _doseUnit => dewormingDoseUnit(productTypeName);
  late Future<Map<String, String>> productTypes;
  bool reminder = false, saving = false;
  List<int> days = [];
  XFile? selectedLabel;
  Uint8List? selectedLabelBytes;
  bool pickingLabel = false;
  String? _initialValues;
  bool _leaving = false;
  String get _values => jsonEncode([
    brand.text,
    dose.text,
    manufacturer.text,
    notes.text,
    kg.text,
    lb.text,
    type,
    productTypeId,
    applied.toIso8601String(),
    next?.toIso8601String(),
    reminder,
    days,
    showLabel,
    selectedLabel?.path,
  ]);
  bool get _changed => _initialValues != null && _values != _initialValues;
  String _weightHelp = 'Ingresa el peso del animal en kg o lb.';

  @override
  void initState() {
    super.initState();
    final record = widget.editing;
    if (record != null) {
      type = record.type;
      productTypeId = record.productTypeId;
      productTypeName = record.productTypeName;
      applied = StringFormatters.parseCivilDate(record.appliedOn) ?? applied;
      next = StringFormatters.parseCivilDate(record.nextDoseDate);
      brand.text = record.brand;
      dose.text = editableDewormingDose(record.dose);
      manufacturer.text = record.data['manufacturer'] as String? ?? '';
      notes.text = record.data['notes'] as String? ?? '';
      days = (record.data['reminderDays'] as List? ?? [])
          .whereType<int>()
          .toList();
      reminder = days.isNotEmpty;
      showLabel = record.hasLabel;
    }
    productTypes = _loadProductTypes();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _initialValues ??= _values);
    });
    final weightKg = record == null
        ? widget.current?.weightKg
        : (record.data['weightKg'] as num?)?.toDouble();
    final weightLb = record == null
        ? widget.current?.weightLb
        : (record.data['weightLb'] as num?)?.toDouble();
    if (record?.data['weightUnit'] == 'LB' &&
        weightLb != null &&
        weightLb.isFinite &&
        weightLb > 0) {
      lb.text = weightLb.toString().replaceAll('.', ',');
      _sync(false);
      return;
    }
    if (weightKg != null && weightKg.isFinite && weightKg > 0) {
      kg.text = weightKg.toString().replaceAll('.', ',');
      _sync(true);
    } else if (weightLb != null && weightLb.isFinite && weightLb > 0) {
      lb.text = weightLb.toString().replaceAll('.', ',');
      _sync(false);
    }
    if (record == null && kg.text.isNotEmpty) {
      _weightHelp = 'El peso precargado se puede editar si ha cambiado.';
      _loadWeightDate();
    }
  }

  Future<void> _loadWeightDate() async {
    try {
      final history = await di.sl<AnimalWeightService>().getAll(
        widget.animal.id,
      );
      if (!mounted || history.isEmpty) return;
      final kg = widget.current!.weightKg;
      final inKg = kg != null && kg.isFinite && kg > 0;
      final original = inKg ? kg : widget.current!.weightLb!;
      DateTime? recordedOn;
      for (final record in history) {
        final value = inKg ? record.weightKg : record.weightKg * 2.20462262;
        if (value.toStringAsFixed(2) != original.toStringAsFixed(2)) continue;
        if (recordedOn == null || record.date.isAfter(recordedOn)) {
          recordedOn = record.date;
        }
      }
      if (recordedOn == null) return;
      final date = StringFormatters.formatSpanishDate(recordedOn);
      setState(() {
        _weightHelp =
            'El peso precargado corresponde al último registrado en la aplicación en:\n$date';
      });
    } catch (_) {
      // Keep the general help available if the weight history cannot be read.
    }
  }

  void _sync(bool fromKg) {
    unit = fromKg ? 'KG' : 'LB';
    syncAnimalWeight((fromKg ? kg : lb).text, fromKg ? lb : kg, fromKg: fromKg);
  }

  @override
  void dispose() {
    notesFocus.dispose();
    for (final c in [kg, lb, brand, dose, manufacturer, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  Future<void> _save() async {
    if (saving ||
        pickingLabel ||
        (widget.editing != null && (!_changed || !widget.editing!.canEdit)) ||
        !key.currentState!.validate())
      return;
    if (applied.isAfter(dewormingApplicationToday())) {
      ErrorDisplay.showError(
        context,
        'La fecha de aplicación no puede ser posterior a hoy en Colombia.',
      );
      return;
    }
    if (next != null && !next!.isAfter(applied)) {
      ErrorDisplay.showError(
        context,
        'La próxima dosis debe ser posterior a la aplicación.',
      );
      return;
    }
    if (reminder && next == null) {
      ErrorDisplay.showError(
        context,
        'Selecciona la fecha de la próxima dosis.',
      );
      return;
    }
    setState(() => saving = true);
    final weight = double.tryParse(_weightText.replaceAll(',', '.'));
    final payload = <String, dynamic>{
      'appliedOn': _date(applied),
      'type': type,
      if (productTypeId != null) 'productTypeId': productTypeId,
      'brand': brand.text.trim(),
      'dose': _savedDose,
      if (weight != null) 'weight': weight,
      if (weight != null) 'weightUnit': unit,
      if (widget.editing case final record?) 'version': record.version,
      'manufacturer': manufacturer.text.trim().isEmpty
          ? null
          : manufacturer.text.trim(),
      'notes': notes.text.trim().isEmpty ? null : notes.text.trim(),
      'nextDoseDate': next == null ? null : _date(next!),
      'reminderDays': reminder ? days : <int>[],
    };
    final labelPath = selectedLabel?.path;
    final submission = jsonEncode([payload, labelPath]);
    if (lastSubmission != submission) {
      intentKey = const Uuid().v4();
      lastSubmission = submission;
    }
    try {
      await widget.service.save(
        widget.animal.id,
        payload,
        labelPath: labelPath,
        idempotencyKey: intentKey,
        editing: widget.editing,
        removeLabel: widget.editing?.hasLabel == true && !showLabel,
      );
      if (!mounted) return;
      if (widget.editing == null && weight != null) {
        if (di.sl.isRegistered<AnimalWeightService>()) {
          di.sl<AnimalWeightService>().invalidateAnimals([widget.animal.id]);
        }
        final animals = context.read<AnimalCubit?>();
        if (animals?.animals.any((animal) => animal.id == widget.animal.id) ==
            true) {
          unawaited(animals!.loadAnimalDetails(widget.animal.id));
        }
      }
      ErrorDisplay.showSuccess(
        context,
        'Desparasitación guardada exitosamente.',
      );
      Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (!mounted) return;
      if (widget.editing != null && error.statusCode == 409) {
        ErrorDisplay.showError(
          context,
          'El registro cambió. Se actualizará el certificado.',
        );
        Navigator.pop(context, false);
      } else {
        ErrorDisplay.showError(
          context,
          error.statusCode == 409
              ? 'El servidor detectó un conflicto al guardar la desparasitación.'
              : error.backendMessage ==
                    'Application requires a valid date up to today'
              ? 'La fecha de aplicación debe ser hoy o anterior.'
              : error.message,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  bool get _showEditingCountdown => widget.editing?.editingDeadline != null;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _leaving || (!_changed && !saving),
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && !saving) _cancel();
    },
    child: ModalPageLayout(
      title: widget.editing == null
          ? 'Nueva desparasitación'
          : 'Editar desparasitación',
      onClose: saving ? () {} : _cancel,
      titleStyle: AppTypography.heading2,
      titlePadding: EdgeInsets.only(
        top: 84,
        bottom: _showEditingCountdown ? 0 : 5,
      ),
      fixedTitle: !_showEditingCountdown,
      fixedHeaderHeight: 89 + MediaQuery.textScalerOf(context).scale(24),
      bottomPadding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.m,
        AppSpacing.l,
        0,
      ),
      bottomChild: CustomButton(
        text: 'Guardar',
        isLoading: saving,
        onPressed:
            (widget.editing != null &&
                    (!_changed || !widget.editing!.canEdit)) ||
                pickingLabel ||
                (reminder && next == null) ||
                brand.text.trim().isEmpty ||
                dose.text.trim().isEmpty ||
                !_validWeight(_weightText) ||
                (widget.editing?.productTypeId != null &&
                    widget.editing?.type != type &&
                    productTypeId == null)
            ? null
            : _save,
      ),
      child: Form(
        key: key,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.l,
            _showEditingCountdown ? 0 : AppSpacing.l,
            AppSpacing.l,
            AppSpacing.l,
          ),
          child: Column(
            children: [
              if (_showEditingCountdown)
                StreamBuilder(
                  stream: Stream.periodic(const Duration(seconds: 1)),
                  builder: (context, _) {
                    final seconds = widget.editing!.editingDeadline!
                        .difference(DateTime.now().toUtc())
                        .inSeconds
                        .clamp(0, 172800);
                    String digits(int value) =>
                        value.toString().padLeft(2, '0');
                    return Container(
                      height: 24,
                      margin: const EdgeInsets.symmetric(vertical: 25),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.bgHielo,
                        borderRadius: AppBorders.xLarge(),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1F000000),
                            blurRadius: 6,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.settings,
                            size: 12,
                            color: AppColors.semanticAzulMedio,
                          ),
                          const SizedBox(width: AppSpacing.xxs),
                          Text(
                            'Modo edición expira en: ${digits(seconds ~/ 3600)}:${digits(seconds % 3600 ~/ 60)}:${digits(seconds % 60)}',
                            style: AppTypography.body5.copyWith(
                              color: AppColors.semanticAzulMedio,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),

              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.bgHielo,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.s),
                  child: _paper(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.m,
                      AppSpacing.xl,
                      AppSpacing.m,
                      AppSpacing.m,
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CustomDateField(
                          key: const Key('deworming-application-date'),
                          label: 'Fecha',
                          value: applied,
                          enabled: !saving,
                          valueStyle: AppTypography.inputValue(
                            enabled: !saving,
                          ),
                          lastDate: dewormingApplicationToday(),
                          fieldDateFormatter:
                              StringFormatters.formatSpanishDate,
                          onChanged: (date) => setState(() {
                            applied = DateUtils.dateOnly(date);
                            if (next?.isAfter(applied) == false) next = null;
                          }),
                        ),
                        const SizedBox(height: AppSpacing.l),
                        Row(
                          children: [
                            Text('Peso', style: AppTypography.body6),
                            const SizedBox(width: AppSpacing.xxs),
                            SideTooltip(
                              message: _weightHelp,
                              child: const SizedBox.square(
                                dimension: 24,
                                child: Icon(
                                  Icons.help,
                                  size: 16,
                                  color: AppColors.greyMedio,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.inputTopPadding),
                        Row(
                          children: [
                            Expanded(child: _weightInput(kg, 'kg')),
                            const SizedBox(width: AppSpacing.m),
                            Expanded(child: _weightInput(lb, 'lb')),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.l),
                        Text(
                          'Tipo de desparasitación',
                          style: AppTypography.body6,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: AppSpacing.m,
                            runSpacing: AppSpacing.s,
                            children: [
                              CustomRadioButton<String>(
                                label: 'Interna',
                                value: 'INTERNAL',
                                groupValue: type,
                                onChanged: saving ? null : _changeType,
                              ),
                              CustomRadioButton<String>(
                                label: 'Externa',
                                value: 'EXTERNAL',
                                groupValue: type,
                                onChanged: saving ? null : _changeType,
                              ),
                              CustomRadioButton<String>(
                                label: 'Mixta',
                                value: 'MIXED',
                                groupValue: type,
                                onChanged: saving ? null : _changeType,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.l),
                        _productTypeField(),
                        const SizedBox(height: AppSpacing.l),
                        _input(brand, 'Marca'),
                        _input(
                          manufacturer,
                          'Fabricante (opcional)',
                          required: false,
                        ),
                        _input(
                          dose,
                          'Dosis/Cantidad',
                          hint: '-$_doseUnit',
                          suffix: _numericDose.hasMatch(dose.text.trim())
                              ? _doseUnit
                              : null,
                          maxLength: _doseMaxLength,
                          validator: (_) => _savedDose.length > _doseMaxLength
                              ? 'Máximo $_doseMaxLength caracteres'
                              : null,
                        ),
                        LabeledToggle(
                          label: 'Subir etiqueta',
                          value: showLabel,
                          onChanged: saving || pickingLabel
                              ? null
                              : (value) => setState(() {
                                  showLabel = value;
                                  if (!value) _clearLabel();
                                }),
                          trailing: true,
                        ),
                        if (showLabel) ...[
                          const SizedBox(height: AppSpacing.l),
                          _labelField(),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.l),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _paper(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.m,
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Observaciones',
                                  style: AppTypography.body4Bold,
                                ),
                              ),
                              IconButton(
                                onPressed: saving
                                    ? null
                                    : notesFocus.requestFocus,
                                tooltip: 'Editar observaciones',
                                padding: EdgeInsets.zero,
                                alignment: Alignment.centerRight,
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
                            ],
                          ),
                          TextFormField(
                            controller: notes,
                            focusNode: notesFocus,
                            readOnly: saving,
                            minLines: 4,
                            maxLines: null,
                            keyboardType: TextInputType.multiline,
                            textCapitalization: TextCapitalization.sentences,
                            style: AppTypography.body4,
                            decoration: InputDecoration(
                              hintText:
                                  'Escribe recomendaciones o notas importantes',
                              hintMaxLines: 2,
                              hintStyle: AppTypography.body4.copyWith(
                                color: AppColors.greyBordes,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.l),
                    VaccinationReminderFields(
                      enabled: reminder,
                      optionalDays: true,
                      date: next,
                      dateValueStyle: AppTypography.inputValue(
                        enabled: !saving,
                      ),
                      showDate: true,
                      showDateWhenDisabled: next != null,
                      onDateChanged: saving
                          ? null
                          : (date) =>
                                setState(() => next = DateUtils.dateOnly(date)),
                      daysBefore: days,
                      onEnabledChanged: saving
                          ? null
                          : (value) => setState(() => reminder = value),
                      onDaysChanged: saving
                          ? null
                          : (value) => setState(() => days = value),
                    ),
                    if (next != null && !reminder)
                      TextButton(
                        onPressed: saving
                            ? null
                            : () => setState(() => next = null),
                        child: const Text('Quitar fecha'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Future<void> _cancel() async {
    if (_changed) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => ConfirmDialog(
          title: '¿Está seguro de cancelar la edición?',
          description: 'Los cambios realizados se perderán.',
          confirmLabel: 'Descartar cambios',
          closeOnConfirm: false,
          onConfirm: () => Navigator.pop(dialogContext, true),
        ),
      );
      if (discard != true || !mounted) return;
    }
    setState(() => _leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  void _changeType(String? value) {
    if (value == null || value == type) return;
    setState(() {
      type = value;
      productTypeId = null;
      productTypeName = null;
      productTypes = _loadProductTypes();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _initialValues ??= _values);
      });
    });
  }

  Future<Map<String, String>> _loadProductTypes() async {
    final requestedType = type;
    final options = await widget.service.productTypes(requestedType);
    final name = options[productTypeId];
    if (mounted &&
        requestedType == type &&
        name != null &&
        name != productTypeName) {
      setState(() => productTypeName = name);
    }
    return options;
  }

  Widget _productTypeField() => FutureBuilder<Map<String, String>>(
    key: ValueKey(type),
    future: productTypes,
    builder: (context, snapshot) {
      final loading = snapshot.connectionState != ConnectionState.done;
      final options = loading
          ? const <String, String>{}
          : snapshot.data ?? const <String, String>{};
      final selected = productTypeId;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDropdown<String>(
            label: 'Tipo de producto',
            hint: loading
                ? 'Cargando tipos…'
                : options.isEmpty
                ? 'Sin tipos disponibles'
                : 'Seleccione el tipo',
            items: options.keys.toList(),
            value: options.containsKey(selected) ? selected : null,
            itemAsString: (id) => options[id] ?? '',
            enabled: !saving && options.isNotEmpty,
            isInline: true,
            scrollIntoViewOnOpen: false,
            preserveOrder: true,
            onChanged: (value) => setState(() {
              productTypeId = value;
              productTypeName = options[value];
            }),
            showClearOption: false,
          ),
          if (snapshot.hasError && !loading)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: saving
                    ? null
                    : () => setState(() => productTypes = _loadProductTypes()),
                child: const Text('Reintentar cargar tipos de producto'),
              ),
            ),
        ],
      );
    },
  );

  Widget _weightInput(TextEditingController controller, String suffix) =>
      animalWeightInput(
        controller: controller,
        unit: suffix,
        enabled: !saving,
        validator: (value) =>
            unit == suffix.toUpperCase() && !_validWeight(value)
            ? 'Peso inválido'
            : null,
        onChanged: (_) => setState(() => _sync(suffix == 'kg')),
      );

  Widget _labelField() {
    const galleryIcon = 'assets/icons/gallery.svg';
    final file = selectedLabel;
    final bytes = selectedLabelBytes;
    if (file != null && bytes != null) {
      return SelectedFileTile(
        name: file.name,
        horizontalPadding: 0,
        deleteAlignment: Alignment.centerRight,
        thumbnail: Image.memory(
          bytes,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => SvgPicture.asset(galleryIcon),
        ),
        sizeText: '${(bytes.length / 1024).ceil()} KB',
        deleteTooltip: 'Eliminar etiqueta',
        onDelete: saving ? null : () => setState(_clearLabel),
      );
    }
    return DashedFilePicker(
      hasSelectedFile: false,
      onTap: saving || pickingLabel ? null : _pickLabel,
      title: widget.editing?.hasLabel == true
          ? 'Pulsa aquí para reemplazar la etiqueta'
          : 'Pulsa aquí para subir una imagen',
      formats: 'PNG, JPG o JPEG',
      sizeLimit: 'hasta 1 MiB',
      singleLineMetadata: true,
      semanticsLabel: 'Seleccionar imagen de la etiqueta',
      horizontalPadding: 25,
      titleStyle: AppTypography.body5,
      icon: SvgPicture.asset(galleryIcon, width: 20, height: 20),
    );
  }

  void _clearLabel() {
    selectedLabel = null;
    selectedLabelBytes = null;
  }

  Future<void> _pickLabel() async {
    if (pickingLabel) return;
    setState(() => pickingLabel = true);
    try {
      await _selectLabel();
    } catch (_) {
      if (mounted) {
        ErrorDisplay.showError(context, 'No se pudo seleccionar la etiqueta.');
      }
    } finally {
      if (mounted) setState(() => pickingLabel = false);
    }
  }

  Future<void> _selectLabel() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file != null) {
      final bytes = await file.length();
      final extension = file.name.split('.').last.toLowerCase();
      if (extension != 'png' && extension != 'jpg' && extension != 'jpeg') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Selecciona una imagen PNG o JPEG')),
          );
        }
        return;
      }
      if (bytes > 1048576) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('La imagen debe pesar máximo 1 MiB')),
          );
        }
        return;
      }
      final imageBytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        selectedLabel = file;
        selectedLabelBytes = imageBytes;
      });
    }
  }

  String get _savedDose {
    final value = dose.text.trim();
    return _numericDose.hasMatch(value) ? '$value $_doseUnit' : value;
  }

  String get _weightText => (unit == 'KG' ? kg : lb).text.trim();

  bool _validWeight(String? value) {
    if (value == null || value.trim().isEmpty) return true;
    final parsed = double.tryParse(value.replaceAll(',', '.'));
    return parsed != null && parsed.isFinite && parsed > 0;
  }

  Widget _input(
    TextEditingController controller,
    String label, {
    bool required = true,
    String? hint,
    String? suffix,
    int? maxLength,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.l),
    child: CustomTextField(
      label: label,
      optionalLabelColor: AppColors.greyBordes,
      hint: hint,
      suffixText: suffix,
      suffixTextWhenNotEmpty: true,
      enabled: !saving,
      controller: controller,
      maxLength: maxLength,
      onChanged: (_) => setState(() {}),
      validator: (value) => required && (value?.trim().isEmpty ?? true)
          ? 'Obligatorio'
          : validator?.call(value),
    ),
  );
}

String _dewormingTypeLabel(String type) => switch (type) {
  'INTERNAL' => 'Interna',
  'EXTERNAL' => 'Externa',
  'MIXED' => 'Mixta',
  _ => type,
};

String dewormingDoseUnit(String? productName) =>
    switch (productName?.trim().toLowerCase()) {
      'tableta' ||
      'tableta o comprimidos' ||
      'tableta o comprimido' ||
      'tableta masticable' ||
      'tabletas masticables' => 'Tabletas',
      'pipeta' || 'collar' || 'collares' => 'ud',
      final String name when name.startsWith('collar ') => 'ud',
      'pasta oral' => 'g',
      _ => 'ml',
    };

String editableDewormingDose(String saved) {
  final match = RegExp(
    r'^(\d+(?:[.,]\d*)?)\s+(?:ml|Tabletas|ud|g)$',
    caseSensitive: false,
  ).firstMatch(saved.trim());
  return match?.group(1) ?? saved;
}
