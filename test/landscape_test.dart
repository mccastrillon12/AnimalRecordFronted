import 'package:animal_record/core/injection_container.dart';
import 'package:animal_record/core/services/token_storage.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/auth/presentation/pages/biometric_confirmation_screen.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_state.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/entities/animal_entity.dart';
import 'package:animal_record/features/home/domain/repositories/agenda_repository.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/domain/repositories/incoming_transfer_preview_repository.dart';
import 'package:animal_record/features/home/presentation/widgets/agenda_calendar.dart';
import 'package:animal_record/features/home/presentation/widgets/animals_section.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_list_control_button.dart';
import 'package:animal_record/features/home/presentation/navigation/home_section_navigation.dart';
import 'package:animal_record/features/home/presentation/pages/home_screen.dart';
import 'package:animal_record/features/home/presentation/widgets/my_animals_content.dart';
import 'package:animal_record/features/home/presentation/widgets/navigation_menu.dart';
import 'package:animal_record/features/home/presentation/widgets/user_header.dart';
import 'package:animal_record/features/shared_files/presentation/cubit/shared_files_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends Mock implements AuthBloc {}

class _Animals extends Mock implements AnimalCubit {}

class _Shared extends Mock implements SharedFilesCubit {}

class _Storage extends Mock implements TokenStorage {}

class _Agenda extends Mock implements AgendaRepository {}

class _Previews extends Mock implements IncomingTransferPreviewRepository {}

class _Transfers extends Mock implements AnimalTransferRepository {}

