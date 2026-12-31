import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';

String? genealogySpeciesError(Object error) => switch (error) {
  GenealogyWriteFailure.speciesMismatch =>
    'Los animales deben ser de la misma especie.',
  GenealogyWriteFailure.speciesUnknown =>
    'No se pudo verificar la especie de uno de los animales.',
  _ => null,
};
