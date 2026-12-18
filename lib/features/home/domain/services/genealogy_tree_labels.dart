import '../entities/genealogy_family_branch.dart';
import '../repositories/animal_genealogy_repository.dart';

typedef _Role = GenealogyRelationship;

/// Labels describe paths from the selected animal. Link IDs belong to their
/// source tree, while registered and shared members have stable identities.
Map<String, Set<String>> genealogyTreeLabels(
  String root,
  List<GenealogyRelative> tree,
  Map<String, ConnectedGenealogy> families,
  Iterable<PersistentGenealogyBranch> branches,
  Map<String, List<GenealogyRelative>> childParents,
) {
  final edges = <String, Map<String, Set<_Role>>>{};
  void add(String a, String b, _Role role) {
    if (a == b) return;
    final forward = role.isParent ? _Role.parent : role;
    final reverse = switch (forward) {
      _Role.parent => _Role.child,
      _Role.child => _Role.parent,
      _ => forward,
    };
    ((edges[a] ??= {})[b] ??= {}).add(forward);
    ((edges[b] ??= {})[a] ??= {}).add(reverse);
  }

  void addTree(String owner, List<GenealogyRelative> links) {
    final ids = {for (final link in links) link.id: genealogyMemberId(link)};
    for (final link in links) {
      final anchor = link.anchorId;
      add(
        anchor == null ? owner : ids[anchor] ?? anchor,
        genealogyMemberId(link),
        link.relationship,
      );
    }
  }

  addTree(root, tree);
  for (final entry in families.entries) {
    addTree(entry.key, entry.value.relatives);
  }
  for (final child in tree) {
    for (final parent
        in childParents[child.id] ?? const <GenealogyRelative>[]) {
      add(genealogyMemberId(child), genealogyMemberId(parent), _Role.parent);
    }
  }
  for (final branch in branches) {
    final a = genealogyMemberId(branch.root);
    final partner = branch.partner ?? branch.pendingPartner;
    final b = partner == null ? null : genealogyMemberId(partner);
    if (b != null) add(a, b, _Role.partner);
    for (final child in [...branch.children, ...branch.pendingChildren]) {
      for (final parent in child.parentIds ?? [a, if (b != null) b]) {
        add(parent, genealogyMemberId(child), _Role.child);
      }
    }
  }

  final labels = <String, Set<String>>{};
  final distance = {root: 0};
  var layer = <String, Set<String>>{
    root: {''},
  };
  for (var depth = 1; layer.isNotEmpty; depth++) {
    final next = <String, Set<String>>{};
    for (final entry in layer.entries) {
      for (final edge in (edges[entry.key] ?? {}).entries) {
        if ((distance[edge.key] ?? depth) < depth) continue;
        distance[edge.key] = depth;
        for (final role in edge.value) {
          final step = switch (role) {
            _Role.parent => 'Progenitor',
            _Role.child => 'Cría',
            _Role.sibling => 'Hermano',
            _ => 'Pareja',
          };
          for (final previous in entry.value) {
            final label = switch ((previous, step)) {
              ('', _) => step,
              ('Progenitor', 'Progenitor') => 'Abuelo',
              ('Abuelo', 'Progenitor') => 'Bisabuelo',
              ('Cría', 'Cría') => 'Nieto',
              ('Nieto', 'Cría') => 'Bisnieto',
              ('Progenitor', 'Cría') => 'Hermano',
              ('Progenitor', 'Hermano') || ('Abuelo', 'Cría') => 'Tío',
              ('Hermano', 'Cría') => 'Sobrino',
              ('Tío', 'Cría') => 'Primo',
              _ => '$step de ${previous.toLowerCase()}',
            };
            (next[edge.key] ??= {}).add(label);
          }
        }
      }
    }
    labels.addAll(next);
    layer = next;
  }
  return labels;
}
