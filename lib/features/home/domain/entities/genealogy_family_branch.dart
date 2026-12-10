import '../repositories/animal_genealogy_repository.dart';

typedef GenealogyFamilyBranch = ({
  String? id,
  GenealogyRelative? partner,
  bool previousPartner,
  List<GenealogyRelative?> children,
  bool persistent,
  bool pending,
});

// A registered animal keeps its ID when a pending link is accepted.
String childFamilyId(GenealogyRelative child) =>
    child.familyBranchId ?? child.relativeAnimalId ?? child.id;

String _partnerBranchId(GenealogyRelative partner) =>
    partner.familyBranchId ?? partner.id;

Map<String, GenealogyRelative> indexGenealogyPartners(
  Iterable<GenealogyRelative> partners,
) => {
  for (final partner in partners) ...{
    _partnerBranchId(partner): partner,
    partner.id: partner,
    if (partner.relativeAnimalId case final id?) id: partner,
  },
};

GenealogyRelative? _savedPartner(
  GenealogyRelative child,
  Map<String, GenealogyRelative> partners,
) =>
    partners[child.familyBranchId] ??
    partners[child.familyPartnerId] ??
    partners[child.familyPartner?.id];

GenealogyRelative? _confirmedPartner(
  String rootId,
  List<GenealogyRelative> parents,
  Map<String, GenealogyRelative> partners,
) {
  final other = parents
      .where(
        (parent) =>
            !parent.pending &&
            parent.relationship.isParent &&
            parent.relativeAnimalId != rootId,
      )
      .singleOrNull;
  if (other == null) return null;
  final partner = partners[other.relativeAnimalId ?? other.id];
  return partner?.pending == false ? partner : null;
}

List<GenealogyFamilyBranch> buildGenealogyBranches(
  List<GenealogyRelative> partners,
  List<GenealogyRelative> children,
  List<GenealogyRelative> tree, {
  required String rootId,
  required Map<String, GenealogyRelationship> drafts,
  required Map<String, List<GenealogyRelative>> childParents,
}) {
  final activePartners = indexGenealogyPartners(partners);
  final branchPartners = <String, GenealogyRelative?>{
    for (final partner in partners) _partnerBranchId(partner): partner,
  };
  final grouped = <String, List<GenealogyRelative>>{};
  for (final child in children) {
    final saved = child.familyPartner;
    final partnerId = child.familyPartnerId ?? saved?.id;
    final active =
        _savedPartner(child, activePartners) ??
        _confirmedPartner(
          rootId,
          childParents[child.id] ?? const [],
          activePartners,
        );
    final id = active == null
        ? child.familyBranchId ?? partnerId ?? childFamilyId(child)
        : _partnerBranchId(active);
    branchPartners.putIfAbsent(
      id,
      () => saved == null
          ? null
          : GenealogyRelative(
              id: saved.id,
              name: saved.name,
              relationship: GenealogyRelationship.partner,
              createdAt: saved.createdAt,
            ),
    );
    (grouped[id] ??= []).add(child);
  }
  // Older manual relatives recorded the known parent in anchorId.
  for (final child in tree) {
    final anchorId = child.anchorId;
    if (child.relationship == GenealogyRelationship.child &&
        child.familyPartner == null &&
        child.familyPartnerId == null &&
        child.familyBranchId == null &&
        anchorId != null &&
        activePartners.containsKey(anchorId)) {
      final id = _partnerBranchId(activePartners[anchorId]!);
      (grouped[id] ??= []).add(child);
    }
  }
  final childDraftIds = <String>{};
  for (final entry in drafts.entries) {
    final partner = activePartners[entry.key];
    final id = partner == null ? entry.key : _partnerBranchId(partner);
    branchPartners.putIfAbsent(id, () => null);
    if (entry.value == GenealogyRelationship.child) childDraftIds.add(id);
  }
  final ordered = branchPartners.keys.toList()
    ..sort((a, b) {
      DateTime? created(String id) {
        final partner = branchPartners[id]?.createdAt;
        final child = grouped[id]?.firstOrNull?.createdAt;
        return partner == null || child != null && child.isBefore(partner)
            ? child
            : partner;
      }

      final first = created(a);
      final second = created(b);
      if (first == null) return second == null ? 0 : 1;
      if (second == null) return -1;
      return first.compareTo(second);
    });
  return [
    for (final id in ordered)
      (
        id: id,
        partner: branchPartners[id],
        previousPartner:
            branchPartners[id] != null &&
            !activePartners.containsKey(branchPartners[id]!.id),
        persistent: false,
        pending: false,
        children: <GenealogyRelative?>[
          ...orderGenealogyChildren(grouped[id] ?? const <GenealogyRelative>[]),
          if (childDraftIds.contains(id)) null,
        ],
      ),
  ];
}

