import '../../../../helpers/tooltip_finder.dart';
import 'dart:async';

import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/core/errors/failure.dart';
import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/layout/top_menu_overlay.dart';
import 'package:animal_record/features/home/domain/entities/animal_entity.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_state.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/navigation/home_section_navigation.dart';
import 'package:animal_record/features/home/presentation/pages/animal_detail_screen.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_card.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_family_icon_box.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_photo_edit.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:mocktail/mocktail.dart';

class _MockAnimalCubit extends Mock implements AnimalCubit {}

class _MockGenealogyRepository extends Mock
    implements AnimalGenealogyRepository {
  _MockGenealogyRepository() {
    when(
      () => familyBranches(any(), periodId: any(named: 'periodId')),
    ).thenAnswer((_) async => []);
  }

  @override
  GenealogyTreeReader beginTreeRead({GenealogyReadError? onError}) =>
      (animalId, {periodId, registeredOnly = false}) =>
          tree(animalId, periodId: periodId);
}

void main() {
  testWidgets('pending header follows updates from the animal list', (
    tester,
  ) async {
    final cubit = _MockAnimalCubit();
    final changes = StreamController<AnimalState>.broadcast();
    addTearDown(changes.close);
    when(() => cubit.state).thenReturn(AnimalInitial());
    when(() => cubit.stream).thenAnswer((_) => changes.stream);
    await tester.pumpWidget(
      BlocProvider<AnimalCubit>.value(
        value: cubit,
        child: const MaterialApp(
          home: AnimalDetailScreen(
            animal: AnimalModel(
              id: 'animal-1',
              name: 'Umi',
              code: 'AR-F025',
              family: 'Felino',
              transferStatus: 'PENDING',
            ),
          ),
        ),
      ),
    );
    expect(find.text('Pendiente'), findsOneWidget);
    changes.add(const AnimalsLoaded([_animalEntity]));
    await tester.pumpAndSettle();
    expect(find.text('Pendiente'), findsNothing);
  });
  testWidgets('opens genealogy from the last option in the animal profile', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final cubit = _MockAnimalCubit();
    when(() => cubit.state).thenReturn(AnimalInitial());
    when(() => cubit.stream).thenAnswer((_) => const Stream.empty());
    final genealogy = _MockGenealogyRepository();
    when(() => genealogy.tree(_animal.id)).thenAnswer((_) async => []);
    di.sl.registerSingleton<AnimalGenealogyRepository>(genealogy);
    addTearDown(() => di.sl.unregister<AnimalGenealogyRepository>());

    await tester.pumpWidget(
      BlocProvider<AnimalCubit>.value(
        value: cubit,
        child: const MaterialApp(home: AnimalDetailScreen(animal: _animal)),
      ),
    );
    final item = find.text('Genealogía');
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(item).dy,
      greaterThan(tester.getTopLeft(find.text('Resultados de laboratorio')).dy),
    );
    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(
      configuredTooltip('Agregar parentesco de ${_animal.name}'),
      findsOneWidget,
    );
    verify(() => genealogy.tree(_animal.id)).called(1);
  });

  testWidgets('active animal shows photo edit button and photo sources', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final animalCubit = _MockAnimalCubit();
    when(() => animalCubit.state).thenReturn(AnimalInitial());
    when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());

    await tester.pumpWidget(
      BlocProvider<AnimalCubit>.value(
        value: animalCubit,
        child: const MaterialApp(home: AnimalDetailScreen(animal: _animal)),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(AnimalCard),
        matching: find.byType(AnimalPhotoEditButton),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byType(AnimalPhotoEditButton));
    await tester.pumpAndSettle();

    expect(find.text('Foto del animal'), findsOneWidget);
    expect(find.text('Tomar foto'), findsOneWidget);
    expect(find.text('Elegir de la galería'), findsOneWidget);
    expect(find.text('Eliminar foto'), findsNothing);
  });

  testWidgets('inactive animal hides photo edit button', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final animalCubit = _MockAnimalCubit();
    when(() => animalCubit.state).thenReturn(AnimalInitial());
    when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());

    await tester.pumpWidget(
      BlocProvider<AnimalCubit>.value(
        value: animalCubit,
        child: const MaterialApp(
          home: AnimalDetailScreen(
            animal: AnimalModel(
              id: 'animal-1',
              name: 'Umi',
              code: 'AR-F025',
              family: 'Felino',
              isActive: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AnimalPhotoEditButton), findsNothing);
  });

  testWidgets('deleting photo requires confirmation and waits for success', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final animalCubit = _MockAnimalCubit();
    final changes = StreamController<AnimalState>.broadcast();
    addTearDown(changes.close);
    when(() => animalCubit.state).thenReturn(AnimalInitial());
    when(() => animalCubit.stream).thenAnswer((_) => changes.stream);
    final deletion = Completer<Failure?>();
    const animal = AnimalModel(
      id: 'animal-1',
      name: 'Umi',
      code: 'AR-F025',
      family: 'Felino',
      imageUrl: 'https://example.com/umi.jpg',
    );
    when(
      () => animalCubit.deleteProfilePicture(animal.toEntity()),
    ).thenAnswer((_) => deletion.future);

    await tester.pumpWidget(
      BlocProvider<AnimalCubit>.value(
        value: animalCubit,
        child: const MaterialApp(home: AnimalDetailScreen(animal: animal)),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(AnimalCard),
        matching: find.byType(CachedNetworkImage),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byType(AnimalPhotoEditButton));
    await tester.pumpAndSettle();
    expect(find.text('Eliminar foto'), findsOneWidget);

    await tester.tap(find.text('Eliminar foto'));
    await tester.pumpAndSettle();
    verifyNever(() => animalCubit.deleteProfilePicture(animal.toEntity()));

    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    verify(() => animalCubit.deleteProfilePicture(animal.toEntity())).called(1);
    expect(find.text('Foto eliminada exitosamente.'), findsNothing);
    expect(find.byType(CachedNetworkImage), findsOneWidget);

    const withoutPhoto = AnimalModel(
      id: 'animal-1',
      name: 'Umi',
      code: 'AR-F025',
      family: 'Felino',
    );
    changes.add(AnimalsLoaded([withoutPhoto.toEntity()]));
    deletion.complete(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(AnimalPhotoEditButton), findsOneWidget);
    expect(find.text('Foto eliminada exitosamente.'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AnimalCard),
        matching: find.byType(CachedNetworkImage),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(AnimalCard),
        matching: find.byType(SvgPicture),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('floating vaccination item opens the same animal screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final animalCubit = _MockAnimalCubit();
    when(
      () => animalCubit.state,
    ).thenReturn(const AnimalsLoaded([_animalEntity]));
    when(() => animalCubit.animals).thenReturn(const [_animalEntity]);
    when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());

    await tester.pumpWidget(
      BlocProvider<AnimalCubit>.value(
        value: animalCubit,
        child: MaterialApp(
          routes: {
            AppRoutes.animalVaccinations: (context) {
              final animal =
                  ModalRoute.of(context)!.settings.arguments as AnimalModel;
              return Scaffold(body: Text('vaccinations-${animal.id}'));
            },
          },
          home: const AnimalDetailScreen(animal: _animal),
        ),
      ),
    );
    await tester.pumpAndSettle();

    tester.widget<TopMenuOverlay>(find.byType(TopMenuOverlay)).onToggle();
    await tester.pumpAndSettle();
    final floatingVaccinations = find.descendant(
      of: find.byType(TopMenuOverlay),
      matching: find.text('Carné vacunas'),
    );
    await tester.tap(floatingVaccinations);
    await tester.pumpAndSettle();

    expect(find.text('vaccinations-animal-1'), findsOneWidget);
  });

  testWidgets('floating vaccination item opens the selector for many animals', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final animalCubit = _MockAnimalCubit();
    when(
      () => animalCubit.state,
    ).thenReturn(const AnimalsLoaded([_animalEntity, _secondAnimalEntity]));
    when(
      () => animalCubit.animals,
    ).thenReturn(const [_animalEntity, _secondAnimalEntity]);
    when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());

    await tester.pumpWidget(
      BlocProvider<AnimalCubit>.value(
        value: animalCubit,
        child: MaterialApp(
          routes: {
            AppRoutes.home: (context) {
              final arguments =
                  ModalRoute.of(context)!.settings.arguments!
                      as Map<String, dynamic>;
              return Scaffold(
                body: Text('home-${arguments[homeInitialSectionArgument]}'),
              );
            },
          },
          home: const AnimalDetailScreen(animal: _animal),
        ),
      ),
    );
    await tester.pumpAndSettle();

    tester.widget<TopMenuOverlay>(find.byType(TopMenuOverlay)).onToggle();
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(TopMenuOverlay),
        matching: find.text('Carné vacunas'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('home-vaccination_cards'), findsOneWidget);
  });

  testWidgets('always opens the clinical histories overview', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final animalCubit = _MockAnimalCubit();
    when(
      () => animalCubit.state,
    ).thenReturn(const AnimalsLoaded([_animalEntity]));
    when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());
    await tester.pumpWidget(
      BlocProvider<AnimalCubit>.value(
        value: animalCubit,
        child: MaterialApp(
          routes: {
            AppRoutes.animalClinicalHistory: (_) =>
                const Scaffold(body: Text('Ventana de historias clínicas')),
          },
          home: const AnimalDetailScreen(animal: _animal),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ayudas diagnósticas'), findsNothing);

    final historyItem = find.byKey(
      const Key('animal-clinical-history-menu-item'),
    );
    await tester.ensureVisible(historyItem);
    await tester.tap(historyItem);
    await tester.pumpAndSettle();

    expect(find.text('Ventana de historias clínicas'), findsOneWidget);
    expect(find.text('Enviar historia clínica'), findsNothing);
  });

  testWidgets('opens the reusable empty pages for diagnostic records', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final animalCubit = _MockAnimalCubit();
    when(
      () => animalCubit.state,
    ).thenReturn(const AnimalsLoaded([_animalEntity]));
    when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());
    await tester.pumpWidget(
      BlocProvider<AnimalCubit>.value(
        value: animalCubit,
        child: MaterialApp(
          routes: {
            AppRoutes.animalDiagnosticImages: (context) => Scaffold(
              body: Column(
                children: [
                  const Text('Listado de imágenes diagnósticas'),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cerrar listado'),
                  ),
                ],
              ),
            ),
            AppRoutes.animalLaboratoryResults: (_) =>
                const Scaffold(body: Text('Listado de resultados')),
          },
          home: AnimalDetailScreen(
            animal: _animal,
            hasMedicalDocuments: (_, _) async => false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final diagnosticImages = find.text('Imágenes diagnósticas');
    await tester.ensureVisible(diagnosticImages);
    await tester.tap(diagnosticImages);
    await tester.pumpAndSettle();

    expect(find.text('Actualmente no tiene archivos subidos'), findsOneWidget);
    expect(
      find.text(
        'Recopila todas las imágenes\n'
        'diagnósticas importantes del animal.',
      ),
      findsOneWidget,
    );
    expect(find.text('Continuar'), findsOneWidget);
    expect(find.text('Cancelar'), findsNothing);
    expect(find.byKey(const Key('close-animal-empty-feature')), findsOneWidget);
    final familyIconBox = find.byType(AnimalFamilyIconBox);
    expect(familyIconBox, findsOneWidget);
    expect(
      find.descendant(of: familyIconBox, matching: find.byType(SvgPicture)),
      findsOneWidget,
    );

    final contentRect = tester.getRect(
      find.byKey(const Key('animal-empty-feature-content')),
    );
    final titleRect = tester.getRect(find.text('Imágenes diagnósticas').last);
    final buttonRect = tester.getRect(
      find.ancestor(
        of: find.text('Continuar'),
        matching: find.byType(ElevatedButton),
      ),
    );
    final topGap = contentRect.top - titleRect.bottom;
    final bottomGap = buttonRect.top - contentRect.bottom;
    expect((topGap - bottomGap).abs(), lessThanOrEqualTo(8));

    final placeholder = tester.widget<Container>(
      find.byKey(const Key('animal-empty-feature-placeholder')),
    );
    final copy = tester.widget<ConstrainedBox>(
      find.byKey(const Key('animal-empty-feature-copy')),
    );
    final contentGap = tester.widget<SizedBox>(
      find.byKey(const Key('animal-empty-feature-content-gap')),
    );
    final textGap = tester.widget<SizedBox>(
      find.byKey(const Key('animal-empty-feature-text-gap')),
    );
    final mainText = tester.widget<Text>(
      find.text('Actualmente no tiene archivos subidos'),
    );
    final subText = tester.widget<Text>(
      find.text(
        'Recopila todas las imágenes\n'
        'diagnósticas importantes del animal.',
      ),
    );

    expect(placeholder.constraints?.maxWidth, 200);
    expect(copy.constraints.maxWidth, 360);
    expect(copy.constraints.maxWidth, isNot(placeholder.constraints?.maxWidth));
    expect(contentGap.height, 48);
    expect(textGap.height, 16);
    expect(mainText.style?.fontSize, AppTypography.body3.fontSize);
    expect(subText.style?.fontSize, AppTypography.body4.fontSize);

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(find.text('Listado de imágenes diagnósticas'), findsOneWidget);
    await tester.tap(find.text('Cerrar listado'));
    await tester.pumpAndSettle();

    final labResults = find.text('Resultados de laboratorio');
    await tester.ensureVisible(labResults);
    await tester.tap(labResults);
    await tester.pumpAndSettle();

    expect(find.text('Actualmente no tiene registros'), findsOneWidget);
    expect(
      find.text(
        'Aquí podrá encontrar todos los resultados de laboratorio que se '
        'suban del animal.',
      ),
      findsOneWidget,
    );
    expect(find.text('Continuar'), findsOneWidget);
    expect(find.text('Cancelar'), findsNothing);
    expect(find.byKey(const Key('close-animal-empty-feature')), findsOneWidget);

    final labContentRect = tester.getRect(
      find.byKey(const Key('animal-empty-feature-content')),
    );
    final labTitleRect = tester.getRect(
      find.text('Resultados de laboratorio').last,
    );
    final labButtonRect = tester.getRect(
      find.ancestor(
        of: find.text('Continuar'),
        matching: find.byType(ElevatedButton),
      ),
    );
    final labTopGap = labContentRect.top - labTitleRect.bottom;
    final labBottomGap = labButtonRect.top - labContentRect.bottom;
    expect((labTopGap - labBottomGap).abs(), lessThanOrEqualTo(8));

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(find.text('Listado de resultados'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens saved diagnostic and laboratory records directly', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final animalCubit = _MockAnimalCubit();
    when(
      () => animalCubit.state,
    ).thenReturn(const AnimalsLoaded([_animalEntity]));
    when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());

    await tester.pumpWidget(
      BlocProvider<AnimalCubit>.value(
        value: animalCubit,
        child: MaterialApp(
          routes: {
            AppRoutes.animalDiagnosticImages: (_) =>
                const Scaffold(body: Text('Listado diagnóstico guardado')),
            AppRoutes.animalLaboratoryResults: (_) =>
                const Scaffold(body: Text('Listado laboratorio guardado')),
          },
          home: AnimalDetailScreen(
            animal: _animal,
            hasMedicalDocuments: (_, _) async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final diagnosticImages = find.text('Imágenes diagnósticas');
    await tester.ensureVisible(diagnosticImages);
    await tester.tap(diagnosticImages);
    await tester.pumpAndSettle();

    expect(find.text('Listado diagnóstico guardado'), findsOneWidget);
    expect(find.text('Actualmente no tiene archivos subidos'), findsNothing);

    Navigator.of(
      tester.element(find.text('Listado diagnóstico guardado')),
    ).pop();
    await tester.pumpAndSettle();

    final laboratoryResults = find.text('Resultados de laboratorio');
    await tester.ensureVisible(laboratoryResults);
    await tester.tap(laboratoryResults);
    await tester.pumpAndSettle();

    expect(find.text('Listado laboratorio guardado'), findsOneWidget);
    expect(find.text('Actualmente no tiene registros'), findsNothing);
  });

  testWidgets(
    'shows the empty documents screen until a formula, order, or referral exists',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final animalCubit = _MockAnimalCubit();
      when(
        () => animalCubit.state,
      ).thenReturn(const AnimalsLoaded([_animalEntity]));
      when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());
      var hasDocuments = false;
      await tester.pumpWidget(
        BlocProvider<AnimalCubit>.value(
          value: animalCubit,
          child: MaterialApp(
            routes: {
              AppRoutes.animalDocuments: (_) => const Scaffold(
                body: Text('Listado de fórmulas, órdenes y remisiones'),
              ),
            },
            home: AnimalDetailScreen(
              animal: _animal,
              hasMedicalDocuments: (_, category) async =>
                  hasDocuments &&
                  category == MedicalDocumentCategory.medicalOrder,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final documents = find.text('Órdenes, fórmulas y remisiones');
      await tester.ensureVisible(documents);
      await tester.tap(documents);
      await tester.pumpAndSettle();

      expect(find.text('Fórmulas, órdenes y remisiones'), findsOneWidget);
      expect(find.text('Actualmente no tiene registros'), findsOneWidget);
      expect(
        find.text(
          'Aquí podrá encontrar todas las fórmulas, órdenes y remisiones '
          'médicas que se le han realizado al animal.',
        ),
        findsOneWidget,
      );
      expect(find.text('Continuar'), findsOneWidget);

      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Listado de fórmulas, órdenes y remisiones'),
        findsOneWidget,
      );

      Navigator.of(
        tester.element(find.text('Listado de fórmulas, órdenes y remisiones')),
      ).pop();
      await tester.pumpAndSettle();

      hasDocuments = true;
      final documentsAgain = find.text('Órdenes, fórmulas y remisiones');
      await tester.ensureVisible(documentsAgain);
      await tester.tap(documentsAgain);
      await tester.pumpAndSettle();

      expect(
        find.text('Listado de fórmulas, órdenes y remisiones'),
        findsOneWidget,
      );
      expect(find.text('Actualmente no tiene registros'), findsNothing);
    },
  );
}

const _animal = AnimalModel(
  id: 'animal-1',
  name: 'Umi',
  code: 'AR-F025',
  family: 'Felino',
);

const _animalEntity = AnimalEntity(
  id: 'animal-1',
  name: 'Umi',
  code: 'AR-F025',
  species: 'CAT',
  breed: 'Criollo',
  sex: 'FEMALE',
  reproductiveStatus: 'SPAYED',
  hasChip: false,
  isAssociationMember: false,
  temperament: [],
  diagnosis: [],
  ownerId: 'owner-1',
);

const _secondAnimalEntity = AnimalEntity(
  id: 'animal-2',
  name: 'Milo',
  code: 'AR-C026',
  species: 'DOG',
  breed: 'Criollo',
  sex: 'MALE',
  reproductiveStatus: 'NEUTERED',
  hasChip: false,
  isAssociationMember: false,
  temperament: [],
  diagnosis: [],
  ownerId: 'owner-1',
);
