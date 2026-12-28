import '../../domain/services/genealogy_tree_labels.dart';
import '../utils/genealogy_line_router.dart';
import 'package:animal_record/features/home/presentation/utils/genealogy_species_feedback.dart';
import 'dart:ui' show ClipOp, PathOperation;
import 'dart:async' show Timer, unawaited;

import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/animal_image_url.dart';
import 'package:animal_record/core/utils/string_formatters.dart';
import 'package:animal_record/core/widgets/feedback/confirm_dialog.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/domain/entities/genealogy_family_branch.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/domain/usecases/get_animal_by_id_usecase.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/domain/services/genealogy_parentage.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_state.dart';
import 'package:animal_record/features/home/presentation/utils/animal_family_label.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_family_icon_box.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_picture.dart';
import 'package:animal_record/features/home/presentation/widgets/genealogy_page_layout.dart';
import 'package:animal_record/features/home/presentation/widgets/home_floating_action.dart';
import 'package:animal_record/features/home/presentation/widgets/genealogy_relative_form.dart';
import 'package:animal_record/features/home/presentation/widgets/genealogy_registered_detail.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

enum _Branch {
  parents('Progenitores'),
  sibling('Hermano'),
  partner('Pareja'),
  child('Cría');

  final String label;
  const _Branch(this.label);
}

typedef _RegisteredPreview = ({
  bool resolved,
  String? sex,
  AnimalModel? animal,
  String? imageUrl,
  bool? sameOwner,
  DateTime? birthDate,
  int? approximateAgeMinMonths,
  int? approximateAgeMaxMonths,
  DateTime? deathDate,
  bool? isAlive,
  String? ownerName,
});

enum _RelativeAction {
  search('Buscar ID'),
  manual('Agregar detalles'),
  details('Ver detalles'),
  unlink('Eliminar'),
  cancel('Cancelar solicitud');

  final String label;
  const _RelativeAction(this.label);
}

const _parentRoles = [
  GenealogyRelationship.father,
  GenealogyRelationship.mother,
];

String _parentLabel(GenealogyRelationship role) => switch (role) {
  GenealogyRelationship.father => 'Padre',
  GenealogyRelationship.mother => 'Madre',
  _ => 'Progenitor',
};

class AnimalGenealogyScreen extends StatelessWidget {
  final AnimalModel animal;
  final AnimalGenealogyRepository repository;
  final bool parentsAlreadyAssigned;

  const AnimalGenealogyScreen({
    super.key,
    required this.animal,
    required this.repository,
    this.parentsAlreadyAssigned = false,
  });

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AuthBloc?>()?.state;
    return _AnimalTree(
      key: ValueKey((
        animal.id,
        animal.ownerId,
        animal.ownershipHistory?.periodId,
        session is AuthSuccess ? session.user.id : session?.runtimeType,
      )),
      animal: animal,
      repository: repository,
      parentsAlreadyAssigned: parentsAlreadyAssigned,
    );
  }
}

class _AnimalTree extends StatefulWidget {
  final AnimalModel animal;
  final AnimalGenealogyRepository repository;
  final bool parentsAlreadyAssigned;

  const _AnimalTree({
    super.key,
    required this.animal,
    required this.repository,
    this.parentsAlreadyAssigned = false,
  });

  @override
  State<_AnimalTree> createState() => _AnimalTreeState();
}

class _AnimalTreeState extends State<_AnimalTree> {
  final _treeHorizontal = ScrollController();
  final _treeVertical = ScrollController();
  final _treeTransform = TransformationController();
  final _treeCanvas = GlobalKey();
  final _treeViewport = GlobalKey();
  final _treePointers = <int, Offset>{};
  double? _pinchDistance;
  double _pinchScale = 1;
  int _pinchGeneration = 0;
  Offset _pinchAnchor = Offset.zero;
  final _expandedAncestors = <String>[];
  final _parentDrafts = <String?>{};
  final _siblingDrafts = <String?, Set<String>>{};
  final _familyDrafts = <String?, Map<String, GenealogyRelationship>>{};
  final _familyBranchOrder = <String?, List<String>>{};
  String? _newDraftId;
  final _newFamilySlot = GlobalKey();
  final _sharedFamilyFocus = GlobalKey();
  final _highlightedFamilyMember = ValueNotifier<String?>(null);
  Timer? _familyHighlightTimer;
  String? _focusedFamilyLayout;
  String? _newSlotAnchor;
  _Branch? _newSlotBranch;
  final _manualSexes =
      <String, ({DateTime expiresAt, Future<String?> value})>{};
  final _manualPreviews =
      <String, ({DateTime expiresAt, Future<GenealogyRelative> value})>{};
  final _photos = <String, ({DateTime expiresAt, Future<String?> value})>{};
  final _registeredPreviews =
      <String, ({DateTime expiresAt, Future<_RegisteredPreview> value})>{};
  final _inverseParents =
      <String, Map<GenealogyRelationship, GenealogyCandidate>>{};
  final _renewedPhotos = <String>{};
  final _replacingPartners = <String>{};
  final _associationIntents = <String, String>{};
  final _removalIntents = <(String, String, GenealogyRelationship), String>{};
  List<String>? _parentSlots;
  Set<String> _ownedParents = const {};
  List<PersistentGenealogyBranch> _savedBranches = const [];
  Map<String, String> _partnerInitiators = const {};
  Map<String, List<String>> _connectedPhotoPaths = const {};
  List<GenealogyRelative> _lastRelatives = const [];
  Set<GenealogySection> _sectionErrors = const {};
  int _loadVersion = 0;
  late GenealogyTreeReader _reader = widget.repository.beginTreeRead();
  late Future<List<GenealogyRelative>> _tree = _load();
  late Future<Map<String, List<GenealogyRelative>>> _branchParents =
      _loadBranchParents(_tree, _reader);
  late Future<Map<String, ConnectedGenealogy>> _relatedFamilies =
      _loadRelatedFamilies(_tree);
  bool _busy = false;

  AnimalModel get _animal => widget.animal;

  String? get _periodId =>
      _animal.isHistorical ? _animal.ownershipHistory?.periodId : null;
  bool get _editable {
    final session = context.read<AuthBloc?>()?.state;
    final ownsAnimal =
        session == null ||
        session is AuthSuccess && session.user.id == _animal.ownerId;
    return ownsAnimal && _animal.canWrite && !_busy;
  }

  String get _name => _animal.name;

  String? _replacementKey(String branchId) {
    final session = context.read<AuthBloc?>()?.state;
    final account = session is AuthSuccess ? session.user.id : _animal.ownerId;
    return account.isEmpty ? null : 'genealogy.replacement.$account.$branchId';
  }

  SharedPreferences? get _preferences => di.sl.isRegistered<SharedPreferences>()
      ? di.sl<SharedPreferences>()
      : null;

  String? get _parentSlotsKey {
    final session = context.read<AuthBloc?>()?.state;
    final account = session is AuthSuccess ? session.user.id : _animal.ownerId;
    return account.isEmpty || _animal.isHistorical
        ? null
        : 'genealogy.parentSlots.$account.${_animal.id}';
  }

  Future<void> _saveParentSlots(String removedId) async {
    final key = _parentSlotsKey;
    final slots = _parentSlots;
    if (key == null || slots == null) return;
    try {
      await _preferences?.setStringList(key, [
        for (final id in slots) id == removedId ? '' : id,
      ]);
    } catch (_) {
      // The current tree still retains the slots in memory.
    }
  }

  List<GenealogyFamilyBranch> _orderedFamilyBranches(
    List<GenealogyFamilyBranch> branches, {
    String? anchorId,
  }) {
    final session = context.read<AuthBloc?>()?.state;
    final account = session is AuthSuccess ? session.user.id : _animal.ownerId;
    final preferences = account.isEmpty ? null : _preferences;
    final key =
        'genealogy.branchOrder.$account.${_animal.id}.'
        '${_periodId ?? ''}.${anchorId ?? ''}';
    final savedOrder = preferences?.getStringList(key) ?? const <String>[];
    final order = _familyBranchOrder.putIfAbsent(
      anchorId,
      () => [...savedOrder],
    );
    final byId = {for (final branch in branches) branch.id!: branch};
    order.addAll(byId.keys.toSet().difference(order.toSet()));
    final drafts = _familyDrafts[anchorId];
    final saved = order
        .where(
          (id) =>
              !(drafts?.containsKey(id) == true &&
                  byId[id]?.persistent != true &&
                  byId[id]?.partner == null),
        )
        .toList();
    if (preferences != null && !listEquals(saved, savedOrder)) {
      unawaited(
        preferences
            .setStringList(key, saved)
            .then<void>((_) {}, onError: (Object _) {}),
      );
    }
    return [
      for (final id in order)
        if (byId[id] case final branch?) branch,
    ];
  }

  void _replaceDraftOrder(String? anchorId, String draftId, String savedId) {
    final order = _familyBranchOrder[anchorId];
    if (draftId == savedId || order == null || !order.contains(draftId)) return;
    order.remove(savedId);
    order[order.indexOf(draftId)] = savedId;
  }

  Future<void> _setReplacement(String branchId, bool pending) async {
    if (pending) {
      _replacingPartners.add(branchId);
    } else {
      _replacingPartners.remove(branchId);
    }
    final key = _replacementKey(branchId);
    if (key == null) return;
    try {
      if (pending) {
        await _preferences?.setBool(key, true);
      } else {
        await _preferences?.remove(key);
      }
    } catch (_) {
      // The branch can still be replaced during the current session.
    }
  }

  Future<List<GenealogyRelative>> _load() async {
    final version = ++_loadVersion;
    if (_animal.isHistorical && _periodId == null) {
      throw StateError('Missing ownership period');
    }
    final errors = <GenealogySection>{};
    _reader = widget.repository.beginTreeRead(
      onError: (animalId, section) {
        if (animalId == _animal.id) errors.add(section);
      },
    );
    final (loaded, branches) = await (
      _reader(_animal.id, periodId: _periodId),
      widget.repository
          .familyBranches(_animal.id, periodId: _periodId)
          .catchError((Object error) {
            errors.add(GenealogySection.familyBranches);
            return {
              for (final branch in _savedBranches) branch.id: branch,
              if (error is GenealogyBranchReadFailure)
                for (final branch in error.branches) branch.id: branch,
            }.values.toList();
          }),
    ).wait;
    if (_animal.isHistorical &&
        errors.length == 3 &&
        _lastRelatives.isEmpty &&
        branches.isEmpty) {
      throw const FormatException('Genealogy snapshot unavailable');
    }
    final relatives = {
      for (final item in _lastRelatives)
        if (errors.contains(_sectionOf(item)))
          (item.id, item.relationship): item,
      for (final item in loaded) (item.id, item.relationship): item,
    }.values.toList();
    if (mounted && version == _loadVersion && _editable) {
      final projected = projectGenealogyBranches(
        _animal.id,
        relatives,
        branches,
        {},
      );
      final parents = {
        for (final relative in [...relatives, ...projected.items])
          if (_isConfirmedRegistered(relative) &&
              (relative.relationship.isParent ||
                  relative.anchorId != null &&
                      relative.relationship == GenealogyRelationship.partner))
            relative.relativeAnimalId!: relative,
      };
      final owned = await Future.wait(
        parents.values.map((parent) async {
          final preview = await _registeredPreview(parent);
          return preview.sameOwner == true && preview.animal?.canWrite != false
              ? parent.relativeAnimalId
              : null;
        }),
      );
      if (mounted && version == _loadVersion) {
        _ownedParents = owned.nonNulls.toSet();
      }
    }
    if (mounted && version == _loadVersion) {
      _sectionErrors = errors;
      _lastRelatives = relatives;
      _savedBranches = branches;
    }
    return relatives;
  }

  @override
  void dispose() {
    _familyHighlightTimer?.cancel();
    _treeHorizontal.dispose();
    _treeVertical.dispose();
    _treeTransform.dispose();
    _highlightedFamilyMember.dispose();
    super.dispose();
  }

  void _highlightFamilyMember(String id) {
    _familyHighlightTimer?.cancel();
    _highlightedFamilyMember.value = id;
    _familyHighlightTimer = Timer(const Duration(milliseconds: 2400), () {
      _highlightedFamilyMember.value = null;
    });
  }

  void _refresh() => setState(() {
    _manualSexes.clear();
    _manualPreviews.clear();
    _photos.clear();
    _registeredPreviews.clear();
    _ownedParents = const {};
    _renewedPhotos.clear();
    _tree = _load();
    _branchParents = _loadBranchParents(_tree, _reader);
    _relatedFamilies = _loadRelatedFamilies(_tree);
    _parentage = null;
    _partnerInitiators = const {};
    _connectedPhotoPaths = const {};
  });

  Future<Map<String, ConnectedGenealogy>> _loadRelatedFamilies(
    Future<List<GenealogyRelative>> tree,
  ) async {
    if (_animal.isHistorical) return {};
    final version = _loadVersion;
    try {
      final relatives = await tree;
      if (!mounted || version != _loadVersion) return {};
      final projection = projectGenealogyBranches(
        _animal.id,
        relatives,
        _savedBranches,
        const {},
      );
      final ids = {
        for (final relative in [
          ...projection.items,
          for (final branch in projection.branches) ...[
            branch.partner,
            ...branch.children,
          ],
          for (final branch in _savedBranches) ...branch.children,
        ].nonNulls)
          if (!relative.isManual && !relative.pending)
            if (relative.relativeAnimalId case final id? when id != _animal.id)
              id,
      };
      final families = await Future.wait(
        ids.map((id) async {
          try {
            return MapEntry(
              id,
              await widget.repository.connected(_animal.id, id),
            );
          } catch (_) {
            return null;
          }
        }),
      );
      final result = Map.fromEntries(families.nonNulls);
      var paths = {for (final id in result.keys) id: <String>[]};
      final authorizedPaths = {...paths};
      final visited = {_animal.id, ...result.keys};
      final attemptedPaths = {for (final id in ids) (id, '')};
      // Follow every authorized family member, including parents and partners.
      // The connected endpoint supports at most three intermediate animals.
      for (var depth = 0; depth < 3 && paths.isNotEmpty; depth++) {
        if (!mounted || version != _loadVersion) return {};
        final next = <(String, String), List<String>>{};
        final sources = paths.keys.toList()..sort();
        for (final source in sources) {
          final family = result[source]!;
          final members = [
            ...family.relatives,
            for (final branch in family.branches) ...[
              branch.root,
              if (branch.partner case final partner?) partner,
              ...branch.children,
            ],
          ];
          for (final member in members) {
            final id = member.relativeAnimalId;
            if (id != null &&
                !member.pending &&
                !member.isManual &&
                !visited.contains(id)) {
              final via = [...paths[source]!, source];
              final route = (id, via.join(','));
              if (!via.contains(id) && attemptedPaths.add(route)) {
                next[route] = via;
                // A visible member can have an accessible profile even when
                // loading its own family fails. Preserve its source route for
                // the detail request, which still checks access on the server.
                authorizedPaths.putIfAbsent(id, () => via);
              }
            }
          }
        }
        final loaded = await Future.wait(
          next.entries.map((entry) async {
            try {
              return (
                entry.key.$1,
                entry.value,
                await widget.repository.connected(
                  _animal.id,
                  entry.key.$1,
                  via: entry.value,
                ),
              );
            } catch (_) {
              return null;
            }
          }),
        );
        paths = {};
        for (final (id, via, family) in loaded.nonNulls) {
          if (!visited.add(id)) continue;
          result[id] = family;
          paths[id] = via;
        }
        authorizedPaths.addAll(paths);
      }
      final available = {
        for (final family in result.values)
          for (final branch in family.branches) branch.id: branch,
        for (final branch in _savedBranches) branch.id: branch,
      };
      final initiators = await Future.wait([
        for (final branch in available.values)
          if (branch.partnerInitiatorAnimalId == null &&
              branch.partner != null &&
              branch.confirmedPartnerRequestId != null)
            () async {
              try {
                final request = await widget.repository.request(
                  branch.confirmedPartnerRequestId!,
                );
                final initiator =
                    request.initiatorAnimalId ?? request.sourceAnimalId;
                return initiator == null
                    ? null
                    : MapEntry(branch.id, initiator);
              } catch (_) {
                return null;
              }
            }(),
      ]);
      if (!mounted || version != _loadVersion) return {};
      _partnerInitiators = Map.fromEntries(initiators.nonNulls);
      _connectedPhotoPaths = authorizedPaths;
      return result;
    } catch (_) {
      return {};
    }
  }

  GenealogySection _sectionOf(GenealogyRelative relative) {
    if (relative.pending) return GenealogySection.outgoingRequests;
    return relative.isManual && !relative.readOnly
        ? GenealogySection.manualRelatives
        : GenealogySection.registeredLinks;
  }

  bool _isRegisteredChild(GenealogyRelative child) =>
      child.relationship == GenealogyRelationship.child &&
      child.relativeAnimalId != null &&
      !child.pending;

  bool _canAddRegisteredParent(
    Iterable<GenealogyRelative> parents,
    GenealogyRelationship role,
  ) =>
      parents.length < 2 &&
      (role == GenealogyRelationship.parent ||
          !parents.any((item) => item.relationship == role));

  Future<Map<String, List<GenealogyRelative>>> _loadBranchParents(
    Future<List<GenealogyRelative>> tree,
    GenealogyTreeReader reader,
  ) async {
    List<GenealogyRelative> relatives;
    try {
      relatives = await tree;
    } catch (_) {
      return const {};
    }
    if (!mounted || _animal.isHistorical) {
      return const {};
    }
    final persistentChildren = {
      for (final branch in _savedBranches)
        for (final child in branch.children) genealogyMemberId(child),
    };
    final partners = relatives
        .where((item) => item.relationship == GenealogyRelationship.partner)
        .toList();
    final byId = indexGenealogyPartners(partners);
    final unresolved = relatives
        .where(
          (child) =>
              _isRegisteredChild(child) &&
              !persistentChildren.contains(genealogyMemberId(child)) &&
              child.familyPartnerId == null &&
              child.familyPartner == null &&
              !byId.containsKey(child.familyBranchId),
        )
        .toList();
    final entries = await Future.wait([
      for (final child in unresolved) _readChildParents(child, reader),
    ]);
    final childParents = Map.fromEntries(entries.nonNulls);
    final externalChildren = {
      for (final child in unresolved)
        if (!childParents.containsKey(child.id))
          child.relativeAnimalId!: child.id,
    };
    if (!mounted || externalChildren.isEmpty) return childParents;
    final partnerChildren = await Future.wait([
      for (final partner in partners)
        if (!partner.pending && partner.relativeAnimalId != null)
          _readPartnerChildren(partner),
    ]);
    for (final (partner, children) in partnerChildren) {
      for (final childId in children) {
        if (externalChildren[childId] case final id?) {
          (childParents[id] ??= []).add(
            GenealogyRelative(
              id: partner.id,
              name: partner.name,
              relativeAnimalId: partner.relativeAnimalId,
              relationship: GenealogyRelationship.parent,
            ),
          );
        }
      }
    }
    return childParents;
  }

  Future<(GenealogyRelative, Set<String>)> _readPartnerChildren(
    GenealogyRelative partner,
  ) async {
    final preview = await _registeredPreview(partner);
    if (!mounted || preview.sameOwner != true) {
      return (partner, const <String>{});
    }
    try {
      return (
        partner,
        await widget.repository.confirmedChildIds(partner.relativeAnimalId!),
      );
    } catch (_) {
      return (partner, const <String>{});
    }
  }