String genealogyMemberId(GenealogyRelative member) =>
    member.relativeAnimalId ?? member.memberId ?? member.id;

GenealogyRelative _branchRelative(
  GenealogyRelative member,
  List<GenealogyRelative> relatives, {
  required String branchId,
  GenealogyRelationship? relationship,
  bool readOnly = false,
}) {
  final role = relationship ?? member.relationship;
  final details = member.pending
      ? null
      : relatives
            .where(
              (relative) =>
                  !relative.pending &&
                  genealogyMemberId(relative) == genealogyMemberId(member) &&
                  (relative.relationship == role ||
                      role.isParent && relative.relationship.isParent),
            )
            .firstOrNull;
  return GenealogyRelative(
    id: member.id,
    memberId: member.memberId,
    relativeAnimalId: member.relativeAnimalId,
    name: member.name,
    relationship: details?.relationship ?? role,
    anchorId: details?.anchorId ?? member.anchorId,
    code: member.code ?? details?.code,
    isManual: member.isManual,
    readOnly: member.readOnly || readOnly,
    pending: member.pending,
    treeAnimalId: member.treeAnimalId ?? details?.treeAnimalId,
    familyBranchId: branchId,
    parentIds: member.parentIds,
    birthDate: details?.birthDate ?? member.birthDate,
    deathDate: details?.isAlive != null
        ? details!.deathDate
        : member.isAlive != null
        ? member.deathDate
        : details?.deathDate ?? member.deathDate,
    sex: details?.sex ?? member.sex,
    tutorName: member.tutorName ?? details?.tutorName,
    isAlive: details?.isAlive ?? member.isAlive,
    photoRevision: details?.photoRevision ?? member.photoRevision,
    profilePictureUrl: details?.profilePictureUrl ?? member.profilePictureUrl,
    approximateAgeMinMonths:
        details?.approximateAgeMinMonths ?? member.approximateAgeMinMonths,
    approximateAgeMaxMonths:
        details?.approximateAgeMaxMonths ?? member.approximateAgeMaxMonths,
  );
}

List<GenealogyRelative> orderGenealogyChildren(
  Iterable<GenealogyRelative> children,
) {
  int compareDate(DateTime? a, DateTime? b) {
    if (a == null) return b == null ? 0 : 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }

  return children.toList()..sort((a, b) {
    final birthOrder = compareDate(a.birthDate, b.birthDate);
    if (birthOrder != 0) return birthOrder;
    final entryOrder = compareDate(a.createdAt, b.createdAt);
    return entryOrder == 0 ? a.id.compareTo(b.id) : entryOrder;
  });
}

