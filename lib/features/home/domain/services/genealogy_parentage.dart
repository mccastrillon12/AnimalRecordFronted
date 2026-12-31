import '../entities/genealogy_family_branch.dart';
import '../repositories/animal_genealogy_repository.dart';

class GenealogyParentage {
  static const duplicate =
      'Un mismo animal no puede registrarse como padre y madre de una cría.';
  static const alreadyParent =
      'Este animal ya se encuentra registrado como progenitor de la cría.';
  static const cycle =
      'Un animal no puede ser su propio ancestro. Revisa las relaciones genealógicas registradas.';
  static const descendant =
      'Un animal no puede ser su propio descendiente. Revisa las relaciones genealógicas registradas.';
  static const fatherSex =
      'El animal seleccionado debe ser macho para registrarlo como padre.';
  static const motherSex =
      'El animal seleccionado debe ser hembra para registrarlo como madre.';

  static String selfMessage(GenealogyRelationship role) => switch (role) {
    GenealogyRelationship.father =>
      'Un animal no puede registrarse como su propio padre.',
    GenealogyRelationship.mother =>
      'Un animal no puede registrarse como su propia madre.',
    GenealogyRelationship.parent => cycle,
    GenealogyRelationship.child => descendant,
    GenealogyRelationship.partner => 'Un animal no puede ser su propia pareja.',
    GenealogyRelationship.sibling =>
      'Un animal no puede registrarse como su propio hermano.',
  };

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
    GenealogyRelationship? role,
  }) {
    if (parents.toSet().length != parents.length) return duplicate;
    if (role?.isParent == true &&
        parents.any((id) => _parents[child]?.contains(id) == true)) {
      return alreadyParent;
    }
    final pending = [...parents];
    final visited = <String>{};
    while (pending.isNotEmpty) {
      final id = pending.removeLast();
      if (id == child) {
        if (role != null && role.isParent && parents.contains(child)) {
          return selfMessage(role);
        }
        return role == GenealogyRelationship.child ? descendant : cycle;
      }
      if (visited.add(id)) pending.addAll(_parents[id] ?? const <String>{});
    }
    return null;
  }
}
