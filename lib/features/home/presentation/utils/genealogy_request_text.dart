import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';

String genealogyLinkAction(GenealogyRequest request) {
  final from = request.sourceName;
  final to = request.targetName;
  final child = request.familyChild?.child;
  if (request.initiatedByChild &&
      request.relationship != GenealogyRelationship.sibling) {
    return 'vincular a $to como progenitor de $from';
  }
  return switch (request.relationship) {
    GenealogyRelationship.partner when request.completionChild != null =>
      'vincular a $from y $to como pareja y a ${request.completionChild!.name} como su cría',
    GenealogyRelationship.partner => 'vincular a $from y $to como pareja',
    GenealogyRelationship.child
        when child != null &&
            child.relativeAnimalId != request.targetAnimalId =>
      'vincular a ${child.name} como cría de $from y $to',
    GenealogyRelationship.child => 'vincular a $to como cría de $from',
    GenealogyRelationship.sibling => 'vincular a $from y $to como hermanos',
    _ => 'vincular a $to como progenitor de $from',
  };
}