({List<GenealogyRelative> items, List<GenealogyFamilyBranch> branches})
projectGenealogyBranches(
  String rootId,
  List<GenealogyRelative> tree,
  List<PersistentGenealogyBranch> savedBranches,
  Map<String, GenealogyRelationship> childDrafts,
) {
  final displayedBranches = <GenealogyFamilyBranch>[];
  final represented = <(String, GenealogyRelationship)>{};
  final branchParents = <GenealogyRelative>[];
  for (final branch in savedBranches) {
    final root = branch.root;
    final partner = branch.partner;
    final currentIsRoot = genealogyMemberId(root) == rootId;
    final currentIsPartner = partner?.relativeAnimalId == rootId;
    if (currentIsRoot || currentIsPartner) {
      final other = currentIsRoot ? partner : root;
      final candidate = branch.pendingPartner;
      final pending = candidate != null;
      final visibleParentIds = {
        rootId,
        if (!branch.partnershipEnded && other != null) genealogyMemberId(other),
      };
      for (final child in branch.children) {
        represented.add((
          genealogyMemberId(child),
          GenealogyRelationship.child,
        ));
      }
      final pendingChildren = {
        for (final child in tree)
          if (child.pending &&
              child.familyBranchId == branch.id &&
              child.relationship == GenealogyRelationship.child)
            child.id: child,
        for (final child in branch.pendingChildren) child.id: child,
      };
      for (final member in [other, candidate].nonNulls) {
        represented.add((
          genealogyMemberId(member),
          GenealogyRelationship.partner,
        ));
      }
      final children = [
        for (final child in branch.children)
          if (child.parentIds?.any(visibleParentIds.contains) != false)
            _branchRelative(
              child,
              tree,
              branchId: branch.id,
              readOnly:
                  pending ||
                  (child.parentIds != null &&
                      !child.parentIds!.contains(rootId)),
            ),
        for (final child in pendingChildren.values)
          if (!branch.children.any(
            (member) => genealogyMemberId(member) == genealogyMemberId(child),
          ))
            _branchRelative(child, tree, branchId: branch.id),
      ];
      for (final child in children) {
        represented.add((
          genealogyMemberId(child),
          GenealogyRelationship.child,
        ));
      }
      if (branch.partnershipEnded && partner != null) {
        final retainedChildren = children
            .where((child) => child.parentIds?.contains(rootId) != false)
            .toList();
        if (retainedChildren.isEmpty) continue;
        displayedBranches.add((
          id: branch.id,
          partner: null,
          previousPartner: true,
          children: orderGenealogyChildren(retainedChildren),
          persistent: true,
          pending: false,
        ));
        continue;
      }
      final outgoingPartner = candidate == null
          ? null
          : tree
                .where(
                  (item) =>
                      item.pending &&
                      item.relationship == GenealogyRelationship.partner &&
                      item.relativeAnimalId == candidate.relativeAnimalId &&
                      (item.familyBranchId == branch.id ||
                          item.id == candidate.id),
                )
                .firstOrNull;
      final shownPartner = outgoingPartner ?? candidate ?? other;
      final hasChildDraft =
          !pending && childDrafts[branch.id] == GenealogyRelationship.child;
      if (shownPartner == null && children.isEmpty && !hasChildDraft) continue;
      displayedBranches.add((
        id: branch.id,
        partner: shownPartner == null
            ? null
            : _branchRelative(
                shownPartner,
                tree,
                branchId: branch.id,
                relationship: GenealogyRelationship.partner,
                readOnly: pending && outgoingPartner == null,
              ),
        previousPartner: false,
        children: [
          ...orderGenealogyChildren(children),
          if (hasChildDraft) null,
        ],
        persistent: true,
        pending: pending,
      ));
    } else {
      final child = branch.children
          .where((member) => member.relativeAnimalId == rootId)
          .firstOrNull;
      if (child == null) continue;
      for (final parent in [root, partner].nonNulls) {
        final id = genealogyMemberId(parent);
        if (child.parentIds != null && !child.parentIds!.contains(id)) {
          continue;
        }
        if (branchParents.any((item) => genealogyMemberId(item) == id)) {
          continue;
        }
        branchParents.add(
          _branchRelative(
            parent,
            tree,
            branchId: branch.id,
            relationship: GenealogyRelationship.parent,
            readOnly: branch.pendingPartner != null,
          ),
        );
      }
      if (branch.pendingPartner case final candidate?
          when partner == null &&
              child.parentIds?.contains(genealogyMemberId(root)) != false) {
        represented.add((
          genealogyMemberId(candidate),
          GenealogyRelationship.partner,
        ));
        branchParents.add(
          _branchRelative(
            candidate,
            tree,
            branchId: branch.id,
            relationship: GenealogyRelationship.parent,
          ),
        );
      }
    }
  }
  final items = [
    for (final item in tree)
      if (item.anchorId == null &&
          !represented.contains((genealogyMemberId(item), item.relationship)) &&
          (!item.relationship.isParent ||
              !branchParents.any(
                (parent) =>
                    genealogyMemberId(parent) == genealogyMemberId(item),
              )))
        item,
    ...branchParents,
  ];
  return (items: items, branches: displayedBranches);
}
