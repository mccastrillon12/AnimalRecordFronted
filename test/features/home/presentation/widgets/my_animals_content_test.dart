import 'dart:async';

import 'package:animal_record/main.dart' show DismissKeyboardOnTapOutside;
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:animal_record/features/home/presentation/widgets/navigation_menu.dart';
import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/dropdowns/app_dropdown.dart';
import 'package:animal_record/core/widgets/dropdowns/app_multi_search_dropdown.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/domain/entities/animal_entity.dart';
import 'package:animal_record/features/home/data/models/animal_data_model.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_card.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_status_tag.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_state.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_list_control_button.dart';
import 'package:animal_record/features/home/presentation/widgets/my_animals_content.dart';
import 'package:animal_record/features/home/presentation/widgets/animals_section.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_refresh_header.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/medical_document_flow_cubit.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/medical_document_flow_state.dart';
import 'package:animal_record/features/shared_files/presentation/cubit/shared_files_cubit.dart';
import 'package:animal_record/features/shared_files/presentation/cubit/shared_files_state.dart';
import 'package:animal_record/features/shared_files/presentation/pages/shared_file_upload_screen.dart';
import 'package:animal_record/features/shared_files/presentation/shared_file_upload_feedback.dart';
import 'package:animal_record/features/shared_files/presentation/shared_file_upload_result.dart';
import 'package:animal_record/features/shared_files/domain/entities/shared_file_entity.dart';
import 'package:flutter/material.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_list_arrow.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockUser extends Mock implements UserEntity {}

void _authenticatedUpload(
  _MockAuthBloc authBloc,
  _MockAnimalCubit animalCubit,
) {
  final user = _MockUser();
  when(() => user.id).thenReturn('owner');
  when(() => authBloc.state).thenReturn(AuthSuccess(user));
  when(
    () => animalCubit.loadAnimals('owner', forceRefresh: true),
  ).thenAnswer((_) async {});
}

class _MockAnimalCubit extends Mock implements AnimalCubit {}

class _MockAuthBloc extends Mock implements AuthBloc {}

class _MockSharedFilesCubit extends Mock implements SharedFilesCubit {}

