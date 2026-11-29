import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/features/auth/presentation/widgets/id_selector.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_recipient.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_cubit.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements AnimalTransferRepository {}

void main() {
  for (final resultsAlreadyVisible in [true, false]) {
    testWidgets(
      'muestra resultados con teclado y recupera las acciones en ambos pasos (resultados previos: $resultsAlreadyVisible)',
      (tester) async {
        const size = Size(390, 740);
        const keyboard = 310.0;
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        final repository = _Repository();
        when(() => repository.getReasons()).thenAnswer(
          (_) async => const [TransferReason(code: 'SALE', name: 'Venta')],
        );
        when(() => repository.searchRecipients('Barb')).thenAnswer(
          (_) async => const TransferPage([
            AnimalTransferRecipient(
              id: 'recipient',
              name: 'bárbara JAMES',
              identificationNumber: '1234567',
              identificationType: 'CC',
            ),
          ], null),
        );
        final cubit = AnimalTransferCubit(
          repository: repository,
          animals: const [
            AnimalModel(
              id: 'animal',
              name: 'Brownie',
              code: 'AR-C010',
              family: 'Canino',
            ),
          ],
        );
        addTearDown(cubit.close);
        if (resultsAlreadyVisible) await cubit.search('Barb');
        await tester.pumpWidget(
          BlocProvider.value(
            value: cubit,
            child: const MaterialApp(home: AnimalTransferScreen()),
          ),
        );
        await tester.pumpAndSettle();

        final search = find.byKey(const Key('transfer-recipient-search'));
        final select = find.byKey(const Key('transfer-select-recipient'));
        await tester.ensureVisible(search);
        await tester.showKeyboard(search);
        tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
        await tester.pumpAndSettle();
        if (!resultsAlreadyVisible) {
          await tester.enterText(search, 'Barb');
          await tester.pump(const Duration(milliseconds: 350));
          await tester.pumpAndSettle();
        }

        final match = find.byKey(const Key('transfer-recipient-recipient'));
        expect(find.text('Bárbara James'), findsOneWidget);
        expect(
          tester.getBottomLeft(match).dy,
          lessThanOrEqualTo(size.height - keyboard),
        );
        expect(match.hitTestable(), findsOneWidget);
        expect(search.hitTestable(), findsOneWidget);
        expect(tester.widget<TextField>(search).focusNode?.hasFocus, isTrue);
        expect(select, findsNothing);

        tester.widget<TextField>(search).focusNode!.unfocus();
        tester.view.viewInsets = const FakeViewPadding(bottom: 12);
        await tester.pump();
        expect(select.hitTestable(), findsOneWidget);

        tester.view.resetViewInsets();
        await tester.pump();

        final searchScroll = find.byType(SingleChildScrollView).first;
        expect(
          tester.getTopLeft(select).dy - tester.getBottomLeft(searchScroll).dy,
          AppSpacing.l,
        );

        cubit.selectRecipient(cubit.state.results.single);
        cubit.confirmRecipient();
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Solicita a Bárbara', findRichText: true),
          findsOneWidget,
        );
        final identification = find.descendant(
          of: find.byType(IdSelector),
          matching: find.byType(TextFormField),
        );
        final confirm = find.byKey(const Key('transfer-confirm'));
        await tester.ensureVisible(identification);
        await tester.showKeyboard(identification);
        tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
        await tester.pumpAndSettle();
        expect(confirm, findsNothing);
        await tester.enterText(identification, '1234567');
        cubit.selectTransferReason('SALE');
        expect(cubit.state.canTransfer, isTrue);

        // The keyboard can dismiss while the input keeps focus.
        tester.view.viewInsets = const FakeViewPadding(bottom: 12);
        await tester.pump();
        expect(confirm.hitTestable(), findsOneWidget);
        final position = tester.getTopLeft(confirm);

        tester.view.resetViewInsets();
        await tester.pump();
        expect(tester.getTopLeft(confirm), position);
      },
    );
  }
}
