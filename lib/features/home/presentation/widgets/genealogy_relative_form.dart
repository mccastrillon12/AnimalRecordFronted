import 'dart:async';
import 'dart:io';

import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/buttons/custom_checkbox.dart';
import 'package:animal_record/core/widgets/buttons/custom_radio_button.dart';
import 'package:animal_record/core/utils/string_formatters.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/domain/usecases/load_animal_photo_usecase.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_family_icon_box.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_photo_edit.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_picture.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_record_search_field.dart';
import 'package:animal_record/features/home/presentation/widgets/genealogy_page_layout.dart';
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
  final String? submitLabel;
  final Future<bool> Function(GenealogyCandidate)? completeFamily;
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
  final ValueChanged<String>? onReloadEditing;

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
    this.submitLabel,
    this.completeFamily,
    required this.searchById,
    this.canUploadPhoto = true,
    this.saveRegistered,
    this.saveManual,
    this.validateCandidate,
    this.editing,
    this.currentPhoto,
    this.onReloadEditing,
  });

  @override
  State<GenealogyRelativeForm> createState() => _GenealogyRelativeFormState();
}

class _GenealogyRelativeFormState extends State<GenealogyRelativeForm> {
  static const _candidatePhotoSize = 52.0;

  final _input = TextEditingController();
  final _searchFocus = FocusNode();
  final _uuid = const Uuid();
  late String _intentId = _uuid.v4();
  late final String? _accountId;
  late final GenealogyRelative? _original;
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
  bool _exactResult = false;
  bool _writeStarted = false;
  bool _requiresReload = false;
  String? _error;
  String? _photoPath;
  String? _relativeId;
  String? _relativeTreeId;
  List<GenealogyCandidate> _candidates = const [];
  GenealogyCandidate? _selectedCandidate;
  GenealogyCandidate? _selectedDetails;
  final _candidatePhotos = <String, Future<String?>>{};