void main() {
  void resize(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
  }

  testWidgets('rotating keeps the active search and navigation usable', (
    tester,
  ) async {
    resize(tester, const Size(390, 844));
    final auth = _Auth();
    final animals = _Animals();
    final files = _Shared();
    final storage = _Storage();
    final agenda = _Agenda();
    registerFallbackValue((from: DateTime(2026), to: DateTime(2027)));
    when(() => agenda.list(any())).thenAnswer((_) async => []);
    final previews = _Previews();
    when(
      () => previews.refreshPending(),
    ).thenAnswer((_) async => const TransferPage<TransferRequest>([], null));
    when(() => previews.prefetchPending()).thenAnswer((_) async {});
    sl.registerSingleton<AgendaRepository>(agenda);
    sl.registerSingleton<IncomingTransferPreviewRepository>(previews);
    sl.registerSingleton<AnimalTransferRepository>(_Transfers());
    addTearDown(() => sl.unregister<AgendaRepository>());
    addTearDown(() => sl.unregister<IncomingTransferPreviewRepository>());
    addTearDown(() => sl.unregister<AnimalTransferRepository>());
    SharedPreferences.setMockInitialValues({});
    sl.registerSingleton<SharedPreferences>(
      await SharedPreferences.getInstance(),
    );
    addTearDown(() => sl.unregister<SharedPreferences>());
    sl.registerSingleton<TokenStorage>(storage);
    addTearDown(() => sl.unregister<TokenStorage>());
    when(
      () => storage.isBiometricActivationPending(),
    ).thenAnswer((_) async => false);
    when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
    when(() => auth.stream).thenAnswer((_) => const Stream.empty());
    when(() => files.hasPendingFiles).thenReturn(false);
    when(() => files.stream).thenAnswer((_) => const Stream.empty());
    final inventory = [
      for (final (code, species) in [
        ('C', 'DOG'),
        ('F', 'CAT'),
        ('B', 'BOVINE'),
        ('E', 'HORSE'),
      ])
        AnimalEntity(
          id: code,
          name: 'Luna $code',
          code: 'AR-${code}001',
          species: species,
          breed: 'Criollo',
          sex: 'FEMALE',
          reproductiveStatus: 'SPAYED',
          hasChip: false,
          isAssociationMember: false,
          temperament: const [],
          diagnosis: const [],
          ownerId: 'owner',
        ),
    ];
    when(() => animals.state).thenReturn(AnimalsLoaded(inventory));
    when(() => animals.animals).thenReturn(inventory);
    when(() => animals.stream).thenAnswer((_) => const Stream.empty());
    when(() => animals.loadAnimals('')).thenAnswer((_) async {});
    when(() => animals.refreshAnimals()).thenAnswer((_) async {});
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<AnimalCubit>.value(value: animals),
          BlocProvider<SharedFilesCubit>.value(value: files),
        ],
        child: const MaterialApp(
          home: HomeScreen(initialSection: homeMyAnimalsSection),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Luna');
    for (final size in [
      const Size(390, 844),
      const Size(844, 390),
      const Size(640, 320),
      const Size(390, 844),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Luna', skipOffstage: false), findsOneWidget);
      final menu = tester.getRect(find.byType(NavigationMenu));
      final body = tester.getRect(
        find.byType(MyAnimalsContent, skipOffstage: false),
      );
      final profile = tester.getRect(find.byType(UserHeader));
      expect(profile.width, size.width);
      expect(profile.height, 168);
      expect(menu.height, 188);
      expect(profile.bottom, lessThanOrEqualTo(menu.top));
      expect(menu.bottom, lessThanOrEqualTo(body.top));
      expect(body.width, size.width);
      expect(menu.width, body.width);
      if (size.width > size.height) {
        await tester.drag(find.byType(NavigationMenu), const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(find.text('Luna').hitTestable(), findsOneWidget);
        expect(
          tester.getTopLeft(find.byType(MyAnimalsContent)).dy,
          closeTo(0, 1),
        );
        expect(
          find.byIcon(Icons.more_vert_rounded).hitTestable(),
          findsOneWidget,
        );
      }
      final list = find.descendant(
        of: find.byType(MyAnimalsContent),
        matching: find.byType(CustomScrollView),
      );
      final position = Scrollable.of(
        tester.element(
          find.descendant(of: list, matching: find.byType(SliverList)).first,
        ),
      ).position;
      await tester.drag(list, const Offset(0, -210));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(100), reason: "$size $position");
      final before = position.pixels;
      await tester.drag(list, const Offset(0, 90));
      await tester.pumpAndSettle();
      expect(position.pixels, lessThan(before));
      verifyNever(() => animals.refreshAnimals());
      await tester.drag(list, Offset(0, position.pixels + 20));
      await tester.pumpAndSettle();
      if (size.width > size.height) {
        await tester.dragFrom(const Offset(180, 150), const Offset(0, 450));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.byType(UserHeader)).dy, closeTo(0, 1));
        expect(find.text('Inicio').hitTestable(), findsOneWidget);
      }
    }
    await tester.tap(find.byType(AnimalListControlButton).first);
    await tester.pumpAndSettle();
    final compactList = find.descendant(
      of: find.byType(MyAnimalsContent),
      matching: find.byType(CustomScrollView),
    );
    await tester.drag(compactList, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Luna E').hitTestable(), findsOneWidget);
    await tester.drag(compactList, const Offset(0, 250));
    await tester.pumpAndSettle();
    expect(find.text('Luna C').hitTestable(), findsOneWidget);
    tester.view.physicalSize = const Size(640, 320);
    tester.view.padding = const FakeViewPadding(top: 24);
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 230);
    await tester.pumpAndSettle();
    expect(find.text('Luna').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    tester.view.resetPadding();
    await tester.pumpAndSettle();
    when(() => animals.state).thenReturn(const AnimalsLoaded([]));
    when(() => animals.animals).thenReturn([]);
    await tester.tap(find.byKey(const Key('navigation-vaccination-cards')));
    await tester.pumpAndSettle();
    expect(find.byType(MyAnimalsContent), findsNothing);
    expect(
      find.byKey(const Key('vaccination-cards-title')).hitTestable(),
      findsOneWidget,
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 230);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Inicio'));
    await tester.pumpAndSettle();
    expect(find.byType(AnimalsSection), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.dragFrom(const Offset(180, 150), const Offset(0, 450));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agenda'));
    await tester.pumpAndSettle();
    expect(find.byType(AgendaCalendar), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(AgendaCalendar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('biometric actions can be reached on a short screen', (
    tester,
  ) async {
    resize(tester, const Size(640, 320));
    await tester.pumpWidget(
      const MaterialApp(home: BiometricConfirmationScreen()),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Cancelar').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