  Future<MapEntry<String, List<GenealogyRelative>>?> _readChildParents(
    GenealogyRelative child,
    GenealogyTreeReader reader,
  ) async {
    final preview = await _registeredPreview(child);
    if (!mounted) return null;
    final childId = child.relativeAnimalId!;
    final inverseParents = _inverseParents[childId];
    try {
      if (preview.sameOwner == true) {
        final links = await reader(childId);
        return MapEntry(
          child.id,
          links
              .where(
                (link) => link.anchorId == null && link.relationship.isParent,
              )
              .toList(),
        );
      }
      if (inverseParents != null) {
        final parents = <GenealogyRelative>[];
        for (final MapEntry(key: role, value: parent)
            in inverseParents.entries) {
          final links = await reader(parent.id, registeredOnly: true);
          final link = links
              .where(
                (link) =>
                    link.relativeAnimalId == childId &&
                    link.relationship == GenealogyRelationship.child,
              )
              .firstOrNull;
          if (link != null) {
            parents.add(
              GenealogyRelative(
                id: link.id,
                name: parent.name,
                code: parent.code,
                relativeAnimalId: parent.id,
                relationship: role,
                profilePictureUrl: parent.profilePictureUrl,
                pending: link.pending,
              ),
            );
          }
        }
        return MapEntry(child.id, parents);
      }
    } catch (_) {
      // A linked animal's branch can still be drawn if its parents cannot be loaded.
    }
    return null;
  }

  Future<void> _reloadTree() async {
    _refresh();
    try {
      await _tree;
    } catch (_) {
      // The tree shows the load error and its retry action.
    }
  }

