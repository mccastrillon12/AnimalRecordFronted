import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/domain/services/genealogy_parentage.dart';
import 'package:flutter_test/flutter_test.dart';

GenealogyRelative member(String id, {String? anchor}) => GenealogyRelative(
  id: 'link-$id',
  name: id,
  relativeAnimalId: id,
  anchorId: anchor,
  relationship: GenealogyRelationship.parent,
);

void main() {
  final graph = GenealogyParentage()
    ..addFamily('a', (
      relatives: [
        member('b'),
        member('c', anchor: 'link-b'),
      ],
      branches: [],
    ))
    ..addFamily('c', (
      relatives: [],
      branches: [
        PersistentGenealogyBranch(
          id: 'branch',
          root: member('d'),
          partner: member('e'),
          children: [member('c')],
          revision: '1',
        ),
      ],
    ));
  test('rejects direct and indirect cycles across connected trees', () {
    for (final id in ['a', 'b', 'c', 'd', 'e']) {
      expect(graph.validate(id, ['a']), GenealogyParentage.cycle);
    }
    expect(graph.validate('e', ['x', 'a']), GenealogyParentage.cycle);
  });
  test('rejects duplicate parent IDs without sex data', () {
    expect(
      graph.validate('a', ['b'], role: GenealogyRelationship.parent),
      GenealogyParentage.alreadyParent,
    );
    expect(graph.validate('x', ['a', 'a']), GenealogyParentage.duplicate);
  });
  test('explains cycles according to the selected role', () {
    expect(
      graph.validate('a', ['a'], role: GenealogyRelationship.father),
      'Un animal no puede registrarse como su propio padre.',
    );
    expect(
      graph.validate('a', ['a'], role: GenealogyRelationship.mother),
      'Un animal no puede registrarse como su propia madre.',
    );
    expect(
      graph.validate('c', ['a'], role: GenealogyRelationship.mother),
      GenealogyParentage.cycle,
    );
    expect(
      graph.validate('c', ['a'], role: GenealogyRelationship.child),
      GenealogyParentage.descendant,
    );
  });
  test('allows distinct parents sharing ancestors', () {
    final tree = GenealogyParentage()
      ..addFamily('a', (relatives: [member('c')], branches: []))
      ..addFamily('b', (relatives: [member('c')], branches: []));
    expect(tree.validate('x', ['a', 'b']), isNull);
  });
}
