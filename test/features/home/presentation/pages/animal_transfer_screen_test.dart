import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/dropdowns/app_dropdown.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:animal_record/features/auth/presentation/widgets/id_selector.dart';
import 'package:animal_record/features/home/presentation/widgets/transfer_otp_input.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_recipient.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_cubit.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:mocktail/mocktail.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository extends Mock implements AnimalTransferRepository {}

void main() {
  Future<AnimalTransferCubit> openFlow(
    WidgetTester tester, {
    int count = 1,
    bool hasAnimalSelection = false,
    Size size = const Size(390, 844),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _Repository();
    when(() => repository.getReasons()).thenAnswer(
      (_) async => const [
        TransferReason(code: 'SALE', name: 'Venta'),
        TransferReason(code: 'OTHER', name: 'Otro'),
      ],
    );
    when(() => repository.searchRecipients('Barb')).thenAnswer(
      (_) async => const TransferPage([
        AnimalTransferRecipient(
          id: 'preview-recipient',
          name: 'Bárbara James',
          identificationNumber: '1234567',
          identificationType: 'CC',
        ),
      ], null),
    );
    when(
      () => repository.searchRecipients('nadie'),
    ).thenAnswer((_) async => const TransferPage([], null));
    TransferChallenge challenge(String id, Duration delay) => TransferChallenge(
      id: id,
      channel: 'EMAIL',
      maskedDestination: 'a***@example.com',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      resendAvailableAt: DateTime.now().add(delay),
    );
    when(
      () => repository.startChallenge(),
    ).thenAnswer((_) async => challenge('first', Duration.zero));
    when(
      () => repository.resendChallenge('first'),
    ).thenAnswer((_) async => challenge('second', const Duration(minutes: 3)));
    final cubit = AnimalTransferCubit(
      animals: List.generate(count, _animal),
      repository: repository,
    );
    addTearDown(cubit.close);
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AnimalTransferScreen(
                      hasAnimalSelection: hasAnimalSelection,
                    ),
                  ),
                ),
                child: const Text('Abrir transferencia'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir transferencia'));
    await tester.pumpAndSettle();
    return cubit;
  }

  testWidgets('searches, selects, confirms and returns without losing input', (
    tester,
  ) async {
    await openFlow(tester);
    expect(find.byKey(const Key('transfer-animal-animal-0')), findsOneWidget);
    expect(find.text('Bárbara James'), findsNothing);
    await tester.enterText(
      find.byKey(const Key('transfer-recipient-search')),
      'Barb',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('transfer-select-recipient'));
    expect(tester.widget<CustomButton>(button).onPressed, isNull);
    final recipient = find.byKey(
      const Key('transfer-recipient-preview-recipient'),
    );
    await tester.ensureVisible(recipient);
    await tester.tap(recipient);
    await tester.pumpAndSettle();
    expect(tester.widget<CustomButton>(button).onPressed, isNotNull);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Confirmar usuario', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('Solicita a Bárbara', findRichText: true),
      findsOneWidget,
    );
    final confirm = find.byKey(const Key('transfer-confirm'));
    expect(tester.widget<CustomButton>(confirm).onPressed, isNull);
    expect(
      tester.widget<IdSelector>(find.byType(IdSelector)).idTypeEnabled,
      isFalse,
    );
    final identification = find.descendant(
      of: find.byType(IdSelector),
      matching: find.byType(TextFormField),
    );
    await tester.ensureVisible(identification);
    await tester.enterText(identification, '1234567');
    await tester.pumpAndSettle();
    expect(tester.widget<CustomButton>(confirm).onPressed, isNull);
    await tester.ensureVisible(find.byKey(const Key('transfer-reason')));
    await tester.tap(find.text('Seleccionar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Venta'));
    await tester.pumpAndSettle();
    expect(tester.widget<CustomButton>(confirm).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('transfer-confirm')));
    await tester.pumpAndSettle();
    expect(find.byType(TransferOtpInput), findsOneWidget);
    final verify = find.byKey(const Key('transfer-verify-code'));
    expect(tester.widget<CustomButton>(verify).onPressed, isNull);
    final code = find.descendant(
      of: find.byType(TransferOtpInput),
      matching: find.byType(TextField),
    );
    await tester.enterText(code, '1234');
    await tester.pumpAndSettle();
    expect(tester.widget<CustomButton>(verify).onPressed, isNull);
    await tester.enterText(code, '12345');
    await tester.pumpAndSettle();
    expect(tester.widget<CustomButton>(verify).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('transfer-verification-back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transfer-back')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('transfer-recipient-search')))
          .controller!
          .text,
      'Barb',
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(identification).initialValue,
      '1234567',
    );
    expect(
      tester
          .widget<AppDropdown<String>>(find.byKey(const Key('transfer-reason')))
          .value,
      'SALE',
    );
    expect(tester.widget<CustomButton>(confirm).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('transfer-back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Limpiar búsqueda'));
    await tester.pumpAndSettle();
    expect(find.text('Bárbara James'), findsNothing);
    expect(find.byKey(const Key('transfer-select-recipient')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expands all five animals in both steps on a small screen', (
    tester,
  ) async {
    final cubit = await openFlow(tester, count: 5, size: const Size(320, 640));
    final toggle = find.byKey(const Key('transfer-animals-toggle'));
    final arrow = find.descendant(of: toggle, matching: find.byType(RotatedBox));
    expect(tester.widget<RotatedBox>(arrow).quarterTurns, 1);
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    expect(tester.widget<RotatedBox>(arrow).quarterTurns, 0);
    expect(find.byKey(const Key('transfer-animal-animal-0')), findsNothing);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<RotatedBox>(arrow).quarterTurns, 1);
    for (var index = 0; index < 5; index++) {
      expect(find.byKey(Key('transfer-animal-animal-$index')), findsOneWidget);
    }
    await cubit.search('Barb');
    cubit.selectRecipient(cubit.state.results.single);
    cubit.confirmRecipient();
    await cubit.loadReasons();
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('transfer-animal-animal-4')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('transfer-confirm')), findsOneWidget);
    final reason = find.byKey(const Key('transfer-reason'));
    await tester.ensureVisible(reason);
    final form = Scrollable.of(tester.element(reason)).position;
    final before = form.pixels;
    await tester.showKeyboard(
      find.descendant(
        of: find.byType(IdSelector),
        matching: find.byType(TextFormField),
      ),
    );
    addTearDown(tester.view.resetViewInsets);
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pumpAndSettle();
    await tester.ensureVisible(reason);
    final openingOffset = form.pixels;
    await tester.tap(find.text('Seleccionar'));
    await tester.pump();
    expect(find.text('Venta'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(form.pixels, openingOffset);
    final viewport = form.viewportDimension;
    for (final inset in [160.0, 80.0, 12.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pump(const Duration(milliseconds: 16));
      expect(form.viewportDimension, viewport);
      expect((form.pixels - openingOffset).abs(), lessThan(60));
    }
    await tester.pumpAndSettle();
    expect(form.extentAfter, 0);
    await tester.tap(find.text('Seleccionar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seleccionar'));
    for (final ms in [0, 16, 150, 300]) {
      await tester.pump(Duration(milliseconds: ms));
      final button = find.byKey(const Key('transfer-confirm'));
      expect(form.extentAfter, 0);
      expect(
        tester.getTopLeft(button).dy - tester.getBottomLeft(reason).dy,
        24,
      );
    }
    expect(form.pixels, greaterThan(before));
    expect(form.extentAfter, 0);
    await tester.tap(find.text('Otro'));
    await tester.pumpAndSettle();
    expect(cubit.state.requiresOtherReason, isTrue);
    await tester.ensureVisible(reason);
    await tester.tap(find.text('Otro'));
    await tester.pumpAndSettle();
    expect(form.extentAfter, 0);
    await tester.tap(find.text('Venta'));
    await tester.pumpAndSettle();
    expect(cubit.state.transferReasonCode, 'SALE');
    expect(tester.takeException(), isNull);
  });

  testWidgets('untouched transfer closes without confirmation', (tester) async {
    await openFlow(tester);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(AnimalTransferScreen), findsNothing);
    expect(find.text('Abrir transferencia'), findsOneWidget);
  });

  testWidgets('manually selected animals require confirmation', (tester) async {
    await openFlow(tester, hasAnimalSelection: true);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí'));
    await tester.pumpAndSettle();
    expect(find.text('Abrir transferencia'), findsOneWidget);
  });

  testWidgets('empty search and cancellation leave the original route intact', (
    tester,
  ) async {
    await openFlow(tester);
    await tester.enterText(
      find.byKey(const Key('transfer-recipient-search')),
      'nadie',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('No se han encontrado resultados'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(find.byType(AnimalTransferScreen), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí'));
    await tester.pumpAndSettle();
    expect(find.byType(AnimalTransferScreen), findsNothing);
    expect(find.text('Abrir transferencia'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('identification mismatch appears only after leaving the field', (
    tester,
  ) async {
    final cubit = await openFlow(tester);
    await cubit.search('Barb');
    cubit.selectRecipient(cubit.state.results.single);
    cubit.confirmRecipient();
    await cubit.loadReasons();
    cubit.selectTransferReason('SALE');
    await tester.pumpAndSettle();

    final input = find.descendant(
      of: find.byType(IdSelector),
      matching: find.byType(TextFormField),
    );
    final error = find.text('La identificación no coincide.');
    final confirm = find.byKey(const Key('transfer-confirm'));
    await tester.ensureVisible(input);
    await tester.enterText(input, '1');
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    expect(tester.widget<CustomButton>(confirm).onPressed, isNull);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(error, findsOneWidget);
    expect(tester.widget<CustomButton>(confirm).onPressed, isNull);

    await tester.showKeyboard(input);
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    await tester.enterText(input, '1234567');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    expect(tester.widget<CustomButton>(confirm).onPressed, isNotNull);
  });

  testWidgets(
    'Other shows a required description field using the shared input',
    (tester) async {
      final cubit = await openFlow(tester);
      await cubit.search('Barb');
      cubit.selectRecipient(cubit.state.results.single);
      cubit.confirmRecipient();
      await cubit.loadReasons();
      cubit.updateIdentificationNumber('1234567');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('transfer-reason')));
      await tester.tap(find.text('Seleccionar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otro'));
      await tester.pumpAndSettle();
      final other = find.byKey(const Key('transfer-other-reason'));
      final confirm = find.byKey(const Key('transfer-confirm'));
      expect(find.text('¿Cuál?', findRichText: true), findsOneWidget);
      expect(tester.widget<CustomButton>(confirm).onPressed, isNull);
      final input = find.descendant(
        of: other,
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(input);
      await tester.enterText(input, 'Cesión familiar');
      await tester.pumpAndSettle();
      expect(tester.widget<CustomButton>(confirm).onPressed, isNotNull);
      await tester.tap(find.byKey(const Key('transfer-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transfer-select-recipient')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CustomTextField>(other).initialValue,
        'Cesión familiar',
      );
      await tester.ensureVisible(find.byKey(const Key('transfer-reason')));
      await tester.tap(find.text('Otro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Venta'));
      await tester.pumpAndSettle();
      expect(other, findsNothing);
      expect(cubit.state.otherReasonDetail, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('OTP resend clears the code and starts the server countdown', (
    tester,
  ) async {
    final cubit = await openFlow(tester);
    await cubit.search('Barb');
    cubit.selectRecipient(cubit.state.results.single);
    cubit.confirmRecipient();
    await cubit.loadReasons();
    cubit.updateIdentificationNumber('1234567');
    cubit.selectTransferReason('SALE');
    cubit.startVerification();
    await tester.pumpAndSettle();
    final otp = find.byType(TransferOtpInput);
    final shared = tester.widget<TransferOtpInput>(otp);
    expect(shared.maskedDestination, 'a***@example.com');
    expect(shared.isPhone, isFalse);
    await tester.enterText(
      find.descendant(of: otp, matching: find.byType(TextField)),
      '12345',
    );
    await tester.pumpAndSettle();
    final resend = find.byKey(const Key('transfer-resend-code'));
    await tester.ensureVisible(resend);
    await tester.tap(resend);
    await tester.pump();
    expect(tester.widget<TransferOtpInput>(otp).controller.text, isEmpty);
    expect(tester.widget<TextButton>(resend).onPressed, isNull);
    expect(
      tester
          .widget<CustomButton>(find.byKey(const Key('transfer-verify-code')))
          .onPressed,
      isNull,
    );
    expect(cubit.state.challenge!.id, 'second');
    await tester.tap(find.byKey(const Key('transfer-verification-back')));
    await tester.pumpAndSettle();
    expect(find.byType(IdSelector), findsOneWidget);
    expect(cubit.state.identificationNumber, '1234567');
    expect(cubit.state.transferReasonCode, 'SALE');
    expect(tester.takeException(), isNull);
  });
}

AnimalModel _animal(int index) => AnimalModel(
  id: 'animal-$index',
  name: 'Brownie $index',
  code: 'AR-C01$index',
  family: 'Canino',
  breed: 'Labrador',
  sex: 'macho',
  ageDisplay: '10 años',
);