  Future<T?> _choose<T>(
    Map<T, String> options, {
    String? title,
    T? destructive,
    Set<T> disabled = const {},
  }) => showModalBottomSheet<T>(
    context: context,
    backgroundColor: AppColors.white,
    barrierColor: const Color(0x5209111C),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 12),
                  child: Text(
                    title,
                    style: AppTypography.body2.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              for (final option in options.entries) ...[
                if (option.key != options.keys.first)
                  const Divider(height: 1, color: AppColors.border),
                ListTile(
                  minTileHeight: 48,
                  enabled: !disabled.contains(option.key),
                  title: Text(
                    option.value,
                    textAlign: TextAlign.center,
                    style: AppTypography.body4.copyWith(
                      color: disabled.contains(option.key)
                          ? AppColors.greyMedio
                          : option.key == destructive
                          ? AppColors.error
                          : AppColors.greyNegro,
                    ),
                  ),
                  onTap: disabled.contains(option.key)
                      ? null
                      : () => Navigator.pop(sheetContext, option.key),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  bool _canAddParents(
    Iterable<GenealogyRelative> parents,
    GenealogyRelative? relative,
  ) =>
      _editable &&
      (relative == null
          ? !widget.parentsAlreadyAssigned
          : relative.relationship != GenealogyRelationship.child) &&
      parents.length < 2;

  bool _isConfirmedRegistered(GenealogyRelative relative) =>
      !relative.isManual &&
      !relative.pending &&
      !relative.readOnly &&
      relative.relativeAnimalId != null;

  bool _ownsManualRelative(GenealogyRelative? relative) =>
      relative != null &&
      relative.isManual &&
      !relative.pending &&
      !relative.readOnly &&
      (relative.treeAnimalId == null || relative.treeAnimalId == _animal.id);

  bool _canAddChild({
    bool rootIsParent = false,
    Iterable<GenealogyRelative> parents = const [],
  }) =>
      _editable &&
      (rootIsParent && _animal.id.isNotEmpty ||
          parents.any(
            (parent) =>
                _isConfirmedRegistered(parent) &&
                _ownedParents.contains(parent.relativeAnimalId),
          ));

  bool _canAddCoupleChild(
    GenealogyFamilyBranch branch,
    GenealogyRelative? anchor,
  ) =>
      !branch.previousPartner &&
      (!branch.pending ||
          _savedBranches.any(
            (saved) => saved.id == branch.id && saved.allowsChildWrites,
          )) &&
      (branch.persistent ||
          branch.partner != null ||
          branch.children.every((child) => child == null)) &&
      (anchor == null || _ownsManualRelative(anchor)) &&
      _canAddChild(
        rootIsParent: anchor == null,
        parents: [if (branch.partner case final partner?) partner],
      );

  Future<void> _addBranch(
    List<GenealogyRelative> tree, {
    GenealogyRelative? relative,
    GenealogyFamilyBranch? couple,
    GenealogyRelative? coupleAnchor,
  }) async {
    if (!_editable || relative != null && !_ownsManualRelative(relative)) {
      return;
    }
    bool canAddChild() => couple == null
        ? _canAddChild(rootIsParent: relative == null)
        : _canAddCoupleChild(couple, coupleAnchor);
    final parents = tree.where(
      (item) => item.anchorId == relative?.id && item.relationship.isParent,
    );
    final branch = await _choose(
      {
        _Branch.parents: _Branch.parents.label,
        _Branch.sibling: _Branch.sibling.label,
        _Branch.partner: _Branch.partner.label,
        if (canAddChild()) _Branch.child: _Branch.child.label,
      },
      title: relative?.name,
      disabled: {if (!_canAddParents(parents, relative)) _Branch.parents},
    );
    if (branch == null || !mounted || !_editable) return;
    if (branch == _Branch.child) {
      if (!canAddChild()) return;
      if (couple != null) {
        await _openCoupleChild(couple, coupleAnchor);
        return;
      }
    }
    _showBranch(branch, relative);
  }

  Future<void> _addParentsChild(
    GenealogyRelative? descendant,
    Iterable<GenealogyRelative> parents,
  ) async {
    if (!_canAddChild(parents: parents)) return;
    await _openSlot(
      'Cría',
      GenealogyRelationship.sibling,
      anchor: descendant,
      parents: parents,
    );
  }

  Future<void> _addCoupleChild(
    GenealogyFamilyBranch branch, [
    GenealogyRelative? anchor,
  ]) async {
    final individual =
        anchor == null && !branch.persistent && branch.partner == null
        ? branch.children.singleOrNull
        : null;
    final individualChildId = individual?.relativeAnimalId;
    if (individual != null &&
        individualChildId != null &&
        _editable &&
        _isRegisteredChild(individual) &&
        !individual.readOnly &&
        !branch.previousPartner &&
        !branch.pending) {
      await _openPersistentSlot(
        'Cría',
        GenealogyRelationship.child,
        branch.id ?? individual.id,
        individualChildId: individualChildId,
      );
      return;
    }
    if (!_canAddCoupleChild(branch, anchor)) {
      if (!_editable) return;
      _showMessage(
        branch.previousPartner
            ? 'El servidor cerró esta rama al retirar la pareja. Las crías siguen vinculadas.'
            : branch.pending
            ? 'Confirma la pareja para poder agregar crías a esta rama.'
            : 'Esta cría se guardó como vínculo individual. El servidor necesita asociarla a una rama para agregar más crías aquí.',
      );
      return;
    }
    await _openCoupleChild(branch, anchor);
  }

  Future<PersistentGenealogyBranch> _associateChild(String childId) async {
    final repository = widget.repository;
    final key = _associationIntents.putIfAbsent(childId, const Uuid().v4);
    try {
      await repository.requestFamilyChild(
        _animal.id,
        GenealogyMemberInput.registered(childId),
        key,
        associateConfirmed: true,
      );
    } on GenealogyWriteFailure {
      _associationIntents.remove(childId);
      rethrow;
    }
    final branches = await repository.familyBranches(_animal.id);
    final branch = branches
        .where(
          (branch) =>
              branch.root.relativeAnimalId == _animal.id &&
              branch.children.any((child) => child.relativeAnimalId == childId),
        )
        .singleOrNull;
    if (branch == null) throw GenealogyWriteFailure.conflict;
    _associationIntents.remove(childId);
    return branch;
  }

  Future<void> _openCoupleChild(
    GenealogyFamilyBranch branch,
    GenealogyRelative? anchor,
  ) => _openSlot(
    'Cría',
    GenealogyRelationship.child,
    anchor: anchor,
    familyPartner: branch.partner?.pending == true ? null : branch.partner,
    familyBranchId: branch.id,
  );

  void _showBranch(_Branch branch, [GenealogyRelative? relative]) {
    setState(() {
      if (relative != null) {
        final anchorIndex = _expandedAncestors.indexOf(relative.anchorId ?? '');
        _expandedAncestors.removeRange(
          anchorIndex + 1,
          _expandedAncestors.length,
        );
        _expandedAncestors.add(relative.id);
      }
      _newDraftId = null;
      if (branch == _Branch.sibling) {
        final id = const Uuid().v4();
        _siblingDrafts.putIfAbsent(relative?.id, () => <String>{}).add(id);
        _newDraftId = id;
      } else if (branch == _Branch.child || branch == _Branch.partner) {
        final id = const Uuid().v4();
        _familyDrafts.putIfAbsent(
          relative?.id,
          () => {},
        )[id] = branch == _Branch.child
            ? GenealogyRelationship.child
            : GenealogyRelationship.partner;
        _newDraftId = id;
      } else {
        _parentDrafts.add(relative?.id);
      }
      _newSlotAnchor = relative?.id;
      _newSlotBranch = branch;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_newFamilySlot.currentContext case final slot?) {
        _treeTransform.value = Matrix4.identity();
        Scrollable.ensureVisible(
          slot,
          alignmentPolicy: branch == _Branch.sibling
              ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
              : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  Iterable<PersistentGenealogyBranch> get _branchesAsChild =>
      _savedBranches.where(
        (branch) =>
            !branch.partnershipEnded &&
            branch.root.relativeAnimalId != null &&
            branch.children.any(
              (child) =>
                  child.relativeAnimalId == _animal.id &&
                  child.parentIds?.contains(branch.root.relativeAnimalId) !=
                      false,
            ),
      );

  bool _hasOnlyBranchRoot(
    GenealogyRelative child,
    PersistentGenealogyBranch branch,
  ) {
    final parents = child.parentIds;
    return parents != null &&
        parents.length == 1 &&
        parents.single == genealogyMemberId(branch.root);
  }

  Future<({String animalId, String id})?> _saveManualBranchPartner(
    PersistentGenealogyBranch branch,
    ManualGenealogyRelative details,
    String childAnimalId,
    String key,
  ) async {
    try {
      final updated = await widget.repository.addBranchMember(
        _animal.id,
        branch.id,
        GenealogyMemberInput.manual(details),
        key,
        partner: true,
        childAnimalId: childAnimalId,
      );
      final partner = updated.partner;
      if (partner == null && updated.pendingPartner != null) return null;
      if (partner == null) throw GenealogyWriteFailure.conflict;
      return (
        animalId: partner.treeAnimalId ?? genealogyMemberId(updated.root),
        id: partner.id,
      );
    } on GenealogyWriteFailure catch (error) {
      if (mounted &&
          (error == GenealogyWriteFailure.conflict ||
              error == GenealogyWriteFailure.parentageApprovalUnverified ||
              error == GenealogyWriteFailure.parentLimit)) {
        _refresh();
      }
      rethrow;
    }
  }

  Future<_RelativeAction?> _chooseSlotAction(
    String title,
    String? anchorId,
    String? branchId,
    GenealogyRelationship relationship, {
    bool emptyParentPair = false,
    Set<_RelativeAction> disabled = const {},
  }) async {
    final drafts = _familyDrafts[anchorId];
    final sibling = relationship == GenealogyRelationship.sibling;
    final canDiscard = sibling
        ? _siblingDrafts[anchorId]?.contains(branchId) == true
        : relationship.isParent
        ? emptyParentPair && _parentDrafts.contains(anchorId)
        : drafts?[branchId] == relationship;
    final action = await _choose(
      {
        _RelativeAction.manual: _RelativeAction.manual.label,
        _RelativeAction.search: _RelativeAction.search.label,
        if (canDiscard) _RelativeAction.unlink: _RelativeAction.unlink.label,
      },
      title: title,
      disabled: disabled,
      destructive: _RelativeAction.unlink,
    );
    if (action != _RelativeAction.unlink) return action;
    if (!mounted || !_editable) return null;
    if (sibling && canDiscard) {
      setState(() => _siblingDrafts[anchorId]?.remove(branchId));
    } else if (relationship.isParent && canDiscard) {
      setState(() => _parentDrafts.remove(anchorId));
    } else if (drafts?[branchId] == relationship) {
      setState(() {
        drafts?.remove(branchId);
        if (_newDraftId == branchId) _newDraftId = null;
      });
    }
    return null;
  }

  Future<GenealogyParentage>? _parentage;

  Future<GenealogyParentage> _buildParentage() async {
    final root = _animal.id;
    final graph = GenealogyParentage();
    final connected = await _relatedFamilies;
    graph.addFamily(root, (
      relatives: _lastRelatives,
      branches: _savedBranches,
    ));
    for (final family in connected.entries) {
      graph.addFamily(family.key, family.value);
    }
    return graph;
  }

  Future<String?> _validateParentage(
    String candidate,
    GenealogyRelationship role, {
    String? childId,
    GenealogyRelative? other,
    Iterable<GenealogyRelative> children = const [],
  }) async {
    final root = _animal.id;
    final graph = await (_parentage ??= _buildParentage());
    if (role.isParent) {
      if (candidate == other?.relativeAnimalId) {
        return GenealogyParentage.duplicate;
      }
      return graph.validate(childId ?? root, [candidate], role: role);
    }
    if (role == GenealogyRelationship.child) {
      return graph.validate(candidate, [
        root,
        if (other != null) genealogyMemberId(other),
      ], role: role);
    }
    if (role == GenealogyRelationship.partner) {
      for (final child in children) {
        final error = graph.validate(genealogyMemberId(child), [
          root,
          candidate,
        ]);
        if (error != null) return error;
      }
    }
    return null;
  }

  Future<void> _openSlot(
    String label,
    GenealogyRelationship relationship, {
    GenealogyRelative? anchor,
    GenealogyRelative? familyPartner,
    String? familyBranchId,
    List<GenealogyRelative?> branchChildren = const [],
    Map<String, GenealogyRelative> manualMothers = const {},
    Iterable<GenealogyRelative> parents = const [],
    String? siblingDraftId,
    bool emptyParentPair = false,
    GenealogyRelative? coParent,
  }) async {
    if (!_editable || anchor != null && !_ownsManualRelative(anchor)) return;
    final firstParent = anchor == null && emptyParentPair;
    final familyAsChild = anchor == null && relationship.isParent
        ? _branchesAsChild
              .where(
                (branch) =>
                    branch.partner == null &&
                    branch.children.any(
                      (child) =>
                          child.relativeAnimalId == _animal.id &&
                          _hasOnlyBranchRoot(child, branch),
                    ),
              )
              .singleOrNull
        : null;
    if (familyAsChild?.pendingPartner case final pending?) {
      if (!pending.readOnly) await _openBranchRequest(pending);
      return;
    }
    final independentSibling = siblingDraftId != null;
    if (relationship == GenealogyRelationship.sibling &&
        !independentSibling &&
        !_canAddChild(parents: parents)) {
      return;
    }
    if (relationship == GenealogyRelationship.child &&
        !_canAddChild(
          rootIsParent: anchor == null,
          parents: [if (familyPartner != null) familyPartner],
        )) {
      return;
    }
    if (anchor == null && familyBranchId != null) {
      var saved = _savedBranches
          .where((branch) => branch.id == familyBranchId)
          .firstOrNull;
      final draft = _familyDrafts[null]?[familyBranchId];
      if (saved == null &&
          relationship == GenealogyRelationship.partner &&
          branchChildren.nonNulls.length > 1) {
        try {
          final branches = await widget.repository.familyBranches(_animal.id);
          saved = branches
              .where((branch) => branch.id == familyBranchId)
              .firstOrNull;
        } catch (_) {
          // The branch may be unavailable or may have changed on the server.
        }
        if (!mounted || !_editable) return;
        if (saved == null ||
            saved.root.relativeAnimalId != _animal.id ||
            saved.partner != null) {
          _showMessage('No se pudo abrir la rama para agregar el progenitor.');
          _refresh();
          return;
        }
      }
      if (saved != null || draft != null && familyPartner == null) {
        await _openPersistentSlot(
          label,
          relationship,
          familyBranchId,
          saved: saved,
          familyPartner: familyPartner,
        );
        return;
      }
    }
    final registeredChildren = relationship == GenealogyRelationship.partner
        ? branchChildren.nonNulls.where(_isRegisteredChild).toList()
        : const <GenealogyRelative>[];
    final hasSavedChildren = branchChildren.any((child) => child != null);
    final manualChildren = branchChildren.nonNulls
        .where(
          (child) =>
              child.isManual &&
              !child.readOnly &&
              !manualMothers.containsKey(child.id),
        )
        .toList();
    final childParents = registeredChildren.isEmpty
        ? const <String, List<GenealogyRelative>>{}
        : await _branchParents;
    if (!mounted || !_editable) return;
    final profiles = await Future.wait(
      registeredChildren.map(_registeredPreview),
    );
    if (!mounted || !_editable) return;
    final editableRegisteredChildren = [
      for (final (index, child) in registeredChildren.indexed)
        if (profiles[index].sameOwner == true &&
            profiles[index].animal?.canWrite != false)
          if (childParents[child.id] case final parents?)
            if (parents.length < 2) child,
    ];
    final canAddDetails =
        relationship != GenealogyRelationship.partner ||
        (!branchChildren.nonNulls.any((child) => child.pending) &&
            profiles.every((profile) => profile.sameOwner == true));
    final canSearch =
        anchor == null ||
        (!independentSibling && relationship != GenealogyRelationship.child);
    final action = await _chooseSlotAction(
      familyPartner == null
          ? '${anchor?.name ?? _name} – $label'
          : '${anchor?.name ?? _name} y ${familyPartner.name} – $label',
      anchor?.id,
      siblingDraftId ?? familyBranchId,
      relationship,
      emptyParentPair: emptyParentPair,
      disabled: {
        if (!canAddDetails) _RelativeAction.manual,
        if (!canSearch) _RelativeAction.search,
      },
    );
    if (action == null || !mounted) return;
    if (registeredChildren.isNotEmpty && action == _RelativeAction.search) {
      final children = registeredChildren
          .where((child) => (childParents[child.id]?.length ?? 0) < 2)
          .toList();
      if (children.isEmpty) {
        _showMessage('Las crías de esta rama ya tienen dos progenitores.');
        return;
      }
      final child = children.singleOrNull;
      if (child == null) {
        _showMessage(
          'No se pudo identificar la rama para agregar el progenitor.',
        );
        return;
      }
      final parents = childParents[child.id] ?? const <GenealogyRelative>[];
      final missingRole = _parentRoles
          .where((role) => _canAddRegisteredParent(parents, role))
          .singleOrNull;
      final confirmedParentSex = parents.singleOrNull?.sex ?? _animal.sex;
      final role =
          missingRole ??
          switch (confirmedParentSex?.trim().toUpperCase()) {
            'MALE' || 'MACHO' => GenealogyRelationship.mother,
            'FEMALE' || 'HEMBRA' => GenealogyRelationship.father,
            _ => GenealogyRelationship.parent,
          };
      await _addRegisteredParent(child, role);
      return;
    }
    final fillingPartner =
        action == _RelativeAction.manual &&
        relationship == GenealogyRelationship.partner &&
        branchChildren.nonNulls.length == 1;
    final manualChild = fillingPartner ? manualChildren.singleOrNull : null;
    final registeredChild = fillingPartner
        ? editableRegisteredChildren.singleOrNull
        : null;
    if (registeredChild != null) {
      final parents = childParents[registeredChild.id]!;
      final role = _parentRoles
          .where((role) => _canAddRegisteredParent(parents, role))
          .singleOrNull;
      if (role != null) {
        await _addRegisteredParent(
          registeredChild,
          role,
          searchById: false,
          title: label,
        );
        return;
      }
    }
    final partnerId = familyPartner == null || familyPartner.pending
        ? null
        : familyPartner.isManual
        ? familyPartner.id
        : familyPartner.relativeAnimalId;
    final drafts = _familyDrafts[anchor?.id];
    final draft = drafts?[familyBranchId];
    final addingChild = relationship == GenealogyRelationship.child;
    bool? partnerOwner;
    if (addingChild && familyPartner?.relativeAnimalId != null) {
      partnerOwner = (await _registeredPreview(familyPartner!)).sameOwner;
      if (!mounted || !_editable) return;
    }
    final registeredPair =
        addingChild &&
        anchor == null &&
        partnerId != null &&
        familyPartner?.relativeAnimalId != null &&
        partnerOwner != null;
    final requestChild = registeredPair && partnerOwner == false;
    final searchUnavailable =
        anchor != null ||
        hasSavedChildren ||
        (addingChild &&
            ((familyBranchId != null &&
                    (partnerId == null || familyPartner?.isManual == true)) ||
                (familyPartner?.relativeAnimalId != null &&
                    partnerOwner == null)));
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => GenealogyRelativeForm(
          animal: _animal,
          repository: widget.repository,
          relationship: manualChild != null
              ? GenealogyRelationship.mother
              : relationship,
          title: familyPartner == null
              ? label
              : '$label con ${familyPartner.name}',
          anchorId: manualChild?.id ?? anchor?.id,
          relationshipAnchor: anchor,
          validationRelationship: relationship,
          coParent: familyAsChild?.root ?? coParent ?? familyPartner,
          children: branchChildren.nonNulls,
          parents: parents,
          familyPartnerId: partnerId,
          onCreated: siblingDraftId != null
              ? (_) => _siblingDrafts[anchor?.id]?.remove(siblingDraftId)
              : draft == null
              ? null
              : (id) {
                  _replaceDraftOrder(anchor?.id, familyBranchId!, id);
                  drafts!.remove(familyBranchId);
                  if (draft == GenealogyRelationship.child &&
                      relationship == GenealogyRelationship.partner) {
                    drafts[id] = GenealogyRelationship.child;
                  }
                },
          linkUnavailable:
              action == _RelativeAction.search && searchUnavailable,
          searchById: action == _RelativeAction.search,
          canUploadPhoto: !requestChild,
          submitLabel:
              action == _RelativeAction.search &&
                  (firstParent || familyAsChild != null)
              ? 'Enviar solicitud'
              : null,
          validateCandidate: (candidate) {
            if (familyAsChild != null &&
                familyAsChild.children.any(
                  (child) => child.relativeAnimalId == candidate.id,
                )) {
              return 'Selecciona un animal que no sea una cría de esta rama.';
            }
            return _validateParentage(
              candidate.id,
              relationship,
              childId: anchor == null ? null : genealogyMemberId(anchor),
              other: familyAsChild?.root ?? coParent ?? familyPartner,
              children: branchChildren.nonNulls,
            );
          },
          saveRegistered: firstParent && familyAsChild == null
              ? (candidate, key) => widget.repository.requestFirstParent(
                  _animal.id,
                  candidate.id,
                  key,
                )
              : familyAsChild != null
              ? (candidate, key) => widget.repository.requestBranchPartner(
                  _animal.id,
                  familyAsChild.id,
                  candidate.id,
                  key,
                  childAnimalId: _animal.id,
                )
              : registeredPair
              ? (candidate, key) async {
                  if (requestChild || !candidate.sameOwner) {
                    await widget.repository.requestFamilyChild(
                      _animal.id,
                      GenealogyMemberInput.registered(candidate.id),
                      key,
                      partnerAnimalId: partnerId,
                    );
                  } else {
                    await widget.repository.link(
                      _animal.id,
                      candidate,
                      GenealogyRelationship.child,
                      key,
                      familyPartnerId: partnerId,
                    );
                  }
                }
              : null,
          saveManual: familyAsChild != null
              ? (details, key) => _saveManualBranchPartner(
                  familyAsChild,
                  details,
                  _animal.id,
                  key,
                )
              : requestChild
              ? (details, key) async {
                  await widget.repository.requestFamilyChild(
                    _animal.id,
                    GenealogyMemberInput.manual(details),
                    key,
                    partnerAnimalId: partnerId,
                  );
                  return null;
                }
              : null,
        ),
      ),
    );
    if (!mounted) return;
    if (changed != false) _refresh();
  }

  Future<void> _openPersistentSlot(
    String label,
    GenealogyRelationship relationship,
    String slotId, {
    PersistentGenealogyBranch? saved,
    GenealogyRelative? familyPartner,
    String? individualChildId,
  }) async {
    if (saved?.partnershipEnded == true && saved?.partner != null) {
      _showMessage(
        'Esta rama conserva los progenitores de las crías. El servidor aún no permite reemplazar la pareja aquí.',
      );
      return;
    }
    final partner = relationship == GenealogyRelationship.partner;
    if (saved?.pendingPartner != null &&
        (partner || !saved!.allowsChildWrites)) {
      return;
    }
    final action = await _chooseSlotAction(
      familyPartner == null
          ? '$_name – $label'
          : '$_name y ${familyPartner.name} – $label',
      null,
      slotId,
      relationship,
    );
    if (!mounted || !_editable || action == null) return;
    final branchChildren =
        partner &&
            saved != null &&
            saved.partner == null &&
            saved.root.relativeAnimalId == _animal.id
        ? saved.children
        : const <GenealogyRelative>[];
    final searchById = action == _RelativeAction.search;
    final onlyChild = searchById
        ? branchChildren.singleOrNull
        : branchChildren
                  .where(
                    (child) =>
                        _isRegisteredChild(child) &&
                        _hasOnlyBranchRoot(child, saved!),
                  )
                  .firstOrNull ??
              branchChildren.singleOrNull;
    final completionChild =
        onlyChild != null &&
            !onlyChild.pending &&
            (onlyChild.isManual
                ? searchById && _hasOnlyBranchRoot(onlyChild, saved!)
                : _isRegisteredChild(onlyChild) &&
                      (_hasOnlyBranchRoot(onlyChild, saved!) ||
                          searchById && onlyChild.parentIds == null))
        ? onlyChild
        : null;
    final repository = widget.repository;
    final rootId = _animal.id;
    final branchRootId = saved?.root.relativeAnimalId ?? rootId;
    final partnerOwner = familyPartner?.relativeAnimalId != null
        ? (await _registeredPreview(familyPartner!)).sameOwner
        : true;
    if (!mounted || !_editable) return;
    if (!partner && partnerOwner == null) {
      _showMessage(
        'No se pudo verificar quién es el tutor de ${familyPartner!.name}.',
      );
      return;
    }
    final replacementKey = saved == null ? null : _replacementKey(saved.id);
    final requestChild = !partner && partnerOwner == false;
    final existingChildIds = {
      if (!partner &&
          saved?.root.relativeAnimalId == rootId &&
          saved?.partner != null)
        for (final child in saved!.children)
          if (_isRegisteredChild(child) &&
              child.parentIds?.singleOrNull == rootId &&
              !saved.pendingChildren.any(
                (pending) => pending.relativeAnimalId == child.relativeAnimalId,
              ))
            child.relativeAnimalId!,
    };
    final replacement =
        partner &&
        saved != null &&
        (_replacingPartners.contains(saved.id) ||
            replacementKey != null &&
                _preferences?.getBool(replacementKey) == true);
    final showChildDraft =
        partner && _familyDrafts[null]?[slotId] == GenealogyRelationship.child;
    var branch = saved;
    var created = false;
    var directPartnerSaved = false;
    Future<PersistentGenealogyBranch> ensureBranch() async {
      if (branch case final existing?) return existing;
      final newBranch = individualChildId == null
          ? await repository.createBranch(rootId, slotId)
          : await _associateChild(individualChildId);
      branch = newBranch;
      created = true;
      _replaceDraftOrder(null, slotId, newBranch.id);
      _familyDrafts[null]?.remove(slotId);
      if (!mounted || !_editable) throw GenealogyWriteFailure.forbidden;
      return newBranch;
    }

    Future<PersistentGenealogyBranch> saveMember(
      GenealogyMemberInput member,
      String key,
    ) async {
      if (branch == null && !partner && individualChildId == null) {
        return repository.createBranch(rootId, key, child: member);
      }
      final family = await ensureBranch();
      final updated = await repository.addBranchMember(
        branchRootId,
        family.id,
        member,
        key,
        partner: partner,
      );
      directPartnerSaved = partner;
      return updated;
    }

    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => GenealogyRelativeForm(
          animal: _animal,
          repository: repository,
          relationship: relationship,
          title: familyPartner == null
              ? label
              : '$label con ${familyPartner.name}',
          searchById: searchById,
          coParent: saved?.partner ?? familyPartner,
          // A partner request establishes parentage only for the child
          // explicitly included in the request.
          children: searchById && partner
              ? [if (completionChild != null) completionChild]
              : saved?.children ?? const [],
          canUploadPhoto: !requestChild,
          validateCandidate: (candidate) =>
              branchChildren.any(
                (child) => child.relativeAnimalId == candidate.id,
              )
              ? 'Selecciona un animal que no sea una cría de esta rama.'
              : _validateParentage(
                  candidate.id,
                  relationship,
                  other: saved?.partner ?? familyPartner,
                  children: [if (completionChild != null) completionChild],
                ),
          submitLabel: searchById && completionChild != null
              ? 'Enviar solicitud'
              : null,
          saveRegistered: (candidate, key) async {
            final member = GenealogyMemberInput.registered(candidate.id);
            if (candidate.id == individualChildId) {
              await ensureBranch();
            } else if (existingChildIds.contains(candidate.id) &&
                (requestChild || !candidate.sameOwner)) {
              await repository.requestFamilyChild(
                rootId,
                member,
                key,
                branchId: saved!.id,
                linkExistingChild: true,
              );
            } else if (partner &&
                (!candidate.sameOwner || branchChildren.isNotEmpty)) {
              final family = await ensureBranch();
              await repository.requestBranchPartner(
                rootId,
                family.id,
                candidate.id,
                key,
                childAnimalId: completionChild?.relativeAnimalId,
                manualChildId: completionChild?.isManual == true
                    ? completionChild!.id
                    : null,
              );
            } else if (!partner && (requestChild || !candidate.sameOwner)) {
              final family = await ensureBranch();
              await repository.requestFamilyChild(
                rootId,
                member,
                key,
                branchId: family.id,
              );
            } else {
              await saveMember(member, key);
            }
          },
          saveManual: (details, key) async {
            if (completionChild?.relativeAnimalId case final childId?) {
              return _saveManualBranchPartner(saved!, details, childId, key);
            }
            final member = GenealogyMemberInput.manual(details);
            if (requestChild) {
              await repository.requestFamilyChild(
                rootId,
                member,
                key,
                branchId: branch!.id,
              );
              return null;
            }
            if (individualChildId != null) await ensureBranch();
            final previous =
                branch?.children.map(genealogyMemberId).toSet() ??
                const <String>{};
            final updated = await saveMember(member, key);
            if (partner &&
                updated.partner == null &&
                updated.pendingPartner != null) {
              return null;
            }
            final relative = partner
                ? updated.partner!
                : updated.children.singleWhere(
                    (child) => !previous.contains(genealogyMemberId(child)),
                  );
            return (
              animalId: relative.treeAnimalId ?? branchRootId,
              id: relative.id,
            );
          },
          onCreated: (_) => _familyDrafts[null]?.remove(slotId),
        ),
      ),
    );
    if (!mounted) return;
    if (changed == true) {
      final drafts = _familyDrafts[null];
      drafts?.remove(slotId);
      if (showChildDraft && branch != null) {
        drafts?[branch!.id] = GenealogyRelationship.child;
      }
      if (replacement && branch != null && directPartnerSaved) {
        await _setReplacement(branch!.id, false);
      }
    }
    if (mounted && (changed != false || created)) _refresh();
  }

  Future<void> _addRegisteredParent(
    GenealogyRelative child,
    GenealogyRelationship role, {
    bool searchById = true,
    String? title,
  }) async {
    if (!_editable || !_isRegisteredChild(child)) return;
    final preview = await _registeredPreview(child);
    if (!mounted || !_editable) return;
    final ownsChild = preview.sameOwner;
    if (ownsChild == null) {
      _showMessage('No se pudo verificar quién es el tutor de ${child.name}.');
      return;
    }
    if (!searchById && !ownsChild) {
      _showMessage(
        'Solo el tutor de ${child.name} puede agregar estos detalles.',
      );
      return;
    }
    if (ownsChild && preview.animal?.canWrite == false) {
      _showMessage(
        'La genealogía de ${child.name} no está disponible para editar.',
      );
      return;
    }
    final childId = child.relativeAnimalId!;
    GenealogyRelative? coParent;
    if (ownsChild) {
      final parents = (await _readChildParents(
        child,
        widget.repository.beginTreeRead(),
      ))?.value;
      if (!mounted || !_editable) return;
      if (parents == null) {
        _showMessage('No se pudo consultar la genealogía de ${child.name}.');
        return;
      }
      if (parents.length >= 2) {
        _showMessage('${child.name} ya tiene dos progenitores.');
        return;
      }
      coParent = parents.singleOrNull;
      if (!_canAddRegisteredParent(parents, role)) {
        final parent = role == GenealogyRelationship.father
            ? 'un padre registrado'
            : 'una madre registrada';
        _showMessage('${child.name} ya tiene $parent o pendiente.');
        return;
      }
    }
    final searchAnimal = ownsChild
        ? _ownedRelativeModel(child, preview)
        : _animal;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => GenealogyRelativeForm(
          animal: searchAnimal,
          primaryAnimalSpecies: _animal.species,
          repository: widget.repository,
          relationship: role,
          relationshipAnchor: _detailsWithPreview(child, preview),
          coParent: coParent,
          enforceParentRole: true,
          title: title ?? '${_parentLabel(role)} de ${child.name}',
          searchById: searchById,
          validateCandidate: (parent) => _validateParentage(
            parent.id,
            role,
            childId: childId,
            other: coParent,
          ),
          verifyBeforeSave: ownsChild
              ? null
              : (parent) => _validateInverseParent(parent, role),
          saveRegistered: (parent, key) async {
            if (ownsChild) {
              await widget.repository.link(childId, parent, role, key);
            } else {
              await widget.repository.link(
                parent.id,
                GenealogyCandidate(
                  id: childId,
                  name: child.name,
                  code: child.code ?? '',
                  sameOwner: false,
                ),
                GenealogyRelationship.child,
                key,
              );
              (_inverseParents[childId] ??= {})[role] = parent;
            }
          },
        ),
      ),
    );
    if (!mounted || changed == false) return;
    _refresh();
    if (!ownsChild && changed == true) {
      _showMessage('Solicitud enviada al tutor de ${child.name}.');
    }
  }

  AnimalModel _ownedRelativeModel(
    GenealogyRelative relative,
    _RegisteredPreview preview,
  ) =>
      preview.animal ??
      AnimalModel(
        id: relative.relativeAnimalId!,
        name: relative.name,
        code: relative.code ?? '',
        family: _animal.family,
        species: _animal.species,
        ownerId: _animal.ownerId,
      );

  Future<String?> _validateInverseParent(
    GenealogyCandidate parent,
    GenealogyRelationship role,
  ) async {
    final isFather = role == GenealogyRelationship.father;
    final relative = switch (role) {
      GenealogyRelationship.father => 'el padre',
      GenealogyRelationship.mother => 'la madre',
      _ => 'el progenitor',
    };
    if (!parent.sameOwner) {
      return 'La cría y $relative pertenecen a otros tutores. Comparte este caso con el equipo del backend.';
    }
    final unavailable = 'No se pudo verificar la ficha de ${parent.name}.';
    if (!di.sl.isRegistered<GetAnimalByIdUseCase>()) return unavailable;
    try {
      final result = await di.sl<GetAnimalByIdUseCase>()(parent.id);
      return result.fold<String?>((_) => unavailable, (animal) {
        if (animal.id != parent.id || animal.ownerId != _animal.ownerId) {
          return unavailable;
        }
        if (!animal.canWrite) {
          return 'La genealogía de ${parent.name} no está disponible para editar.';
        }
        final sex = animal.sex.trim().toUpperCase();
        if (role == GenealogyRelationship.parent) {
          return switch (sex) {
            'MALE' || 'MACHO' || 'FEMALE' || 'HEMBRA' => null,
            _ => 'Elige un progenitor con el sexo registrado.',
          };
        }
        return switch ((isFather, sex)) {
          (true, 'MALE' || 'MACHO') || (false, 'FEMALE' || 'HEMBRA') => null,
          (true, _) => GenealogyParentage.fatherSex,
          (false, _) => GenealogyParentage.motherSex,
        };
      });
    } catch (_) {
      return unavailable;
    }
  }

  Future<void> _openRelative(
    String label,
    GenealogyRelative relative, {
    GenealogyRelative? registeredChild,
  }) async {
    if (relative.pending && relative.familyBranchId != null) {
      await _openBranchRequest(relative);
      return;
    }
    final action = await _choose(
      {
        if (relative.pending)
          _RelativeAction.cancel: _RelativeAction.cancel.label
        else ...{
          _RelativeAction.details: _RelativeAction.details.label,
          _RelativeAction.unlink: _RelativeAction.unlink.label,
        },
      },
      title: '$_name – $label',
      disabled: {
        if (!_editable || relative.readOnly) _RelativeAction.unlink,
        if (!_editable || relative.readOnly) _RelativeAction.cancel,
      },
      destructive: relative.pending
          ? _RelativeAction.cancel
          : _RelativeAction.unlink,
    );
    if (!mounted || action == null) return;
    if (action == _RelativeAction.cancel) {
      await _cancel(relative);
      return;
    }
    if (action == _RelativeAction.unlink) {
      await _unlink(relative, animalId: registeredChild?.relativeAnimalId);
      return;
    }
    if (relative.isManual && !_animal.isHistorical) {
      await _showManualDetails(
        relative,
        connectedAnimalId: registeredChild?.relativeAnimalId,
      );
      return;
    }
    await _showDetails(relative);
  }

  Future<void> _openBranchRequest(GenealogyRelative relative) async {
    if (!_editable) return;
    final requestId = relative.id;
    setState(() => _busy = true);
    try {
      final request = await widget.repository.request(requestId);
      if (!mounted) return;
      final processId = request.parentProcessId ?? request.parentProcess?.id;
      final action = await _choose(
        {
          if (request.canDecide) 'accept': 'Aceptar',
          if (request.canDecide) 'reject': 'Rechazar',
          if (!request.incoming && request.status == 'PENDING')
            'cancel': 'Cancelar solicitud',
          'close': 'Cerrar',
        },
        title: relative.name,
        destructive: 'cancel',
      );
      if (!mounted || action == null || action == 'close') return;
      if (action == 'cancel') {
        await widget.repository.cancel(processId ?? requestId);
      } else {
        final updated = await widget.repository.decide(
          requestId,
          accept: action == 'accept',
        );
        if (processId != null) await widget.repository.request(processId);
        if (mounted &&
            updated.approvals?.viewerDecision == 'ACCEPT' &&
            updated.status == 'PENDING') {
          _showMessage('Registraste tu aprobación.');
        }
        if (updated.status == 'ACCEPTED') {
          await Future.wait(
            (updated.familyPartner?.childRequestIds ?? const <String>[]).map(
              widget.repository.request,
            ),
          );
        }
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          genealogySpeciesError(error) ??
              'No se pudo consultar o actualizar la solicitud.',
        );
      }
    } finally {
      if (mounted) {
        _busy = false;
        _refresh();
      }
    }
  }

