import 'package:animal_record/core/constants/app_strings.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/auth/presentation/cubit/register_cubit.dart';
import 'package:animal_record/features/auth/presentation/pages/edit_profile_screen.dart';
import 'package:animal_record/features/auth/presentation/widgets/email_or_phone_field.dart';
import 'package:animal_record/features/auth/presentation/widgets/register_steps/owner_method_selection_step.dart';
import 'package:animal_record/features/auth/presentation/widgets/register_steps/personal_data_step.dart';
import 'package:animal_record/features/auth/presentation/pages/my_account_screen.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/auth/presentation/pages/social_register_completion_screen.dart';
import 'package:animal_record/features/auth/presentation/widgets/phone_input_field.dart';
import 'package:animal_record/features/locations/domain/entities/country_entity.dart';
import 'package:animal_record/features/locations/presentation/cubit/locations_cubit.dart';
import 'package:animal_record/features/locations/presentation/cubit/locations_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends Mock implements AuthBloc {}

class _Locations extends Mock implements LocationsCubit {}

void main() {
  Future<void> checkPhoneError(WidgetTester tester, Finder field) async {
    final error = find.text(AppStrings.phoneError);
    await tester.enterText(field, '312');
    await tester.pump(const Duration(seconds: 3));
    expect(error, findsNothing);
    for (var attempt = 0; attempt < 2; attempt++) {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(error, findsOneWidget);
      await tester.showKeyboard(field);
      await tester.pumpAndSettle();
      expect(error, findsNothing);
    }
    await tester.enterText(field, '3123456789');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(error, findsNothing);
  }

  testWidgets('login and recovery hide errors throughout editing', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: EmailOrPhoneField(controller: controller)),
      ),
    );
    await checkPhoneError(tester, find.byType(TextField));
  });

  testWidgets('owner access options keep their left margin after selection', (
    tester,
  ) async {
    final locations = _Locations();
    when(() => locations.stream).thenAnswer((_) => const Stream.empty());
    when(() => locations.fetchCountries()).thenAnswer((_) async {});
    when(() => locations.state).thenReturn(const LocationsLoading());
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<LocationsCubit>.value(value: locations),
          BlocProvider(create: (_) => RegisterCubit(role: 'PROPIETARIO_MASCOTA')),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Center(child: OwnerMethodSelectionStep()),
            ),
          ),
        ),
      ),
    );

    final prompt = find.text('Seleccione el método de acceso a su cuenta:');
    final phone = find.text('Número celular');
    final initialX = tester.getTopLeft(phone).dx;
    expect(tester.getTopLeft(prompt).dx, 20);
    for (final option in [find.text('Correo electrónico'), phone]) {
      await tester.tap(option);
      await tester.pump();
      expect(tester.getTopLeft(prompt).dx, 20);
      expect(tester.getTopLeft(phone).dx, initialX);
    }
  });

  testWidgets('registration validates phone while countries load', (
    tester,
  ) async {
    final locations = _Locations();
    when(() => locations.stream).thenAnswer((_) => const Stream.empty());
    when(() => locations.fetchCountries()).thenAnswer((_) async {});
    when(() => locations.state).thenReturn(const LocationsInitial());
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<LocationsCubit>.value(value: locations),
          BlocProvider(create: (_) => RegisterCubit(role: 'VETERINARIO')),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: PersonalDataStep()),
          ),
        ),
      ),
    );
    await checkPhoneError(
      tester,
      find.descendant(
        of: find.byType(PhoneInputField),
        matching: find.byType(TextField),
      ),
    );
  });

  testWidgets('edit profile phone errors follow focus', (tester) async {
    final auth = _Auth();
    final locations = _Locations();
    when(() => auth.state).thenReturn(
      AuthSuccess(
        UserEntity.empty().copyWith(
          name: 'Ana Perez',
          authMethod: 'EMAIL',
          email: 'ana@example.com',
        ),
      ),
    );
    when(() => auth.stream).thenAnswer((_) => const Stream.empty());
    when(() => locations.stream).thenAnswer((_) => const Stream.empty());
    when(() => locations.fetchCountries()).thenAnswer((_) async {});
    when(() => locations.fetchDepartments('co')).thenAnswer((_) async {});
    when(() => locations.state).thenReturn(
      const LocationsLoaded(
        countries: [
          CountryEntity(
            id: 'co',
            name: 'Colombia',
            isoCode: 'CO',
            dialCode: '+57',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<LocationsCubit>.value(value: locations),
        ],
        child: const MaterialApp(home: EditProfileScreen()),
      ),
    );
    await checkPhoneError(
      tester,
      find.descendant(
        of: find.byType(PhoneInputField),
        matching: find.byType(TextField),
      ),
    );
  });

  testWidgets('account phone errors follow focus and block invalid saves', (
    tester,
  ) async {
    final auth = _Auth();
    final locations = _Locations();
    when(() => auth.state).thenReturn(
      AuthSuccess(
        UserEntity.empty().copyWith(
          name: 'Ana Perez',
          authMethod: 'EMAIL',
          email: 'ana@example.com',
        ),
      ),
    );
    when(() => auth.stream).thenAnswer((_) => const Stream.empty());
    when(() => locations.stream).thenAnswer((_) => const Stream.empty());
    when(() => locations.fetchCountries()).thenAnswer((_) async {});
    when(
      () => locations.state,
    ).thenReturn(const LocationsLoaded(countries: []));
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<LocationsCubit>.value(value: locations),
        ],
        child: const MaterialApp(home: MyAccountScreen()),
      ),
    );
    final phone = find.descendant(
      of: find.byType(PhoneInputField),
      matching: find.byType(TextField),
    );
    final error = find.text(AppStrings.phoneError);
    CustomButton save() =>
        tester.widget<CustomButton>(find.byType(CustomButton).first);
    await tester.enterText(phone, '312345678');
    await tester.pump();
    expect(error, findsNothing);
    expect(save().onPressed, isNull);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(error, findsOneWidget);
    await tester.showKeyboard(phone);
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    await tester.enterText(phone, '3123456789');
    await tester.pump();
    expect(save().onPressed, isNotNull);
    await tester.enterText(phone, '');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(error, findsNothing);
  });

  testWidgets('social registration shows phone errors only after editing', (
    tester,
  ) async {
    final auth = _Auth();
    final locations = _Locations();
    when(() => auth.state).thenReturn(AuthInitial());
    when(() => auth.stream).thenAnswer((_) => const Stream.empty());
    when(() => locations.stream).thenAnswer((_) => const Stream.empty());
    when(() => locations.fetchCountries()).thenAnswer((_) async {});
    when(() => locations.state).thenReturn(
      const LocationsLoaded(
        countries: [
          CountryEntity(
            id: 'co',
            name: 'Colombia',
            isoCode: 'CO',
            dialCode: '+57',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<LocationsCubit>.value(value: locations),
        ],
        child: const MaterialApp(
          home: SocialRegisterCompletionScreen(
            name: 'Prueba',
            email: 'test@example.com',
            preAuthToken: 'test',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final phone = find
        .descendant(
          of: find.byType(PhoneInputField),
          matching: find.byType(TextField),
        )
        .last;
    await tester.enterText(phone, '312');
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.phoneError), findsNothing);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.phoneError), findsOneWidget);
    await tester.enterText(phone, '3123456789');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.phoneError), findsNothing);
  });
}