class _MockMedicalDocumentFlowCubit extends Mock
    implements MedicalDocumentFlowCubit {}

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'dismiss numeric and text keyboards outside fields on $platform',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            builder: (_, child) => DismissKeyboardOnTapOutside(child: child!),
            home: const Scaffold(
              body: Column(
                children: [
                  CustomTextField(
                    label: 'Peso',
                    keyboardType: TextInputType.number,
                  ),
                  TextField(),
                ],
              ),
            ),
          ),
        );
        for (final field in find.byType(EditableText).evaluate().toList()) {
          final editable = field.widget as EditableText;
          await tester.tap(find.byWidget(editable));
          await tester.pumpAndSettle();
          expect(editable.focusNode.hasFocus, isTrue);
          await tester.tapAt(const Offset(50, 500));
          await tester.pumpAndSettle();
          expect(editable.focusNode.hasFocus, isFalse);
          expect(tester.testTextInput.isVisible, isFalse);
        }
      },
    );
  }

  testWidgets('restores minimized menu across dashboard header changes', (
    tester,
  ) async {
    Widget dashboard(bool vaccines) => MaterialApp(
      home: Scaffold(
        body: vaccines
            ? const Align(
                alignment: Alignment.topCenter,
                child: NavigationMenu(activeSection: 'vaccination_cards'),
              )
            : const Column(children: [NavigationMenu()]),
      ),
    );
    await tester.pumpWidget(dashboard(true));
    final menu = find.byType(NavigationMenu);
    await tester.tap(find.descendant(of:menu,matching:find.byType(GestureDetector)).last);
    await tester.pumpAndSettle();
    expect(find.text('Mapa'), findsNothing);
    await tester.pumpWidget(dashboard(false));
    await tester.pumpAndSettle();
    expect(find.text('Mapa'), findsNothing);
    await tester.tap(find.descendant(of:menu,matching:find.byType(GestureDetector)).last);
    await tester.pumpAndSettle();
    await tester.pumpWidget(dashboard(true));
    expect(find.text('Mapa'), findsOneWidget);
  });

  testWidgets('search only folds the expanded navigation row', (tester) async {
    Future<void> show(bool searching) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: NavigationMenu(collapseOnSearch: searching)),
      ));
      await tester.pumpAndSettle();
    }

    await show(false);
    expect(find.text('Mapa'), findsOneWidget);
    for (final initiallyOpen in [true, false]) {
      if (!initiallyOpen) {
        final menu = find.byType(NavigationMenu);
        await tester.tap(
          find.descendant(of: menu, matching: find.byType(GestureDetector)).last,
        );
        await tester.pumpAndSettle();
      }
      await show(true);
      expect(find.text('Mapa'), findsNothing);
      expect(find.text('Inicio'), findsOneWidget);
      expect(find.text('Mis animales'), findsOneWidget);
      expect(find.text('Carné vacunas'), findsOneWidget);
      await show(false);
      expect(find.text('Mapa'), initiallyOpen ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('keeps both card modes after leaving Mis animales', (
    tester,
  ) async {
    final cubit = _MockAnimalCubit();
    when(() => cubit.state).thenReturn(const AnimalsLoaded([_animal]));
    when(() => cubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.animals).thenReturn(const [_animal]);
    Future<void> show(bool animals) async {
      await tester.pumpWidget(
        BlocProvider<AnimalCubit>.value(
          value: cubit,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(.8)),
              child: child!,
            ),
            home: Scaffold(
              body: animals ? const MyAnimalsContent() : const SizedBox(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(true);
    final arrow = find.descendant(
      of: find.byType(AnimalListArrow),
      matching: find.byType(RotatedBox),
    );
    expect(tester.widget<RotatedBox>(arrow).quarterTurns, 1);
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    expect(tester.widget<RotatedBox>(arrow).quarterTurns, 0);
    expect(find.byType(AnimalCard), findsNothing);
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    expect(tester.widget<RotatedBox>(arrow).quarterTurns, 1);
    expect(find.byType(AnimalCard), findsOneWidget);
    for (final mode in [AnimalCardMode.compactList, AnimalCardMode.grid]) {
      await tester.tap(find.byType(AnimalListControlButton).first);
      await show(false);
      await show(true);
      expect(tester.widget<AnimalCard>(find.byType(AnimalCard)).mode, mode);
    }
  });
  for (final isHome in [true, false]) {
    testWidgets(
      'actualiza al deslizar desde el encabezado (${isHome ? 'Inicio' : 'Mis animales'})',
      (tester) async {
        final cubit = _MockAnimalCubit();
        when(() => cubit.state).thenReturn(const AnimalsLoaded([]));
        when(() => cubit.stream).thenAnswer((_) => const Stream.empty());
        when(() => cubit.refreshAnimals()).thenAnswer((_) async {});
        final indicator = GlobalKey<RefreshIndicatorState>();
        final content = isHome
            ? Column(
                children: [
                  AnimalRefreshHeader(
                    indicator: indicator,
                    child: const SizedBox(
                      height: 110,
                      child: Center(child: Text('Inicio')),
                    ),
                  ),
                  Expanded(
                    child: AnimalsSection(refreshIndicatorKey: indicator),
                  ),
                ],
              )
            : MyAnimalsContent(refreshIndicatorKey: indicator);
        await tester.pumpWidget(
          BlocProvider<AnimalCubit>.value(
            value: cubit,
            child: MaterialApp(home: Scaffold(body: content)),
          ),
        );
        await tester.pumpAndSettle();

        final heading = find.text(isHome ? 'Inicio' : 'Mis animales');
        await tester.drag(heading, const Offset(0, 20));
        await tester.pumpAndSettle();
        verifyNever(() => cubit.refreshAnimals());
        await tester.drag(heading, const Offset(0, 150));
        await tester.pumpAndSettle();
        verify(() => cubit.refreshAnimals()).called(1);
      },
    );
  }

  for (final (screen, content) in [
    ('Inicio', const AnimalsSection()),
    ('Mis animales', const MyAnimalsContent()),
  ]) {
    testWidgets('actualiza $screen al deslizar aunque la lista esté vacía', (
      tester,
    ) async {
      final cubit = _MockAnimalCubit();
      when(() => cubit.state).thenReturn(const AnimalsLoaded([]));
      when(() => cubit.stream).thenAnswer((_) => const Stream.empty());
      when(() => cubit.refreshAnimals()).thenAnswer((_) async {});
      await tester.pumpWidget(
        BlocProvider<AnimalCubit>.value(
          value: cubit,
          child: MaterialApp(home: Scaffold(body: content)),
        ),
      );
      await tester.pumpAndSettle();

      final scrollable = find.descendant(
        of: find.byType(RefreshIndicator),
        matching: find.byType(Scrollable),
      );
      await tester.drag(scrollable, const Offset(0, 300));
      await tester.pumpAndSettle();

      verify(() => cubit.refreshAnimals()).called(1);
    });
  }

  testWidgets(
    'agrupa transferidos con inactivos y deja las etiquetas solo en lista',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      AnimalEntity card(String id, String? status, {bool active = true}) =>
          AnimalDataModel.fromJson({
            'id': id,
            'name': id,
            'code': 'E01',
            'species': 'EQUINE',
            'sex': 'FEMALE',
            'transferStatus': status,
            'readOnly': status == 'TRANSFERRED',
            'isActive': active,
          });
      final animals = [
        card('Pendiente', 'PENDING'),
        card('Transferido', 'TRANSFERRED'),
        card('Inactivo', null, active: false),
      ];
      final cubit = _MockAnimalCubit();
      when(() => cubit.state).thenReturn(AnimalsLoaded(animals));
      when(() => cubit.stream).thenAnswer((_) => const Stream.empty());
      when(() => cubit.animals).thenReturn(animals);
      await tester.pumpWidget(
        BlocProvider<AnimalCubit>.value(
          value: cubit,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(.9)),
              child: child!,
            ),
            home: const Scaffold(body: MyAnimalsContent()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Transferidos e inactivos'), findsOneWidget);
      expect(find.byType(AnimalStatusTag), findsNothing);
      expect(find.byType(AnimalCard), findsNWidgets(3));
      await tester.tap(find.byType(AnimalListControlButton).first);
      await tester.pumpAndSettle();
      expect(find.byType(AnimalStatusTag), findsNWidgets(3));
      await tester.tap(find.text('Transferidos e inactivos'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<AnimalCard>(find.byType(AnimalCard))
            .map((card) => card.animal.id),
        ['Pendiente'],
      );
      expect(animals[1].isActive, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'uses the shared animal filter and applies the selection locally',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final animalCubit = _MockAnimalCubit();
      AnimalState animalState = AnimalInitial();
      final animalStates = StreamController<AnimalState>.broadcast();
      addTearDown(animalStates.close);
      when(() => animalCubit.state).thenAnswer((_) => animalState);
      when(() => animalCubit.stream).thenAnswer((_) => animalStates.stream);
      when(() => animalCubit.animals).thenReturn(const [_animal, _maleAnimal]);

      await tester.pumpWidget(
        BlocProvider<AnimalCubit>.value(
          value: animalCubit,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(0.9)),
              child: child!,
            ),
            home: const Scaffold(body: MyAnimalsContent()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(AnimalListControlButton).first);
      await tester.pump();

      await tester.tap(find.byKey(const Key('my-animals-filter-button')));
      await tester.pumpAndSettle();
      expect(find.text('Filtros'), findsOneWidget);

      await tester.tap(find.text('Macho'));
      await tester.tap(find.text('Filtrar'));
      await tester.pumpAndSettle();

      animalState = const AnimalsLoaded([_animal, _maleAnimal]);
      animalStates.add(animalState);
      await tester.pumpAndSettle();

      expect(find.text('Umi'), findsNothing);
      expect(find.text('Max'), findsOneWidget);

      await tester.tap(find.byKey(const Key('my-animals-filter-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Limpiar filtros'));
      await tester.tap(find.text('Filtrar'));
      await tester.pumpAndSettle();

      expect(find.text('Umi'), findsOneWidget);
      expect(find.text('Max'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'preselects the only active animal when uploading from My animals',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final animalCubit = _MockAnimalCubit();
      when(() => animalCubit.state).thenReturn(AnimalInitial());
      when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());
      when(() => animalCubit.animals).thenReturn(const [_animal]);
      RouteSettings? uploadRouteSettings;

      await tester.pumpWidget(
        BlocProvider<AnimalCubit>.value(
          value: animalCubit,
          child: MaterialApp(
            onGenerateRoute: (settings) {
              if (settings.name == AppRoutes.sharedFileUpload) {
                uploadRouteSettings = settings;
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => const Scaffold(body: Text('Flujo de subida')),
                );
              }
              return null;
            },
            home: const Scaffold(body: MyAnimalsContent()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final actionsMenu = tester.widget<PopupMenuButton<String>>(
        find.byKey(const Key('my-animals-actions-menu')),
      );
      expect(
        (actionsMenu.shape! as RoundedRectangleBorder).borderRadius,
        BorderRadius.zero,
      );
      actionsMenu.onSelected?.call('subir_documento');
      await tester.pumpAndSettle();

      final arguments = uploadRouteSettings?.arguments as Map<String, dynamic>;
      expect(arguments['manualUpload'], isTrue);
      expect(arguments['preselectedAnimal'], same(_animal));
      expect(find.text('Flujo de subida'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('cancels an upload silently without leaving My animals', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final animalCubit = _MockAnimalCubit();
    when(() => animalCubit.state).thenReturn(AnimalInitial());
    when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => animalCubit.animals).thenReturn(const [_animal]);
    var cancellationReported = false;
    Object result = SharedFileUploadCancellation.userCancelled;

    await tester.pumpWidget(
      BlocProvider<AnimalCubit>.value(
        value: animalCubit,
        child: MaterialApp(
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.sharedFileUpload) {
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.pop(context, result),
                    child: const Text('Cancelar carga'),
                  ),
                ),
              );
            }
            return null;
          },
          home: Scaffold(
            body: MyAnimalsContent(
              onUploadCancelled: () => cancellationReported = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final actionsMenu = tester.widget<PopupMenuButton<String>>(
      find.byKey(const Key('my-animals-actions-menu')),
    );
    actionsMenu.onSelected?.call('subir_documento');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar carga'));
    await tester.pumpAndSettle();

    expect(cancellationReported, isFalse);
    expect(find.text(sharedFileUploadErrorMessage), findsNothing);
    result = false;
    actionsMenu.onSelected?.call('subir_documento');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar carga'));
    await tester.pumpAndSettle();
    expect(cancellationReported, isTrue);
    expect(find.byKey(const Key('my-animals-actions-menu')), findsOneWidget);
  });

  testWidgets('shows analysis status immediately while uploading', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final animalCubit = _MockAnimalCubit();
    final authBloc = _MockAuthBloc();
    final sharedFilesCubit = _MockSharedFilesCubit();
    final medicalDocumentFlowCubit = _MockMedicalDocumentFlowCubit();
    when(() => animalCubit.state).thenReturn(const AnimalsLoaded([_animal]));
    when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => animalCubit.animals).thenReturn(const [_animal]);
    _authenticatedUpload(authBloc, animalCubit);
    when(() => authBloc.stream).thenAnswer((_) => const Stream.empty());
    when(() => sharedFilesCubit.state).thenReturn(SharedFilesInitial());
    when(() => sharedFilesCubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => sharedFilesCubit.pendingFiles).thenReturn(const []);
    var flowState = const MedicalDocumentFlowState(
      phase: MedicalDocumentFlowPhase.uploading,
    );
    final flowStates = StreamController<MedicalDocumentFlowState>.broadcast();
    addTearDown(flowStates.close);
    when(() => medicalDocumentFlowCubit.state).thenAnswer((_) => flowState);
    when(
      () => medicalDocumentFlowCubit.stream,
    ).thenAnswer((_) => flowStates.stream);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AnimalCubit>.value(value: animalCubit),
          BlocProvider<AuthBloc>.value(value: authBloc),
          BlocProvider<SharedFilesCubit>.value(value: sharedFilesCubit),
          BlocProvider<MedicalDocumentFlowCubit>.value(
            value: medicalDocumentFlowCubit,
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(
                    arguments: {
                      'manualUpload': true,
                      'preselectedAnimal': _animal,
                    },
                  ),
                  builder: (_) => const SharedFileUploadScreen(),
                ),
              ),
              child: const Text('Abrir subida'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir subida'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final selector = tester.widget<AppDropdown<AnimalEntity>>(
      find.byType(AppDropdown<AnimalEntity>),
    );
    expect(selector.value, same(_animal));
    expect(selector.enabled, isFalse);
    expect(find.byType(AppMultiSearchDropdown<AnimalEntity>), findsNothing);
    final analysisLabel = tester.widget<Text>(
      find.text(_progressMessages.first),
    );
    final safetyLabel = tester.widget<Text>(find.text(_safetyMessage));
    final overlay = tester.widget<ColoredBox>(
      find.byKey(const Key('analysis-progress-overlay')),
    );
    final indicator = tester.widget<CircularProgressIndicator>(
      find.descendant(
        of: find.byKey(const Key('analysis-progress-indicator')),
        matching: find.byType(CircularProgressIndicator),
      ),
    );
    expect(overlay.color, Colors.black.withValues(alpha: 0.8));
    expect(analysisLabel.style?.color, AppColors.white);
    expect(analysisLabel.style?.fontSize, AppTypography.body1.fontSize);
    expect(analysisLabel.style?.fontWeight, FontWeight.w600);
    expect(analysisLabel.style?.height, 1.5);
    expect(analysisLabel.style?.decoration, TextDecoration.none);
    expect(safetyLabel.style, analysisLabel.style);
    expect(
      tester.getTopLeft(find.text(_safetyMessage)).dy,
      tester.getBottomLeft(find.text(_progressMessages.first)).dy,
    );
    expect(indicator.color, AppColors.white);
    expect(indicator.strokeWidth, 6);
    expect(find.text(_safetyMessage), findsOneWidget);
    expect(find.text('La IA está analizando tu archivo'), findsNothing);
    expect(
      tester.widget<CustomButton>(find.byType(CustomButton)).text,
      'Subir archivo',
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();

    expect(find.text(_progressMessages.first), findsOneWidget);
    expect(find.text(_safetyMessage), findsOneWidget);
    verifyNever(() => medicalDocumentFlowCubit.pausePolling());

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(find.text(_progressMessages.first), findsOneWidget);
    expect(find.text(_safetyMessage), findsOneWidget);
    verifyNever(() => medicalDocumentFlowCubit.resumePolling());

    for (var index = 1; index <= _progressMessages.length; index++) {
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.text(_progressMessages[index % _progressMessages.length]),
        findsOneWidget,
      );
      expect(find.text(_safetyMessage), findsOneWidget);
    }

    flowState = const MedicalDocumentFlowState(
      phase: MedicalDocumentFlowPhase.completed,
    );
    flowStates.add(flowState);
    await tester.pump();
    expect(find.text(_progressMessages.first), findsNothing);
    expect(find.text(_safetyMessage), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'selects and locks the only active animal for an external shared file',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final animalCubit = _MockAnimalCubit();
      final authBloc = _MockAuthBloc();
      final sharedFilesCubit = _MockSharedFilesCubit();
      final medicalDocumentFlowCubit = _MockMedicalDocumentFlowCubit();
      when(() => animalCubit.state).thenReturn(const AnimalsLoaded([_animal]));
      when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());
      when(() => animalCubit.animals).thenReturn(const [_animal]);
      _authenticatedUpload(authBloc, animalCubit);
      when(() => authBloc.stream).thenAnswer((_) => const Stream.empty());
      when(() => sharedFilesCubit.state).thenReturn(SharedFilesInitial());
      when(
        () => sharedFilesCubit.stream,
      ).thenAnswer((_) => const Stream.empty());
      when(
        () => sharedFilesCubit.pendingFiles,
      ).thenReturn(const [_externalFile]);
      when(
        () => medicalDocumentFlowCubit.state,
      ).thenReturn(const MedicalDocumentFlowState());
      when(
        () => medicalDocumentFlowCubit.stream,
      ).thenAnswer((_) => const Stream.empty());

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AnimalCubit>.value(value: animalCubit),
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<SharedFilesCubit>.value(value: sharedFilesCubit),
            BlocProvider<MedicalDocumentFlowCubit>.value(
              value: medicalDocumentFlowCubit,
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(
                      arguments: {'externalShare': true},
                    ),
                    builder: (_) => const SharedFileUploadScreen(),
                  ),
                ),
                child: const Text('Abrir archivo externo'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir archivo externo'));
      await tester.pumpAndSettle();

      final selector = tester.widget<AppDropdown<AnimalEntity>>(
        find.byType(AppDropdown<AnimalEntity>),
      );
      expect(selector.value, same(_animal));
      expect(selector.enabled, isFalse);
      expect(find.byType(AppMultiSearchDropdown<AnimalEntity>), findsNothing);
      expect(
        tester.widget<CustomButton>(find.byType(CustomButton)).onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keeps an external analysis open while the notification shade is visible',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final animalCubit = _MockAnimalCubit();
      final authBloc = _MockAuthBloc();
      final sharedFilesCubit = _MockSharedFilesCubit();
      final medicalDocumentFlowCubit = _MockMedicalDocumentFlowCubit();
      const flowState = MedicalDocumentFlowState(
        phase: MedicalDocumentFlowPhase.analyzing,
      );
      when(() => animalCubit.state).thenReturn(const AnimalsLoaded([_animal]));
      when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());
      when(() => animalCubit.animals).thenReturn(const [_animal]);
      when(() => authBloc.state).thenReturn(AuthInitial());
      when(() => authBloc.stream).thenAnswer((_) => const Stream.empty());
      when(() => sharedFilesCubit.state).thenReturn(SharedFilesInitial());
      when(
        () => sharedFilesCubit.stream,
      ).thenAnswer((_) => const Stream.empty());
      when(
        () => sharedFilesCubit.pendingFiles,
      ).thenReturn(const [_externalFile]);
      when(() => medicalDocumentFlowCubit.state).thenAnswer((_) => flowState);
      when(
        () => medicalDocumentFlowCubit.stream,
      ).thenAnswer((_) => const Stream.empty());

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AnimalCubit>.value(value: animalCubit),
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<SharedFilesCubit>.value(value: sharedFilesCubit),
            BlocProvider<MedicalDocumentFlowCubit>.value(
              value: medicalDocumentFlowCubit,
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(
                      arguments: {'externalShare': true},
                    ),
                    builder: (_) => const SharedFileUploadScreen(),
                  ),
                ),
                child: const Text('Abrir archivo externo'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir archivo externo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();

      expect(find.byType(SharedFileUploadScreen), findsOneWidget);
      expect(find.text(_progressMessages.first), findsOneWidget);
      expect(find.text(_safetyMessage), findsOneWidget);
      verifyNever(() => medicalDocumentFlowCubit.pausePolling());
      verifyNever(() => sharedFilesCubit.clear());
      verifyNever(() => medicalDocumentFlowCubit.discardCurrentFlow());

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(find.byType(SharedFileUploadScreen), findsOneWidget);
      expect(find.text(_progressMessages.first), findsOneWidget);
      expect(find.text(_safetyMessage), findsOneWidget);
      verifyNever(() => medicalDocumentFlowCubit.resumePolling());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'discards and closes an external upload when the app is backgrounded',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final animalCubit = _MockAnimalCubit();
      final authBloc = _MockAuthBloc();
      final sharedFilesCubit = _MockSharedFilesCubit();
      final medicalDocumentFlowCubit = _MockMedicalDocumentFlowCubit();
      when(() => animalCubit.state).thenReturn(const AnimalsLoaded([_animal]));
      when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());
      when(() => animalCubit.animals).thenReturn(const [_animal]);
      when(() => authBloc.state).thenReturn(AuthInitial());
      when(() => authBloc.stream).thenAnswer((_) => const Stream.empty());
      when(() => sharedFilesCubit.state).thenReturn(SharedFilesInitial());
      when(
        () => sharedFilesCubit.stream,
      ).thenAnswer((_) => const Stream.empty());
      when(
        () => sharedFilesCubit.pendingFiles,
      ).thenReturn(const [_externalFile]);
      when(() => medicalDocumentFlowCubit.state).thenReturn(
        const MedicalDocumentFlowState(
          phase: MedicalDocumentFlowPhase.analyzing,
        ),
      );
      when(
        () => medicalDocumentFlowCubit.stream,
      ).thenAnswer((_) => const Stream.empty());
      when(
        () => medicalDocumentFlowCubit.discardCurrentFlow(),
      ).thenAnswer((_) async => true);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AnimalCubit>.value(value: animalCubit),
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<SharedFilesCubit>.value(value: sharedFilesCubit),
            BlocProvider<MedicalDocumentFlowCubit>.value(
              value: medicalDocumentFlowCubit,
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Column(
                children: [
                  const Text('Inicio normal'),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(
                          arguments: {'externalShare': true},
                        ),
                        builder: (_) => const SharedFileUploadScreen(),
                      ),
                    ),
                    child: const Text('Abrir archivo externo'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir archivo externo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Subir archivo'), findsWidgets);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Inicio normal'), findsOneWidget);
      expect(find.byType(SharedFileUploadScreen), findsNothing);
      expect(find.text(sharedFileAnalysisInterruptedMessage), findsOneWidget);
      verify(() => sharedFilesCubit.clear()).called(1);
      verify(() => medicalDocumentFlowCubit.discardCurrentFlow()).called(1);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 4));
    },
  );

  testWidgets(
    'discards an internal analysis and reports why when the app resumes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final animalCubit = _MockAnimalCubit();
      final authBloc = _MockAuthBloc();
      final sharedFilesCubit = _MockSharedFilesCubit();
      final medicalDocumentFlowCubit = _MockMedicalDocumentFlowCubit();
      when(() => animalCubit.state).thenReturn(const AnimalsLoaded([_animal]));
      when(() => animalCubit.stream).thenAnswer((_) => const Stream.empty());
      when(() => animalCubit.animals).thenReturn(const [_animal]);
      when(() => authBloc.state).thenReturn(AuthInitial());
      when(() => authBloc.stream).thenAnswer((_) => const Stream.empty());
      when(() => sharedFilesCubit.state).thenReturn(SharedFilesInitial());
      when(
        () => sharedFilesCubit.stream,
      ).thenAnswer((_) => const Stream.empty());
      when(() => sharedFilesCubit.pendingFiles).thenReturn(const []);
      when(() => medicalDocumentFlowCubit.state).thenReturn(
        const MedicalDocumentFlowState(
          phase: MedicalDocumentFlowPhase.uploading,
        ),
      );
      when(
        () => medicalDocumentFlowCubit.stream,
      ).thenAnswer((_) => const Stream.empty());
      when(
        () => medicalDocumentFlowCubit.discardCurrentFlow(),
      ).thenAnswer((_) async => true);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AnimalCubit>.value(value: animalCubit),
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<SharedFilesCubit>.value(value: sharedFilesCubit),
            BlocProvider<MedicalDocumentFlowCubit>.value(
              value: medicalDocumentFlowCubit,
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Column(
                children: [
                  const Text('Inicio normal'),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(
                          arguments: {
                            'manualUpload': true,
                            'preselectedAnimal': _animal,
                          },
                        ),
                        builder: (_) => const SharedFileUploadScreen(),
                      ),
                    ),
                    child: const Text('Abrir subida'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir subida'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(_progressMessages.first), findsOneWidget);
      expect(find.text(_safetyMessage), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();

      expect(find.byType(SharedFileUploadScreen), findsOneWidget);
      verify(() => medicalDocumentFlowCubit.discardCurrentFlow()).called(1);
      verifyNever(() => sharedFilesCubit.clear());

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Inicio normal'), findsOneWidget);
      expect(find.byType(SharedFileUploadScreen), findsNothing);
      expect(find.text(sharedFileAnalysisInterruptedMessage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 4));
    },
  );
}

const _progressMessages = [
  'Estamos analizando tu archivo…',
  'Estamos organizando la información encontrada…',
  'En un momento obtendrás los resultados.',
  'Estamos preparando la información para ti…',
];

const _safetyMessage = 'Por favor, no salgas de la pantalla.';

const _animal = AnimalEntity(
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

const _maleAnimal = AnimalEntity(
  id: 'animal-2',
  name: 'Max',
  code: 'AR-C001',
  species: 'DOG',
  breed: 'Labrador',
  sex: 'MALE',
  reproductiveStatus: 'INTACT',
  hasChip: false,
  isAssociationMember: false,
  temperament: [],
  diagnosis: [],
  ownerId: 'owner-1',
);

const _externalFile = SharedFileEntity(
  path: '/shared/document.pdf',
  name: 'document.pdf',
  mimeType: 'application/pdf',
  type: SharedFileType.pdf,
);
