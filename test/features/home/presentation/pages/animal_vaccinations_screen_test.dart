import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'dart:async';
import 'package:dartz/dartz.dart' show Right;
import 'package:animal_record/features/home/domain/usecases/get_animal_by_id_usecase.dart';
import 'package:animal_record/features/home/presentation/navigation/dose_preview.dart';
import 'package:animal_record/features/home/presentation/pages/vaccination_card_screen.dart';

import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_shadows.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/animal_vaccinations_screen.dart';
import 'package:animal_record/features/home/presentation/pages/vaccination_group_detail_screen.dart';
import 'package:animal_record/core/widgets/dropdowns/app_multi_search_dropdown.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:animal_record/core/widgets/inputs/labeled_toggle.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:animal_record/features/medical_documents/domain/repositories/medical_documents_repository.dart';
import 'package:animal_record/features/medical_documents/domain/usecases/medical_document_usecases.dart';
import 'package:animal_record/features/medical_documents/presentation/mappers/vaccination_group_mapper.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/animal_medical_documents_cubit.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/medical_document_detail_cubit.dart';
import 'package:animal_record/features/medical_documents/presentation/widgets/medical_document_card.dart';
import 'package:animal_record/features/medical_documents/presentation/widgets/vaccination_reminder_fields.dart';
import 'package:animal_record/features/shared_files/domain/entities/shared_file_entity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import '../../../../helpers/medical_field_catalog_test_data.dart';

class MockAnimalMedicalDocumentsCubit extends Mock
    implements AnimalMedicalDocumentsCubit {}

class MockMedicalDocumentDetailCubit extends Mock
    implements MedicalDocumentDetailCubit {}

class _ReminderRepository extends Mock implements MedicalDocumentsRepository {}

class _Animals extends Mock implements AnimalCubit {}

class _AnimalLookup extends Mock implements GetAnimalByIdUseCase {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(registerMedicalFieldCatalogTestDependencies);
  tearDown(unregisterMedicalFieldCatalogTestDependencies);

  const animal = AnimalModel(
    id: 'animal-1',
    name: 'Brownie',
    code: 'AR-C012',
    family: 'Canino',
  );

  Widget withAnimal(BuildContext context, Widget? child) {
    final animals = _Animals();
    when(() => animals.animals).thenReturn([animal.toEntity()]);
    when(() => animals.stream).thenAnswer((_) => const Stream.empty());
    return BlocProvider<AnimalCubit>.value(value: animals, child: child);
  }

