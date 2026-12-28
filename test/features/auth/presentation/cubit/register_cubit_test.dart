import 'package:animal_record/features/auth/presentation/cubit/register_cubit.dart';
import 'package:animal_record/features/auth/presentation/cubit/register_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late RegisterCubit cubit;

  setUp(() {
    cubit = RegisterCubit(role: 'PROPIETARIO_MASCOTA');
    addTearDown(cubit.close);
  });

  test('switching to phone leaves the optional email empty', () {
    cubit
      ..accessMethodChanged(AccessMethod.email)
      ..emailChanged('ana@example.com')
      ..emailErrorChanged(true)
      ..accessMethodChanged(AccessMethod.phone)
      ..phoneChanged('3123456789')
      ..nextStep();

    expect(cubit.state.email.value, isEmpty);
    expect(cubit.state.isEmailAttempted, isFalse);
    expect(cubit.state.emailError, isFalse);
    expect(cubit.state.phone.value, '3123456789');
  });

  test('switching to email clears the phone and its validation', () {
    cubit
      ..accessMethodChanged(AccessMethod.phone)
      ..phoneCountryIdChanged('CO')
      ..phoneChanged('3123456789')
      ..phoneErrorChanged(true)
      ..accessMethodChanged(AccessMethod.email);

    expect(cubit.state.phone.value, isEmpty);
    expect(cubit.state.phoneCountryId, isEmpty);
    expect(cubit.state.isPhoneAttempted, isFalse);
    expect(cubit.state.phoneError, isFalse);
  });

  test('selecting the current method again preserves the input', () {
    cubit
      ..accessMethodChanged(AccessMethod.email)
      ..emailChanged('ana@example.com')
      ..accessMethodChanged(AccessMethod.email);

    expect(cubit.state.email.value, 'ana@example.com');
  });
}
