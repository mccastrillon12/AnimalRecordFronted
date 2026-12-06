import 'package:animal_record/features/home/domain/entities/create_animal_params.dart';
import 'package:animal_record/features/home/domain/entities/update_animal_params.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('create sends every animal name with capitalized words', () {
    const params = CreateAnimalParams(
      id: 'animal-1',
      name: 'juan pABLo',
      species: 'DOG',
      breed: 'Mestizo',
      sex: 'MALE',
      reproductiveStatus: 'INTACT',
      hasChip: false,
      isAssociationMember: false,
      temperament: [],
      diagnosis: [],
      ownerId: 'owner-1',
    );

    expect(params.toJson()['name'], 'Juan Pablo');
  });

  test('update sends every animal name with capitalized words', () {
    const params = UpdateAnimalParams(
      id: 'animal-1',
      name: 'mARIA jOSÉ',
      species: 'DOG',
      breed: 'Mestizo',
      sex: 'FEMALE',
      reproductiveStatus: 'STERILIZED',
      hasChip: false,
      isAssociationMember: false,
      temperament: [],
      diagnosis: [],
      ownerId: 'owner-1',
    );

    expect(params.toJson()['name'], 'Maria José');
    expect(params.toJson(), isNot(contains('deathDate')));
  });

  test('update sends an optional civil death date or clears it explicitly', () {
    Map<String, dynamic> update({String? date, bool clear = false}) =>
        UpdateAnimalParams(
          id: 'animal-1',
          name: 'Luna',
          species: 'DOG',
          breed: 'Mestizo',
          sex: 'FEMALE',
          reproductiveStatus: 'STERILIZED',
          hasChip: false,
          isAssociationMember: false,
          temperament: [],
          diagnosis: [],
          ownerId: 'owner-1',
          isActive: false,
          deactivationReason: 'Fallecimiento del paciente',
          deathDate: date,
          clearDeathDate: clear,
        ).toJson();

    expect(update(), isNot(contains('deathDate')));
    expect(update(date: '2026-11-01')['deathDate'], '2026-11-01');
    expect(update(clear: true), containsPair('deathDate', null));
  });
}
