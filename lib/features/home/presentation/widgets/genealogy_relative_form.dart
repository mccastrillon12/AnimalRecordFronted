import 'dart:async';
import 'dart:io';

import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/buttons/app_close_button.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/buttons/custom_checkbox.dart';
import 'package:animal_record/core/widgets/buttons/custom_radio_button.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/domain/usecases/load_animal_photo_usecase.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_family_icon_box.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_photo_edit.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_picture.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

class GenealogyRelativeForm extends StatefulWidget {
  final AnimalModel animal;
  final AnimalGenealogyRepository repository;
  final GenealogyRelationship relationship;
  final String title;
  final String? anchorId;
  final String? familyPartnerId;
  final void Function(String id)? onCreated;
  final String? linkUnavailableReason;
  final String? notice;
  final bool searchById;
  final bool canUploadPhoto;
  final Future<void> Function(GenealogyCandidate candidate, String intentId)?
  saveRegistered;
  final Future<({String animalId, String id})?> Function(
    ManualGenealogyRelative relative,
    String intentId,
  )?
  saveManual;
  final FutureOr<String?> Function(GenealogyCandidate candidate)?
  validateCandidate;
  final GenealogyRelative? editing;
  final Widget? currentPhoto;

  const GenealogyRelativeForm({
    super.key,
    required this.animal,
    required this.repository,
    required this.relationship,
    required this.title,
    this.anchorId,
    this.familyPartnerId,
    this.onCreated,
    this.linkUnavailableReason,
    this.notice,
    required this.searchById,
    this.canUploadPhoto = true,
    this.saveRegistered,
    this.saveManual,
    this.validateCandidate,
    this.editing,
    this.currentPhoto,
  });

  @override
  State<GenealogyRelativeForm> createState() => _GenealogyRelativeFormState();
}

class _GenealogyRelativeFormState extends State<GenealogyRelativeForm> {
  final _input = TextEditingController();
  final _searchFocus = FocusNode();
  final _uuid = const Uuid();
  late String _intentId = _uuid.v4();
  late final String? _accountId;
  late String _photoIntentId = _uuid.v4();
  GenealogySex? _sex;
  Timer? _debounce;
  int _searchVersion = 0;
  DateTime? _birthDate;
  DateTime? _deathDate;
  bool _isAlive = true;
  bool _saving = false;
  bool _searching = false;
  bool _searched = false;
  bool _writeStarted = false;
  bool _requiresReload = false;
  String? _error;
  String? _photoPath;
  String? _relativeId;
  String? _relativeTreeId;
  List<GenealogyCandidate> _candidates = const [];
  GenealogyCandidate? _selectedCandidate;
  final _candidatePhotos = <String, Future<String?>>{};

