import 'dart:async';

import 'package:animal_record/core/widgets/buttons/custom_radio_button.dart';
import 'package:animal_record/core/widgets/dropdowns/app_dropdown.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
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
  const speciesId = 'bovine-id';
  const meat = CatalogItemEntity(id: 'meat-id', name: 'Carne');
  const milk = CatalogItemEntity(id: 'milk-id', name: 'Leche');
  const dual = CatalogItemEntity(id: 'dual-id', name: 'Doble propósito');
  const shared = BreedEntity(id: 'shared-id', name: 'Cebú');
  const renamed = BreedEntity(id: 'shared-id', name: 'Cebú seleccionado');
  const sameName = BreedEntity(id: 'other-id', name: 'Cebú seleccionado');
  late _CatalogsCubit catalogs;
  late Completer<List<BreedEntity>> milkResponse, dualResponse;

  Future<void> openForm(WidgetTester tester, {bool rotate = false}) async {
    final animals = _AnimalCubit();
    catalogs = _CatalogsCubit();
    milkResponse = Completer<List<BreedEntity>>();
    dualResponse = Completer<List<BreedEntity>>();
    when(() => catalogs.temperaments).thenReturn(const []);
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
    if (rotate) {
      tester.view.physicalSize = const Size(800, 360);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bovino'));
    }
    await tester.tap(find.text('Bovino'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'el registro conserva los datos al girar y permite llegar a Guardar',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await openForm(tester, rotate: true);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      Finder barOf(String label) => find.ancestor(
        of: find.text(label),
        matching: find.byType(RawScrollbar),
      );
      expect(barOf('Macho'), findsOneWidget);
      tester
          .widget<AppDropdown<CatalogItemEntity>>(
            find.byType(AppDropdown<CatalogItemEntity>),
          )
          .onChanged!(meat);
      await tester.pumpAndSettle();
      tester
          .widget<AppDropdown<BreedEntity>>(
            find.byType(AppDropdown<BreedEntity>),
          )
          .onChanged!(shared);
      await tester.enterText(find.byType(EditableText).first, 'Luna');
      for (final radio in tester.widgetList<CustomRadioButton<String>>(
        find.byType(CustomRadioButton<String>),
      )) {
        if (['hembra', 'desconocido', 'no'].contains(radio.value)) {
          radio.onChanged!(radio.value);
        }
      }
      tester
          .widget<CustomRadioButton<bool>>(
            find.byType(CustomRadioButton<bool>).last,
          )
          .onChanged!(false);
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      final label = find.text('Diagnosticado con');
      expect(label, findsOneWidget);
      expect(barOf('Diagnosticado con'), findsNothing);
      final position = Scrollable.of(tester.element(label)).position;
      expect(position.maxScrollExtent, 0);
      await tester.drag(label, const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(position.pixels, 0);
      tester.view.physicalSize = const Size(800, 360);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Otro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otro'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(EditableText).last);
      await tester.enterText(find.byType(EditableText).last, 'Prueba');
      addTearDown(tester.view.resetViewInsets);
      tester.view.viewInsets = const FakeViewPadding(bottom: 190);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(EditableText).last);
      await tester.pumpAndSettle();
      expect(find.byType(EditableText).last.hitTestable(), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Guardar').hitTestable(), findsOneWidget);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.text('Prueba'), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 350);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(EditableText).last);
      await tester.pumpAndSettle();
      expect(find.byType(EditableText).last.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('filtra las razas bovinas y conserva la selección por ID', (
    tester,
  ) async {
    await openForm(tester);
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