  Future<void> _unlink(GenealogyRelative relative, {String? animalId}) async {
    if (!_editable || relative.readOnly || _busy) return;
    final manual = relative.isManual;
    final branchId = relative.familyBranchId;
    final role = relative.relationship.isParent
        ? GenealogyRelationship.parent
        : relative.relationship;
    final memberId = manual ? relative.id : relative.relativeAnimalId;
    final removal =
        branchId != null &&
            memberId != null &&
            role != GenealogyRelationship.sibling
        ? (branchId, memberId, role)
        : null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => ConfirmDialog(
        title:
            '¿Está seguro de que desea eliminar a ${relative.name} '
            'del árbol genealógico?',
        description:
            'Esta acción también eliminará todos los lazos '
            'genealógicos que dependan de este vínculo.',
        confirmLabel: 'Eliminar',
        headerSpacing: 38,
        closeOnConfirm: false,
        onConfirm: () => Navigator.pop(dialogContext, true),
      ),
    );
    if (!mounted || confirmed != true || !_editable || _busy) return;
    setState(() => _busy = true);
    try {
      if (removal != null) {
        final (branchId, memberId, role) = removal;
        await widget.repository.removeBranchMember(
          _animal.id,
          branchId,
          memberId,
          role,
          _removalIntents.putIfAbsent(removal, const Uuid().v4),
        );
        _removalIntents.remove(removal);
        if (role == GenealogyRelationship.partner) {
          _familyDrafts[null]?.remove(branchId);
          if (manual && mounted) await _setReplacement(branchId, true);
        }
      } else if (manual) {
        await widget.repository.deleteManualRelative(
          relative.treeAnimalId ?? animalId ?? _animal.id,
          relative.id,
        );
        if (relative.relationship == GenealogyRelationship.partner) {
          if (relative.familyBranchId case final branchId?) {
            if (mounted) await _setReplacement(branchId, true);
          }
        }
      } else {
        final id = relative.relativeAnimalId;
        if (id == null) throw GenealogyWriteFailure.missing;
        await widget.repository.unlink(
          animalId ?? _animal.id,
          id,
          relative.relationship,
        );
        if (relative.relationship == GenealogyRelationship.partner) {
          _familyDrafts[null]?.remove(relative.familyBranchId);
        }
      }
      if (role.isParent && animalId == null && memberId != null && mounted) {
        await _saveParentSlots(memberId);
      }
    } catch (error) {
      if (error is GenealogyWriteFailure) _removalIntents.remove(removal);
      if (mounted) {
        _showMessage(
          error == GenealogyWriteFailure.conflict
              ? 'No se pudo eliminar el vínculo en el estado actual de la rama.'
              : 'No se pudo eliminar el vínculo. Intenta de nuevo.',
        );
      }
    } finally {
      if (mounted) {
        _busy = false;
        _refresh();
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showManualDetails(
    GenealogyRelative relative, {
    String? connectedAnimalId,
  }) async {
    Timer? photoTimer;
    var closed = false;
    var editable = false;
    var loadVersion = 0;
    var editVersion = 0;
    StateSetter? updateRoute;
    late Future<GenealogyRelative> details;
    final origin = relative.treeAnimalId;
    final detailSource =
        connectedAnimalId ??
        (origin != _animal.id && _connectedPhotoPaths.containsKey(origin)
            ? origin
            : null);
    final detailPath = _connectedPhotoPaths[detailSource] ?? const <String>[];

    Future<ManualGenealogyDetails> readDetails() =>
        widget.repository.manualDetails(
          _animal.id,
          relative.id,
          familyBranchId: relative.familyBranchId,
          connectedAnimalId: detailSource,
          via: detailPath,
        );

    Future<GenealogyRelative> load() async {
      final version = ++loadVersion;
      photoTimer?.cancel();
      try {
        final result = await readDetails();
        if (result.photoValidity case final validity?
            when !closed && version == loadVersion) {
          photoTimer = Timer(validity, () {
            updateRoute?.call(() {
              details = load();
            });
          });
        }
        return result.relative;
      } on ApiException catch (error) {
        if (!closed && mounted && _manualDetailsUnavailable(error)) _refresh();
        rethrow;
      }
    }

    details = load();
    try {
      final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => StatefulBuilder(
            builder: (context, setState) {
              updateRoute = (callback) {
                if (context.mounted) setState(callback);
              };
              return FutureBuilder<GenealogyRelative>(
                key: ValueKey(editVersion),
                future: details,
                builder: (context, snapshot) {
                  final item = snapshot.data;
                  if (snapshot.hasError) {
                    return GenealogyPageLayout(
                      title: relative.name,
                      useBackButton: true,
                      child: Center(
                        child: Text(
                          _manualDetailsUnavailable(snapshot.error)
                              ? 'La ficha ya no está disponible.'
                              : 'No se pudo cargar la ficha.',
                        ),
                      ),
                    );
                  }
                  if (item == null) {
                    return GenealogyPageLayout(
                      title: relative.name,
                      useBackButton: true,
                      child: const Center(child: CircularProgressIndicator()),
                    );
                  }
                  editable =
                      _editable &&
                      !relative.readOnly &&
                      !item.readOnly &&
                      connectedAnimalId == null &&
                      item.treeAnimalId == _animal.id;
                  if (editable) {
                    final anchorId = item.anchorId ?? relative.anchorId;
                    final memberId = genealogyMemberId(relative);
                    final parents = <GenealogyRelative>[];
                    final children = <GenealogyRelative>[];
                    for (final branch in _savedBranches) {
                      for (final child in branch.children) {
                        for (final parent in [
                          branch.root,
                          branch.partner,
                        ].nonNulls) {
                          final parentId = genealogyMemberId(parent);
                          if (child.parentIds?.contains(parentId) == false) {
                            continue;
                          }
                          if (parentId == memberId) children.add(child);
                          if (genealogyMemberId(child) == memberId) {
                            parents.add(parent);
                          }
                        }
                      }
                    }
                    return GenealogyRelativeForm(
                      animal: _animal,
                      repository: widget.repository,
                      relationship: item.relationship,
                      title: item.name,
                      parents: parents,
                      children: children,
                      anchorId: anchorId,
                      relationshipAnchor: anchorId == null
                          ? null
                          : [..._lastRelatives, ...parents, ...children]
                                .where(
                                  (child) =>
                                      child.id == anchorId ||
                                      genealogyMemberId(child) == anchorId,
                                )
                                .firstOrNull,
                      searchById: false,
                      editing: item,
                      currentPhoto: _picture(item, 120, connected: true),
                      onReloadEditing: (message) {
                        if (!context.mounted) return;
                        _showMessage(message);
                        _refresh();
                        setState(() {
                          editVersion++;
                          details = load();
                        });
                      },
                    );
                  }
                  return GenealogyRegisteredDetail(
                    animal: item,
                    photo: _picture(
                      item,
                      GenealogyRegisteredDetail.photoSize,
                      connected: true,
                    ),
                    approximateAge: _approximateAge(item),
                  );
                },
              );
            },
          ),
        ),
      );
      if (mounted && editable && changed != false) _refresh();
      if (mounted && changed == true) {
        closed = true;
        photoTimer?.cancel();
        try {
          await readDetails();
        } catch (_) {
          // The tree already reloads after a successful save.
        }
      }
    } finally {
      closed = true;
      photoTimer?.cancel();
    }
  }

  bool _manualDetailsUnavailable(Object? error) =>
      error is ApiException &&
      (error.statusCode == 403 || error.statusCode == 404);

