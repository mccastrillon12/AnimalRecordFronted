import 'dart:async';

import 'package:animal_record/core/widgets/dropdowns/app_dropdown.dart';
import 'package:animal_record/features/catalogs/domain/entities/breed_entity.dart';
import 'package:animal_record/features/catalogs/domain/entities/catalog_item_entity.dart';
import 'package:animal_record/features/catalogs/domain/entities/species_entity.dart';
import 'package:animal_record/features/catalogs/presentation/cubit/catalogs_cubit.dart';
import 'package:animal_record/features/catalogs/presentation/cubit/catalogs_state.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_state.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_creation_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _AnimalCubit extends Mock implements AnimalCubit {}

class _CatalogsCubit extends Mock implements CatalogsCubit {}

void main() {
  testWidgets('filtra las razas bovinas y conserva la selección por ID', (
    tester,
  ) async {
    final animals = _AnimalCubit();
    final catalogs = _CatalogsCubit();
    const speciesId = 'bovine-id';
    const meat = CatalogItemEntity(id: 'meat-id', name: 'Carne');
    const milk = CatalogItemEntity(id: 'milk-id', name: 'Leche');
    const dual = CatalogItemEntity(id: 'dual-id', name: 'Doble propósito');
    const shared = BreedEntity(id: 'shared-id', name: 'Cebú');
    const renamed = BreedEntity(id: 'shared-id', name: 'Cebú seleccionado');
    const sameName = BreedEntity(id: 'other-id', name: 'Cebú seleccionado');
    final milkResponse = Completer<List<BreedEntity>>();
    final dualResponse = Completer<List<BreedEntity>>();
    when(() => animals.state).thenReturn(AnimalInitial());
    when(() => animals.stream).thenAnswer((_) => const Stream.empty());
    when(() => catalogs.state).thenReturn(CatalogsInitial());
    when(() => catalogs.stream).thenAnswer((_) => const Stream.empty());
    when(
      () => catalogs.species,
    ).thenReturn(const [SpeciesEntity(id: speciesId, name: 'Bovino')]);
    when(
      () => catalogs.animalPurposesForSpecies(speciesId),
    ).thenReturn(const [meat, milk, dual]);
    when(() => catalogs.adoptionSources).thenReturn(const []);
    when(() => catalogs.registrationAssociations).thenReturn(const []);
    when(() => catalogs.identificationTypes).thenReturn(const []);
    when(
      () =>
          catalogs.loadAnimalCatalogs(speciesId: speciesId, forceRefresh: true),
    ).thenAnswer((_) async {});
    when(
      () => catalogs.loadBreeds(speciesId, purposeId: meat.id),
    ).thenAnswer((_) async => const [shared]);
    when(
      () => catalogs.loadBreeds(speciesId, purposeId: milk.id),
    ).thenAnswer((_) => milkResponse.future);
    when(
      () => catalogs.loadBreeds(speciesId, purposeId: dual.id),
    ).thenAnswer((_) => dualResponse.future);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AnimalCubit>.value(value: animals),
          BlocProvider<CatalogsCubit>.value(value: catalogs),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(0.8)),
            child: child!,
          ),
          home: const Scaffold(body: AnimalCreationModal()),
        ),
      ),
    );
    await tester.tap(find.text('Bovino'));
    await tester.pumpAndSettle();

    AppDropdown<BreedEntity> breed() =>
        tester.widget(find.byType(AppDropdown<BreedEntity>));
    AppDropdown<CatalogItemEntity> purpose() =>
        tester.widget(find.byType(AppDropdown<CatalogItemEntity>));

    verify(
      () =>
          catalogs.loadAnimalCatalogs(speciesId: speciesId, forceRefresh: true),
    ).called(1);
    verifyNever(() => catalogs.loadBreeds(speciesId));
    expect(breed().enabled, isFalse);
    purpose().onChanged!(meat);
    await tester.pumpAndSettle();
    expect(breed().items, [shared]);
    expect(breed().onAddItem, isNull);
    breed().onChanged!(shared);
    await tester.pump();

    purpose().onChanged!(milk);
    await tester.pump();
    expect(breed().enabled, isFalse);
    purpose().onChanged!(dual);
    dualResponse.complete(const [renamed]);
    await tester.pumpAndSettle();
    expect(breed().value, renamed);

    milkResponse.complete(const [sameName]);
    await tester.pumpAndSettle();
    expect(breed().items, [renamed]);
    expect(breed().value, renamed);

    purpose().onChanged!(milk);
    await tester.pumpAndSettle();
    expect(breed().items, [sameName]);
    expect(breed().value, isNull);
    verify(() => catalogs.loadBreeds(speciesId, purposeId: milk.id)).called(2);
  });
}