  @override
  void initState() {
    super.initState();
    _accountId = _account(context.read<AuthBloc?>()?.state);
    if (widget.editing case final relative?) {
      _input.text = relative.name;
      _birthDate = relative.birthDate;
      _deathDate = relative.deathDate;
      _isAlive = relative.isAlive ?? true;
      _sex = switch (relative.sex) {
        'MALE' => GenealogySex.male,
        'FEMALE' => GenealogySex.female,
        _ => null,
      };
    } else {
      _sex = widget.relationship == GenealogyRelationship.mother
          ? GenealogySex.female
          : GenealogySex.male;
    }
    if (widget.searchById) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  String? _account(AuthState? session) =>
      session is AuthSuccess ? session.user.id : null;

  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _search(String input, {bool immediate = false}) {
    if (_saving) return;
    _debounce?.cancel();
    final version = ++_searchVersion;
    final normalized = input.trim().toUpperCase();
    final suffix = normalized.startsWith('AR-')
        ? normalized.substring(3)
        : normalized;
    final code = 'AR-$suffix';
    final valid = RegExp(r'^[A-Z][A-Z0-9]*$').hasMatch(suffix);
    setState(() {
      _candidates = const [];
      _candidatePhotos.clear();
      _selectedCandidate = null;
      _searched = false;
      _searching = valid;
      _error = null;
      if (!_writeStarted) _intentId = _uuid.v4();
    });
    if (!valid) return;
    if (immediate) {
      unawaited(
        _lookup(
          code,
          version,
          exact: RegExp(r'^AR-[A-Z][0-9]{3,}$').hasMatch(code),
        ),
      );
    } else {
      _debounce = Timer(
        const Duration(milliseconds: 300),
        () => _lookup(code, version),
      );
    }
  }

  Future<void> _lookup(String code, int version, {bool exact = false}) async {
    try {
      final List<GenealogyCandidate> found;
      if (exact) {
        final match = await widget.repository.findAnimal(
          widget.animal.id,
          code,
        );
        found = [if (match != null) match];
      } else {
        found = await widget.repository.suggestAnimals(widget.animal.id, code);
      }
      if (!mounted || version != _searchVersion) return;
      setState(() {
        _candidates = {
          for (final item in found)
            if (item.id != widget.animal.id) item.id: item,
        }.values.take(10).toList();
        for (final candidate in _candidates) {
          if (candidate.profilePictureUrl == null && candidate.sameOwner) {
            _candidatePhotos[candidate.id] = _loadOwnedPhoto(candidate.id);
          }
        }
        _searched = true;
        _searching = false;
      });
    } catch (error) {
      if (!mounted || version != _searchVersion) return;
      setState(() {
        _searching = false;
        _error = error is ApiException && error.statusCode == 400
            ? 'No se pudo buscar con ese prefijo. Revisa el ID de AnimalRecord.'
            : 'No se pudo realizar la búsqueda. Intenta de nuevo.';
      });
    }
  }

  Future<String?> _loadOwnedPhoto(String id) async {
    if (!di.sl.isRegistered<LoadAnimalPhotoUseCase>()) return null;
    try {
      return await di.sl<LoadAnimalPhotoUseCase>().renewCurrentPhoto(id);
    } catch (_) {
      return null;
    }
  }

  void _renewSearchPicture(GenealogyCandidate candidate) {
    if (!mounted || _candidatePhotos.containsKey(candidate.id)) return;
    setState(() {
      _candidatePhotos[candidate.id] = () async {
        try {
          final result = await widget.repository.findAnimal(
            widget.animal.id,
            candidate.code,
          );
          if (result?.id == candidate.id) return result?.profilePictureUrl;
        } catch (_) {
          // A photo refresh does not affect selection of the animal.
        }
        return null;
      }();
    });
  }

  Widget _searchPicture(GenealogyCandidate candidate) => FutureBuilder<String?>(
    key: ValueKey(candidate.id),
    future: _candidatePhotos[candidate.id],
    builder: (context, snapshot) => ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox.square(
        dimension: 52,
        child: ColoredBox(
          color: AppColors.greyDelineante,
          child: AnimalPicture(
            animal: AnimalModel(
              id: candidate.id,
              name: candidate.name,
              code: candidate.code,
              family: widget.animal.family,
              ownerId: candidate.sameOwner ? widget.animal.ownerId : '',
              imageUrl: snapshot.data ?? candidate.profilePictureUrl,
            ),
            width: 52,
            height: 52,
            iconSize: 25,
            onImageError: candidate.profilePictureUrl == null
                ? null
                : (_) => _renewSearchPicture(candidate),
          ),
        ),
      ),
    ),
  );

  bool get _canSave =>
      !_requiresReload &&
      widget.linkUnavailableReason == null &&
      (widget.searchById
          ? _selectedCandidate != null
          : widget.editing != null
          ? _photoPath != null
          : _input.text.trim().isNotEmpty &&
                (_isAlive ||
                    _deathDate == null ||
                    _birthDate == null ||
                    !DateUtils.dateOnly(
                      _deathDate!,
                    ).isBefore(DateUtils.dateOnly(_birthDate!))));