  testWidgets('agenda opens the matching vaccine history and certificate', (
    tester,
  ) async {
    final repository = _ReminderRepository();
    final lookup = _AnimalLookup();
    when(
      () => lookup(animal.id),
    ).thenAnswer((_) async => Right(animal.toEntity()));
    di.sl.registerSingleton<GetAnimalByIdUseCase>(lookup);
    di.sl.registerSingleton<GetAnimalMedicalDocumentsUseCase>(
      GetAnimalMedicalDocumentsUseCase(repository),
    );
    di.sl.registerSingleton<GetMedicalDocumentUseCase>(
      GetMedicalDocumentUseCase(repository),
    );
    addTearDown(() => di.sl.unregister<GetAnimalByIdUseCase>());
    addTearDown(() => di.sl.unregister<GetAnimalMedicalDocumentsUseCase>());
    addTearDown(() => di.sl.unregister<GetMedicalDocumentUseCase>());
    final docs = [
      for (final id in ['first', 'second'])
        _vaccinationDocument(
          id: id,
          vaccinationId: id,
          fields: {'name': 'Rabia'},
        ),
      _vaccinationDocument(
        id: 'other',
        vaccinationId: 'second',
        fields: {'name': 'Moquillo'},
      ),
    ];
    for (final doc in docs) {
      when(() => repository.getById(doc.id)).thenAnswer((_) async => doc);
    }
    when(
      () => repository.getByAnimal(
        animal.id,
        category: MedicalDocumentCategory.vaccinationCard,
        forceRefresh: true,
      ),
    ).thenAnswer((_) async => docs);
    final page = await loadAgendaDoseDestination((
      type: 'VACCINATION',
      animalId: animal.id,
      documentId: 'second',
      vaccinationId: 'second',
      recordId: null,
    ));
    await tester.pumpWidget(MaterialApp(builder: withAnimal, home: page!));
    await tester.pumpAndSettle();
    final detail = tester.widget<VaccinationGroupDetailScreen>(
      find.byType(VaccinationGroupDetailScreen),
    );
    expect(
      detail.group.applications.map((a) => a.document.id),
      unorderedEquals(['first', 'second']),
    );
    detail.onSend!();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<VaccinationCardScreen>(find.byType(VaccinationCardScreen))
          .selectedGroup,
      detail.group,
    );
  });

  testWidgets('vaccination reminder fields follow the review switch', (
    tester,
  ) async {
    final date = DateTime(2027, 3, 10);
    var enabled = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, setState) => VaccinationReminderFields(
              showDate: true,
              date: date,
              daysBefore: const [7],
              enabled: enabled,
              onEnabledChanged: (value) => setState(() => enabled = value),
              onDateChanged: (_) {},
              onDaysChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    final dateField = find.byType(CustomDateField);
    final intervals = find.byType(AppMultiSearchDropdown<int>);
    expect(tester.widget<CustomDateField>(dateField).value, date);
    expect(intervals, findsOneWidget);
    await tester.tap(find.byType(LabeledToggle));
    await tester.pumpAndSettle();
    expect(dateField, findsNothing);
    expect(intervals, findsNothing);
    await tester.tap(find.byType(LabeledToggle));
    await tester.pumpAndSettle();
    expect(tester.widget<CustomDateField>(dateField).value, date);
    expect(
      tester.widget<AppMultiSearchDropdown<int>>(intervals).selectedItems,
      [7],
    );
  });

  for (final hoursSinceUpload in [1, 49]) {
    testWidgets(
      'only the reminder switch is editable at ${hoursSinceUpload}h',
      (tester) async {
        final repository = _ReminderRepository();
        di.sl.registerSingleton<MedicalDocumentsRepository>(repository);
        addTearDown(() => di.sl.unregister<MedicalDocumentsRepository>());
        di.sl.registerSingleton<GetMedicalDocumentUseCase>(
          GetMedicalDocumentUseCase(repository),
        );
        addTearDown(() => di.sl.unregister<GetMedicalDocumentUseCase>());

        final updatedAt = DateTime.now().subtract(
          Duration(hours: hoursSinceUpload),
        );
        MedicalDocumentEntity document(bool enabled, int version) =>
            MedicalDocumentEntity(
              id: 'reminder-document',
              animalIds: [animal.id],
              originalFileName: 'rabia.pdf',
              mimeType: 'application/pdf',
              fileSize: 100,
              status: MedicalDocumentStatus.accepted,
              finalCategory: MedicalDocumentCategory.vaccinationCard,
              validatedExtraction: const MedicalDocumentExtractionEntity(
                documentType: MedicalDocumentCategory.vaccinationCard,
                issuer: {
                  'name': 'Alexander Martinez, DVM',
                  'clinic': 'AARDVARK ANIMAL CLINIC',
                  'professionalId': '11116',
                },
                vaccinations: [
                  MedicalDocumentItemEntity(
                    id: 'rabies',
                    fields: {'name': 'Rabia', 'nextDoseDate': '2027-03-10'},
                  ),
                ],
              ),
              updatedAt: updatedAt,
              canReplace: true,
              version: version,
              vaccinationReminders: [
                VaccinationReminder(
                  animalId: animal.id,
                  vaccinationId: 'rabies',
                  nextDoseDate: '2027-03-10',
                  daysBefore: const [7, 0],
                  enabled: enabled,
                ),
              ],
            );
        when(
          () => repository.setVaccinationReminderEnabled(
            'reminder-document',
            'rabies',
            documentVersion: 2,
            enabled: false,
          ),
        ).thenAnswer((_) async => document(false, 3));
        when(
          () => repository.setVaccinationReminderEnabled(
            'reminder-document',
            'rabies',
            documentVersion: 3,
            enabled: true,
          ),
        ).thenAnswer((_) async => document(true, 4));
        final reopenedDocument = Completer<MedicalDocumentEntity>();
        when(
          () => repository.getById('reminder-document'),
        ).thenAnswer((_) => reopenedDocument.future);

        final group = groupVaccinations(
          [document(true, 2)],
          medicalFieldCatalogTestData(MedicalDocumentCategory.vaccinationCard),
        ).single;
        await tester.pumpWidget(
          MaterialApp(
            home: VaccinationGroupDetailScreen(
              animalId: animal.id,
              group: group,
              documentsLoaded: true,
              onSend: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        final toggle = find.byType(LabeledToggle);
        await tester.ensureVisible(toggle);
        expect(tester.widget<LabeledToggle>(toggle).value, isTrue);
        expect(find.byType(CustomDateField), findsNothing);
        expect(find.text('10/03/2027'), findsOneWidget);
        final dropdown = tester.widget<AppMultiSearchDropdown<int>>(
          find.byType(AppMultiSearchDropdown<int>),
        );
        expect(dropdown.enabled, isFalse);
        expect(dropdown.selectedItems, [7, 0]);
        expect(
          tester.getBottomLeft(find.text('11116')).dy,
          lessThan(tester.getTopLeft(find.text('Recordar próxima dosis')).dy),
        );

        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(tester.widget<LabeledToggle>(toggle).value, isFalse);
        expect(find.byType(AppMultiSearchDropdown<int>), findsNothing);
        expect(find.text('10/03/2027'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          MaterialApp(
            home: VaccinationGroupDetailScreen(
              animalId: animal.id,
              group: group,
              onSend: () {},
            ),
          ),
        );
        await tester.pump();
        expect(find.text('10/03/2027'), findsOneWidget);
        expect(toggle, findsNothing);
        reopenedDocument.complete(document(false, 3));
        await tester.pumpAndSettle();
        expect(tester.widget<LabeledToggle>(toggle).value, isFalse);

        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(tester.widget<LabeledToggle>(toggle).value, isTrue);
        expect(
          tester
              .widget<AppMultiSearchDropdown<int>>(
                find.byType(AppMultiSearchDropdown<int>),
              )
              .selectedItems,
          [7, 0],
        );
      },
    );
  }

  testWidgets('renders the empty vaccinations record without cards', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final documentsCubit = MockAnimalMedicalDocumentsCubit();
    when(() => documentsCubit.state).thenReturn(
      const AnimalMedicalDocumentsLoaded(
        [],
        category: MedicalDocumentCategory.vaccinationCard,
      ),
    );
    when(() => documentsCubit.stream).thenAnswer((_) => const Stream.empty());

    await tester.pumpWidget(
      BlocProvider<AnimalMedicalDocumentsCubit>.value(
        value: documentsCubit,
        child: const MaterialApp(
          home: AnimalVaccinationsScreen(animal: animal),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ver carné'), findsOneWidget);
    final viewCardCenter = tester.getCenter(
      find.byKey(const Key('view-vaccination-card-button')),
    );
    final closeCenter = tester.getCenter(
      find.byKey(const Key('close-vaccinations-button')),
    );
    expect(viewCardCenter.dy, closeCenter.dy);
    expect(find.text('Carné de vacunas'), findsOneWidget);
    final panelTop = tester.getTopLeft(
      find.byKey(const Key('vaccinations-panel')),
    );
    final titleTop = tester.getTopLeft(
      find.byKey(const Key('vaccinations-title')),
    );
    expect(titleTop.dy - panelTop.dy, 80);
    final title = tester.widget<Text>(
      find.byKey(const Key('vaccinations-title')),
    );
    expect(title.style?.fontSize, 16);
    expect(title.style?.fontWeight, FontWeight.w600);
    expect(title.style?.fontFamily, AppTypography.body1.fontFamily);
    expect(find.text('Verifica que las vacunas estén al día'), findsOneWidget);
    expect(find.textContaining('Brownie', findRichText: true), findsOneWidget);
    expect(find.textContaining('AR-C012', findRichText: true), findsOneWidget);
    final identification = tester.widget<Text>(
      find.byKey(const Key('vaccinations-animal-identification')),
    );
    final identificationSpan = identification.textSpan! as TextSpan;
    final nameSpan = identificationSpan.children!.first as TextSpan;
    expect(nameSpan.style?.fontSize, 14);
    expect(nameSpan.style?.fontWeight, FontWeight.w600);
    expect(identificationSpan.style?.fontSize, 14);
    expect(identificationSpan.style?.fontWeight, FontWeight.w400);
    expect(identification.maxLines, 1);
    expect(find.byKey(const Key('vaccinations-search-field')), findsOneWidget);
    expect(find.byKey(const Key('vaccinations-sort-button')), findsOneWidget);
    final sortButton = tester.widget<Container>(
      find
          .descendant(
            of: find.byKey(const Key('vaccinations-sort-button')),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((sortButton.decoration! as BoxDecoration).boxShadow, const [
      AppShadows.card,
    ]);
    final listGap = tester.widget<SizedBox>(
      find.byKey(const Key('vaccinations-list-gap')),
    );
    expect(listGap.height, 24);
    expect(find.text('El registro de vacunas está vacío'), findsOneWidget);
    expect(
      find.text('Aquí se podrán visualizar las vacunas que se creen.'),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('animal-document-upload-menu')),
      findsOneWidget,
    );
    expect(find.text('Rabia'), findsNothing);
    expect(find.text('Moquillo canino'), findsNothing);
    expect(find.text('Parvovirus'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('groups vaccines without translating backend content', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final documentsCubit = MockAnimalMedicalDocumentsCubit();
    when(() => documentsCubit.state).thenReturn(
      AnimalMedicalDocumentsLoaded([
        _vaccinationDocument(
          id: 'rabies-en',
          vaccinationId: 'rabies-1',
          fields: const {
            'name': 'Rabies',
            'applicationDate': 'June 10, 2024',
            'nextDoseDate': 'June 10, 2025',
          },
        ),
        _vaccinationDocument(
          id: 'rabies-es',
          vaccinationId: 'rabies-2',
          description: 'Refuerzo anual',
          fields: const {
            'name': 'Rabia',
            'applicationDate': '10/27/2025',
            'nextDoseDate': '10/27/2028',
          },
        ),
        _vaccinationDocument(
          id: 'distemper-en',
          vaccinationId: 'distemper-1',
          fields: const {
            'name': 'CANINE DISTEMPER',
            'applicationDate': 'May 1, 2025',
          },
        ),
      ], category: MedicalDocumentCategory.vaccinationCard),
    );
    when(() => documentsCubit.stream).thenAnswer((_) => const Stream.empty());

    await tester.pumpWidget(
      BlocProvider<AnimalMedicalDocumentsCubit>.value(
        value: documentsCubit,
        child: const MaterialApp(
          home: AnimalVaccinationsScreen(animal: animal),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rabia'), findsOneWidget);
    expect(find.text('Canine distemper'), findsOneWidget);
    expect(find.text('CANINE DISTEMPER'), findsNothing);
    expect(find.text('27/10/2025'), findsOneWidget);
    expect(find.text('27/10/2028'), findsOneWidget);
    expect(find.text('Última aplicación:'), findsNWidgets(2));
    expect(find.text('Fecha de aplicación:'), findsNothing);
    expect(find.text('Próxima dosis:'), findsOneWidget);
    expect(find.text('Descripción:'), findsNothing);
    expect(find.text('Refuerzo anual'), findsNothing);
    for (final finder in [
      find.text('Rabia'),
      find.text('27/10/2025'),
      find.text('27/10/2028'),
      find.text('Próxima dosis:'),
    ]) {
      final text = tester.widget<Text>(finder);
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);
    }
    final rabiesCard = find.byKey(const Key('vaccination-group-rabies'));
    final lastApplicationLabel = find.descendant(
      of: rabiesCard,
      matching: find.text('Última aplicación:'),
    );
    final nextDoseLabel = find.descendant(
      of: rabiesCard,
      matching: find.text('Próxima dosis:'),
    );
    expect(
      tester.getTopLeft(lastApplicationLabel).dx,
      tester.getTopLeft(find.text('Rabia')).dx,
    );
    expect(
      tester.getTopLeft(nextDoseLabel).dx,
      tester.getTopLeft(find.text('Rabia')).dx,
    );
    expect(
      tester.getTopLeft(find.text('27/10/2025')).dx,
      tester.getTopLeft(find.text('27/10/2028')).dx,
    );
    expect(
      tester.getTopLeft(find.text('27/10/2025')).dx,
      greaterThan(tester.getTopRight(lastApplicationLabel).dx),
    );
    expect(
      tester.getCenter(find.text('Próxima dosis:')).dy,
      tester.getCenter(find.text('27/10/2028')).dy,
    );
    expect(find.byKey(const Key('vaccination-group-rabies')), findsOneWidget);
    expect(
      find.byKey(const Key('vaccination-group-distemper')),
      findsOneWidget,
    );
    final vaccineCardFinder = find.byKey(const Key('vaccination-group-rabies'));
    expect(tester.widget(vaccineCardFinder), isA<MedicalDocumentCard>());
    final vaccineCard = tester.widget<Container>(
      find
          .descendant(of: vaccineCardFinder, matching: find.byType(Container))
          .first,
    );
    expect((vaccineCard.decoration! as BoxDecoration).boxShadow, const [
      AppShadows.card,
    ]);
    final distemperCard = find.byKey(const Key('vaccination-group-distemper'));
    expect(
      tester.getTopLeft(rabiesCard).dy,
      lessThan(tester.getTopLeft(distemperCard).dy),
    );

    await tester.tap(find.byKey(const Key('vaccinations-sort-button')));
    await tester.pump();
    expect(
      tester.getTopLeft(distemperCard).dy,
      lessThan(tester.getTopLeft(rabiesCard).dy),
    );

    await tester.enterText(
      find.byKey(const Key('vaccinations-search-field')),
      'Rabies',
    );
    await tester.pump();
    expect(find.text('Rabia'), findsOneWidget);
    expect(find.text('Moquillo canino'), findsNothing);

    expect(tester.takeException(), isNull);
  });

  testWidgets('shows editing controls only on doses inside the 48-hour window', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final documentsCubit = MockAnimalMedicalDocumentsCubit();
    when(() => documentsCubit.state).thenReturn(
      AnimalMedicalDocumentsLoaded([
        _vaccinationDocument(
          id: 'editable-rabies',
          vaccinationId: 'rabies-1',
          fields: const {
            'name': 'Rabia',
            'applicationDate': 'October 15, 2026',
          },
          canReplace: true,
          updatedAt: DateTime.now().subtract(const Duration(hours: 47)),
        ),
        _vaccinationDocument(
          id: 'expired-rabies',
          vaccinationId: 'rabies-2',
          fields: const {
            'name': 'Rabia',
            'applicationDate': 'October 12, 2026',
          },
          canReplace: true,
          updatedAt: DateTime.now().subtract(const Duration(hours: 49)),
        ),
      ], category: MedicalDocumentCategory.vaccinationCard),
    );
    when(() => documentsCubit.stream).thenAnswer((_) => const Stream.empty());

    await tester.pumpWidget(
      BlocProvider<AnimalMedicalDocumentsCubit>.value(
        value: documentsCubit,
        child: MaterialApp(
          builder: withAnimal,
          home: AnimalVaccinationsScreen(animal: animal),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('vaccination-group-rabies')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(
        const Key('medical-document-editing-controls-editable-rabies'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const Key(
          'medical-document-edit-expiration-expired-rabies-1-inline-expiration',
        ),
      ),
      findsNothing,
    );
    expect(find.text('Continuar editando'), findsOneWidget);
    expect(find.text('Eliminar archivo'), findsOneWidget);
    expect(find.textContaining('Modo edición expira en:'), findsOneWidget);
    final editableRecord = find.byKey(
      const Key('vaccination-record-editable-rabies-0'),
    );
    final vaccineName = find.descendant(
      of: editableRecord,
      matching: find.text('Rabia'),
    );
    final expiration = find.descendant(
      of: editableRecord,
      matching: find.byKey(
        const Key(
          'medical-document-edit-expiration-editable-rabies-0-inline-expiration',
        ),
      ),
    );
    expect(
      tester.getTopLeft(expiration).dy,
      greaterThan(tester.getBottomLeft(vaccineName).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('edits and deletes an eligible vaccination dose', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final document = _vaccinationDocument(
      id: 'editable-dose',
      vaccinationId: 'rabies-editable',
      fields: const {'name': 'Rabia', 'applicationDate': 'October 15, 2026'},
      canReplace: true,
      updatedAt: DateTime.now().subtract(const Duration(hours: 1)),
    );
    final documentsCubit = MockAnimalMedicalDocumentsCubit();
    when(() => documentsCubit.state).thenReturn(
      AnimalMedicalDocumentsLoaded([
        document,
      ], category: MedicalDocumentCategory.vaccinationCard),
    );
    when(() => documentsCubit.stream).thenAnswer((_) => const Stream.empty());
    when(
      () => documentsCubit.load(
        'animal-1',
        category: MedicalDocumentCategory.vaccinationCard,
      ),
    ).thenAnswer((_) async {});

    final detailCubit = MockMedicalDocumentDetailCubit();
    when(
      () => detailCubit.state,
    ).thenReturn(const MedicalDocumentDetailState());
    when(() => detailCubit.stream).thenAnswer((_) => const Stream.empty());
    when(
      () => detailCubit.ensureCanEdit(document, animalId: animal.id),
    ).thenAnswer((_) async => true);
    when(() => detailCubit.close()).thenAnswer((_) async {});
    when(
      () => detailCubit.loadRelatedDocuments('editable-dose'),
    ).thenAnswer((_) async => [document]);
    when(() => detailCubit.loadOriginalFile(document)).thenAnswer(
      (_) async => const SharedFileEntity(
        path: 'vacuna.pdf',
        name: 'vacuna.pdf',
        mimeType: 'application/pdf',
        type: SharedFileType.pdf,
      ),
    );
    when(
      () => detailCubit.deleteDocument(
        animalId: 'animal-1',
        documentId: 'editable-dose',
        documentVersion: 1,
      ),
    ).thenAnswer((_) async => true);
    di.sl.unregister<MedicalDocumentDetailCubit>();
    di.sl.registerFactory<MedicalDocumentDetailCubit>(() => detailCubit);

    await tester.pumpWidget(
      MaterialApp(
        builder: withAnimal,
        routes: {
          AppRoutes.sharedFileUpload: (_) =>
              const Scaffold(body: Center(child: Text('Edición de la dosis'))),
        },
        home: BlocProvider<AnimalMedicalDocumentsCubit>.value(
          value: documentsCubit,
          child: const AnimalVaccinationsScreen(animal: animal),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('vaccination-group-rabies')));
    await tester.pumpAndSettle();

    final continueButton = find.byKey(
      const Key('medical-document-continue-editing-editable-dose'),
    );
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();

    expect(find.text('Edición de la dosis'), findsOneWidget);
    verify(() => detailCubit.loadRelatedDocuments('editable-dose')).called(1);
    verify(() => detailCubit.loadOriginalFile(document)).called(1);

    Navigator.of(tester.element(find.text('Edición de la dosis'))).pop();
    await tester.pumpAndSettle();

    final deleteButton = find.byKey(
      const Key('medical-document-delete-file-editable-dose'),
    );
    await tester.ensureVisible(deleteButton);
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    expect(find.text('¿Desea eliminar el archivo?'), findsOneWidget);

    await tester.tap(find.text('Sí'));
    await tester.pumpAndSettle();
    // Let the deletion success message dismiss before disposing the page.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    verify(
      () => detailCubit.deleteDocument(
        animalId: 'animal-1',
        documentId: 'editable-dose',
        documentVersion: 1,
      ),
    ).called(1);
    verify(
      () => documentsCubit.load(
        'animal-1',
        category: MedicalDocumentCategory.vaccinationCard,
      ),
    ).called(1);
    expect(find.byKey(const Key('vaccinations-panel')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'shows a document archived as vaccination with another extraction',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final documentsCubit = MockAnimalMedicalDocumentsCubit();
      when(() => documentsCubit.state).thenReturn(
        const AnimalMedicalDocumentsLoaded([
          MedicalDocumentEntity(
            id: 'overridden-prescription',
            description: 'No mostrar en carné de vacunación',
            animalIds: ['animal-1'],
            originalFileName: 'formula-brownie.pdf',
            mimeType: 'application/pdf',
            fileSize: 100,
            status: MedicalDocumentStatus.accepted,
            finalCategory: MedicalDocumentCategory.vaccinationCard,
            validatedExtraction: MedicalDocumentExtractionEntity(
              documentType: MedicalDocumentCategory.prescription,
              rawExtraction: {
                'documentType': 'PRESCRIPTION',
                'medications': [
                  {'name': 'Medicamento completo'},
                ],
              },
            ),
            version: 1,
          ),
        ], category: MedicalDocumentCategory.vaccinationCard),
      );
      when(() => documentsCubit.stream).thenAnswer((_) => const Stream.empty());

      await tester.pumpWidget(
        BlocProvider<AnimalMedicalDocumentsCubit>.value(
          value: documentsCubit,
          child: const MaterialApp(
            home: AnimalVaccinationsScreen(animal: animal),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('medical-document-card-overridden-prescription')),
        findsOneWidget,
      );
      expect(find.text('Adjunto: Carnet de vacunación'), findsOneWidget);
      expect(find.text('formula-brownie.pdf'), findsOneWidget);
      expect(find.text('Descripción:'), findsNothing);
      expect(find.text('No mostrar en carné de vacunación'), findsNothing);
      expect(find.text('El registro de vacunas está vacío'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'opens an unclassified vaccination in the certificate and animal card',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final documentsCubit = MockAnimalMedicalDocumentsCubit();
      when(() => documentsCubit.state).thenReturn(
        const AnimalMedicalDocumentsLoaded([
          MedicalDocumentEntity(
            id: 'unclassified-vaccination',
            animalIds: ['animal-1'],
            originalFileName: 'vacuna-sin-clasificar.pdf',
            mimeType: 'application/pdf',
            fileSize: 100,
            status: MedicalDocumentStatus.accepted,
            finalCategory: MedicalDocumentCategory.vaccinationCard,
            validatedExtraction: MedicalDocumentExtractionEntity(
              documentType: MedicalDocumentCategory.other,
            ),
            version: 1,
          ),
        ], category: MedicalDocumentCategory.vaccinationCard),
      );
      when(() => documentsCubit.stream).thenAnswer((_) => const Stream.empty());

      await tester.pumpWidget(
        BlocProvider<AnimalMedicalDocumentsCubit>.value(
          value: documentsCubit,
          child: const MaterialApp(
            home: AnimalVaccinationsScreen(animal: animal),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final card = find.byKey(
        const Key('vaccination-group-unclassified-unclassified-vaccination'),
      );
      expect(card, findsOneWidget);
      expect(find.text('Vacuna no identificada'), findsOneWidget);

      await tester.tapAt(tester.getTopLeft(card) + const Offset(30, 30));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('export-vaccination-group')), findsOneWidget);
      expect(find.text('Enviar'), findsOneWidget);

      await tester.tap(find.byKey(const Key('export-vaccination-group')));
      await tester.pumpAndSettle();
      expect(find.text('Certificado de vacunación'), findsOneWidget);
      expect(find.text('Vacuna no identificada'), findsOneWidget);

      Navigator.of(
        tester.element(find.text('Certificado de vacunación')),
      ).pop();
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('Enviar'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('view-vaccination-card-button')));
      await tester.pumpAndSettle();
      expect(find.text('Carné de vacunación'), findsOneWidget);
      expect(find.text('Vacuna no identificada'), findsOneWidget);
    },
  );

  testWidgets('opens the grouped vaccination detail with every dose', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final documentsCubit = MockAnimalMedicalDocumentsCubit();
    when(() => documentsCubit.state).thenReturn(
      AnimalMedicalDocumentsLoaded([
        _vaccinationDocument(
          id: 'rabies-old',
          vaccinationId: 'rabies-1',
          fields: const {
            'name': 'Rabies',
            'applicationDate': 'June 10, 2024',
            'brand': 'Virbac',
          },
          issuer: const {'name': 'Juanita Doe', 'professionalId': 'TP-1'},
          patient: const MedicalDocumentPatientEntity(
            name: 'Max',
            identifier: 'AR-MAX',
            species: 'Canino',
          ),
          owner: const MedicalDocumentOwnerEntity(
            name: 'John Doe',
            identification: 'C.C. 4567',
          ),
        ),
        _vaccinationDocument(
          id: 'rabies-new',
          vaccinationId: 'rabies-2',
          fields: const {
            'name': 'Rabia',
            'applicationDate': '10/27/2025',
            'nextDoseDate': '10/27/2028',
            'manufacturer': 'Medicine Lab',
          },
          issuer: const {'name': 'María Ríos', 'professionalId': 'TP-2'},
          patient: const MedicalDocumentPatientEntity(
            name: 'Brownie',
            identifier: 'AR-C012',
            species: 'Canino',
          ),
          owner: const MedicalDocumentOwnerEntity(
            name: 'Barbara James',
            identification: 'C.C. 1152234567',
          ),
        ),
      ], category: MedicalDocumentCategory.vaccinationCard),
    );
    when(() => documentsCubit.stream).thenAnswer((_) => const Stream.empty());

    await tester.pumpWidget(
      BlocProvider<AnimalMedicalDocumentsCubit>.value(
        value: documentsCubit,
        child: const MaterialApp(
          home: AnimalVaccinationsScreen(animal: animal),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final rabiesCard = find.byKey(const Key('vaccination-group-rabies'));
    await tester.tapAt(tester.getTopLeft(rabiesCard) + const Offset(30, 30));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('export-vaccination-group')), findsOneWidget);
    expect(find.text('Enviar'), findsOneWidget);
    expect(find.byKey(const Key('vaccination-ai-notice')), findsOneWidget);
    expect(
      find.textContaining('Análisis realizado con IA.', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Verifica siempre los datos con el archivo original.',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(find.text('Detalle de vacunación'), findsNWidgets(2));
    expect(find.text('Próxima dosis'), findsOneWidget);
    expect(find.text('27/10/2028'), findsOneWidget);
    expect(find.text('Dosis 1'), findsOneWidget);
    expect(find.text('Dosis 2'), findsOneWidget);
    expect(find.text('Ver original'), findsNWidgets(2));
    expect(find.byType(Divider), findsNWidgets(2));
    expect(
      find.textContaining('María Ríos', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('Juanita Doe', findRichText: true),
      findsOneWidget,
    );

    final firstRecord = find.byKey(
      const Key('vaccination-record-rabies-new-0'),
    );
    final secondRecord = find.byKey(
      const Key('vaccination-record-rabies-old-1'),
    );
    await tester.ensureVisible(secondRecord);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Barbara James', findRichText: true),
      findsNothing,
    );
    expect(find.textContaining('Brownie', findRichText: true), findsNothing);
    expect(find.textContaining('John Doe', findRichText: true), findsNothing);
    expect(find.textContaining('Max', findRichText: true), findsNothing);
    expect(
      find.textContaining('Propietario', findRichText: true),
      findsNothing,
    );
    expect(find.textContaining('Paciente', findRichText: true), findsNothing);
    expect(
      tester.getTopLeft(secondRecord).dy - tester.getBottomLeft(firstRecord).dy,
      AppSpacing.xl,
    );
    await tester.tap(find.byKey(const Key('export-vaccination-group')));
    await tester.pumpAndSettle();
    expect(find.text('Certificado de vacunación'), findsOneWidget);
    expect(
      find.byKey(const Key('vaccination-certificate-menu')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('vaccination-type-rabia')), findsOneWidget);
    expect(find.text('Dosis 1'), findsOneWidget);
    expect(find.text('Dosis 2'), findsOneWidget);
    expect(
      find.byKey(const Key('vaccination-card-footer-logo')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens doses that share the same medical document id', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final documentsCubit = MockAnimalMedicalDocumentsCubit();
    when(() => documentsCubit.state).thenReturn(
      AnimalMedicalDocumentsLoaded([
        _vaccinationDocument(
          id: 'shared-vaccine-document',
          vaccinationId: 'bordetella-1',
          fields: const {
            'name': 'BORDETELLA',
            'applicationDate': 'January 24, 2023',
          },
          additionalVaccinations: const [
            MedicalDocumentItemEntity(
              id: 'bordetella-2',
              fields: {
                'name': 'BORDETELLA',
                'applicationDate': 'January 24, 2024',
              },
            ),
          ],
          canReplace: true,
          updatedAt: DateTime.now().subtract(const Duration(hours: 1)),
        ),
      ], category: MedicalDocumentCategory.vaccinationCard),
    );
    when(() => documentsCubit.stream).thenAnswer((_) => const Stream.empty());

    await tester.pumpWidget(
      BlocProvider<AnimalMedicalDocumentsCubit>.value(
        value: documentsCubit,
        child: MaterialApp(
          builder: withAnimal,
          home: AnimalVaccinationsScreen(animal: animal),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('vaccination-group-bordetella')));
    await tester.pumpAndSettle();

    expect(find.text('Bordetella'), findsNWidgets(2));
    expect(find.text('BORDETELLA'), findsNothing);
    final firstDose = find.byKey(
      const Key('vaccination-record-shared-vaccine-document-0'),
    );
    final lastDose = find.byKey(
      const Key('vaccination-record-shared-vaccine-document-1'),
    );
    expect(firstDose, findsOneWidget);
    expect(lastDose, findsOneWidget);
    expect(find.text('Dosis 1'), findsOneWidget);
    expect(find.text('Dosis 2'), findsOneWidget);
    expect(find.textContaining('Modo edición expira en:'), findsNWidgets(2));
    expect(find.text('Continuar editando'), findsOneWidget);
    expect(find.text('Eliminar archivo'), findsOneWidget);
    expect(
      find.descendant(
        of: firstDose,
        matching: find.textContaining('Modo edición expira en:'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: firstDose, matching: find.text('Continuar editando')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: lastDose,
        matching: find.textContaining('Modo edición expira en:'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: lastDose, matching: find.text('Continuar editando')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}

MedicalDocumentEntity _vaccinationDocument({
  required String id,
  required String vaccinationId,
  required Map<String, dynamic> fields,
  String description = '',
  Map<String, dynamic>? issuer,
  MedicalDocumentPatientEntity? patient,
  MedicalDocumentOwnerEntity? owner,
  List<MedicalDocumentItemEntity> additionalVaccinations = const [],
  DateTime? updatedAt,
  bool canReplace = false,
}) {
  return MedicalDocumentEntity(
    id: id,
    description: description,
    animalIds: const ['animal-1'],
    originalFileName: '$id.pdf',
    mimeType: 'application/pdf',
    fileSize: 100,
    status: MedicalDocumentStatus.accepted,
    finalCategory: MedicalDocumentCategory.vaccinationCard,
    validatedExtraction: MedicalDocumentExtractionEntity(
      documentType: MedicalDocumentCategory.vaccinationCard,
      issuer: issuer,
      patient: patient,
      owner: owner,
      vaccinations: [
        MedicalDocumentItemEntity(id: vaccinationId, fields: fields),
        ...additionalVaccinations,
      ],
    ),
    version: 1,
    updatedAt: updatedAt,
    canReplace: canReplace,
  );
}
