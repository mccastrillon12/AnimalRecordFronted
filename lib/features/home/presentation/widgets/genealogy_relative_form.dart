import 'package:animal_record/features/home/presentation/utils/genealogy_species_feedback.dart';
import 'package:animal_record/core/widgets/feedback/side_tooltip.dart';
import 'dart:async';
import 'dart:io';

import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/dropdowns/app_dropdown.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/buttons/custom_checkbox.dart';
import 'package:animal_record/core/widgets/buttons/custom_radio_button.dart';
import 'package:animal_record/core/utils/string_formatters.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:animal_record/core/widgets/inputs/labeled_toggle.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/domain/services/genealogy_parentage.dart';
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
  final String? primaryAnimalSpecies;
  final AnimalGenealogyRepository repository;
  final GenealogyRelationship relationship;
  final String title;
  final String? anchorId;
  final String? familyPartnerId;
  final void Function(String id)? onCreated;
  final bool linkUnavailable;
  final String? submitLabel;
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
  final Future<String?> Function(GenealogyCandidate candidate)?
  verifyBeforeSave;
  final GenealogyRelative? relationshipAnchor;
  final GenealogyRelative? coParent;
  final Iterable<GenealogyRelative> children;
  final Iterable<GenealogyRelative> parents;
  final GenealogyRelationship? validationRelationship;
  final bool enforceParentRole;
  final GenealogyRelative? editing;
  final Widget? currentPhoto;
  final ValueChanged<String>? onReloadEditing;

  const GenealogyRelativeForm({
    super.key,
    required this.animal,
    this.primaryAnimalSpecies,
    required this.repository,
    required this.relationship,
    required this.title,
    this.anchorId,
    this.familyPartnerId,
    this.onCreated,
    this.linkUnavailable = false,
    this.submitLabel,
    required this.searchById,
    this.canUploadPhoto = true,
    this.saveRegistered,
    this.saveManual,
    this.validateCandidate,
    this.verifyBeforeSave,
    this.relationshipAnchor,
    this.coParent,
    this.children = const [],
    this.parents = const [],
    this.validationRelationship,
    this.enforceParentRole = false,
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
  bool _unknownExactDate = false;
  (int, int)? _approximateAge;
  DateTime? _deathDate;
  bool _isAlive = true;
  bool _saving = false;
  bool _searching = false;
  bool _loadingCandidateDetails = false;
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
  final _resolvedCandidates = <String, GenealogyCandidate>{};
  final _blockedReasons = <String, String>{};
  final _blockedTooltips = <String, GlobalKey<SideTooltipState>>{};
  final _candidatePhotos = <String, Future<String?>>{};

  @override
  void initState() {
    super.initState();
    _accountId = _account(context.read<AuthBloc?>()?.state);
    _original = widget.editing;
    if (_original case final relative?) {
      _input.text = relative.name;
      _birthDate = relative.birthDate;
      if (_birthDate == null) {
        _approximateAge = _storedAge(relative);
        _unknownExactDate = _approximateAge != null;
      }
      _deathDate = relative.deathDate;
      _isAlive = relative.isAlive ?? true;
      _sex = _manualSex(relative.sex);
    } else {
      _sex =
          _lockedSex ??
          (widget.relationship == GenealogyRelationship.mother
              ? GenealogySex.female
              : GenealogySex.male);
    }
    if (widget.searchById) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  String? _account(AuthState? session) =>
      session is AuthSuccess ? session.user.id : null;

  GenealogySex? _manualSex(String? value) =>
      switch (value?.trim().toUpperCase()) {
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
      _loadingCandidateDetails = false;
      _resolvedCandidates.clear();
      _blockedReasons.clear();
      _blockedTooltips.clear();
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

  static String? _normalizeSpecies(String? value) =>
      switch (value?.trim().toUpperCase()) {
        'DOG' || 'PERRO' => 'DOG',
        'CAT' || 'GATO' => 'CAT',
        'BOVINE' || 'BOVINO' => 'BOVINE',
        'EQUINE' || 'EQUINO' => 'EQUINE',
        _ => null,
      };

  String? get _primarySpecies =>
      _normalizeSpecies(widget.primaryAnimalSpecies ?? widget.animal.species);

  bool _matchesSpecies(GenealogyCandidate candidate) {
    final species = _primarySpecies;
    return species != null && _normalizeSpecies(candidate.species) == species;
  }

  Future<void> _lookup(String code, int version, {bool exact = false}) async {
    if (!mounted || version != _searchVersion) return;
    if (_primarySpecies == null) {
      setState(() {
        _searching = false;
        _error =
            'Registra la especie del animal principal para buscar familiares.';
      });
      return;
    }
    try {
      final animal = widget.animal;
      final ownCode = animal.code.trim().toUpperCase();
      final matchesSelf = exact ? ownCode == code : ownCode.startsWith(code);
      final List<GenealogyCandidate> found;
      if (exact && matchesSelf) {
        found = const [];
      } else if (exact) {
        final match = await widget.repository.findAnimal(
          widget.animal.id,
          code,
        );
        found = [if (match != null) match];
      } else {
        found = await widget.repository.suggestAnimals(widget.animal.id, code);
      }
      if (!mounted || version != _searchVersion) return;
      final byId = {
        for (final item in found)
          if (_matchesSpecies(item)) item.id: item,
      };
      if (matchesSelf) {
        byId[animal.id] ??= GenealogyCandidate(
          id: animal.id,
          name: animal.name,
          code: animal.code,
          sex: animal.sex,
          species: _primarySpecies,
          sameOwner: true,
          ownerName: animal.ownerName,
          profilePictureUrl: animal.imageUrl,
        );
      }
      final matches = byId.values.toList();
      final reasons = <String, String>{};
      if (widget.validateCandidate case final validate?) {
        for (final candidate in matches) {
          if (candidate.id == animal.id && !_addingManualRelativeParent) {
            continue;
          }
          final reason = await validate(candidate);
          if (!mounted || version != _searchVersion) return;
          if (reason != null) reasons[candidate.id] = reason;
        }
      }
      setState(() {
        _blockedReasons
          ..clear()
          ..addAll(reasons);
        _candidates = matches;
        _exactResult = exact;
        _searching = false;
        if (matches.isEmpty && found.isNotEmpty) {
          _error = found.any((item) => _normalizeSpecies(item.species) == null)
              ? 'No se pudo verificar la especie de los animales encontrados.'
              : 'No se encontraron animales de la misma especie.';
        }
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
    future: candidate.profilePictureUrl == null && candidate.sameOwner
        ? _candidatePhotos.putIfAbsent(
            candidate.id,
            () => _loadOwnedPhoto(candidate.id),
          )
        : _candidatePhotos[candidate.id],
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
    if (_requiresReload || widget.linkUnavailable) return false;
    if (widget.searchById) {
      final candidate = _selectedDetails ?? _selectedCandidate;
      return candidate != null &&
          _matchesSpecies(candidate) &&
          _candidateBlockReason(candidate) == null &&
          !_loadingCandidateDetails;
    }
    final validDates = _birthDateError == null && _deathDateError == null;
    final validAge = _unknownExactDate
        ? _approximateAge != null
        : _birthDate != null;
    if (_original case final relative?) {
      return !relative.readOnly &&
          relative.treeAnimalId != null &&
          _input.text.trim().isNotEmpty &&
          validDates &&
          (validAge ||
              (!_unknownExactDate &&
                  relative.birthDate == null &&
                  _storedAge(relative) == null)) &&
          (_photoPath != null || _manualChanges(relative).isNotEmpty);
    }
    return _input.text.trim().isNotEmpty && validAge && validDates;
  }

  (int, int)? _storedAge(GenealogyRelative relative) {
    final min = relative.approximateAgeMinMonths;
    final max = relative.approximateAgeMaxMonths;
    if (min == null && max == null) return null;
    return (min ?? max!, max ?? min!);
  }

  Map<String, Object?> _manualChanges(GenealogyRelative original) {
    String? civilDate(DateTime? date) =>
        date?.toIso8601String().split('T').first;
    final name = _input.text.trim();
    final birth = civilDate(_birthDate);
    final death = civilDate(_deathDate);
    return {
      if (name != original.name.trim()) 'name': name,
      if (_unknownExactDate) ...{
        if (_approximateAge case (final min, final max)
            when original.birthDate != null ||
                _approximateAge != _storedAge(original)) ...{
          'unknownBirthDate': true,
          'approximateAgeMinMonths': min,
          'approximateAgeMaxMonths': max,
        },
      } else if (birth != null && birth != civilDate(original.birthDate))
        'birthDate': birth,
      if (_sex != _manualSex(original.sex)) 'sex': _sex?.name.toUpperCase(),
      if (_isAlive != (original.isAlive ?? true)) 'isAlive': _isAlive,
      if (!_isAlive && death != civilDate(original.deathDate))
        'deathDate': death,
    };
  }

  // To guarantee strict order, compare the youngest possible parent
  // with the oldest possible child, including when only one age is exact.
  DateTime? _birthLimit(
    DateTime? birth,
    int? min,
    int? max, {
    required bool parent,
  }) {
    if (min == null && max == null) return birth;
    return _monthsAgo(parent ? min ?? 0 : max ?? 1200);
  }

  DateTime? _relativeBirth(
    GenealogyRelative relative, {
    required bool parent,
  }) => _birthLimit(
    relative.birthDate,
    relative.approximateAgeMinMonths,
    relative.approximateAgeMaxMonths,
    parent: parent,
  );

  bool get _isProgenitor {
    final role = widget.validationRelationship ?? widget.relationship;
    return role.isParent || role == GenealogyRelationship.partner;
  }

  GenealogySex? get _lockedSex {
    if (widget.editing != null) return null;
    final role = widget.validationRelationship ?? widget.relationship;
    if (widget.enforceParentRole && role == GenealogyRelationship.father) {
      return GenealogySex.male;
    }
    if (widget.enforceParentRole && role == GenealogyRelationship.mother) {
      return GenealogySex.female;
    }
    final anchor = widget.relationshipAnchor;
    final other = role == GenealogyRelationship.partner
        ? _manualSex(anchor == null ? widget.animal.sex : anchor.sex)
        : role.isParent
        ? _manualSex(widget.coParent?.sex)
        : null;
    return switch (other) {
      GenealogySex.male => GenealogySex.female,
      GenealogySex.female => GenealogySex.male,
      null => null,
    };
  }

  DateTime? _manualBirth({required bool parent}) => _unknownExactDate
      ? _birthLimit(
          null,
          _approximateAge?.$1,
          _approximateAge?.$2,
          parent: parent,
        )
      : _birthDate;

  String? get _birthDateError {
    if (_original case final original?) {
      final changed = _unknownExactDate
          ? original.birthDate != null ||
                _approximateAge != _storedAge(original)
          : !DateUtils.isSameDay(_birthDate, original.birthDate);
      if (!changed) return null;
    }
    final birth = _manualBirth(parent: _isProgenitor);
    return birth == null
        ? null
        : _relationshipError(null, birth, datesOnly: true);
  }

  DateTime? _rootBirth() {
    if (widget.animal.unknownBirthDate) return null;
    return StringFormatters.parseBirthDate(widget.animal.birthdate);
  }

  String? get _deathDateError {
    final birth = _birthDate;
    final death = _deathDate;
    if (!_isAlive &&
        birth != null &&
        death != null &&
        DateUtils.dateOnly(death).isBefore(DateUtils.dateOnly(birth))) {
      return 'La fecha de fallecimiento no puede ser anterior al nacimiento.';
    }
    return null;
  }

  Widget _dateError(String message) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xxs),
    child: Text(
      message,
      style: AppTypography.body6.copyWith(color: AppColors.error),
    ),
  );

  String? _relationshipError(
    GenealogySex? sex,
    DateTime? birth, {
    bool datesOnly = false,
  }) {
    final anchor = widget.relationshipAnchor;
    final anchorSex = _manualSex(
      anchor == null ? widget.animal.sex : anchor.sex,
    );
    final role = widget.validationRelationship ?? widget.relationship;
    final anchorBirth = anchor != null
        ? _relativeBirth(anchor, parent: !role.isParent)
        : widget.anchorId != null && _original != null
        ? null
        : _rootBirth() ??
              _birthLimit(
                null,
                widget.animal.approximateAgeMinMonths,
                widget.animal.approximateAgeMaxMonths,
                parent: !role.isParent,
              );

    String? parentOrder(DateTime? parent, DateTime? child) {
      if (parent != null &&
          child != null &&
          !DateUtils.dateOnly(parent).isBefore(DateUtils.dateOnly(child))) {
        return 'El progenitor debe haber nacido antes que la cría.';
      }
      return null;
    }

    String? pairError(GenealogySex? first, GenealogySex? second) {
      if (!datesOnly && first != null && second != null && first == second) {
        if (_isProgenitor) {
          return first == GenealogySex.male
              ? GenealogyParentage.motherSex
              : GenealogyParentage.fatherSex;
        }
        return 'No puedes seleccionar este animal porque ya existe una pareja del mismo sexo vinculada.';
      }
      return null;
    }

    // A member being edited can be a child in one branch and a parent in another.
    if (_original != null) {
      for (final parent in widget.parents) {
        final error = parentOrder(
          _relativeBirth(parent, parent: true),
          _manualBirth(parent: false),
        );
        if (error != null) return error;
      }
      for (final child in widget.children) {
        final error = parentOrder(
          _manualBirth(parent: true),
          _relativeBirth(child, parent: false),
        );
        if (error != null) return error;
      }
      if (role == GenealogyRelationship.partner ||
          role == GenealogyRelationship.sibling) {
        return null;
      }
    }
    if (role == GenealogyRelationship.partner) {
      final error = pairError(anchorSex, sex);
      if (error != null) return error;
      for (final child in widget.children) {
        final childBirth = _relativeBirth(child, parent: false);

        final error =
            parentOrder(birth, childBirth) ??
            parentOrder(anchorBirth, childBirth);
        if (error != null) return error;
      }
    } else if (role.isParent) {
      if (widget.enforceParentRole &&
          sex != null &&
          ((role == GenealogyRelationship.father && sex != GenealogySex.male) ||
              (role == GenealogyRelationship.mother &&
                  sex != GenealogySex.female))) {
        return role == GenealogyRelationship.father
            ? GenealogyParentage.fatherSex
            : GenealogyParentage.motherSex;
      }
      if (widget.coParent case final other?) {
        final error = pairError(_manualSex(other.sex), sex);
        if (error != null) return error;
      }
      return parentOrder(birth, anchorBirth);
    } else if (role == GenealogyRelationship.child) {
      if (widget.coParent case final other?) {
        final error =
            pairError(anchorSex, _manualSex(other.sex)) ??
            parentOrder(_relativeBirth(other, parent: true), birth);
        if (error != null) return error;
      }
      return parentOrder(anchorBirth, birth);
    } else if (role == GenealogyRelationship.sibling) {
      for (final parent in widget.parents) {
        final error = parentOrder(_relativeBirth(parent, parent: true), birth);
        if (error != null) return error;
      }
    }
    return null;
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
    if (!widget.searchById && _original == null && _relativeId == null) {
      final error = _relationshipError(
        _sex,
        _manualBirth(parent: _isProgenitor),
      );
      if (error != null) {
        setState(() => _error = error);
        return;
      }
    }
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
        final relationshipError = await widget.validateCandidate?.call(
          selected,
        );
        final message =
            relationshipError ?? await widget.verifyBeforeSave?.call(selected);
        if (!mounted ||
            _accountId != _account(context.read<AuthBloc?>()?.state)) {
          return;
        }
        if (message != null) {
          final blocked =
              relationshipError != null ||
              message == GenealogyParentage.fatherSex ||
              message == GenealogyParentage.motherSex;
          setState(() {
            _saving = false;
            _writeStarted = false;
            if (blocked) {
              _blockedReasons[selected.id] = message;
              _selectedCandidate = null;
              _selectedDetails = null;
            } else {
              _error = message;
            }
          });
          if (blocked) _showBlockedTooltip(selected.id);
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
            approximateAge: _approximateAge,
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
            error == GenealogyWriteFailure.parentageApprovalUnverified ||
            error == GenealogyWriteFailure.missing;
        final validationError =
            error is ApiException &&
            (error.statusCode == 400 || error.statusCode == 422);
        if (_relativeId == null &&
            (error is GenealogyWriteFailure || validationError)) {
          _writeStarted = false;
        }
        _error =
            genealogySpeciesError(error) ??
            switch (error) {
              GenealogyWriteFailure.forbidden =>
                'Tu cuenta no tiene permiso para modificar esta genealogía.',
              GenealogyWriteFailure.missing =>
                'El pariente o la rama ya no están disponibles. Actualiza el árbol.',
              GenealogyWriteFailure.conflict when _relativeId != null =>
                'El pariente se guardó, pero la foto cambió. Cierra para actualizar el árbol.',
              GenealogyWriteFailure.parentLimit =>
                'Este animal ya tiene dos progenitores.',
              GenealogyWriteFailure.parentageApprovalUnverified =>
                'No se pudo verificar la aprobación del parentesco para los tutores actuales. Cierra el formulario para revisar el árbol actualizado.',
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
    final rows = <(GenealogyCandidate, String?)>[];
    final disabled = <(GenealogyCandidate, String)>[];
    for (final candidate in _candidates) {
      final reason = _candidateBlockReason(candidate);
      if (reason == null) {
        rows.add((candidate, null));
      } else {
        disabled.add((candidate, reason));
      }
    }
    rows.addAll(disabled);
    final footer = <Widget>[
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
            textAlign: widget.searchById ? TextAlign.center : null,
            style: AppTypography.body6.copyWith(color: AppColors.error),
          ),
        ),
    ];
    return PopScope(
      canPop: !_saving,
      child: GenealogyPageLayout(
        title: widget.title,
        scrollBody: !widget.searchById,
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
        child: widget.searchById
            ? ListView.builder(
                padding: EdgeInsets.zero,
                itemCount: 1 + rows.length + footer.length,
                itemBuilder: (_, index) {
                  if (index == 0) {
                    return Column(children: _searchFields());
                  }
                  final row = index - 1;
                  if (row >= rows.length) {
                    return footer[row - rows.length];
                  }
                  final (candidate, reason) = rows[row];
                  return Padding(
                    key: ValueKey(candidate.id),
                    padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                    child: _candidateTile(candidate, reason),
                  );
                },
              )
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [..._manualFields(), ...footer],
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
    if (_exactResult && _candidates.isEmpty && _error == null)
      const Center(child: Text('No se encontró un animal con ese ID.')),
  ];

  void _showBlockedTooltip(String id) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _blockedTooltips[id]?.currentState?.show();
    });
  }

  DateTime? _candidateBirthForValidation(GenealogyCandidate candidate) {
    if (!candidate.unknownBirthDate && candidate.birthDate != null) {
      return candidate.birthDate;
    }
    return _birthLimit(
      null,
      candidate.approximateAgeMinMonths,
      candidate.approximateAgeMaxMonths,
      parent: _isProgenitor,
    );
  }

  DateTime? _monthsAgo(int? months) {
    if (months == null || months < 0) return null;
    final today = DateTime.now();
    final month = DateTime(today.year, today.month - months);
    final lastDay = DateUtils.getDaysInMonth(month.year, month.month);
    return DateTime(month.year, month.month, today.day.clamp(1, lastDay));
  }

  bool get _addingManualRelativeParent =>
      widget.relationshipAnchor?.isManual == true &&
      (widget.validationRelationship ?? widget.relationship).isParent;

  String? _candidateBlockReason(GenealogyCandidate candidate) {
    if (candidate.id == widget.animal.id) {
      if (_addingManualRelativeParent) {
        return _blockedReasons[candidate.id] ?? GenealogyParentage.cycle;
      }
      return GenealogyParentage.selfMessage(
        widget.validationRelationship ?? widget.relationship,
      );
    }
    final details = _resolvedCandidates[candidate.id] ?? candidate;
    return _blockedReasons[candidate.id] ??
        _relationshipError(
          _manualSex(details.sex ?? candidate.sex),
          _candidateBirthForValidation(details),
        );
  }

  Widget _candidateTile(GenealogyCandidate candidate, String? blockReason) {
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
    final tooltip = blockReason == null
        ? null
        : _blockedTooltips.putIfAbsent(
            candidate.id,
            GlobalKey<SideTooltipState>.new,
          );
    final candidateStyle = blockReason == null
        ? AppTypography.body4
        : tutorStyle;
    final tile = Material(
      type: MaterialType.transparency,
      child: ListTile(
        enabled: blockReason == null,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
        minVerticalPadding: AppSpacing.m,
        minTileHeight: _candidatePhotoSize + 2 * AppSpacing.m,
        selected: selected,
        onTap: _writeStarted || blockReason != null
            ? null
            : () => _toggleCandidate(candidate),
        leading: Opacity(
          opacity: blockReason == null ? 1 : AnimalPicture.dimmedOpacity,
          child: _searchPicture(candidate),
        ),
        title: Wrap(
          spacing: AppSpacing.xs,
          children: [
            Text(candidate.name, style: candidateStyle),
            if (ownerName != null && ownerName.isNotEmpty)
              Text(ownerName, style: tutorStyle),
          ],
        ),
        subtitle: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(candidate.code, style: candidateStyle),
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
        trailing: blockReason != null
            ? TooltipVisibility(
                visible: true,
                child: SideTooltip(
                  key: tooltip,
                  manual: true,
                  message: blockReason,
                  anchorOnRight: true,
                  child: const Icon(
                    Icons.info_outline,
                    color: AppColors.greyMedio,
                  ),
                ),
              )
            : selected
            ? const Icon(Icons.check_circle)
            : null,
      ),
    );
    if (tooltip == null) return tile;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => tooltip.currentState?.show(),
      child: tile,
    );
  }

  Future<void> _toggleCandidate(GenealogyCandidate candidate) async {
    _searchFocus.unfocus();
    if (_saving ||
        !_matchesSpecies(candidate) ||
        _candidateBlockReason(candidate) != null) {
      return;
    }
    final alreadySelected = _selectedCandidate?.id == candidate.id;
    final loadDetails =
        !alreadySelected && !_exactResult && candidate.code.isNotEmpty;
    final intentId = _uuid.v4();
    setState(() {
      _intentId = intentId;
      _selectedCandidate = alreadySelected ? null : candidate;
      _loadingCandidateDetails = loadDetails;
      _selectedDetails = null;
      _error = null;
    });
    if (!loadDetails) {
      return;
    }
    try {
      final details = await widget.repository.findAnimal(
        widget.animal.id,
        candidate.code,
      );
      if (!mounted || intentId != _intentId || details?.id != candidate.id) {
        return;
      }
      if (details != null && !_matchesSpecies(details)) {
        setState(() {
          _selectedCandidate = null;
          _candidates = _candidates
              .where((item) => item.id != candidate.id)
              .toList();
          _error = _normalizeSpecies(details.species) == null
              ? 'No se pudo verificar la especie del animal encontrado.'
              : 'No se encontraron animales de la misma especie.';
        });
        return;
      }
      if (details != null) _resolvedCandidates[candidate.id] = details;
      final blocked = _candidateBlockReason(candidate) != null;
      setState(() {
        _selectedDetails = blocked ? null : details;
        if (blocked) _selectedCandidate = null;
      });
      if (blocked) _showBlockedTooltip(candidate.id);
    } catch (_) {
      // The preview can still be selected if the detail request fails.
    } finally {
      if (mounted && intentId == _intentId) {
        setState(() => _loadingCandidateDetails = false);
      }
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
    final birthError = _birthDateError;
    final creating = widget.editing == null;
    final editable = !_writeStarted && widget.editing?.readOnly != true;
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
        enabled: editable && !_unknownExactDate,
        valueStyle: AppTypography.inputValue(
          enabled: editable && !_unknownExactDate,
        ),
        onChanged: (date) => setState(() {
          _birthDate = date;
          _intentId = _uuid.v4();
        }),
      ),
      if (!_unknownExactDate && birthError != null) _dateError(birthError),
      if (editable || _unknownExactDate) ...[
        const SizedBox(height: AppSpacing.m),
        LabeledToggle(
          label: 'No sé la fecha exacta',
          value: _unknownExactDate,
          onChanged: !editable
              ? null
              : (value) => setState(() {
                  _unknownExactDate = value;
                  if (value) {
                    _birthDate = null;
                  } else {
                    _approximateAge = null;
                  }
                  _intentId = _uuid.v4();
                }),
        ),
        if (_unknownExactDate) ...[
          const SizedBox(height: AppSpacing.m),
          AppDropdown<(int, int)>(
            label: 'Edad aproximada',
            hint: 'Seleccionar',
            value: _approximateAge,
            enabled: editable,
            isInline: true,
            items: {
              ...AnimalModel.approximateAgeRanges.values,
              if (_approximateAge case final age?) age,
            }.toList(),
            itemAsString: (age) =>
                AnimalModel.approximateAgeLabel(age.$1, age.$2),
            onChanged: (age) => setState(() {
              _approximateAge = age;
              _intentId = _uuid.v4();
            }),
            preserveOrder: true,
          ),
          if (birthError != null) _dateError(birthError),
        ],
      ],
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
              onChanged: !editable || _lockedSex != null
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
        if (_deathDateError case final message?) _dateError(message),
      ],
    ];
  }
}
