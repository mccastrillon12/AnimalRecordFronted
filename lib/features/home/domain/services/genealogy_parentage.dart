import '../entities/genealogy_family_branch.dart';
import '../repositories/animal_genealogy_repository.dart';

class GenealogyParentage {
  static const duplicate =
      'El mismo animal no puede ser padre y madre de una cría.';
  static const cycle =
      'Este vínculo haría que un animal fuera su propio ancestro.';
  final _parents = <String, Set<String>>{};

  void addFamily(String root, ConnectedGenealogy family) {
    final ids = {for (final r in family.relatives) r.id: genealogyMemberId(r)};
    for (final r in family.relatives) {
      final id = genealogyMemberId(r);
      final anchor = ids[r.anchorId] ?? r.anchorId ?? root;
      if (r.relationship.isParent) _add(anchor, id);
      if (r.relationship == GenealogyRelationship.child) {
        _add(id, anchor);
        final partner = r.familyPartnerId ?? r.familyPartner?.id;
        if (partner != null) _add(id, ids[partner] ?? partner);
      }
      for (final parent in r.parentIds ?? const <String>[]) {
        _add(id, ids[parent] ?? parent);
      }
    }
    for (final branch in family.branches) {
      for (final child in [...branch.children, ...branch.pendingChildren]) {
        final id = genealogyMemberId(child);
        final parents = child.parentIds;
        if (parents != null && parents.isNotEmpty) {
          for (final parent in parents) {
            _add(id, parent);
          }
        } else {
          _add(id, genealogyMemberId(branch.root));
          if (branch.partner case final partner?) {
            _add(id, genealogyMemberId(partner));
          }
        }
      }
    }
  }

  void _add(String child, String parent) =>
      (_parents[child] ??= {}).add(parent);

  String? validate(
    String child,
    List<String> parents, {
    bool addingParent = false,
  }) {
    if (parents.toSet().length != parents.length ||
        addingParent &&
            parents.any((id) => _parents[child]?.contains(id) == true)) {
      return duplicate;
    }
    final pending = [...parents];
    final visited = <String>{};
    while (pending.isNotEmpty) {
      final id = pending.removeLast();
      if (id == child) return cycle;
      if (visited.add(id)) pending.addAll(_parents[id] ?? const <String>{});
    }
    return null;
  }
}
