import 'package:animal_record/core/constants/app_strings.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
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