  @override
  void initState() {
    super.initState();
    _accountId = _account(context.read<AuthBloc?>()?.state);
    _original = widget.editing;
    if (_original case final relative?) {
      _input.text = relative.name;
      _birthDate = relative.birthDate;
      _deathDate = relative.deathDate;
      _isAlive = relative.isAlive ?? true;
      _sex = _manualSex(relative.sex);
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

  GenealogySex? _manualSex(String? value) => switch (value?.toUpperCase()) {
    'MALE' || 'MACHO' => GenealogySex.male,
    'FEMALE' || 'HEMBRA' => GenealogySex.female,
    _ => null,
  };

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
      _selectedDetails = null;
      _searched = false;
      _exactResult = false;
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
        _exactResult = exact;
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
        dimension: _candidatePhotoSize,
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
            width: _candidatePhotoSize,
            height: _candidatePhotoSize,
            iconSize: 25,
            onImageError: candidate.profilePictureUrl == null
                ? null
                : (_) => _renewSearchPicture(candidate),
          ),
        ),
      ),
    ),
  );

  bool get _canSave {
    if (_requiresReload || widget.linkUnavailableReason != null) return false;
    if (widget.searchById) return _selectedCandidate != null;
    final birth = _birthDate;
    final death = _deathDate;
    final validDates =
        _isAlive ||
        birth == null ||
        death == null ||
        !DateUtils.dateOnly(death).isBefore(DateUtils.dateOnly(birth));
    if (_original case final relative?) {
      return !relative.readOnly &&
          relative.treeAnimalId != null &&
          _input.text.trim().isNotEmpty &&
          validDates &&
          (_photoPath != null || _manualChanges(relative).isNotEmpty);
    }
    return _input.text.trim().isNotEmpty && birth != null && validDates;
  }

  Map<String, Object?> _manualChanges(GenealogyRelative original) {
    String? civilDate(DateTime? date) =>
        date?.toIso8601String().split('T').first;
    final name = _input.text.trim();
    final birth = civilDate(_birthDate);
    final death = civilDate(_deathDate);
    return {
      if (name != original.name.trim()) 'name': name,
      if (birth != civilDate(original.birthDate)) 'birthDate': birth,
      if (_sex != _manualSex(original.sex)) 'sex': _sex?.name.toUpperCase(),
      if (_isAlive != (original.isAlive ?? true)) 'isAlive': _isAlive,
      if (!_isAlive && death != civilDate(original.deathDate))
        'deathDate': death,
    };
  }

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
          if (_original case final relative?) {
            final changes = _manualChanges(relative);
            if (changes.isNotEmpty) {
              await widget.repository.updateManual(
                relative.treeAnimalId!,
                relative.id,
                changes,
              );
            }
            _relativeTreeId = relative.treeAnimalId;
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
            photoRevision: _original?.photoRevision,
          );
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      if (widget.editing != null &&
          _relativeId == null &&
          error is ApiException &&
          (error.statusCode == 403 || error.statusCode == 409)) {
        final message = error.statusCode == 403
            ? 'Ya no tienes permiso para editar este animal.'
            : 'La ficha cambió. Revisa los datos actualizados antes de guardar.';
        if (widget.onReloadEditing case final reload?) {
          reload(message);
        } else {
          Navigator.pop(context);
        }
        return;
      }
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
    final messageInset = widget.searchById ? AppSpacing.l : 0.0;
    final creatingManualRelative = !widget.searchById && widget.editing == null;
    return PopScope(
      canPop: !_saving,
      child: GenealogyPageLayout(
        title: widget.title,
        useBackButton: !widget.searchById,
        titleStyle: widget.searchById ? AppTypography.body1 : null,
        headerBottomSpacing: widget.searchById ? AppSpacing.l : AppSpacing.m,
        onClose: _saving ? () {} : _close,
        bottomPadding: creatingManualRelative
            ? const EdgeInsets.only(
                left: AppSpacing.l,
                top: AppSpacing.l,
                right: AppSpacing.l,
              )
            : const EdgeInsets.fromLTRB(24, 8, 24, 16),
        bottomChild: widget.searchById && _candidates.isEmpty
            ? const SizedBox.shrink()
            : CustomButton(
                text:
                    widget.submitLabel ??
                    (widget.searchById
                        ? 'Agregar'
                        : widget.editing != null
                        ? 'Guardar cambios'
                        : 'Guardar'),
                isLoading: _saving,
                onPressed: _canSave ? _save : null,
              ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.searchById ? 0 : AppSpacing.l,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.notice case final notice?)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    messageInset,
                    0,
                    messageInset,
                    AppSpacing.m,
                  ),
                  child: Text(notice, style: AppTypography.body4),
                ),
              if (widget.searchById) ..._searchFields() else ..._manualFields(),
              if (widget.completeFamily case final complete?)
                if (_selectedCandidate case final candidate?)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: messageInset),
                    child: OutlinedButton(
                      onPressed: _saving || _writeStarted
                          ? null
                          : () async {
                              if (ModalRoute.of(context)?.isCurrent != true) {
                                return;
                              }
                              final changed = await complete(candidate);
                              if (changed && context.mounted) {
                                Navigator.pop(context, true);
                              }
                            },
                      child: const Text('Completar rama con una cría'),
                    ),
                  ),
              if (widget.linkUnavailableReason case final reason?)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: messageInset),
                  child: Text(reason, style: AppTypography.body4),
                ),
              if (_error case final message?)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    messageInset,
                    AppSpacing.m,
                    messageInset,
                    0,
                  ),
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
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ingresa el ID de AnimalRecord del animal que deseas agregar',
            style: AppTypography.body4.copyWith(color: AppColors.greyTextos),
          ),
          const SizedBox(height: AppSpacing.l),
          AnimalRecordSearchField(
            controller: _input,
            focusNode: _searchFocus,
            prefixText: 'AR -',
            hintText: null,
            enabled: !_writeStarted,
            maxLength: 50,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]')),
            ],
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.search,
            onChanged: _search,
            onSubmitted: (value) => _search(value, immediate: true),
            onClear: _input.text.isEmpty || _writeStarted
                ? null
                : () {
                    _input.clear();
                    _search('');
                    _searchFocus.requestFocus();
                  },
          ),
        ],
      ),
    ),
    const SizedBox(height: AppSpacing.l),
    if (_searching) const Center(child: CircularProgressIndicator()),
    if (_searched && _candidates.isEmpty && _error == null)
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
        child: Text(
          'No hay coincidencias para la búsqueda.\nRevisa que el identificador sea correcto.',
          textAlign: TextAlign.center,
          style: AppTypography.body4.copyWith(color: AppColors.textSecondary),
        ),
      ),
    if (_candidates.isNotEmpty) ...[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
        child: Text(
          _candidates.length == 1
              ? 'Animal encontrado'
              : 'Animales encontrados',
          style: AppTypography.body3,
        ),
      ),
      const SizedBox(height: AppSpacing.m),
      for (final candidate in _candidates)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
          child: _candidateTile(candidate),
        ),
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
    final details = _exactResult
        ? candidate
        : (selected ? _selectedDetails : null);
    final death = details?.deathDate;
    final birth = details?.birthDate;
    final ageAtDeath = death != null && birth != null
        ? StringFormatters.ageInYears(birth, death)
        : null;
    final tutorStyle = AppTypography.body4.copyWith(
      color: AppColors.greyBordes,
    );
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
        minVerticalPadding: AppSpacing.m,
        minTileHeight: _candidatePhotoSize + 2 * AppSpacing.m,
        selected: selected,
        onTap: _writeStarted ? null : () => _selectCandidate(candidate),
        leading: _searchPicture(candidate),
        title: Wrap(
          spacing: AppSpacing.xs,
          children: [
            Text(candidate.name, style: AppTypography.body4),
            if (ownerName != null && ownerName.isNotEmpty)
              Text(ownerName, style: tutorStyle),
          ],
        ),
        subtitle: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(candidate.code, style: AppTypography.body4),
            if (email != null) Text(email, style: tutorStyle),
            if (details?.isAlive == false ||
                (death != null && details?.isAlive != true)) ...[
              Text('Fallecido', style: tutorStyle),
              if (death != null)
                Text(
                  StringFormatters.formatSpanishDate(death),
                  style: tutorStyle,
                ),
              if (ageAtDeath != null && ageAtDeath >= 0)
                Text(
                  'Edad al fallecer: $ageAtDeath ${ageAtDeath == 1 ? 'año' : 'años'}',
                  style: tutorStyle,
                ),
            ],
          ],
        ),
        trailing: selected ? const Icon(Icons.check_circle) : null,
      ),
    );
  }

  Future<void> _selectCandidate(GenealogyCandidate candidate) async {
    _searchFocus.unfocus();
    final alreadySelected = _selectedCandidate?.id == candidate.id;
    setState(() {
      if (!alreadySelected) {
        _intentId = _uuid.v4();
        _selectedDetails = null;
      }
      _selectedCandidate = candidate;
    });
    if (_exactResult || _selectedDetails != null || candidate.code.isEmpty) {
      return;
    }
    final version = _searchVersion;
    try {
      final details = await widget.repository.findAnimal(
        widget.animal.id,
        candidate.code,
      );
      if (!mounted ||
          version != _searchVersion ||
          _selectedCandidate?.id != candidate.id ||
          details?.id != candidate.id) {
        return;
      }
      setState(() => _selectedDetails = details);
    } catch (_) {
      // The preview can still be selected if the detail request fails.
    }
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
    final creating = widget.editing == null;
    final editable = !_writeStarted && widget.editing?.readOnly != true;
    final fixedSex =
        creating &&
        (widget.relationship == GenealogyRelationship.father ||
            widget.relationship == GenealogyRelationship.mother);
    return [
      if (creating)
        Center(
          child: AnimalPhotoEditPreview(
            onEditPhoto: !_saving ? _editPhoto : null,
            child: switch (_photoPath) {
              final String path => Image.file(File(path), fit: BoxFit.cover),
              null => AnimalPicture(
                animal: AnimalModel(
                  id: widget.animal.id,
                  name: '',
                  code: widget.animal.code,
                  family: widget.animal.family,
                  species: widget.animal.species,
                ),
                iconSize: AppSpacing.iconSizeMedium,
                iconHeight: AnimalPhotoEditPreview.iconHeight,
                iconColor: null,
              ),
            },
          ),
        )
      else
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
      SizedBox(height: creating ? AppSpacing.m : AppSpacing.l),
      CustomTextField(
        label: 'Nombre',
        hint: creating ? 'Ingresa el nombre' : null,
        controller: _input,
        enabled: editable,
        maxLength: 100,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() => _intentId = _uuid.v4()),
      ),
      const SizedBox(height: AppSpacing.m),
      CustomDateField(
        label: 'Fecha de nacimiento',
        value: _birthDate,
        showAge: true,
        enabled: editable,
        valueStyle: AppTypography.inputValue(enabled: editable),
        onChanged: (date) => setState(() {
          _birthDate = date;
          _intentId = _uuid.v4();
        }),
      ),
      const SizedBox(height: AppSpacing.m),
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
          value: _deathDate,
          enabled: editable,
          valueStyle: AppTypography.inputValue(enabled: editable),
          onChanged: (date) => setState(() {
            _deathDate = date;
            _intentId = _uuid.v4();
          }),
        ),
        if (!creating && editable && _deathDate != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _deathDate = null),
              child: const Text('Quitar fecha de fallecimiento'),
            ),
          ),
      ],
    ];
  }
}
