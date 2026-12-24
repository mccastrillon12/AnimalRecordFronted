import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:animal_record/features/home/data/services/animal_weight_service.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/animal_weight_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Weights extends Mock implements AnimalWeightService {}

void main() {
  testWidgets('Guardar requiere fecha y peso positivo en kg o lb', (
    tester,
  ) async {
    final weights = _Weights();
    when(() => weights.cachedHistory('a')).thenReturn([]);
    when(() => weights.cachedPreferences).thenReturn(const WeightPreferences());
    di.sl.registerSingleton<AnimalWeightService>(weights);
    addTearDown(() => di.sl.unregister<AnimalWeightService>());
    await tester.pumpWidget(
      const MaterialApp(
        home: AnimalWeightScreen(
          animal: AnimalModel(
            id: 'a',
            name: 'Luna',
            family: 'Felino',
            code: 'AR-F001',
          ),
        ),
      ),
    );
    expect(find.text('Cancelar'), findsNothing);
    final closePosition = tester.getCenter(find.byIcon(Icons.close));
    await tester.tap(find.textContaining('Registrar peso').last);
    await tester.pumpAndSettle();
    expect(find.text('Cancelar'), findsOneWidget);
    expect(tester.getCenter(find.byIcon(Icons.close)), closePosition);
    bool enabled() =>
        tester
            .widget<CustomButton>(find.widgetWithText(CustomButton, 'Guardar'))
            .onPressed !=
        null;
    final date = tester.widget<CustomDateField>(find.byType(CustomDateField));
    final today = DateTime.now().toUtc().subtract(const Duration(hours: 5));
    expect(DateUtils.isSameDay(date.value, today), isTrue);
    expect(enabled(), isFalse);
    final fields = find.byType(EditableText);
    await tester.enterText(fields.first, '5');
    await tester.pump();
    expect(enabled(), isTrue);
    date.onChanged!(DateTime(2025, 1, 1));
    await tester.pump();
    expect(enabled(), isTrue);
    await tester.enterText(fields.first, '');
    await tester.pump();
    expect(enabled(), isFalse);
    await tester.enterText(fields.last, '0');
    await tester.pump();
    expect(enabled(), isFalse);
    await tester.enterText(fields.last, '12');
    await tester.pump();
    expect(enabled(), isTrue);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 320);
    addTearDown(tester.view.reset);
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.pumpAndSettle();
    await tester.ensureVisible(fields.last);
    await tester.pumpAndSettle();
    expect(fields.last.hitTestable(), findsOneWidget);
    expect(tester.widget<EditableText>(fields.last).controller.text, '12');
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.text('Cancelar').hitTestable(), findsOneWidget);
    expect(find.text('Guardar').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