  Future<void> _save() async {
    if (!_canSave ||
        _saving ||
        _accountId != _account(context.read<AuthBloc?>()?.state) ||
        !widget.animal.canWrite ||
        widget.animal.isHistorical) {
      return;
    }
    if (!widget.canUploadPhoto && _photoPath != null) {
      setState(
        () => _error =
            'Puedes agregar la foto después de que se confirme la solicitud.',
      );
      return;
    }
    final candidate = _selectedCandidate;
    final name = _input.text.trim();
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _writeStarted = true;
      _error = null;
    });
    try {
      if (widget.searchById) {
        final selected = candidate!;
        final message = await widget.validateCandidate?.call(selected);
        if (!mounted ||
            _accountId != _account(context.read<AuthBloc?>()?.state)) {
          return;
        }
        if (message != null) {
          setState(() {
            _saving = false;
            _writeStarted = false;
            _error = message;
          });
          return;
        }
        if (widget.saveRegistered case final save?) {
          await save(selected, _intentId);
        } else {
          await widget.repository.link(
            widget.animal.id,
            selected,
            switch (widget.relationship) {
              GenealogyRelationship.father ||
              GenealogyRelationship.mother => GenealogyRelationship.parent,
              final relationship => relationship,
            },
            _intentId,
            familyPartnerId: widget.familyPartnerId,
          );
        }
        widget.onCreated?.call(selected.id);
      } else {
        if (_relativeId == null) {
          final fields = ManualGenealogyRelative(
            name: name,
            relationship: widget.relationship,
            anchorId: widget.anchorId,
            sex: _sex,
            birthDate: _birthDate,
            deathDate: _isAlive ? null : _deathDate,
            isAlive: _isAlive,
            familyPartnerId: widget.familyPartnerId,
          );
          if (widget.editing case final relative?) {
            _relativeTreeId = relative.treeAnimalId ?? widget.animal.id;
            _relativeId = relative.id;
          } else if (widget.saveManual case final save?) {
            final member = await save(fields, _intentId);
            if (member == null) {
              if (mounted) Navigator.pop(context, true);
              return;
            }
            _relativeId = member.id;
            _relativeTreeId = member.animalId;
            widget.onCreated?.call(member.id);
          } else {
            final id = await widget.repository.createManual(
              widget.animal.id,
              fields,
              _intentId,
            );
            _relativeId = id;
            widget.onCreated?.call(id);
          }
        }
        if (!mounted ||
            _accountId != _account(context.read<AuthBloc?>()?.state)) {
          return;
        }
        if (_photoPath case final path?) {
          await widget.repository.uploadPhoto(
            _relativeTreeId ?? widget.animal.id,
            _relativeId!,
            path,
            _photoIntentId,
            photoRevision: widget.editing?.photoRevision,
          );
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _requiresReload =
            error == GenealogyWriteFailure.conflict ||
            error == GenealogyWriteFailure.missing;
        final validationError =
            error is ApiException &&
            (error.statusCode == 400 || error.statusCode == 422);
        if (_relativeId == null &&
            (error is GenealogyWriteFailure || validationError)) {
          _writeStarted = false;
        }
        _error = switch (error) {
          GenealogyWriteFailure.forbidden =>
            'Tu cuenta no tiene permiso para modificar esta genealogía.',
          GenealogyWriteFailure.missing =>
            'El pariente o la rama ya no están disponibles. Actualiza el árbol.',
          GenealogyWriteFailure.conflict when _relativeId != null =>
            'El pariente se guardó, pero la foto cambió. Cierra para actualizar el árbol.',
          GenealogyWriteFailure.parentLimit =>
            'Este animal ya tiene dos progenitores.',
          GenealogyWriteFailure.conflict =>
            'Este parentesco entra en conflicto con el árbol actual.',
          ApiException(path: null, :final message) => message,
          ApiException(statusCode: 400 || 422, :final message) => message,
          _ when _relativeId != null =>
            'El pariente se guardó. Puedes reintentar la foto o cerrar.',
          GenealogyWriteFailure.unsupportedPartner =>
            'El servidor necesita una actualización para guardar el parentesco en esta rama.',
          GenealogyWriteFailure.invalidData =>
            'El servidor rechazó los datos del parentesco. Revisa los campos e inténtalo de nuevo.',
          _ => 'No se pudo guardar el parentesco. Intenta de nuevo.',
        };
      });
    }
  }

  void _editPhoto() {
    showAnimalPhotoSourceSheet(
      context: context,
      hasPhoto: _photoPath != null,
      onPhotoSelected: (path) => setState(() {
        _photoPath = path;
        _photoIntentId = _uuid.v4();
      }),
      onPhotoRemoved: () => setState(() => _photoPath = null),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_accountId != _account(context.watch<AuthBloc?>()?.state)) {
      return const SizedBox.shrink();
    }
    return PopScope(
      canPop: !_saving,
      child: ModalPageLayout(
        title: widget.title,
        showTopHandle: true,
        panelTopRadius: 18,
        titleStyle: AppTypography.heading1,
        titlePadding: const EdgeInsets.fromLTRB(24, 74, 24, 24),
        trailingTop: 26,
        trailingIcon: widget.editing != null
            ? const SizedBox.shrink()
            : AppCloseButton(
                contentColor: AppColors.greyMedio,
                onClose: _saving ? () {} : _close,
              ),
        headerChildren: widget.editing == null
            ? null
            : [
                Positioned(
                  top: 16,
                  left: 20,
                  child: TextButton.icon(
                    onPressed: _saving ? null : _close,
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text('Atrás'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      textStyle: AppTypography.body4,
                    ),
                  ),
                ),
              ],
        bottomPadding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        bottomChild: widget.searchById && _candidates.isEmpty
            ? const SizedBox.shrink()
            : CustomButton(
                text: widget.searchById
                    ? 'Agregar'
                    : widget.editing != null
                    ? 'Guardar cambios'
                    : 'Guardar',
                isLoading: _saving,
                onPressed: _canSave ? _save : null,
              ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.notice case final notice?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(notice, style: AppTypography.body4),
                ),
              if (widget.searchById) ..._searchFields() else ..._manualFields(),
              if (widget.linkUnavailableReason case final reason?)
                Text(reason, style: AppTypography.body4),
              if (_error case final message?)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    message,
                    style: AppTypography.body6.copyWith(color: AppColors.error),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _close() =>
      Navigator.pop(context, _writeStarted || _requiresReload ? null : false);

  List<Widget> _searchFields() => [
    Text(
      'Empieza con la letra del ID de AnimalRecord, por ejemplo F.',
      style: AppTypography.body3,
    ),
    const SizedBox(height: 16),
    CustomTextField(
      label: '',
      controller: _input,
      focusNode: _searchFocus,
      prefixText: 'AR-',
      prefixIcon: const Icon(Icons.search),
      enabled: !_writeStarted,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]')),
      ],
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.search,
      onChanged: _search,
      onSubmitted: (value) => _search(value, immediate: true),
      suffixIcon: _input.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Limpiar búsqueda',
              onPressed: _writeStarted
                  ? null
                  : () {
                      _input.clear();
                      _search('');
                      _searchFocus.requestFocus();
                    },
              icon: const Icon(Icons.close),
            ),
    ),
    if (_searching)
      const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
    if (_searched && _candidates.isEmpty && _error == null)
      Padding(
        padding: const EdgeInsets.only(top: 120),
        child: Text(
          'No hay coincidencias para la búsqueda.\nRevisa que el identificador sea correcto.',
          textAlign: TextAlign.center,
          style: AppTypography.body4.copyWith(color: AppColors.textSecondary),
        ),
      ),
    if (_candidates.isNotEmpty) ...[
      const SizedBox(height: 26),
      Text(
        _candidates.length == 1 ? 'Animal encontrado' : 'Animales encontrados',
        style: AppTypography.body5,
      ),
      const SizedBox(height: 12),
      for (final candidate in _candidates) _candidateTile(candidate),
    ],
  ];

  Widget _candidateTile(GenealogyCandidate candidate) {
    final session = context.read<AuthBloc?>()?.state;
    final owner = candidate.sameOwner && session is AuthSuccess
        ? session.user
        : null;
    final ownerName =
        (candidate.ownerName ??
                owner?.name ??
                (candidate.sameOwner ? widget.animal.ownerName : null))
            ?.trim();
    final email = _maskOwnerEmail(candidate.ownerEmail ?? owner?.email);
    final selected = _selectedCandidate?.id == candidate.id;
    return ListTile(
      tileColor: AppColors.background,
      selectedTileColor: AppColors.bgHielo,
      selected: selected,
      isThreeLine: email != null,
      onTap: _writeStarted
          ? null
          : () {
              _searchFocus.unfocus();
              setState(() {
                if (!selected) _intentId = _uuid.v4();
                _selectedCandidate = candidate;
              });
            },
      leading: _searchPicture(candidate),
      title: Row(
        children: [
          Flexible(
            child: Text(
              candidate.name,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body3,
            ),
          ),
          if (ownerName != null && ownerName.isNotEmpty) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                ownerName,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body4.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(candidate.code, style: AppTypography.body4Bold),
          if (email != null)
            Text(
              email,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body5.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
      trailing: selected ? const Icon(Icons.check_circle) : null,
    );
  }

  String? _maskOwnerEmail(String? value) {
    final parts = value?.trim().split('@');
    if (parts == null ||
        parts.length != 2 ||
        parts.any((part) => part.isEmpty)) {
      return null;
    }
    String mask(String part) {
      if (part.endsWith('***')) return part;
      final visible = part.length > 4 ? 4 : part.length - 1;
      return '${part.substring(0, visible)}***';
    }

    return '${mask(parts.first)}@${mask(parts.last)}';
  }

  List<Widget> _manualFields() {
    final editable = !_writeStarted && widget.editing == null;
    final fixedSex =
        widget.editing == null &&
        (widget.relationship == GenealogyRelationship.father ||
            widget.relationship == GenealogyRelationship.mother);
    return [
      Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            children: [
              if (_photoPath case final path?)
                Image.file(
                  File(path),
                  width: 120,
                  height: 120,
                  fit: BoxFit.cover,
                )
              else
                widget.currentPhoto ??
                    AnimalFamilyIconBox(
                      family: widget.animal.family,
                      species: widget.animal.species,
                      code: widget.animal.code,
                      size: 120,
                      iconSize: 56,
                    ),
              Positioned(
                top: 8,
                right: 8,
                child: AnimalPhotoEditButton(
                  onTap: !_saving ? _editPhoto : null,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 24),
      CustomTextField(
        label: 'Nombre',
        controller: _input,
        enabled: editable,
        maxLength: 100,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() => _intentId = _uuid.v4()),
      ),
      const SizedBox(height: 16),
      CustomDateField(
        label: 'Fecha de nacimiento',
        hint: 'dd/mm/yyyy',
        value: _birthDate,
        showAge: widget.editing != null,
        enabled: editable,
        onChanged: (date) => setState(() {
          _birthDate = date;
          _intentId = _uuid.v4();
        }),
      ),
      const SizedBox(height: 16),
      Text('Sexo', style: AppTypography.body6),
      const SizedBox(height: AppSpacing.xs),
      Wrap(
        spacing: AppSpacing.xxxl,
        runSpacing: AppSpacing.xs,
        children: [
          for (final sex in GenealogySex.values)
            CustomRadioButton<GenealogySex>(
              label: sex == GenealogySex.male ? 'Macho' : 'Hembra',
              value: sex,
              groupValue: _sex,
              onChanged: !editable || fixedSex
                  ? null
                  : (value) => setState(() {
                      _sex = value;
                      _intentId = _uuid.v4();
                    }),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.m),
      CustomCheckbox(
        label: 'Está vivo/a',
        value: _isAlive,
        onChanged: !editable
            ? null
            : (value) => setState(() {
                _isAlive = value;
                _intentId = _uuid.v4();
              }),
      ),
      if (!_isAlive) ...[
        const SizedBox(height: AppSpacing.m),
        CustomDateField(
          label: 'Fecha de fallecimiento',
          hint: 'dd/mm/yyyy',
          value: _deathDate,
          enabled: editable,
          onChanged: (date) => setState(() {
            _deathDate = date;
            _intentId = _uuid.v4();
          }),
        ),
      ],
    ];
  }
}