  Future<void> _showDetails(
    GenealogyRelative relative, {
    bool connected = false,
  }) {
    Future<GenealogyRelative>? load;
    Future<GenealogyRelative> readDetails() =>
        connected && !relative.isManual && !_animal.isHistorical
        ? _connectedRegisteredDetails(relative)
        : !relative.isManual && !_animal.isHistorical && !connected
        ? _registeredDetails(relative)
        : Future.value(relative);
    return Navigator.push<void>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => FutureBuilder<GenealogyRelative>(
          future: load ??= readDetails(),
          builder: (context, snapshot) {
            if (connected &&
                !relative.isManual &&
                !_animal.isHistorical &&
                (snapshot.hasError || !snapshot.hasData)) {
              return GenealogyPageLayout(
                title: 'Ficha del familiar',
                useBackButton: true,
                child: snapshot.hasError
                    ? Text(
                        _manualDetailsUnavailable(snapshot.error)
                            ? 'No tienes acceso a la ficha de este familiar.'
                            : 'No se pudo cargar la ficha. Intenta nuevamente.',
                      )
                    : const Center(child: CircularProgressIndicator()),
              );
            }
            final item = snapshot.data ?? relative;
            return GenealogyRegisteredDetail(
              animal: item,
              photo: _picture(
                item,
                GenealogyRegisteredDetail.photoSize,
                connected: connected,
              ),
              approximateAge: _approximateAge(item),
              loading: snapshot.connectionState == ConnectionState.waiting,
              hasError: snapshot.hasError,
            );
          },
        ),
      ),
    );
  }

  Future<T> _signedPicture<T>(
    Map<String, ({DateTime expiresAt, Future<T> value})> cache,
    String key,
    Future<T> Function() load,
  ) {
    final now = DateTime.now();
    final saved = cache[key];
    if (saved != null && now.isBefore(saved.expiresAt)) return saved.value;
    final value = load();
    cache[key] = (
      expiresAt: now.add(const Duration(seconds: 300)),
      value: value,
    );
    return value;
  }

  String _previewKey(GenealogyRelative relative, bool connected) => connected
      ? 'connected/${relative.relativeAnimalId ?? relative.id}'
      : relative.id;

  Future<_RegisteredPreview> _registeredPreview(
    GenealogyRelative relative, {
    bool connected = false,
  }) => _signedPicture(
    _registeredPreviews,
    _previewKey(relative, connected),
    () => _loadTreePreview(relative, connected: connected),
  );

  Future<_RegisteredPreview> _loadTreePreview(
    GenealogyRelative relative, {
    required bool connected,
  }) async {
    final preview = connected
        ? await _registeredPreview(relative)
        : await _loadRegisteredPreview(relative);
    if (!connected ||
        relative.pending ||
        (preview.imageUrl != null && !_renewedPhotos.contains(relative.id))) {
      return preview;
    }
    try {
      final profile = await _connectedRegisteredDetails(relative);
      return (
        resolved: true,
        animal: preview.animal,
        imageUrl: profile.profilePictureUrl ?? preview.imageUrl,
        sameOwner: preview.sameOwner,
        sex: profile.sex ?? preview.sex,
        birthDate: profile.birthDate ?? preview.birthDate,
        approximateAgeMinMonths:
            profile.approximateAgeMinMonths ?? preview.approximateAgeMinMonths,
        approximateAgeMaxMonths:
            profile.approximateAgeMaxMonths ?? preview.approximateAgeMaxMonths,
        deathDate: profile.deathDate ?? preview.deathDate,
        isAlive: profile.isAlive ?? preview.isAlive,
        ownerName: profile.tutorName ?? preview.ownerName,
      );
    } catch (_) {
      // A failed profile request must not hide a photo already available in
      // the visible branch or prevent the rest of the tree from rendering.
      return preview;
    }
  }

  Future<_RegisteredPreview> _loadRegisteredPreview(
    GenealogyRelative relative,
  ) async {
    GenealogyCandidate? candidate;
    if (relative.code case final code?) {
      try {
        final match = await widget.repository.findAnimal(_animal.id, code);
        if (match?.id == relative.relativeAnimalId ||
            relative.relativeAnimalId == null) {
          candidate = match;
        }
      } catch (_) {
        // The link can still identify an owned animal if code lookup fails.
      }
    }

    AnimalModel? owned;
    final animalId = relative.relativeAnimalId ?? candidate?.id;
    if (animalId != null &&
        !relative.pending &&
        candidate?.sameOwner != false &&
        di.sl.isRegistered<GetAnimalByIdUseCase>()) {
      try {
        final result = await di.sl<GetAnimalByIdUseCase>()(animalId);
        owned = result.fold(
          (_) => null,
          (entity) =>
              entity.id == animalId &&
                  (_animal.ownerId.isEmpty || entity.ownerId == _animal.ownerId)
              ? AnimalModel.fromEntity(entity)
              : null,
        );
      } catch (_) {
        // The restricted profile endpoint may reject a relative from another owner.
      }
    }

    final deathDate = owned != null
        ? StringFormatters.parseCivilDate(owned.deathDate)
        : candidate?.isAlive != null
        ? candidate?.deathDate
        : candidate?.deathDate ?? relative.deathDate;
    return (
      resolved: candidate != null || owned != null,
      animal: owned,
      sex: [owned?.sex, candidate?.sex, relative.sex]
          .whereType<String>()
          .where((value) => value.trim().isNotEmpty)
          .firstOrNull,
      sameOwner: owned != null ? true : candidate?.sameOwner,
      ownerName: owned?.ownerName ?? candidate?.ownerName,
      approximateAgeMinMonths:
          owned?.approximateAgeMinMonths ?? candidate?.approximateAgeMinMonths,
      approximateAgeMaxMonths:
          owned?.approximateAgeMaxMonths ?? candidate?.approximateAgeMaxMonths,
      birthDate:
          (owned?.unknownBirthDate ?? candidate?.unknownBirthDate) == true
          ? null
          : StringFormatters.parseBirthDate(owned?.birthdate) ??
                candidate?.birthDate ??
                relative.birthDate,
      deathDate: deathDate,
      isAlive:
          (owned?.deactivationReason == 'Fallecimiento del paciente'
              ? false
              : null) ??
          candidate?.isAlive ??
          relative.isAlive ??
          (deathDate != null ||
                  owned?.deactivationReason == 'Fallecimiento del paciente'
              ? false
              : (owned?.isActive == true ? true : null)),
      imageUrl:
          validAnimalImageUrl(owned?.imageUrl) ??
          candidate?.profilePictureUrl ??
          relative.profilePictureUrl,
    );
  }

  Future<GenealogyRelative> _connectedRegisteredDetails(
    GenealogyRelative relative,
  ) async {
    late GenealogyRelative profile;
    try {
      profile = await widget.repository.connectedDetail(
        _animal.id,
        relative.relativeAnimalId ?? relative.id,
        via:
            _connectedPhotoPaths[relative.relativeAnimalId ?? relative.id] ??
            const [],
      );
    } on ApiException catch (error) {
      if (error.statusCode != 404) rethrow;
      // A missing connected genealogy does not imply that the registered
      // animal's independently authorized profile is unavailable as well.
      final preview = await _loadRegisteredPreview(relative);
      if (!preview.resolved) rethrow;
      return _detailsWithPreview(relative, preview, readOnly: true);
    }
    // Connected responses may contain only a summary. Keep the member's known
    // fields and load the same permitted profile used for direct relatives.
    return _registeredDetails(
      GenealogyRelative(
        id: profile.id,
        relativeAnimalId: profile.relativeAnimalId ?? relative.relativeAnimalId,
        name: profile.name,
        relationship: relative.relationship,
        code: profile.code ?? relative.code,
        birthDate: profile.birthDate ?? relative.birthDate,
        deathDate: profile.deathDate ?? relative.deathDate,
        sex: profile.sex ?? relative.sex,
        isAlive: profile.isAlive ?? relative.isAlive,
        tutorName: profile.tutorName ?? relative.tutorName,
        profilePictureUrl:
            profile.profilePictureUrl ?? relative.profilePictureUrl,
        approximateAgeMinMonths:
            profile.approximateAgeMinMonths ?? relative.approximateAgeMinMonths,
        approximateAgeMaxMonths:
            profile.approximateAgeMaxMonths ?? relative.approximateAgeMaxMonths,
        readOnly: true,
      ),
      refresh: true,
    );
  }

  Future<GenealogyRelative> _registeredDetails(
    GenealogyRelative link, {
    bool refresh = false,
  }) async {
    final preview = refresh
        ? await _loadRegisteredPreview(link)
        : await _registeredPreview(link);
    return _detailsWithPreview(link, preview);
  }

  GenealogyRelative _detailsWithPreview(
    GenealogyRelative link,
    _RegisteredPreview preview, {
    bool readOnly = false,
  }) {
    final owned = preview.animal;
    return GenealogyRelative(
      id: link.id,
      relativeAnimalId: owned?.id ?? link.relativeAnimalId,
      name: owned?.name ?? link.name,
      code: owned != null && owned.code.isNotEmpty ? owned.code : link.code,
      relationship: link.relationship,
      readOnly: link.readOnly || readOnly,
      birthDate: preview.birthDate ?? link.birthDate,
      deathDate: preview.deathDate,
      approximateAgeMinMonths:
          preview.approximateAgeMinMonths ?? link.approximateAgeMinMonths,
      approximateAgeMaxMonths:
          preview.approximateAgeMaxMonths ?? link.approximateAgeMaxMonths,
      sex: preview.sex,
      isAlive: preview.isAlive,
      tutorName:
          preview.ownerName ??
          link.tutorName ??
          (preview.sameOwner == true ? _animal.ownerName : null),
      profilePictureUrl: preview.imageUrl,
    );
  }

  String? _approximateAge(GenealogyRelative? relative, [AnimalModel? owned]) {
    final min =
        owned?.approximateAgeMinMonths ??
        (relative == null
            ? _animal.approximateAgeMinMonths
            : relative.approximateAgeMinMonths);
    final max =
        owned?.approximateAgeMaxMonths ??
        (relative == null
            ? _animal.approximateAgeMaxMonths
            : relative.approximateAgeMaxMonths);
    if (min == null && max == null) return null;
    return AnimalModel.approximateAgeLabel(min ?? max!, max ?? min!);
  }

  Future<void> _cancel(GenealogyRelative relative) async {
    if (!_editable || relative.readOnly) return;
    setState(() => _busy = true);
    try {
      await widget.repository.cancel(relative.id);
    } on Exception {
      try {
        await widget.repository.request(relative.id);
      } catch (_) {
        // Refresh the tree even if the request is no longer accessible.
      }
      if (mounted) _showMessage('No se pudo cancelar la solicitud.');
    } finally {
      if (mounted) {
        _busy = false;
        _refresh();
      }
    }
  }

  Future<GenealogyRelative> _manualPreview(
    GenealogyRelative item,
    String? source,
  ) => _signedPicture(
    _manualPreviews,
    '${item.familyBranchId}/${item.id}/$source',
    () async {
      final details = await widget.repository.manualDetails(
        _animal.id,
        item.id,
        familyBranchId: item.familyBranchId,
        connectedAnimalId: source,
        via: _connectedPhotoPaths[source] ?? const [],
      );
      return details.relative;
    },
  );

  Future<String?> _manualSex(GenealogyRelative item, String? origin) async {
    for (final source in {if (origin != _animal.id) origin, null}) {
      try {
        final relative = await _manualPreview(item, source);
        if (relative.sex != null) return relative.sex;
      } catch (_) {
        // A shared branch may grant access directly from the current tree.
      }
    }
    return null;
  }

  Future<String?> _photo(
    GenealogyRelative item,
    String? animalId,
    String? connectedAnimalId,
  ) async {
    if (item.isManual &&
        !_animal.isHistorical &&
        (connectedAnimalId != null ||
            item.readOnly ||
            item.treeAnimalId != null && item.treeAnimalId != _animal.id)) {
      final origin = connectedAnimalId ?? item.treeAnimalId;
      for (final source in {if (origin != _animal.id) origin, null}) {
        try {
          final relative = await _manualPreview(item, source);
          if (relative.profilePictureUrl case final url?) return url;
        } catch (_) {
          // The branch can also grant access directly from the active tree.
        }
      }
      return null;
    }
    try {
      return await widget.repository.photo(
        item.treeAnimalId ?? animalId ?? _animal.id,
        item.id,
        periodId: _periodId,
      );
    } catch (_) {
      return null;
    }
  }

  Widget _picture(
    GenealogyRelative? item,
    double size, {
    String? animalId,
    String? connectedAnimalId,
    bool connected = false,
    bool highlighted = false,
  }) {
    final code = item?.code ?? '';
    final family = animalFamilyFromCode(code);
    final fallback = AnimalFamilyIconBox(
      family: family.isEmpty ? _animal.family : family,
      species: family.isEmpty ? _animal.species : '',
      code: family.isEmpty ? _animal.code : code,
      size: size,
      iconSize: size * .52,
      iconColor: highlighted ? AppColors.primaryFrances : AppColors.greyBordes,
    );
    if (item == null || item.relativeAnimalId == _animal.id) {
      return ColoredBox(
        color: AppColors.bgHielo,
        child: AnimalPicture(
          animal: _animal,
          width: size,
          height: size,
          iconSize: 34,
        ),
      );
    }
    if (!item.isManual && !_animal.isHistorical) {
      return FutureBuilder<_RegisteredPreview>(
        future: _registeredPreview(item, connected: connected),
        builder: (context, snapshot) {
          final preview = snapshot.data;
          final owned = preview?.animal;
          if (owned != null && validAnimalImageUrl(owned.imageUrl) != null) {
            return AnimalPicture(
              animal: owned,
              width: size,
              height: size,
              iconSize: size * .52,
            );
          }
          final url = preview?.imageUrl ?? item.profilePictureUrl;
          return _networkPicture(
            item,
            url,
            size,
            fallback,
            () => _registeredPreviews.remove(_previewKey(item, connected)),
          );
        },
      );
    }
    final sharedManual =
        item.isManual &&
        !_animal.isHistorical &&
        (connected ||
            item.readOnly ||
            item.treeAnimalId != null && item.treeAnimalId != _animal.id);
    if (item.profilePictureUrl == null &&
        !sharedManual &&
        (item.photoRevision == null || connected)) {
      return fallback;
    }
    final photoKey =
        '${connectedAnimalId ?? item.treeAnimalId ?? animalId ?? _animal.id}/${item.familyBranchId}/${item.id}/${item.photoRevision}';
    final renewPhoto = _renewedPhotos.contains(item.id);
    return FutureBuilder<String?>(
      future: item.profilePictureUrl == null || renewPhoto
          ? _signedPicture(
              _photos,
              photoKey,
              () => _photo(item, animalId, connectedAnimalId),
            )
          : null,
      builder: (context, snapshot) => _networkPicture(
        item,
        snapshot.data ?? (renewPhoto ? null : item.profilePictureUrl),
        size,
        fallback,
        () => _photos.remove(photoKey),
      ),
    );
  }

  Widget _networkPicture(
    GenealogyRelative item,
    String? url,
    double size,
    Widget fallback,
    VoidCallback renew,
  ) {
    if (url == null) return fallback;
    return Image.network(
      url,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) {
        if (_renewedPhotos.add(item.id)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _renewedPhotos.contains(item.id)) setState(renew);
          });
        }
        return fallback;
      },
    );
  }

  Offset? _treePinchPosition() {
    final canvas = _treeCanvas.currentContext?.findRenderObject() as RenderBox?;
    if (canvas == null || _treePointers.length != 2) return null;
    final points = _treePointers.values.toList();
    return canvas.globalToLocal((points[0] + points[1]) / 2);
  }

  void _startTreePointer(PointerDownEvent event) {
    _treePointers[event.pointer] = event.position;
    if (_treePointers.length != 2) return;
    final focal = _treePinchPosition();
    if (focal == null) return;
    final points = _treePointers.values.toList();
    _pinchDistance = (points[0] - points[1]).distance;
    _pinchScale = _treeTransform.value.getMaxScaleOnAxis();
    _pinchAnchor = focal;
    setState(() {});
  }

  void _moveTreePointer(PointerMoveEvent event) {
    if (!_treePointers.containsKey(event.pointer)) return;
    _treePointers[event.pointer] = event.position;
    final initialDistance = _pinchDistance;
    if (initialDistance == null || initialDistance == 0) return;
    final focal = _treePinchPosition();
    if (focal == null) return;
    final points = _treePointers.values.toList();
    final scale =
        (_pinchScale * (points[0] - points[1]).distance / initialDistance)
            .clamp(0.001, 3.0);
    final viewport =
        _treeViewport.currentContext?.findRenderObject() as RenderBox?;
    final canvas = _treeCanvas.currentContext?.findRenderObject() as RenderBox?;
    if (viewport == null || canvas == null) return;
    final midpoint = viewport.globalToLocal((points[0] + points[1]) / 2);
    final width = canvas.size.width;
    final anchor = _pinchAnchor;
    final generation = ++_pinchGeneration;
    _treeTransform.value = Matrix4.diagonal3Values(scale, scale, scale);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _pinchGeneration) return;
      final leftInset = ((viewport.size.width - width * scale) / 2).clamp(
        0.0,
        double.infinity,
      );
      void position(ScrollController controller, double offset) {
        if (!controller.hasClients) return;
        controller.jumpTo(
          offset.clamp(0.0, controller.position.maxScrollExtent),
        );
      }

      position(_treeHorizontal, anchor.dx * scale + leftInset - midpoint.dx);
      position(_treeVertical, anchor.dy * scale + 4 - midpoint.dy);
    });
  }

  void _endTreePointer(PointerEvent event) {
    _treePointers.remove(event.pointer);
    if (_treePointers.length < 2 && _pinchDistance != null) {
      setState(() => _pinchDistance = null);
    }
  }

  void _fitTree() {
    final canvas = _treeCanvas.currentContext?.findRenderObject() as RenderBox?;
    final viewport =
        _treeViewport.currentContext?.findRenderObject() as RenderBox?;
    if (canvas == null ||
        viewport == null ||
        !canvas.hasSize ||
        !viewport.hasSize) {
      return;
    }
    if (_treeHorizontal.hasClients) _treeHorizontal.jumpTo(0);
    if (_treeVertical.hasClients) _treeVertical.jumpTo(0);
    final height = (viewport.size.height - HomeFloatingAction.scrollClearance)
        .clamp(1.0, double.infinity);
    final widthScale = ((viewport.size.width - 48) / canvas.size.width).clamp(
      0.001,
      1.0,
    );
    final heightScale = (height / canvas.size.height).clamp(0.001, 1.0);
    final scale = widthScale < heightScale ? widthScale : heightScale;
    _pinchGeneration++;
    _treeTransform.value = Matrix4.diagonal3Values(scale, scale, scale);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthBloc?>();
    final layout = GenealogyPageLayout(
      title: 'Genealogía',
      scrollBody: false,
      showHeaderShadow: true,
      subtitle: Text.rich(
        TextSpan(
          text: _name,
          children: [
            if (_animal.code.isNotEmpty)
              TextSpan(
                text: ' - ${_animal.code}',
                style: const TextStyle(color: AppColors.greyMedio),
              ),
          ],
        ),
        style: AppTypography.body4.copyWith(color: AppColors.greyTextos),
        textAlign: TextAlign.center,
      ),
      child: FutureBuilder<List<GenealogyRelative>>(
        future: _tree,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _animal.isHistorical
                        ? 'Histórico de genealogía no disponible.'
                        : 'No se pudo cargar la genealogía.',
                  ),
                  TextButton(
                    onPressed: _refresh,
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting ||
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return FutureBuilder<Map<String, List<GenealogyRelative>>>(
            future: _branchParents,
            builder: (context, parents) =>
                parents.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator())
                : FutureBuilder<Map<String, ConnectedGenealogy>>(
                    future: _relatedFamilies,
                    builder: (context, families) =>
                        families.connectionState == ConnectionState.waiting
                        ? const Center(child: CircularProgressIndicator())
                        : LayoutBuilder(
                            builder: (context, constraints) => _diagram(
                              snapshot.data!,
                              parents.data ?? const {},
                              constraints.maxWidth,
                              families.data ?? const {},
                            ),
                          ),
                  ),
          );
        },
      ),
    );
    final cubit = context.read<AnimalCubit?>();
    if (cubit == null || _animal.isHistorical) return layout;
    return BlocListener<AnimalCubit, AnimalState>(
      bloc: cubit,
      listenWhen: (_, state) => state is AnimalUpdated,
      listener: (_, _) => _refresh(),
      child: layout,
    );
  }

  Widget _diagram(
    List<GenealogyRelative> tree,
    Map<String, List<GenealogyRelative>> childParents,
    double viewportWidth,
    Map<String, ConnectedGenealogy> relatedFamilies,
  ) {
    final rootDrafts =
        _familyDrafts[null] ?? const <String, GenealogyRelationship>{};
    final (items: items, branches: displayedBranches) =
        projectGenealogyBranches(_animal.id, tree, _savedBranches, rootDrafts);
    final fathers = _relatives(items, GenealogyRelationship.father);
    final mothers = _relatives(items, GenealogyRelationship.mother);
    final unspecified = _relatives(items, GenealogyRelationship.parent);
    final rootPartners = _relatives(items, GenealogyRelationship.partner);
    final children = _relatives(items, GenealogyRelationship.child);
    final siblings = _relatives(items, GenealogyRelationship.sibling);
    final showParents =
        _parentDrafts.contains(null) ||
        fathers.isNotEmpty ||
        mothers.isNotEmpty ||
        unspecified.isNotEmpty;
    final empty =
        !showParents &&
        (_siblingDrafts[null]?.isEmpty ?? true) &&
        rootDrafts.isEmpty &&
        items.isEmpty &&
        displayedBranches.isEmpty;
    final nodes = <Positioned>[];
    final occurrenceButtons = <Positioned>[];
    final lines = <(Offset, Offset)>[];
    final pendingLines = <(Offset, Offset)>[];
    final branchesById = {
      for (final family in relatedFamilies.values)
        for (final branch in family.branches) branch.id: branch,
      for (final branch in _savedBranches) branch.id: branch,
    };
    final roles = genealogyTreeLabels(
      _animal.id,
      tree,
      relatedFamilies,
      branchesById.values,
      childParents,
    );
    final pendingJointChildren = {
      for (final branch in branchesById.values)
        if (branch.pendingParentProcess case final process?
            when process.status == 'PENDING')
          branch.id: process.children.map((child) => child.childId).toSet(),
    };
    void drawProposedParentage(Offset parent, Offset child, double railY) {
      final start = Offset(parent.dx, railY - 8);
      final end = Offset(child.dx + 10, start.dy);
      pendingLines.addAll([
        (parent, start),
        (start, end),
        (end, Offset(end.dx, child.dy)),
      ]);
    }

    void drawPartnerLine(
      Offset start,
      Offset junction,
      Offset end, {
      required bool pending,
      required bool hasConfirmedChildren,
    }) {
      if (!pending) {
        lines.add((start, end));
      } else if (hasConfirmedChildren) {
        lines.add((start, junction));
        pendingLines.add((junction, end));
      } else {
        pendingLines.add((start, end));
      }
    }

    final circleClearances = <Rect>[];
    final labelClearances = <Rect>[];
    final locations = <String, (GenealogyRelative, Offset)>{};
    const parentGap = 74.0;
    const generationGap = 156.0;
    const childSpacing = 106.0;
    const childRailInset = 84.0;
    const partnerRowGap = 112.0;
    const nodeGutter = 44.0;
    const labelHalfWidth = 49.0;
    double halfSpanForChildren(double width) =>
        parentGap + (width > childSpacing ? (width - childSpacing) / 2 : 0);
    double halfSpanBesideTrunk(double span, double childWidth) {
      final minimum = childWidth / 2 + labelHalfWidth + 7;
      return span < minimum ? minimum : span;
    }

    double childOverhangWidth(int count) =>
        count > 1 ? (count - 1) * childSpacing : 0;
    double childOverhang(int count) =>
        count > 2 ? (count - 2) * childSpacing / 2 : 0;
    List<double> siblingOffsets(List<GenealogyRelative?> children) {
      final offsets = <double>[];
      var x = 0.0;
      for (final child in children) {
        offsets.add(x);
        x += childSpacing;
        if (child?.relativeAnimalId case final childId?) {
          final related = relatedFamilies[childId];
          var room = 0.0;
          for (final branch
              in related?.branches ?? const <PersistentGenealogyBranch>[]) {
            if (branch.partner == null ||
                branch.partnershipEnded ||
                (genealogyMemberId(branch.root) != childId &&
                    genealogyMemberId(branch.partner!) != childId)) {
              continue;
            }
            final width =
                2 * (parentGap + childOverhang(branch.children.length));
            if (width > room) room = width;
          }
          x += room;
        }
      }
      return offsets;
    }

    double coupleHalfSpan(
      List<GenealogyFamilyBranch> branches, {
      bool hasTrunk = false,
    }) {
      var maxWidth = 0.0;
      var trunkWidth = 0.0;
      for (final (index, branch) in branches.indexed) {
        final width = siblingOffsets(branch.children).lastOrNull ?? 0;
        if (width > maxWidth) maxWidth = width;
        if (index < branches.length - 1 && width > trunkWidth) {
          trunkWidth = width;
        }
      }
      final span = halfSpanForChildren(maxWidth);
      return hasTrunk ? halfSpanBesideTrunk(span, trunkWidth) : span;
    }

    final rootY =
        (showParents
            ? 242.0
            : empty
            ? 162.0
            : 198.0) +
        _expandedAncestors.length * generationGap;
    final rootPosition = Offset(0, rootY);
    var leftEdge = -52.0;
    var rightEdge = 52.0;
    var topEdge = 0.0;
    var bottom = rootY + 76;
    final manualMothers = {
      for (final item in tree)
        if (item.isManual && item.relationship == GenealogyRelationship.mother)
          if (item.anchorId case final childId?) childId: item,
    };

    GenealogyRelative? parentForBranch(GenealogyFamilyBranch branch) {
      if (branch.persistent ||
          branch.partner != null ||
          branch.children.isEmpty) {
        return null;
      }
      final child = branch.children.singleOrNull;
      if (child?.isManual == true) return manualMothers[child!.id];
      final parents = branch.children.map(
        (child) => childParents[child?.id]
            ?.where(
              (parent) =>
                  parent.relationship.isParent &&
                  parent.relationship != GenealogyRelationship.parent &&
                  (parent.isManual || parent.relativeAnimalId != null) &&
                  parent.relativeAnimalId != _animal.id,
            )
            .singleOrNull,
      );
      final parent = parents.first;
      return parent != null &&
              parents.every(
                (other) =>
                    (other?.relativeAnimalId ?? other?.id) ==
                        (parent.relativeAnimalId ?? parent.id) &&
                    other?.relationship == parent.relationship &&
                    other?.pending == parent.pending,
              )
          ? parent
          : null;
    }

    void node(
      Offset position,
      String label, {
      GenealogyRelative? item,
      GenealogyRelationship? relationship,
      bool isRoot = false,
      GenealogyRelative? anchor,
      String? familyBranchId,
      String? siblingDraftId,
      bool isChildDraft = false,
      bool projectedParent = false,
      GenealogyRelative? familyPartner,
      List<GenealogyRelative?> branchChildren = const [],
      GenealogyRelative? registeredChild,
      GenealogyFamilyBranch? couple,
      GenealogyRelative? coupleAnchor,
      bool connected = false,
      bool emptyParentPair = false,
      GenealogyRelative? coParent,
      bool shared = false,
      bool highlighted = false,
      String? matchId,
      GenealogyRelative? branchPartnerAction,
      GenealogyRelative? sharedPictureMember,
      VoidCallback? onOpenSharedDetails,
      VoidCallback? onShowOccurrences,
    }) {
      final isPlaceholder = !isRoot && item == null;
      final diameter = isRoot && !shared ? 68.0 : 60.0;
      final memberId = isRoot
          ? _animal.id
          : item == null
          ? null
          : genealogyMemberId(item);
      final principal = memberId == _animal.id;
      final role = roles[memberId]?.join(' · ') ?? 'Familiar';
      String sexFor(_RegisteredPreview? preview, String? manualSex) {
        final sex =
            (principal
                    ? _animal.sex
                    : preview?.sex ??
                          preview?.animal?.sex ??
                          item?.sex ??
                          manualSex)
                ?.toLowerCase();
        return switch (sex) {
          'male' || 'macho' => 'Macho',
          'female' || 'hembra' => 'Hembra',
          _ => 'Sexo sin registrar',
        };
      }

      final loadProfile =
          item != null && !item.isManual && !_animal.isHistorical;
      Widget withProfile(
        Widget Function(_RegisteredPreview?, [String?]) buildContent,
      ) {
        return loadProfile
            ? FutureBuilder<_RegisteredPreview>(
                future: _registeredPreview(item, connected: connected),
                builder: (_, snapshot) => buildContent(snapshot.data),
              )
            : item != null &&
                  item.isManual &&
                  item.sex == null &&
                  !_animal.isHistorical
            ? FutureBuilder<String?>(
                future: _signedPicture(
                  _manualSexes,
                  '${item.familyBranchId}/${item.id}/${anchor?.relativeAnimalId}',
                  () => _manualSex(
                    item,
                    anchor?.relativeAnimalId ?? item.treeAnimalId,
                  ),
                ),
                builder: (_, snapshot) => buildContent(null, snapshot.data),
              )
            : buildContent(null);
      }

      final action = branchPartnerAction != null
          ? () => _openRelative(label, branchPartnerAction)
          : item == null || (projectedParent && !item.isManual)
          ? null
          : connected
          ? () => item.isManual
                ? _showManualDetails(
                    item,
                    connectedAnimalId: anchor?.relativeAnimalId,
                  )
                : _showDetails(item, connected: true)
          : () => _openRelative(label, item, registeredChild: registeredChild);
      final clearance = Rect.fromCircle(center: position, radius: diameter / 2);
      final isNewSlot =
          isPlaceholder &&
          (siblingDraftId ?? familyBranchId) == _newDraftId &&
          anchor?.id == _newSlotAnchor &&
          (siblingDraftId != null && _newSlotBranch == _Branch.sibling ||
              isChildDraft && _newSlotBranch == _Branch.child ||
              relationship == GenealogyRelationship.partner &&
                  _newSlotBranch == _Branch.partner);
      circleClearances.add(clearance.inflate(1));
      final roleLines = principal ? 0 : (role.length / 18).ceil().clamp(1, 12);
      final labelHeight =
          14.0 +
          (roleLines + 1 + (!principal && item?.pending == true ? 1 : 0)) * 12;
      if (!isPlaceholder) {
        labelClearances.add(
          Rect.fromLTRB(
            position.dx - labelHalfWidth,
            clearance.top - labelHeight - 3,
            position.dx + labelHalfWidth,
            clearance.top + 1,
          ),
        );
      }
      nodes.add(
        Positioned(
          top: position.dy - diameter / 2,
          left: position.dx - diameter / 2,
          width: diameter,
          height: diameter,
          child: withProfile(
            (preview, [manualSex]) => _GenealogyCircle(
              borderColor: isPlaceholder || principal
                  ? null
                  : switch (sexFor(preview, manualSex)) {
                      'Macho' => const Color(0xFF1E91D6),
                      'Hembra' => const Color(0xFFF941C5),
                      _ => null,
                    },
              key: isRoot && shared
                  ? _sharedFamilyFocus
                  : isNewSlot
                  ? _newFamilySlot
                  : null,
              label: isRoot ? _name : item?.name ?? label,
              picture: isPlaceholder
                  ? null
                  : _picture(
                      isRoot ? null : sharedPictureMember ?? item,
                      diameter,
                      animalId: registeredChild?.relativeAnimalId,
                      connectedAnimalId: connected
                          ? anchor?.relativeAnimalId
                          : null,
                      connected: connected,
                      highlighted: highlighted,
                    ),
              root: isRoot || highlighted,
              matchId: matchId,
              highlightedMember: _highlightedFamilyMember,
              pictureBackground: highlighted
                  ? AppColors.greyDelineante
                  : AppColors.bgHielo,
              pending: item?.pending == true,
              onTap: isRoot && _editable
                  ? () => _addBranch(tree)
                  : isPlaceholder &&
                        !connected &&
                        _editable &&
                        relationship != null &&
                        (!isChildDraft ||
                            _canAddChild(
                              rootIsParent: anchor == null,
                              parents: [
                                if (familyPartner != null) familyPartner,
                              ],
                            ))
                  ? () => _openSlot(
                      label,
                      relationship,
                      anchor: anchor,
                      familyPartner: familyPartner,
                      familyBranchId: familyBranchId,
                      siblingDraftId: siblingDraftId,
                      branchChildren: branchChildren,
                      manualMothers: manualMothers,
                      emptyParentPair: emptyParentPair,
                      coParent: coParent,
                    )
                  : onOpenSharedDetails ?? action,
              onBadge: isRoot
                  ? (_editable ? () => _addBranch(tree) : null)
                  : branchPartnerAction != null
                  ? (_editable && !branchPartnerAction.readOnly ? action : null)
                  : connected
                  ? null
                  : (!_editable
                        ? null
                        : item?.readOnly == true
                        ? null
                        : registeredChild != null
                        ? null
                        : _ownsManualRelative(item)
                        ? () => _addBranch(
                            tree,
                            relative: item,
                            couple: couple,
                            coupleAnchor: coupleAnchor,
                          )
                        : item?.isManual == true
                        ? null
                        : action),
              showMore: !isRoot && item != null && !item.isManual,
            ),
          ),
        ),
      );
      if (onShowOccurrences != null) {
        occurrenceButtons.add(
          Positioned(
            left: position.dx - diameter / 2 - 7,
            top: position.dy + diameter / 2 - 29,
            width: 36,
            height: 36,
            child: Tooltip(
              message: 'Mismo animal',
              ignorePointer: true,
              child: Material(
                color: AppColors.white,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onShowOccurrences,
                  child: const Icon(
                    Icons.link,
                    size: 17,
                    color: AppColors.primaryFrances,
                  ),
                ),
              ),
            ),
          ),
        );
      }
      if (!isPlaceholder) {
        if (item != null) locations[item.id] = (item, position);
        Widget labelFor(_RegisteredPreview? preview, [String? manualSex]) {
          final name = principal ? _name : preview?.animal?.name ?? item!.name;
          final lines = [
            name,
            if (principal)
              sexFor(preview, manualSex)
            else
              '$role\n${sexFor(preview, manualSex)}',
            if (!principal && item?.pending == true) 'Confirmación pendiente',
          ];
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, line) in lines.indexed)
                Text(
                  line,
                  textAlign: TextAlign.center,
                  maxLines: index == 1 ? roleLines + 1 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body6.copyWith(
                    fontSize: 9,
                    height: 1.25,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          );
        }

        nodes.add(
          Positioned(
            top: position.dy - diameter / 2 - (labelHeight + 3),
            left: position.dx - labelHalfWidth,
            width: 98,
            height: labelHeight,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: withProfile(labelFor),
            ),
          ),
        );
      }
      if (position.dx - 52 < leftEdge) leftEdge = position.dx - 52;
      if (position.dx + 52 > rightEdge) rightEdge = position.dx + 52;
      if (connected && position.dy - 76 < topEdge) topEdge = position.dy - 76;
      if (position.dy + 58 > bottom) bottom = position.dy + 58;
    }

    void childrenRow(
      Offset junction,
      double y,
      List<GenealogyRelative?> children, {
      double? childCenterX,
      GenealogyRelative? anchor,
      GenealogyRelative? partner,
      String? familyBranchId,
      Offset? rootPosition,
      Offset? partnerPosition,
      bool connected = false,
    }) {
      if (children.isEmpty) return;
      final railY = y - childRailInset;
      final offsets = siblingOffsets(children);
      final firstX = (childCenterX ?? junction.dx) - offsets.last / 2;
      final proposedChildren = pendingJointChildren[familyBranchId];
      final separateParentLines =
          rootPosition != null &&
          partner != null &&
          !partner.pending &&
          children.nonNulls.where((child) => !child.pending).length > 1;
      for (final (index, child) in children.indexed) {
        final x = firstX + offsets[index];
        final position = Offset(x, y);
        if (child?.pending == true) {
          final start = partner?.pending == true
              ? rootPosition ?? junction
              : junction;
          final junctionOnRail = Offset(start.dx, railY);
          pendingLines.addAll([
            (start, junctionOnRail),
            (junctionOnRail, Offset(x, railY)),
            (Offset(x, railY), position),
          ]);
        } else {
          final ids = child?.parentIds;
          final fromRoot =
              rootPosition == null ||
              ids == null ||
              ids.contains(
                anchor == null ? _animal.id : genealogyMemberId(anchor),
              );
          final fromPartner =
              partner != null &&
              !partner.pending &&
              ids?.contains(genealogyMemberId(partner)) == true;
          final start = fromRoot
              ? (separateParentLines && ids != null && !fromPartner
                    ? rootPosition
                    : junction)
              : (fromPartner ? partnerPosition : null);
          if (start != null) {
            final y = start == junction ? railY : railY + 6;
            lines.addAll([
              (start, Offset(start.dx, y)),
              (Offset(start.dx, y), Offset(x, y)),
              (Offset(x, y), position),
            ]);
          }
          if (child != null &&
              partnerPosition != null &&
              partner?.pending == true &&
              proposedChildren?.contains(genealogyMemberId(child)) == true) {
            drawProposedParentage(partnerPosition, position, railY);
          }
        }
        node(
          position,
          'Cría ${index + 1}',
          item: child,
          relationship: GenealogyRelationship.child,
          anchor: anchor,
          familyPartner: partner,
          familyBranchId: familyBranchId,
          isChildDraft: child == null,
          connected: connected,
        );
      }
    }

    bool isOccupied(Offset position) => circleClearances.any(
      (circle) =>
          (circle.center.dx - position.dx).abs() < 84 &&
          (circle.center.dy - position.dy).abs() < 104,
    );

    void drawSiblings(
      Offset source,
      Iterable<GenealogyRelative> siblings, {
      GenealogyRelative? anchor,
      bool connected = false,
    }) {
      var position = source.translate(-childSpacing, 0);
      var previous = source;
      for (final sibling in siblings) {
        while (isOccupied(position)) {
          position = position.translate(-childSpacing, 0);
        }
        (sibling.pending ? pendingLines : lines).add((previous, position));
        previous = position;
        node(
          position,
          sibling.name,
          item: sibling,
          anchor: anchor,
          connected: connected,
        );
        position = position.translate(-childSpacing, 0);
      }
      if (connected) return;
      for (final id in _siblingDrafts[anchor?.id] ?? const <String>{}) {
        while (isOccupied(position)) {
          position = position.translate(-childSpacing, 0);
        }
        lines.add((previous, position));
        node(
          position,
          _Branch.sibling.label,
          relationship: GenealogyRelationship.sibling,
          anchor: anchor,
          siblingDraftId: id,
        );
        previous = position;
        position = position.translate(-childSpacing, 0);
      }
    }

    void parentRow(
      Offset descendant,
      double rowY,
      List<GenealogyRelative> relatives, {
      GenealogyRelative? anchor,
      bool connected = false,
    }) {
      final parents = relatives
          .where((item) => item.relationship.isParent)
          .toList();
      final firstParentId = anchor == null
          ? _branchesAsChild.singleOrNull?.root.relativeAnimalId
          : relatedFamilies[anchor.relativeAnimalId]?.branches
                .where(
                  (branch) => branch.children.any(
                    (child) =>
                        genealogyMemberId(child) == genealogyMemberId(anchor),
                  ),
                )
                .singleOrNull
                ?.root
                .relativeAnimalId;
      parents.sort((a, b) {
        if (firstParentId != null) {
          final aFirst = a.relativeAnimalId == firstParentId;
          final bFirst = b.relativeAnimalId == firstParentId;
          if (aFirst != bFirst) return aFirst ? -1 : 1;
        }
        if (a.pending != b.pending) return a.pending ? 1 : -1;
        final aCreated = a.createdAt;
        final bCreated = b.createdAt;
        if ((aCreated == null) != (bCreated == null)) {
          return aCreated == null ? 1 : -1;
        }
        if (aCreated != null && bCreated != null) {
          final order = aCreated.compareTo(bCreated);
          if (order != 0) return order;
        }
        return genealogyMemberId(a).compareTo(genealogyMemberId(b));
      });
      final byId = {
        for (final parent in parents) genealogyMemberId(parent): parent,
      };
      final slots = anchor == null && !connected ? _parentSlots : null;
      final previousLeft = byId[slots?.firstOrNull];
      final previousRight = byId[slots?.skip(1).firstOrNull];
      final unplaced = parents.where(
        (parent) => parent != previousLeft && parent != previousRight,
      );
      final left = previousLeft ?? unplaced.firstOrNull;
      final right =
          previousRight ??
          unplaced.where((parent) => parent != left).firstOrNull;
      if (anchor == null && !connected) {
        _parentSlots = [
          if (left != null) genealogyMemberId(left) else '',
          if (right != null) genealogyMemberId(right) else '',
        ];
      }
      final canAddParent = !connected && _canAddParents(parents, anchor);
      final awaitingFirstParent =
          anchor == null &&
          parents.any(
            (parent) => parent.pending && parent.familyBranchId != null,
          );
      // Connected families can span several occupied generations. Reserve a
      // clear column for the whole descent, including the labels above nodes.
      var column = descendant.dx;
      if (connected) {
        final direction = descendant.dx > rootPosition.dx ? 1 : -1;
        while (circleClearances.any(
              (circle) =>
                  circle.center.dy > rowY &&
                  circle.center.dy < descendant.dy &&
                  (circle.center.dx - column).abs() < labelHalfWidth + 7,
            ) ||
            isOccupied(Offset(column - parentGap, rowY)) ||
            isOccupied(Offset(column + parentGap, rowY))) {
          column += direction * (labelHalfWidth + 7);
        }
      }
      final needsSideLane =
          !connected &&
          anchor != null &&
          circleClearances.any(
            (circle) =>
                circle.center != descendant &&
                circle.bottom > rowY &&
                circle.top < descendant.dy &&
                descendant.dx > circle.left &&
                descendant.dx < circle.right,
          );
      final side = needsSideLane && descendant.dx >= rootPosition.dx ? 1 : -1;
      final junction = Offset(
        needsSideLane
            ? side == 1
                  ? rightEdge + parentGap + 52
                  : leftEdge - parentGap - 52
            : column,
        rowY,
      );
      final leftPosition = junction.translate(-parentGap, 0);
      final rightPosition = junction.translate(parentGap, 0);
      if (needsSideLane || column != descendant.dx) {
        final attachment = descendant.translate(
          0,
          connected ? nodeGutter - generationGap : nodeGutter,
        );
        final elbow = Offset(junction.dx, attachment.dy);
        lines.addAll([
          (junction, elbow),
          (elbow, attachment),
          (attachment, descendant),
        ]);
      } else {
        lines.add((junction, descendant));
      }
      if (canAddParent || left != null) {
        (left?.pending == true ? pendingLines : lines).add((
          leftPosition,
          junction,
        ));
        node(
          leftPosition,
          'Progenitor 1',
          item: left,
          relationship: awaitingFirstParent
              ? null
              : GenealogyRelationship.father,
          emptyParentPair: parents.isEmpty,
          coParent: parents.singleOrNull,
          anchor: anchor,
          connected: connected,
        );
      }
      if (canAddParent || right != null) {
        (right?.pending == true ? pendingLines : lines).add((
          junction,
          rightPosition,
        ));
        node(
          rightPosition,
          'Progenitor 2',
          item: right,
          relationship: awaitingFirstParent
              ? null
              : GenealogyRelationship.mother,
          emptyParentPair: parents.isEmpty,
          coParent: parents.singleOrNull,
          anchor: anchor,
          connected: connected,
        );
      }
      if (!connected && _canAddChild(parents: parents)) {
        nodes.add(
          _junction(
            junction,
            () => _addParentsChild(anchor, parents),
            label:
                'Agregar cría de los progenitores de ${anchor?.name ?? _name}',
          ),
        );
      }
      final additionalParents = parents
          .where((item) => item != left && item != right)
          .toList();
      if (additionalParents.isNotEmpty) {
        final rail = Offset(junction.dx, rowY - 86);
        lines.add((junction, rail));
        lines.add((
          rail,
          Offset(
            rightPosition.dx + childSpacing * additionalParents.length,
            rail.dy,
          ),
        ));
        for (final (index, item) in additionalParents.indexed) {
          final position = rightPosition.translate(
            childSpacing * (index + 1),
            -22,
          );
          lines.add((Offset(position.dx, rail.dy), position));
          node(
            position,
            'Progenitor ${index + 3}',
            item: item,
            anchor: anchor,
            connected: connected,
          );
        }
      }
    }

    Widget diagramContent() {
      final router = GenealogyLineRouter(circleClearances, labelClearances);
      final (routedLines, routedPending) = router.routeTree(
        lines,
        pendingLines,
      );
      for (final (a, b) in routedLines.followedBy(routedPending)) {
        for (final point in [a, b]) {
          if (point.dx - 2 < leftEdge) leftEdge = point.dx - 2;
          if (point.dx + 2 > rightEdge) rightEdge = point.dx + 2;
          if (point.dy - 2 < topEdge) topEdge = point.dy - 2;
          if (point.dy + 2 > bottom) bottom = point.dy + 2;
        }
      }
      final content = Column(
        children: [
          const SizedBox(height: 4),
          SingleChildScrollView(
            key: const Key('genealogy-horizontal-scroll'),
            controller: _treeHorizontal,
            physics: _pinchDistance != null
                ? const NeverScrollableScrollPhysics()
                : null,
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: viewportWidth),
              child: Center(
                child: ValueListenableBuilder<Matrix4>(
                  key: const Key('genealogy-zoom'),
                  valueListenable: _treeTransform,
                  builder: (context, transform, child) {
                    final scale = transform.getMaxScaleOnAxis();
                    return SizedBox(
                      width: (rightEdge - leftEdge) * scale,
                      height: (bottom - topEdge) * scale,
                      child: FittedBox(
                        fit: BoxFit.fill,
                        alignment: Alignment.topLeft,
                        child: child,
                      ),
                    );
                  },
                  child: SizedBox(
                    key: _treeCanvas,
                    width: rightEdge - leftEdge,
                    height: bottom - topEdge,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _GenealogyLines(
                              routedLines,
                              routedPending,
                              circleClearances,
                              labelClearances,
                              -leftEdge,
                              -topEdge,
                            ),
                          ),
                        ),
                        for (final node in nodes.followedBy(occurrenceButtons))
                          Positioned(
                            left: node.left! - leftEdge,
                            top: node.top! - topEdge,
                            width: node.width,
                            height: node.height,
                            child: node.child,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (empty && _sectionErrors.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(36, 12, 36, 32),
              child: Text(
                _editable
                    ? 'Toca el "+" de $_name para empezar a llenar su árbol generacional'
                    : '$_name aún no tiene parentescos registrados.',
                textAlign: TextAlign.center,
                style: AppTypography.body4.copyWith(color: AppColors.greyMedio),
              ),
            ),
        ],
      );
      final scroll = RefreshIndicator(
        onRefresh: _reloadTree,
        child: SingleChildScrollView(
          key: const Key('genealogy-vertical-scroll'),
          controller: _treeVertical,
          physics: _pinchDistance != null
              ? const NeverScrollableScrollPhysics()
              : const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(
            bottom: HomeFloatingAction.scrollClearance,
          ),
          child: content,
        ),
      );
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _startTreePointer,
        onPointerMove: _moveTreePointer,
        onPointerUp: _endTreePointer,
        onPointerCancel: _endTreePointer,
        child: Stack(
          key: _treeViewport,
          fit: StackFit.expand,
          children: [
            scroll,
            HomeFloatingAction(
              icon: Icons.fit_screen_rounded,
              color: AppColors.primaryFrances,
              buildAction: (button) => Semantics(
                label: 'Ver toda la genealogía',
                button: true,
                child: Tooltip(
                  message: 'Ver todo',
                  child: InkWell(onTap: _fitTree, child: button),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final parentSlotsKey = _parentSlotsKey;
    if (_parentSlots == null && parentSlotsKey != null) {
      _parentSlots = _preferences?.getStringList(parentSlotsKey);
    }
    final sharedBranches = _sharedBranches(tree, relatedFamilies);
    final placements = _familyPlacements(sharedBranches);
    final sharedParents = sharedBranches
        .where(
          (branch) => branch.children.any(
            (child) => child.relativeAnimalId == _animal.id,
          ),
        )
        .singleOrNull;
    if (sharedBranches.isNotEmpty) {
      if (sharedParents != null) {
        _parentSlots = [
          genealogyMemberId(sharedParents.root),
          if (sharedParents.partner case final partner?)
            genealogyMemberId(partner)
          else
            '',
        ];
      }
      final sharedChildren = [
        for (final branch in sharedBranches) ...branch.children,
      ];
      final localRelationships = [
        ...items,
        for (final branch in displayedBranches)
          ...[branch.partner, ...branch.children].nonNulls,
      ].where((relative) => !relative.pending).toList();
      final sharedMembers = {
        for (final relative in localRelationships)
          genealogyMemberId(relative): relative,
      };
      final repeatedMembers = <String, GenealogyRelative>{};
      for (final branch in sharedBranches) {
        if (branch.partner case final partner?
            when placements.referencePartners.contains(branch.id)) {
          repeatedMembers[genealogyMemberId(partner)] = partner;
        }
        for (final child in branch.children) {
          final id = genealogyMemberId(child);
          if (placements.childBranches[id] != branch.id) {
            repeatedMembers[id] = child;
          }
        }
      }
      for (final id in repeatedMembers.keys.toList()) {
        repeatedMembers[id] = sharedMembers[id] ?? repeatedMembers[id]!;
      }
      const familyOrigin = Offset(0, 86);
      bottom = familyOrigin.dy + 76;
      Offset? currentPosition;
      void familyNode(
        Offset position,
        GenealogyRelative member, {
        bool reference = false,
        GenealogyRelative? branchAction,
        String? branchId,
      }) {
        final id = genealogyMemberId(member);
        final current = id == _animal.id;
        if (current && !reference) currentPosition = position;
        final local =
            branchAction ??
            localRelationships
                .where(
                  (relative) =>
                      genealogyMemberId(relative) == id &&
                      (branchId != null
                          ? relative.familyBranchId == branchId
                          : relative.relationship.isParent),
                )
                .firstOrNull;
        final common = repeatedMembers[id];
        final details = common ?? local ?? member;
        node(
          position,
          member.name,
          item: reference ? member : local ?? member,
          isRoot: current && !reference,
          connected: reference || !current && local == null,
          shared: true,
          highlighted: reference && current,
          matchId: common == null ? null : id,
          branchPartnerAction: branchAction,
          sharedPictureMember: common,
          onOpenSharedDetails: common != null && (!current || reference)
              ? () => details.isManual
                    ? _showManualDetails(details)
                    : _showDetails(
                        details,
                        connected: local == null && !current,
                      )
              : null,
          onShowOccurrences: reference
              ? () => _highlightFamilyMember(id)
              : null,
        );
      }

      final unions = <String, List<PersistentGenealogyBranch>>{};
      final repeatedUnions = {
        for (final branch in sharedBranches)
          if (placements.referencePartners.contains(branch.id))
            branch.id: branch,
      };
      for (final branch in sharedBranches) {
        if (repeatedUnions.containsKey(branch.id)) continue;
        (unions[genealogyMemberId(branch.root)] ??= []).add(branch);
      }
      for (final branch in repeatedUnions.values) {
        (unions[genealogyMemberId(branch.root)] ??= []).add(branch);
      }
      final partnerDrafts = buildGenealogyBranches(
        const [],
        const [],
        const [],
        rootId: _animal.id,
        drafts: rootDrafts,
        childParents: const {},
      );
      if (partnerDrafts.isNotEmpty) {
        (unions[_animal.id] ??= []).addAll([
          for (final draft in partnerDrafts)
            PersistentGenealogyBranch(
              id: draft.id!,
              root: GenealogyRelative(
                id: _animal.id,
                name: _name,
                relationship: GenealogyRelationship.partner,
              ),
              children: const [],
              revision: '',
            ),
        ]);
      }
      final spans = <String, double>{};
      final extents = <String, double>{};
      late double Function(String) familyExtent;
      double childExtent(GenealogyRelative child, String branchId) {
        final id = genealogyMemberId(child);
        return placements.childBranches[id] == branchId ? familyExtent(id) : 0;
      }

      List<double> childOffsets(
        List<GenealogyRelative> children,
        String branchId,
      ) {
        final offsets = <double>[];
        var x = 0.0;
        for (final child in children) {
          offsets.add(x);
          x += childSpacing + childExtent(child, branchId);
        }
        return offsets;
      }

      double childRowWidth(PersistentGenealogyBranch branch) =>
          childOverhangWidth(branch.children.length) +
          branch.children.fold<double>(
            0,
            (extent, child) => extent + childExtent(child, branch.id),
          );

      double unionSpan(String id) => spans.putIfAbsent(id, () {
        final branches = unions[id];
        if (branches == null) return 0;
        var widest = 0.0;
        var trunkWidth = 0.0;
        for (final (index, branch) in branches.indexed) {
          final width = childRowWidth(branch);
          if (width > widest) widest = width;
          if (index < branches.length - 1) {
            if (width > trunkWidth) trunkWidth = width;
          }
        }
        return halfSpanBesideTrunk(halfSpanForChildren(widest), trunkWidth);
      });
      familyExtent = (id) => extents.putIfAbsent(id, () {
        final branches = unions[id];
        if (branches == null) return 0;
        final span = unionSpan(id);
        var right = 2 * span;
        for (final branch in branches) {
          final children = orderGenealogyChildren(branch.children);
          if (children.isEmpty) continue;
          final lastOffset = childOffsets(children, branch.id).last;
          final edge =
              span +
              lastOffset -
              childRowWidth(branch) / 2 +
              childExtent(children.last, branch.id);
          if (edge > right) right = edge;
        }
        for (final branch in branches) {
          final partner = branch.partner;
          if (partner != null && !repeatedUnions.containsKey(branch.id)) {
            final edge = 2 * span + familyExtent(genealogyMemberId(partner));
            if (edge > right) right = edge;
          }
        }
        return right;
      });

      double drawUnions(Offset origin, GenealogyRelative root) {
        final id = genealogyMemberId(root);
        final branches = unions[id];
        if (branches == null) return origin.dy;
        final span = unionSpan(id);
        var rowY = origin.dy;
        var lastRow = rowY;
        for (final (index, branch) in branches.indexed) {
          final partner = branch.partner;
          final start = Offset(origin.dx, rowY);
          final end = start.translate(2 * span, 0);
          final junction = start.translate(span, 0);
          lastRow = rowY;
          drawPartnerLine(
            start,
            junction,
            end,
            pending: branch.pendingPartner != null,
            hasConfirmedChildren: branch.children.any(
              (child) => !child.pending,
            ),
          );
          final localBranch = displayedBranches
              .followedBy(partnerDrafts)
              .where((family) => family.id == branch.id)
              .firstOrNull;
          final repeated = repeatedUnions[branch.id];
          if (partner != null && repeated != null) {
            familyNode(
              end,
              partner,
              reference: true,
              branchAction: localBranch?.partner,
              branchId: branch.id,
            );
          } else if (partner != null) {
            familyNode(end, partner, branchId: branch.id);
          } else if (branch.pendingPartner case final candidate?) {
            final isCandidate = candidate.relativeAnimalId == _animal.id;
            node(
              end,
              candidate.name,
              item: localBranch?.partner ?? candidate,
              shared: true,
              highlighted: isCandidate,
              connected:
                  localBranch == null &&
                  (sharedParents?.id != branch.id || candidate.readOnly),
            );
          } else {
            final asChild = sharedParents?.id == branch.id;
            node(
              end,
              asChild ? 'Progenitor 2' : 'Pareja ${index + 1}',
              relationship: asChild
                  ? GenealogyRelationship.parent
                  : GenealogyRelationship.partner,
              familyBranchId: asChild ? null : branch.id,
              branchChildren: asChild ? const [] : branch.children,
              connected: !asChild && localBranch == null,
            );
          }
          if (_editable && localBranch != null) {
            nodes.add(
              _junction(
                junction,
                () => _addCoupleChild(localBranch),
                label: repeated == null
                    ? 'Agregar cría de Pareja ${index + 1}'
                    : 'Agregar cría de ${repeated.root.name} y ${repeated.partner!.name}',
              ),
            );
          } else if (branch.children.any(
            (child) => child.relativeAnimalId == _animal.id,
          )) {
            final parents = items.where(
              (item) =>
                  item.relationship.isParent &&
                  (genealogyMemberId(item) == id ||
                      partner != null &&
                          genealogyMemberId(item) ==
                              genealogyMemberId(partner)),
            );
            if (_canAddChild(parents: parents)) {
              nodes.add(
                _junction(
                  junction,
                  () => _addParentsChild(null, parents),
                  label: 'Agregar cría de los progenitores de $_name',
                ),
              );
            }
          }

          final children = orderGenealogyChildren(branch.children);
          var lowest = rowY;
          if (localBranch != null &&
              localBranch.children.any((child) => child == null)) {
            childrenRow(
              junction,
              rowY + generationGap,
              const [null],
              partner: localBranch.partner,
              familyBranchId: branch.id,
            );
            lowest = rowY + generationGap;
          }
          if (children.isNotEmpty) {
            final offsets = childOffsets(children, branch.id);
            final railY = rowY + generationGap - childRailInset;
            for (final (childIndex, child) in children.indexed) {
              final position = Offset(
                junction.dx - childRowWidth(branch) / 2 + offsets[childIndex],
                rowY + generationGap,
              );
              final parentIds = child.parentIds;
              final fromRoot = parentIds == null || parentIds.contains(id);
              final fromPartner =
                  partner != null &&
                  (parentIds == null ||
                      parentIds.contains(genealogyMemberId(partner)));
              final attachment = fromRoot && (fromPartner || partner == null)
                  ? junction
                  : fromRoot
                  ? start
                  : end;
              final childRailY = fromRoot && fromPartner ? railY : railY + 6;
              final rail = Offset(position.dx, childRailY);
              lines.addAll([
                (attachment, Offset(attachment.dx, childRailY)),
                (Offset(attachment.dx, childRailY), rail),
                (rail, position),
              ]);
              if (pendingJointChildren[branch.id]?.contains(
                    genealogyMemberId(child),
                  ) ==
                  true) {
                drawProposedParentage(end, position, railY);
              }
              final reference =
                  placements.childBranches[genealogyMemberId(child)] !=
                  branch.id;
              familyNode(
                position,
                child,
                reference: reference,
                branchId: branch.id,
                branchAction: reference
                    ? localBranch?.children.nonNulls
                          .where(
                            (member) =>
                                genealogyMemberId(member) ==
                                genealogyMemberId(child),
                          )
                          .firstOrNull
                    : null,
              );
              if (!reference) {
                final childBottom = drawUnions(position, child);
                if (childBottom > lowest) lowest = childBottom;
              } else if (position.dy > lowest) {
                lowest = position.dy;
              }
            }
          }
          if (partner != null && repeated == null) {
            final partnerBottom = drawUnions(end, partner);
            if (partnerBottom > lowest) lowest = partnerBottom;
          }
          rowY = lowest + partnerRowGap;
        }
        if (lastRow != origin.dy) {
          lines.add((origin, Offset(origin.dx, lastRow)));
        }
        return rowY - partnerRowGap;
      }

      var origin = familyOrigin;
      for (final familyRoot in placements.roots) {
        familyNode(origin, familyRoot);
        drawUnions(origin, familyRoot);
        origin = origin.translate(
          familyExtent(genealogyMemberId(familyRoot)) + 2 * childSpacing,
          0,
        );
      }
      if (currentPosition case final position?) {
        final visibleMembers = {
          for (final (item, _) in locations.values) genealogyMemberId(item),
        };
        drawSiblings(
          position,
          siblings.where(
            (item) => !visibleMembers.contains(genealogyMemberId(item)),
          ),
        );
      }
      final layoutId = [
        _animal.id,
        for (final branch in sharedBranches) branch.id,
        for (final child in sharedChildren) genealogyMemberId(child),
      ].join('/');
      if (_focusedFamilyLayout != layoutId) {
        _focusedFamilyLayout = layoutId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_sharedFamilyFocus.currentContext case final target?) {
            _treeTransform.value = Matrix4.identity();
            Scrollable.ensureVisible(target, alignment: .5);
          }
        });
      }
      return diagramContent();
    }
    _focusedFamilyLayout = null;

    if (showParents) {
      parentRow(rootPosition, rootY - generationGap, items);
    }

    final legacyBranches = buildGenealogyBranches(
      rootPartners,
      children,
      tree,
      rootId: _animal.id,
      drafts: {
        for (final entry in rootDrafts.entries)
          if (!displayedBranches.any((branch) => branch.id == entry.key))
            entry.key: entry.value,
      },
      childParents: childParents,
    );
    final familyBranches = _orderedFamilyBranches([
      ...legacyBranches.where((branch) => branch.partner?.createdAt != null),
      ...displayedBranches,
      ...legacyBranches.where((branch) => branch.partner?.createdAt == null),
    ]);
    final halfSpan = coupleHalfSpan(familyBranches, hasTrunk: true);
    var laneY = rootY;
    var coupleNumber = 0;
    for (final branch in familyBranches) {
      final partner = branch.previousPartner ? null : branch.partner;
      final parent = branch.previousPartner ? null : parentForBranch(branch);
      final start = Offset(rootPosition.dx, laneY);
      final junction = start.translate(halfSpan, 0);
      final position = start.translate(2 * halfSpan, 0);
      coupleNumber++;
      drawPartnerLine(
        start,
        junction,
        position,
        pending: (partner ?? parent)?.pending == true,
        hasConfirmedChildren: branch.children.nonNulls.any(
          (child) => !child.pending,
        ),
      );
      if (branch.previousPartner) {
        node(
          position,
          'Pareja $coupleNumber',
          relationship: branch.persistent
              ? GenealogyRelationship.partner
              : null,
          familyBranchId: branch.id,
        );
      } else {
        node(
          position,
          parent == null
              ? 'Pareja $coupleNumber'
              : _parentLabel(parent.relationship),
          item: partner ?? parent,
          relationship: GenealogyRelationship.partner,
          familyBranchId: branch.id,
          projectedParent: parent != null,
          couple: partner == null ? null : branch,
          branchChildren: branch.children,
          registeredChild:
              parent?.isManual == true &&
                  branch.children.singleOrNull?.isManual == false
              ? branch.children.single
              : null,
        );
      }
      if (_editable) {
        nodes.add(
          _junction(
            junction,
            () => _addCoupleChild(branch),
            label: 'Agregar cría de Pareja $coupleNumber',
          ),
        );
      }
      final children = branch.children;
      childrenRow(
        junction,
        laneY + generationGap,
        children,
        partner: partner,
        familyBranchId: branch.id,
        rootPosition: branch.persistent ? start : null,
        partnerPosition: branch.persistent ? position : null,
      );
      if (coupleNumber < familyBranches.length) {
        laneY += partnerRowGap + (children.isEmpty ? 0 : generationGap);
      }
    }
    if (familyBranches.length > 1) {
      lines.add((rootPosition, Offset(rootPosition.dx, laneY)));
    }
    drawSiblings(rootPosition, siblings);
    node(rootPosition, _name, isRoot: true);
    for (final (index, id) in _expandedAncestors.indexed) {
      final location = locations[id];
      if (location == null) break;
      final (anchor, position) = location;
      final relatives = tree
          .where(
            (item) =>
                item.anchorId == id &&
                !(item.relationship == GenealogyRelationship.mother &&
                    locations.containsKey(item.id)),
          )
          .toList();
      if (_parentDrafts.contains(id) ||
          relatives.any(
            (item) =>
                item.relationship == GenealogyRelationship.father ||
                item.relationship == GenealogyRelationship.mother ||
                item.relationship == GenealogyRelationship.parent,
          )) {
        parentRow(
          position,
          rootY - (index + (showParents ? 2 : 1)) * generationGap,
          relatives,
          anchor: anchor,
        );
      }
      drawSiblings(
        position,
        _relatives(relatives, GenealogyRelationship.sibling),
        anchor: anchor,
      );
      final partners = _relatives(relatives, GenealogyRelationship.partner);
      final isLegacyPartner =
          anchor.relationship == GenealogyRelationship.partner;
      final children = _relatives(relatives, GenealogyRelationship.child)
          .where(
            (child) =>
                !isLegacyPartner ||
                child.familyPartner != null ||
                child.familyPartnerId != null ||
                child.familyBranchId != null,
          )
          .toList();
      final drafts =
          _familyDrafts[id] ?? const <String, GenealogyRelationship>{};
      if (partners.isEmpty && children.isEmpty && drafts.isEmpty) {
        continue;
      }

      final familyBranches = _orderedFamilyBranches(
        buildGenealogyBranches(
          partners,
          children,
          tree,
          rootId: _animal.id,
          drafts: drafts,
          childParents: childParents,
        ),
        anchorId: id,
      );
      final direction = position.dx < rootPosition.dx ? -1 : 1;
      final halfSpan = direction * coupleHalfSpan(familyBranches);
      final trunk = Offset(
        direction < 0 ? leftEdge - 42 : rightEdge + 42,
        position.dy + nodeGutter,
      );
      var rowY = trunk.dy;
      var coupleNumber = 0;
      final elbow = Offset(position.dx, trunk.dy);
      lines.addAll([(position, elbow), (elbow, trunk)]);
      for (final branch in familyBranches) {
        final partner = branch.previousPartner ? null : branch.partner;
        final parent = branch.previousPartner ? null : parentForBranch(branch);
        final start = Offset(trunk.dx, rowY);
        final familyChildren = branch.children;
        final junction = start.translate(halfSpan, 0);
        final target = start.translate(2 * halfSpan, 0);
        coupleNumber++;
        drawPartnerLine(
          start,
          junction,
          target,
          pending: (partner ?? parent)?.pending == true,
          hasConfirmedChildren: familyChildren.nonNulls.any(
            (child) => !child.pending,
          ),
        );
        if (branch.previousPartner) {
          node(target, 'Pareja $coupleNumber');
        } else {
          node(
            target,
            parent == null
                ? 'Pareja $coupleNumber'
                : _parentLabel(parent.relationship),
            item: partner ?? parent,
            relationship: GenealogyRelationship.partner,
            anchor: anchor,
            familyBranchId: branch.id,
            projectedParent: parent != null,
            couple: partner == null ? null : branch,
            coupleAnchor: anchor,
            branchChildren: branch.children,
            registeredChild:
                parent?.isManual == true &&
                    branch.children.singleOrNull?.isManual == false
                ? branch.children.single
                : null,
          );
        }
        if (_canAddCoupleChild(branch, anchor)) {
          nodes.add(
            _junction(
              junction,
              () => _addCoupleChild(branch, anchor),
              label: 'Agregar cría de Pareja $coupleNumber de ${anchor.name}',
            ),
          );
        }
        childrenRow(
          junction,
          rowY + generationGap,
          familyChildren,
          anchor: anchor,
          partner: partner,
          familyBranchId: branch.id,
        );
        if (coupleNumber < familyBranches.length) {
          rowY += partnerRowGap + (familyChildren.isEmpty ? 0 : generationGap);
        }
      }
      if (familyBranches.length > 1) {
        lines.add((trunk, Offset(trunk.dx, rowY)));
      }
    }

    if (relatedFamilies.isNotEmpty) {
      final mainWidth = rightEdge - leftEdge;
      final positions = <String, Offset>{
        _animal.id: rootPosition,
        for (final (relative, position) in locations.values)
          if (!relative.pending) genealogyMemberId(relative): position,
      };
      final anchors = {
        for (final (relative, _) in locations.values)
          if (!relative.pending) genealogyMemberId(relative): relative,
      };
      final remainingFamilies = Map.of(relatedFamilies);
      final visibleFamilies = <MapEntry<String, ConnectedGenealogy>>[];
      void enqueueFamily(String id) {
        if (remainingFamilies.remove(id) case final family?) {
          visibleFamilies.add(MapEntry(id, family));
        }
      }

      for (final id in relatedFamilies.keys.where(anchors.containsKey)) {
        enqueueFamily(id);
      }
      bool isNew(GenealogyRelative relative) =>
          !relative.pending &&
          !positions.containsKey(genealogyMemberId(relative));

      void rememberNodes() {
        for (final (relative, position) in locations.values) {
          if (!relative.pending) {
            final id = genealogyMemberId(relative);
            positions.putIfAbsent(id, () => position);
            if (!anchors.containsKey(id)) {
              anchors[id] = relative;
              enqueueFamily(id);
            }
          }
        }
      }

      for (var index = 0; index < visibleFamilies.length; index++) {
        final MapEntry(key: id, value: family) = visibleFamilies[index];
        final anchor = anchors[id]!;
        final source = positions[id]!;
        final projection = projectGenealogyBranches(
          id,
          family.relatives,
          family.branches,
          const {},
        );
        final relatives = projection.items
            .where((item) => !item.pending)
            .toList();
        final parents = relatives
            .where((item) => item.relationship.isParent && isNew(item))
            .toList();
        if (parents.isNotEmpty) {
          var parentY = source.dy - generationGap;
          while (isOccupied(Offset(source.dx - parentGap, parentY)) ||
              isOccupied(Offset(source.dx + parentGap, parentY))) {
            parentY -= generationGap;
          }
          parentRow(source, parentY, parents, anchor: anchor, connected: true);
          rememberNodes();
        }
        drawSiblings(
          source,
          _relatives(relatives, GenealogyRelationship.sibling).where(isNew),
          anchor: anchor,
          connected: true,
        );
        rememberNodes();

        final branches = [
          ...buildGenealogyBranches(
            _relatives(relatives, GenealogyRelationship.partner),
            _relatives(relatives, GenealogyRelationship.child),
            family.relatives,
            rootId: id,
            drafts: const {},
            childParents: const {},
          ),
          ...projection.branches,
        ];
        final extraBranches = [
          for (final branch in branches)
            if ((branch.partner != null &&
                    isNew(branch.partner!) &&
                    !branch.previousPartner) ||
                branch.children.nonNulls.any(isNew))
              branch,
        ];
        final aligned = branches.where((branch) {
          final partner = branch.partner;
          final position = partner == null
              ? null
              : positions[genealogyMemberId(partner)];
          return position != null &&
              position.dx > source.dx &&
              position.dy == source.dy;
        }).firstOrNull;
        final alignedPartner = aligned?.partner;
        final alignedPosition = alignedPartner == null
            ? null
            : positions[genealogyMemberId(alignedPartner)];
        final halfSpan = alignedPosition == null
            ? coupleHalfSpan(extraBranches)
            : (alignedPosition.dx - source.dx) / 2;
        var rowY =
            source.dy +
            (aligned == null
                ? 0
                : partnerRowGap +
                      (aligned.children.isEmpty ? 0 : generationGap));
        for (final branch in extraBranches) {
          final partner =
              branch.previousPartner || branch.partner?.pending == true
              ? null
              : branch.partner;
          final children = branch.children.nonNulls
              .where(isNew)
              .where(
                (child) =>
                    child.parentIds?.contains(id) != false ||
                    (partner != null &&
                        child.parentIds!.contains(genealogyMemberId(partner))),
              )
              .toList();
          final partnerPosition = partner == null
              ? null
              : positions[genealogyMemberId(partner)];
          if (partnerPosition != null) {
            if (children.isEmpty) continue;
            final coupleY = source.dx < partnerPosition.dx
                ? partnerPosition.dy
                : source.dy;
            final middle = Offset(
              (source.dx + partnerPosition.dx) / 2,
              coupleY,
            );
            final childY = coupleY + generationGap;
            var childCenterX = middle.dx;
            final offsets = siblingOffsets(children);
            bool childRowOccupied() => offsets.any(
              (offset) => isOccupied(
                Offset(childCenterX + offset - offsets.last / 2, childY),
              ),
            );
            if (childRowOccupied()) {
              childCenterX = middle.dx - childSpacing - offsets.last / 2;
              while (childRowOccupied()) {
                childCenterX -= childSpacing;
              }
            }
            childrenRow(
              middle,
              childY,
              children,
              childCenterX: childCenterX,
              anchor: anchor,
              partner: partner,
              rootPosition: source,
              partnerPosition: partnerPosition,
              connected: true,
            );
          } else {
            if (partner == null && children.isEmpty) continue;
            var span = halfSpan;
            final childWidth = siblingOffsets(children).lastOrNull ?? 0;
            // Widen the union for descendants only while its rail is clear.
            // If the rail would cut through a family, start a new row below it.
            bool railBlocked() {
              final right = source.dx + 2 * span;
              final rail = Rect.fromLTRB(
                source.dx + 1,
                rowY - 6,
                right + 1,
                rowY + 6,
              );
              return circleClearances.any(
                    (circle) =>
                        circle.center.dx > source.dx &&
                        circle.center.dx < right + 84 &&
                        (circle.center.dy - rowY).abs() < 104,
                  ) ||
                  lines
                      .followedBy(pendingLines)
                      .any(
                        (line) =>
                            rail.overlaps(Rect.fromPoints(line.$1, line.$2)),
                      );
            }

            bool childrenBlocked() {
              if (children.isEmpty) return false;
              final center = source.dx + span;
              return circleClearances.any(
                (circle) =>
                    circle.center.dy > rowY &&
                    circle.center.dy < rowY + generationGap + 104 &&
                    (circle.center.dx - center).abs() < childWidth / 2 + 84,
              );
            }

            while (true) {
              if (railBlocked()) {
                rowY += generationGap;
                span = halfSpan;
              } else if (childrenBlocked()) {
                span += childSpacing;
              } else {
                break;
              }
            }
            final start = Offset(source.dx, rowY);
            final junction = start.translate(span, 0);
            final position = start.translate(2 * span, 0);
            if (start != source) lines.add((source, start));
            lines.add((start, position));
            node(
              position,
              'Pareja',
              item: partner,
              anchor: anchor,
              relationship: GenealogyRelationship.partner,
              connected: true,
            );
            childrenRow(
              junction,
              rowY + generationGap,
              children,
              anchor: anchor,
              partner: partner,
              rootPosition: start,
              partnerPosition: position,
              connected: true,
            );
            rowY += partnerRowGap + (children.isEmpty ? 0 : generationGap);
          }
          rememberNodes();
        }
      }
      if (rightEdge - leftEdge > viewportWidth && mainWidth < viewportWidth) {
        leftEdge -= (viewportWidth - mainWidth) / 2;
      }
    }
    return diagramContent();
  }

  Set<PersistentGenealogyBranch> _parentChildUnions(
    List<PersistentGenealogyBranch> branches,
  ) {
    final parentChildPairs = <(String, String)>{
      for (final branch in branches)
        for (final child in branch.children)
          for (final parent in [branch.root, branch.partner].nonNulls)
            if (child.parentIds?.contains(genealogyMemberId(parent)) != false)
              (genealogyMemberId(parent), genealogyMemberId(child)),
    };
    return {
      for (final branch in branches)
        if (branch.partner case final partner?)
          if (parentChildPairs.contains((
                genealogyMemberId(branch.root),
                genealogyMemberId(partner),
              )) ||
              parentChildPairs.contains((
                genealogyMemberId(partner),
                genealogyMemberId(branch.root),
              )))
            branch,
    };
  }

  ({
    List<GenealogyRelative> roots,
    Map<String, String> childBranches,
    Set<String> referencePartners,
  })
  _familyPlacements(List<PersistentGenealogyBranch> branches) {
    final ordered = [...branches]..sort((a, b) => a.id.compareTo(b.id));
    final parentChildUnions = _parentChildUnions(branches);
    final childBranches = <String, String>{};
    final layoutParents = <String, String>{};
    for (final branch in ordered) {
      for (final child in branch.children) {
        final id = genealogyMemberId(child);
        childBranches.putIfAbsent(id, () => branch.id);
        layoutParents.putIfAbsent(id, () => genealogyMemberId(branch.root));
      }
    }
    bool closesLayoutCycle(String root, String partner) {
      final visited = <String>{};
      for (
        String? id = root;
        id != null && visited.add(id);
        id = layoutParents[id]
      ) {
        if (id == partner) return true;
      }
      return false;
    }

    final primaryPartners = <String>{};
    final referencePartners = <String>{};
    for (final branch in ordered) {
      final partner = branch.partner;
      if (partner == null) continue;
      final id = genealogyMemberId(partner);
      if (parentChildUnions.contains(branch) ||
          childBranches.containsKey(id) ||
          closesLayoutCycle(genealogyMemberId(branch.root), id) ||
          !primaryPartners.add(id)) {
        referencePartners.add(branch.id);
      } else {
        layoutParents[id] = genealogyMemberId(branch.root);
      }
    }
    final roots = {
      for (final branch in ordered)
        if (!childBranches.containsKey(genealogyMemberId(branch.root)) &&
            !primaryPartners.contains(genealogyMemberId(branch.root)))
          genealogyMemberId(branch.root): branch.root,
    };
    return (
      roots: roots.values.toList()
        ..sort((a, b) => genealogyMemberId(a).compareTo(genealogyMemberId(b))),
      childBranches: childBranches,
      referencePartners: referencePartners,
    );
  }

  PersistentGenealogyBranch _orientUnion(
    PersistentGenealogyBranch branch, {
    bool partnerAnchorsFamily = false,
  }) {
    final partner = branch.partner;
    final initiator =
        branch.partnerInitiatorAnimalId ?? _partnerInitiators[branch.id];
    if (partner == null ||
        initiator != genealogyMemberId(partner) &&
            !(initiator == null && partnerAnchorsFamily)) {
      return branch;
    }
    return PersistentGenealogyBranch(
      id: branch.id,
      root: partner,
      partner: branch.root,
      pendingPartner: branch.pendingPartner,
      pendingParentProcess: branch.pendingParentProcess,
      pendingChildren: branch.pendingChildren,
      allowsChildWrites: branch.allowsChildWrites,
      children: branch.children,
      revision: branch.revision,
      partnershipEnded: branch.partnershipEnded,
      confirmedPartnerRequestId: branch.confirmedPartnerRequestId,
      partnerInitiatorAnimalId: initiator,
    );
  }

  List<PersistentGenealogyBranch> _sharedBranches(
    List<GenealogyRelative> tree,
    Map<String, ConnectedGenealogy> relatedFamilies,
  ) {
    if (_animal.isHistorical ||
        _parentDrafts.contains(null) ||
        _expandedAncestors.isNotEmpty ||
        _familyDrafts.entries.any(
          (entry) => entry.key != null && entry.value.isNotEmpty,
        )) {
      return const [];
    }
    final available =
        {
          for (final family in relatedFamilies.values)
            for (final branch in family.branches) branch.id: branch,
          for (final branch in _savedBranches) branch.id: branch,
        }..removeWhere(
          (_, branch) =>
              branch.partner == null &&
              branch.pendingPartner == null &&
              branch.children.isEmpty &&
              branch.pendingChildren.isEmpty,
        );
    final familyOwners = <String, int>{};
    final parentsWithChildren = <String>{};
    final descendants = <String>{};
    for (final branch in available.values) {
      final owner = genealogyMemberId(branch.root);
      familyOwners.update(owner, (count) => count + 1, ifAbsent: () => 1);
      if (branch.children.isNotEmpty) parentsWithChildren.add(owner);
      descendants.addAll(branch.children.map(genealogyMemberId));
    }
    final branches = [
      for (final branch in available.values)
        _orientUnion(
          branch,
          partnerAnchorsFamily:
              branch.partner != null &&
              familyOwners[genealogyMemberId(branch.root)] == 1 &&
              !descendants.contains(genealogyMemberId(branch.root)) &&
              parentsWithChildren.contains(genealogyMemberId(branch.partner!)),
        ),
    ];
    final hasKnownInitiator = branches.any(
      (branch) =>
          branch.partnerInitiatorAnimalId != null ||
          _partnerInitiators.containsKey(branch.id),
    );
    final placements = _familyPlacements(branches);
    if (branches.isEmpty ||
        !hasKnownInitiator &&
            placements.referencePartners.isEmpty &&
            !branches.any((branch) => branch.children.isNotEmpty)) {
      return const [];
    }
    if (placements.roots.isEmpty) return const [];
    if (placements.roots.length > 1 &&
        !branches.any((branch) {
          final partner = branch.partner;
          return (partner != null &&
                  placements.referencePartners.contains(branch.id) &&
                  (descendants.contains(genealogyMemberId(partner)) ||
                      familyOwners.containsKey(genealogyMemberId(partner)))) ||
              branch.children.any(
                (child) =>
                    placements.childBranches[genealogyMemberId(child)] !=
                    branch.id,
              );
        })) {
      return const [];
    }
    final byRoot = <String, List<PersistentGenealogyBranch>>{};
    final members = <String>{};
    bool isPendingLinkForExistingChild(
      PersistentGenealogyBranch branch,
      GenealogyRelative pending,
    ) =>
        branch.partner != null &&
        branch.children.length > 1 &&
        pending.relationship == GenealogyRelationship.child &&
        branch.children.any(
          (child) =>
              !child.pending &&
              genealogyMemberId(child) == genealogyMemberId(pending),
        );

    for (final branch in branches) {
      final ownerId = genealogyMemberId(branch.root);
      (byRoot[ownerId] ??= []).add(branch);
      members.add(ownerId);
      final partner = branch.partner;
      if (partner != null) members.add(genealogyMemberId(partner));
      final process = branch.pendingParentProcess;
      if (process?.status == 'PENDING' && branch.pendingPartner != null) {
        members.add(genealogyMemberId(branch.pendingPartner!));
      }
      if (branches.length == 1 &&
              partner == null &&
              branch.pendingPartner == null &&
              branch.children.length < 2 &&
              !hasKnownInitiator ||
          branch.partnershipEnded ||
          branch.pendingPartner != null &&
              (partner != null ||
                  branch.children.length == 1 && process == null) ||
          branch.pendingChildren.any(
            (pending) => !isPendingLinkForExistingChild(branch, pending),
          )) {
        return const [];
      }
      final partnerId = partner == null ? null : genealogyMemberId(partner);
      for (final child in branch.children) {
        final parents = child.parentIds;
        if (child.pending ||
            branches.length == 1 &&
                branch.children.length == 1 &&
                parents != null &&
                partnerId != null &&
                !parents.contains(partnerId) ||
            (parents != null &&
                !parents.contains(ownerId) &&
                (partnerId == null || !parents.contains(partnerId)))) {
          return const [];
        }
        members.add(genealogyMemberId(child));
      }
    }
    if (!members.contains(_animal.id) ||
        [
          ...tree,
          for (final family in relatedFamilies.values) ...family.relatives,
        ].any(
          (item) => item.pending
              ? !branches.any((branch) {
                  final candidate = branch.pendingPartner;
                  return (candidate != null &&
                          (candidate.id == item.id ||
                              item.familyBranchId == branch.id &&
                                  (item.relationship.isParent ||
                                      item.relationship ==
                                          GenealogyRelationship.partner) &&
                                  genealogyMemberId(item) ==
                                      genealogyMemberId(candidate))) ||
                      (item.familyBranchId == branch.id &&
                          isPendingLinkForExistingChild(branch, item));
                })
              : !members.contains(genealogyMemberId(item)),
        )) {
      return const [];
    }
    int branchOrder(PersistentGenealogyBranch a, PersistentGenealogyBranch b) {
      if (a.children.isEmpty != b.children.isEmpty) {
        return a.children.isEmpty ? 1 : -1;
      }
      return a.id.compareTo(b.id);
    }

    final ordered = <PersistentGenealogyBranch>[];
    void visit(String id) {
      final unions = byRoot.remove(id);
      if (unions == null) return;
      unions.sort((a, b) {
        final aReference = placements.referencePartners.contains(a.id);
        final bReference = placements.referencePartners.contains(b.id);
        if (aReference != bReference) return aReference ? 1 : -1;
        return branchOrder(a, b);
      });
      ordered.addAll(unions);
      for (final branch in unions) {
        if (branch.partner case final partner?
            when !placements.referencePartners.contains(branch.id)) {
          visit(genealogyMemberId(partner));
        }
        for (final child in branch.children) {
          final childId = genealogyMemberId(child);
          if (placements.childBranches[childId] == branch.id) visit(childId);
        }
      }
    }

    for (final root in placements.roots) {
      visit(genealogyMemberId(root));
    }
    return byRoot.isEmpty ? ordered : const [];
  }

  List<GenealogyRelative> _relatives(
    List<GenealogyRelative> items,
    GenealogyRelationship relationship,
  ) => items.where((item) => item.relationship == relationship).toList();

  Positioned _junction(
    Offset position,
    VoidCallback onPressed, {
    String label = 'Agregar parentesco',
  }) => Positioned(
    left: position.dx - 22,
    top: position.dy - 22,
    child: SizedBox.square(
      dimension: 44,
      child: _GenealogyBadge(onPressed: onPressed, label: label),
    ),
  );
}

class _GenealogyLines extends CustomPainter {
  final List<(Offset, Offset)> lines;
  final List<(Offset, Offset)> pendingLines;
  final List<Rect> circleClearances;
  final List<Rect> labelClearances;
  final double horizontalOffset;
  final double verticalOffset;
  const _GenealogyLines(
    this.lines,
    this.pendingLines,
    this.circleClearances,
    this.labelClearances,
    this.horizontalOffset,
    this.verticalOffset,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.greyMedio;
    final originalJunctions = {
      for (final (start, end) in lines) ...[start, end],
    };
    final horizontal = _mergeLines(horizontal: true);
    final vertical = _mergeLines(horizontal: false);
    canvas.save();
    canvas.translate(horizontalOffset, verticalOffset);
    final circles = Path();
    for (final circle in circleClearances) {
      // Leave a visible gap around nodes for solid and pending connections.
      circles.addOval(circle.inflate(7));
    }
    canvas.clipPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(
          Rect.fromLTWH(
            -horizontalOffset,
            -verticalOffset,
            size.width,
            size.height,
          ),
        ),
        circles,
      ),
    );
    for (final clearance in labelClearances) {
      canvas.clipRect(clearance, clipOp: ClipOp.difference, doAntiAlias: false);
    }
    for (final (start, end) in horizontal) {
      canvas.drawLine(start, end, paint);
    }
    // Break only the vertical stroke where two unrelated lines cross.
    for (final (left, right) in horizontal) {
      for (final (top, bottom) in vertical) {
        final crossing = Offset(top.dx, left.dy);
        if (crossing.dx > left.dx &&
            crossing.dx < right.dx &&
            crossing.dy > top.dy &&
            crossing.dy < bottom.dy &&
            !originalJunctions.contains(crossing)) {
          canvas.clipRect(
            Rect.fromCenter(center: crossing, width: 8, height: 14),
            clipOp: ClipOp.difference,
            doAntiAlias: false,
          );
        }
      }
    }
    for (final (start, end) in vertical) {
      canvas.drawLine(start, end, paint);
    }
    for (final (start, end) in pendingLines) {
      final delta = end - start;
      final length = delta.distance;
      if (length == 0) continue;
      final direction = delta / length;
      for (var offset = 0.0; offset < length; offset += 7) {
        canvas.drawLine(
          start + direction * offset,
          start + direction * (offset + 4).clamp(0.0, length).toDouble(),
          paint,
        );
      }
    }
    canvas.restore();
  }

  List<(Offset, Offset)> _mergeLines({required bool horizontal}) {
    final lanes = <double, List<(double, double)>>{};
    for (final (start, end) in lines) {
      final lane = horizontal ? start.dy : start.dx;
      if (lane != (horizontal ? end.dy : end.dx) || start == end) continue;
      final from = horizontal ? start.dx : start.dy;
      final to = horizontal ? end.dx : end.dy;
      (lanes[lane] ??= []).add(from < to ? (from, to) : (to, from));
    }
    final result = <(Offset, Offset)>[];
    for (final entry in lanes.entries) {
      final ranges = entry.value..sort((a, b) => a.$1.compareTo(b.$1));
      Offset point(double value) =>
          horizontal ? Offset(value, entry.key) : Offset(entry.key, value);
      var (start, end) = ranges.first;
      for (final (from, to) in ranges.skip(1)) {
        if (from > end) {
          result.add((point(start), point(end)));
          start = from;
          end = to;
        } else if (to > end) {
          end = to;
        }
      }
      result.add((point(start), point(end)));
    }
    return result;
  }

  @override
  bool shouldRepaint(_GenealogyLines oldDelegate) =>
      oldDelegate.lines != lines ||
      oldDelegate.pendingLines != pendingLines ||
      oldDelegate.circleClearances != circleClearances ||
      oldDelegate.labelClearances != labelClearances ||
      oldDelegate.horizontalOffset != horizontalOffset ||
      oldDelegate.verticalOffset != verticalOffset;
}

class _GenealogyCircle extends StatelessWidget {
  final String label;
  final Widget? picture;
  final Color? borderColor;
  final Color pictureBackground;
  final bool root;
  final String? matchId;
  final ValueListenable<String?> highlightedMember;
  final bool pending;
  final bool showMore;
  final VoidCallback? onTap;
  final VoidCallback? onBadge;

  const _GenealogyCircle({
    super.key,
    required this.label,
    required this.picture,
    required this.borderColor,
    required this.pictureBackground,
    required this.root,
    required this.matchId,
    required this.highlightedMember,
    required this.pending,
    required this.showMore,
    required this.onTap,
    required this.onBadge,
  });

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    fit: StackFit.expand,
    children: [
      Semantics(
        label: label,
        child: _withMatchOutline(
          Material(
            color: picture == null
                ? AppColors.primaryFrances
                : pictureBackground,
            shape: CircleBorder(
              side: borderColor != null || root
                  ? BorderSide(
                      color: borderColor ?? const Color(0xFFCDE7F7),
                      width: root ? 4 : 3,
                    )
                  : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: picture == null
                  ? Center(
                      child: Text(
                        label.replaceFirst('Progenitor', 'Prog.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                        ),
                      ),
                    )
                  : Padding(
                      padding: EdgeInsets.all(root ? 4 : 0),
                      child: ClipOval(child: picture),
                    ),
            ),
          ),
        ),
      ),
      if (onBadge != null || pending)
        Positioned(
          right: -8,
          bottom: -8,
          child: SizedBox.square(
            dimension: 36,
            child: _GenealogyBadge(
              pending: pending,
              showMore: showMore,
              onPressed: onBadge,
              label: pending
                  ? 'Confirmación pendiente'
                  : showMore
                  ? 'Opciones de $label'
                  : 'Agregar parentesco de $label',
            ),
          ),
        ),
    ],
  );

  Widget _withMatchOutline(Widget child) {
    if (matchId == null) return child;
    return ValueListenableBuilder<String?>(
      valueListenable: highlightedMember,
      child: child,
      builder: (context, highlightedId, child) => AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeInOut,
        foregroundDecoration: ShapeDecoration(
          shape: CircleBorder(
            side: BorderSide(
              color: highlightedId == matchId
                  ? AppColors.primaryFrances
                  : AppColors.primaryFrances.withAlpha(0),
              width: 4,
            ),
          ),
        ),
        child: child,
      ),
    );
  }
}

class _GenealogyBadge extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool pending;
  final bool showMore;
  final String label;

  const _GenealogyBadge({
    required this.onPressed,
    this.pending = false,
    this.showMore = false,
    this.label = 'Agregar parentesco',
  });

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    padding: EdgeInsets.zero,
    icon: Material(
      color: pending ? AppColors.greyBordes : AppColors.white,
      shape: const CircleBorder(),
      elevation: 3,
      child: SizedBox.square(
        dimension: 24,
        child: Icon(
          showMore ? Icons.more_horiz : Icons.add,
          color: pending ? AppColors.white : AppColors.primaryFrances,
          size: 18,
        ),
      ),
    ),
  );
}
