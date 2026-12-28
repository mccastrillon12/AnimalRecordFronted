import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/features/home/data/services/animal_deworming_service.dart';
import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/features/home/data/services/animal_weight_service.dart';
import 'package:animal_record/core/widgets/media/image_preview_dialog.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/widgets/buttons/custom_radio_button.dart';
import 'package:animal_record/core/widgets/dropdowns/app_dropdown.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:animal_record/core/widgets/inputs/dashed_file_picker.dart';
import 'package:animal_record/core/widgets/inputs/labeled_toggle.dart';
import 'package:animal_record/core/widgets/inputs/reminder_days_field.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/animal_deworming_screen.dart';
import 'package:animal_record/features/medical_documents/presentation/widgets/medical_document_card.dart';
import 'package:animal_record/features/shared_files/domain/entities/shared_file_analysis_entity.dart';
import 'package:animal_record/features/shared_files/domain/usecases/export_shared_file_analysis_pdf_usecase.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';

class _CapturePdfExport extends Fake
    implements ExportSharedFileAnalysisPdfUseCase {
  final requests = <SharedFileAnalysisEntity>[];

  @override
  Future<bool> call(SharedFileAnalysisEntity analysis) async {
    requests.add(analysis);
    return false;
  }
}

void main() {
  test('agenda opens editing only for writable records under 48 hours', () {
    final dio = Dio();
    addTearDown(dio.close);
    final service = AnimalDewormingService(
      ApiClient(dio: dio, logger: Logger(level: Level.off)),
    );
    final now = DateTime.now().toUtc();
    final recent = now.subtract(const Duration(hours: 47, minutes: 59));
    DewormingCertificate certificate(
      DateTime? created, {
      bool writable = true,
      String? periodId,
      Map<String, dynamic> flags = const {},
    }) => DewormingCertificate(
      animal: AnimalModel(
        id: 'animal-1',
        name: 'Brownie',
        code: 'AR-C012',
        family: 'Canino',
        readOnly: !writable,
      ),
      periodId: periodId,
      service: service,
      record: DewormingRecord({
        'id': 'record-1',
        'createdAt': created?.toIso8601String(),
        'appliedOn': '2020-01-01',
        ...flags,
      }),
    );

    final editable = certificate(recent);
    expect(editable.agendaDestination(), isNot(isA<DewormingCertificate>()));
    for (final preview in [
      certificate(now.subtract(const Duration(hours: 48))),
      certificate(now.subtract(const Duration(hours: 49))),
      certificate(null),
      certificate(recent, flags: {'createdAt': 'invalid'}),
      certificate(recent, flags: {'readOnly': true}),
      certificate(recent, flags: {'canEdit': false}),
      certificate(recent, writable: false),
      certificate(recent, periodId: 'previous'),
    ]) {
      expect(preview.agendaDestination(), same(preview));
    }
  });

  test('Numeric doses round-trip for every catalog product', () {
    for (final entry in {
      'Suspensión oral': 'ml',
      'Inyectable': 'ml',
      'Spray': 'ml',
      'Shampoo': 'ml',
      'Solución tópica': 'ml',
      'Tableta': 'Tabletas',
      'Tableta o comprimidos': 'Tabletas',
      'Tabletas masticables': 'Tabletas',
      'Pipeta': 'ud',
      'Collar': 'ud',
      'Collar antiparasitario': 'ud',
      'Collares': 'ud',
      'Pasta oral': 'g',
    }.entries) {
      expect(dewormingDoseUnit(entry.key), entry.value);
      expect(editableDewormingDose('0,75 ${entry.value}'), '0,75');
    }
    expect(editableDewormingDose('Media tableta'), 'Media tableta');
  });
  test('application day follows Colombia at the UTC day boundary', () {
    expect(
      dewormingApplicationToday(DateTime.utc(2026, 12, 18, 3, 8)),
      DateTime(2026, 12, 17),
    );
    expect(
      dewormingApplicationToday(DateTime.utc(2026, 12, 18, 5)),
      DateTime(2026, 12, 18),
    );
  });
  testWidgets('invita a registrar la primera desparasitación en Vigente', (
    tester,
  ) async {
    final dio = Dio();
    addTearDown(dio.close);
    Map<String, dynamic>? created;
    Map<String, dynamic>? mixedRecord() => created == null
        ? null
        : {
            ...created!,
            'id': 'mixed-record',
            'productTypeName': 'Solución tópica',
            'version': 1,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          };
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (request.method == 'POST') {
            created = request.data as Map<String, dynamic>;
          }
          final data = switch (request.path) {
            '/catalogs/deworming-product-types' => [
              if (request.queryParameters['type'] == 'MIXED')
                {
                  'id': 'mixed-topical',
                  'type': 'MIXED',
                  'name': 'Solución tópica',
                },
            ],
            '/animals/animal-1/deworming/current' => {
              'internal': null,
              'external': null,
              'mixed': mixedRecord(),
            },
            '/animals/animal-1/deworming/mixed-record' => mixedRecord(),
            _ => {
              'items': [if (mixedRecord() case final record?) record],
            },
          };
          handler.resolve(Response(requestOptions: request, data: data));
        },
      ),
    );
    di.sl.registerSingleton<ApiClient>(
      ApiClient(
        dio: dio,
        logger: Logger(level: Level.off),
      ),
    );
    addTearDown(() => di.sl.unregister<ApiClient>());
    await tester.pumpWidget(
      const MaterialApp(
        home: AnimalDewormingScreen(
          animal: AnimalModel(
            id: 'animal-1',
            name: 'Brownie',
            code: 'AR-C012',
            family: 'Canino',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MedicalDocumentCard), findsNothing);
    expect(
      find.text('Aún no hay registros de desparasitación.'),
      findsOneWidget,
    );
    final invitation = find.text(
      'Registra la primera desparasitación de tu animal.',
    );
    expect(invitation, findsOneWidget);
    expect(find.text('+ Nueva desparasitación'), findsOneWidget);
    await tester.tap(find.text('+ Nueva desparasitación'));
    await tester.pumpAndSettle();
    final kg = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.hintText == '- kg',
    );
    expect(tester.widget<TextField>(kg).controller!.text, isEmpty);
    await tester.tap(find.byIcon(Icons.help).first);
    await tester.pumpAndSettle();
    expect(find.text('Ingresa el peso del animal en kg o lb.'), findsOneWidget);
    await tester.enterText(kg, '5');
    await tester.pump();
    expect(find.text('11,02'), findsOneWidget);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '5.2',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    await tester.pump();
    final controller = tester.widget<TextField>(kg).controller!;
    expect(controller.text, '5,2');
    expect(controller.selection.baseOffset, 2);
    expect(find.text('11,46'), findsOneWidget);
    await tester.enterText(kg, '');
    final mixedOption = find.text('Mixta');
    await Scrollable.ensureVisible(tester.element(mixedOption), alignment: 0.4);
    await tester.pumpAndSettle();
    final radios = find.byType(CustomRadioButton<String>);
    final internal = tester.getRect(radios.at(0));
    final external = tester.getRect(radios.at(1));
    final mixed = tester.getRect(radios.at(2));
    expect(
      external.left - internal.right,
      closeTo(mixed.left - external.right, 0.5),
    );
    expect(
      mixed.right,
      closeTo(tester.getTopRight(find.byType(AppDropdown<String>)).dx, 0.5),
    );
    await tester.tap(mixedOption);
    await tester.pumpAndSettle();
    final selector = tester.widget<AppDropdown<String>>(
      find.byType(AppDropdown<String>),
    );
    expect(selector.items, ['mixed-topical']);
    selector.onChanged!('mixed-topical');
    await tester.pumpAndSettle();
    for (final entry in {
      'Marca': 'Marca de prueba',
      'Dosis/Cantidad': '0,75',
    }.entries) {
      final field = find.descendant(
        of: find.byWidgetPredicate(
          (widget) => widget is CustomTextField && widget.label == entry.key,
        ),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(field);
      await tester.enterText(field, entry.value);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(created?['type'], 'MIXED');
    expect(created?['productTypeId'], 'mixed-topical');
    expect(created?['dose'], '0,75 ml');
    expect(created?.containsKey('weight'), isFalse);
    expect(created?.containsKey('weightUnit'), isFalse);
    await tester.pump(const Duration(seconds: 4));
    final mixedTitle = find.text('Desparasitación mixta');
    await tester.scrollUntilVisible(
      mixedTitle,
      150,
      scrollable: find.byType(Scrollable).last,
    );
    expect(mixedTitle, findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver certificado'));
    await tester.pumpAndSettle();
    expect(find.byType(DewormingCertificate), findsOneWidget);
    expect(find.text('Mixta'), findsOneWidget);
    await tester.tap(find.byKey(const Key('deworming-certificate-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AppDropdown<String>>(find.byType(AppDropdown<String>))
          .value,
      'mixed-topical',
    );
    final countdown = find.textContaining('Modo edición expira en');
    expect(
      tester.widget<Text>(countdown).style?.color,
      AppColors.semanticAzulMedio,
    );
    final badge = tester.widget<Container>(
      find.ancestor(of: countdown, matching: find.byType(Container)).first,
    );
    expect((badge.decoration! as BoxDecoration).color, AppColors.bgHielo);
  });

  testWidgets('opens current records, history, certificate and creation form', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dio = Dio();
    addTearDown(dio.close);
    const record = {
      'id': 'record-1',
      'type': 'INTERNAL',
      'appliedOn': '2026-12-08',
      'brand': 'Milpro',
      'createdByName': 'Bárbara James',
      'dose': 'Texto del tutor',
      'productTypeId': 'internal-chewable',
      'productTypeName': 'Tableta masticable',
      'hasLabel': true,
      'weightKg': 7,
      'weightLb': 15.4321,
      'weightUnit': 'LB',
      'version': 1,
    };
    Map<String, dynamic>? savedPayload;
    var rejectEdit = true;
    var recordVersion = 1;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (request.method == 'POST' || request.method == 'PUT') {
            savedPayload = request.data as Map<String, dynamic>;
            if (request.method == 'PUT' && rejectEdit) {
              rejectEdit = false;
              recordVersion = 2;
              handler.reject(
                DioException(
                  requestOptions: request,
                  type: DioExceptionType.badResponse,
                  response: Response(requestOptions: request, statusCode: 409),
                ),
              );
              return;
            }
          }
          final type = request.queryParameters['type'];
          final data = switch (request.path) {
            '/catalogs/deworming-product-types' => [
              {
                'id': type == 'INTERNAL'
                    ? 'internal-chewable'
                    : 'external-chewable',
                'type': type,
                'name': 'Tableta masticable',
              },
            ],
            '/animals/animal-1/weights' => {
              'items': [
                {'id': 'c', 'date': '2025-03-15', 'weightKg': 9, 'version': 1},
                {'id': 'a', 'date': '2025-03-01', 'weightKg': 8, 'version': 1},
                {'id': 'b', 'date': '2025-03-10', 'weightKg': 8, 'version': 1},
              ],
            },
            '/animals/animal-1/deworming/current' => {
              'internal': record,
              'external': null,
              'currentWeightKg': 8,
            },
            '/animals/animal-1/deworming'
                when request.queryParameters['cursor'] == 'older' =>
              {
                'items': [
                  {
                    'id': 'record-3',
                    'type': 'INTERNAL',
                    'appliedOn': '2026-11-10',
                    'brand': 'Interna anterior',
                    'manufacturer': null,
                    'dose': 'Texto del tutor',
                    'hasLabel': false,
                  },
                  {
                    'id': 'record-4',
                    'type': 'EXTERNAL',
                    'appliedOn': '2026-10-09',
                    'brand': 'Externa anterior',
                    'manufacturer': null,
                    'dose': 'Texto del tutor',
                    'hasLabel': false,
                  },
                  record,
                ],
                'nextCursor': null,
              },
            '/animals/animal-1/deworming' => {
              'items': [
                record,
                {
                  'id': 'record-2',
                  'type': 'EXTERNAL',
                  'appliedOn': '2026-12-07',
                  'brand': 'Revolución 6%',
                  'manufacturer': null,
                  'dose': 'Texto del tutor',
                  'hasLabel': false,
                },
              ],
              'nextCursor': 'older',
            },
            '/animals/animal-1/deworming/record-1' => {
              ...record,
              'version': recordVersion,
            },
            '/animals/animal-1/deworming/record-1/label/download-url' => {
              'downloadUrl': 'https://example.test/etiqueta.png',
            },
            _ => throw StateError('Ruta inesperada: ${request.path}'),
          };
          handler.resolve(
            Response(requestOptions: request, data: data, statusCode: 200),
          );
        },
      ),
    );
    di.sl.registerSingleton<ApiClient>(
      ApiClient(
        dio: dio,
        logger: Logger(level: Level.off),
      ),
    );
    addTearDown(() => di.sl.unregister<ApiClient>());
    final export = _CapturePdfExport();
    di.sl.registerSingleton<AnimalWeightService>(
      AnimalWeightService(di.sl<ApiClient>()),
    );
    addTearDown(() => di.sl.unregister<AnimalWeightService>());
    di.sl.registerSingleton<ExportSharedFileAnalysisPdfUseCase>(export);
    addTearDown(() => di.sl.unregister<ExportSharedFileAnalysisPdfUseCase>());
    await tester.pumpWidget(
      const MaterialApp(
        home: AnimalDewormingScreen(
          animal: AnimalModel(
            id: 'animal-1',
            name: 'Brownie',
            code: 'AR-C012',
            family: 'Canino',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MedicalDocumentCard), findsNWidgets(3));
    expect(find.text('Ver certificado'), findsOneWidget);
    final emptyCard = find.byType(MedicalDocumentCard).last;
    expect(
      find.descendant(of: emptyCard, matching: find.text('—')),
      findsNWidgets(2),
    );
    final activeCard = find.byType(MedicalDocumentCard).first;
    final product = find.descendant(
      of: activeCard,
      matching: find.text('Milpro'),
    );
    final action = find.descendant(
      of: activeCard,
      matching: find.byWidgetPredicate((widget) => widget is TextButton),
    );
    expect(tester.getTopLeft(action).dy - tester.getBottomLeft(product).dy, 24);
    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.text('Diciembre 8, 2026'), findsOneWidget);
    await tester.longPress(find.text('Diciembre 8, 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Editar desparasitación'), findsNothing);
    expect(find.text('Por:'), findsOneWidget);
    expect(find.text('Bárbara James'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Por:')).dy -
          tester.getBottomLeft(find.text('Producto:').first).dy,
      8,
    );
    expect(find.text('Interna'), findsOneWidget);
    expect(find.text('Externa'), findsOneWidget);
    final historyMenus = find.byIcon(Icons.more_vert);
    expect(historyMenus, findsNWidgets(2));
    expect(
      tester.getCenter(historyMenus.first).dy,
      closeTo(tester.getCenter(find.text('Diciembre 8, 2026')).dy, 2),
    );
    for (final option in ['Editar', 'Eliminar']) {
      await tester.tap(historyMenus.first);
      await tester.pumpAndSettle();
      expect(find.text('Editar'), findsOneWidget);
      expect(find.text('Eliminar'), findsOneWidget);
      expect(
        tester
            .getTopRight(find.widgetWithText(PopupMenuItem<String>, 'Editar'))
            .dx,
        closeTo(tester.getCenter(historyMenus.first).dx, 0.5),
      );
      expect(
        tester.widget<Text>(find.text('Eliminar')).style?.color,
        AppColors.errorRojo,
      );
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
      if (option == 'Editar') {
        expect(find.text('Editar desparasitación'), findsOneWidget);
        await tester.binding.handlePopRoute();
      } else {
        expect(
          find.text('¿Está seguro de eliminar esta desparasitación?'),
          findsOneWidget,
        );
        await tester.tap(find.text('Cancelar'));
      }
      await tester.pumpAndSettle();
      expect(historyMenus, findsNWidgets(2));
      expect(find.byType(DewormingCertificate), findsNothing);
    }
    await tester.tap(find.text('Ver certificado').first);
    await tester.pumpAndSettle();
    expect(find.byType(DewormingCertificate), findsOneWidget);
    expect(find.text('15,43 lb'), findsOneWidget);
    expect(find.text('Tableta masticable'), findsOneWidget);
    final title = find.byKey(const Key('deworming-certificate-title'));
    final titlePosition = tester.getTopLeft(title);
    await tester.tap(find.byKey(const Key('deworming-certificate-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Editar'), findsOneWidget);
    await tester.tap(find.text('Enviar'));
    await tester.pumpAndSettle();
    final pdf = export.requests.single;
    expect(pdf.documentType, dewormingCardPdfTitle);
    expect(pdf.patient.weight, '15,43 lb');
    expect(pdf.veterinarian, isNull);
    expect(
      pdf.medications.first.originalUrl,
      'https://example.test/etiqueta.png',
    );
    expect(pdf.medications.map((application) => application.name), [
      'Interna',
      'Interna',
      'Externa',
      'Externa',
    ]);
    expect(
      pdf.medications.map(
        (application) => application.details
            .firstWhere((field) => field.label == 'Marca')
            .value,
      ),
      ['Milpro', 'Interna anterior', 'Revolución 6%', 'Externa anterior'],
    );
    final menu = find.byKey(const Key('deworming-certificate-menu'));
    final menuCenter = tester.getCenter(menu);
    final label = find.text('Ver etiqueta');
    await Scrollable.ensureVisible(tester.element(label), alignment: 0.4);
    await tester.pumpAndSettle();
    await tester.tap(label);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      tester
          .widget<PreviewOverlayControls>(find.byType(PreviewOverlayControls))
          .closeButtonRect
          .center,
      menuCenter,
    );
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    final gap = find.byKey(
      const Key('deworming-certificate-fixed-content-gap'),
    );
    expect(tester.getSize(gap).height, AppSpacing.xl);
    final footer = find.byKey(const Key('deworming-certificate-footer-logo'));
    await tester.scrollUntilVisible(
      footer,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(
      find.descendant(of: footer, matching: find.text('ANIMAL RECORD')),
      findsOneWidget,
    );
    expect(tester.getTopLeft(title), titlePosition);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    expect(find.text('Editar desparasitación'), findsOneWidget);
    final editKg = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.hintText == '- lb',
    );
    await tester.enterText(editKg, '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(savedPayload?['version'], 1);
    expect(find.byType(DewormingCertificate), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(editKg, '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(savedPayload?['version'], 2);
    expect(savedPayload?.containsKey('weight'), isFalse);
    expect(savedPayload?.containsKey('weightUnit'), isFalse);
    expect(savedPayload?.containsKey('removeLabel'), isFalse);
    expect(find.byType(DewormingCertificate), findsNothing);
    expect(find.text('Desparasitación guardada exitosamente.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vigente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Nueva desparasitación'));
    await tester.pumpAndSettle();
    final header = find.byKey(const Key('deworming-application-date'));
    expect(header, findsOneWidget);
    expect(find.text('-ml'), findsOneWidget);
    final labelToggle = find.widgetWithText(LabeledToggle, 'Subir etiqueta');
    await Scrollable.ensureVisible(tester.element(labelToggle), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(labelToggle);
    await tester.pumpAndSettle();
    expect(find.byType(DashedFilePicker), findsOneWidget);
    expect(find.text('Pulsa aquí para subir una imagen'), findsOneWidget);
    await tester.tap(labelToggle);
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(find.text('Peso')),
      alignment: 0.45,
    );
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(header).dy,
      lessThan(tester.getTopLeft(find.text('Peso')).dy),
    );
    await tester.tap(find.byIcon(Icons.help).first);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'El peso precargado corresponde al último registrado en la aplicación en:\nMarzo 10, 2025',
      ),
      findsOneWidget,
    );
    final help = find.ancestor(
      of: find.byIcon(Icons.help).first,
      matching: find.byType(Tooltip),
    );
    final shape =
        (tester.widget<Tooltip>(help).decoration as ShapeDecoration).shape;
    expect(shape.preferPaintInterior, isFalse);
    final outline = shape.getOuterPath(const Rect.fromLTWH(0, 0, 256, 80));
    expect(outline.contains(const Offset(-3, 30)), isTrue);
    expect(outline.contains(const Offset(0, 30)), isTrue);

    await tester.pump(const Duration(seconds: 3));
    expect(find.textContaining('Marzo 10, 2025'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('Marzo 10, 2025'), findsNothing);
    for (final unit in ['kg', 'lb']) {
      final field = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == '- $unit',
      );
      expect(
        tester.widget<TextField>(field).controller!.text,
        unit == 'kg' ? '8,0' : '17,64',
      );
    }
    final formTitle = find.text('Nueva desparasitación');
    final formTitlePosition = tester.getTopLeft(formTitle);
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(formTitle), formTitlePosition);
    final reminder = find.widgetWithText(
      LabeledToggle,
      'Recordar próxima dosis',
    );
    await tester.ensureVisible(reminder);
    await tester.tap(reminder);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ReminderDaysField>(find.byType(ReminderDaysField))
          .selectedDays,
      isEmpty,
    );
    TextSpan optionalLabel(String name) =>
        tester
                .widget<RichText>(
                  find.text('$name (opcional)', findRichText: true),
                )
                .text
            as TextSpan;
    final manufacturer = optionalLabel('Fabricante');
    final notification = optionalLabel('Notificar recordatorio');
    expect(
      notification.children!.first.style,
      manufacturer.children!.first.style,
    );
    expect(
      notification.children!.last.style,
      manufacturer.children!.last.style,
    );
    expect(
      find.descendant(
        of: find.byType(ReminderDaysField),
        matching: find.byIcon(Icons.info),
      ),
      findsNothing,
    );
    expect(find.text('Guardar'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(find.text('Guardar'), findsNothing);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.text('Guardar'), findsOneWidget);
    await tester.ensureVisible(reminder);
    await tester.tap(reminder);
    await tester.pumpAndSettle();
    final dropdown = find.byType(AppDropdown<String>);
    AppDropdown<String> selector() => tester.widget(dropdown);
    expect(selector().items, ['internal-chewable']);
    await Scrollable.ensureVisible(tester.element(dropdown), alignment: 0.4);
    await tester.pumpAndSettle();
    final hint = find.text('Seleccione el tipo');
    final offsetBeforeOpen = Scrollable.of(
      tester.element(dropdown),
    ).position.pixels;
    await tester.tap(hint);
    await tester.pumpAndSettle();
    final chewable = find.text('Tableta masticable');
    expect(chewable, findsOneWidget);
    expect(
      tester.getTopLeft(chewable).dy,
      greaterThan(tester.getBottomLeft(hint).dy),
    );
    expect(tester.getTopLeft(formTitle), formTitlePosition);
    await tester.dragFrom(
      Offset(20, tester.getCenter(dropdown).dy),
      const Offset(0, -80),
    );
    await tester.pumpAndSettle();
    expect(
      Scrollable.of(tester.element(dropdown)).position.pixels,
      greaterThan(offsetBeforeOpen),
    );
    await Scrollable.ensureVisible(tester.element(dropdown), alignment: 0.4);
    await tester.pumpAndSettle();
    await tester.tap(chewable);
    await tester.pumpAndSettle();
    expect(selector().value, 'internal-chewable');
    final external = find.text('Externa');
    await Scrollable.ensureVisible(tester.element(external), alignment: 0.4);
    await tester.pumpAndSettle();
    await tester.tap(external);
    await tester.pumpAndSettle();
    expect(selector().items, ['external-chewable']);
    expect(selector().value, isNull);
    selector().onChanged!('external-chewable');
    await tester.pumpAndSettle();

    final appliedOn = dewormingApplicationToday()
        .toIso8601String()
        .split('T')
        .first;
    final inputs = {
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == '- kg',
      ): '7',
      for (final entry in {
        'Marca': 'Marca de prueba',
        'Dosis/Cantidad': '0,75',
      }.entries)
        find.descendant(
          of: find.byWidgetPredicate(
            (widget) => widget is CustomTextField && widget.label == entry.key,
          ),
          matching: find.byType(TextField),
        ): entry.value,
    };
    for (final entry in inputs.entries) {
      await Scrollable.ensureVisible(tester.element(entry.key), alignment: 0.4);
      await tester.pumpAndSettle();
      await tester.enterText(entry.key, entry.value);
      await tester.pumpAndSettle();
      if (entry.value == '0,75') {
        expect(
          tester.widget<TextField>(entry.key).decoration?.suffixText,
          'Tabletas',
        );
      }
    }
    final save = find.widgetWithText(ElevatedButton, 'Guardar');
    await tester.ensureVisible(reminder);
    expect(tester.widget<ElevatedButton>(save).onPressed, isNotNull);
    await tester.tap(reminder);
    await tester.pumpAndSettle();
    expect(tester.widget<ElevatedButton>(save).onPressed, isNull);
    await tester.tap(reminder);
    await tester.pumpAndSettle();
    expect(tester.widget<ElevatedButton>(save).onPressed, isNotNull);
    await tester.tap(reminder);
    await tester.pumpAndSettle();
    expect(tester.widget<ElevatedButton>(save).onPressed, isNull);
    final nextDose = dewormingApplicationToday().add(const Duration(days: 7));
    final dateField = find.byWidgetPredicate(
      (widget) => widget is CustomDateField && widget.label == 'Fecha',
    );
    tester.widget<CustomDateField>(dateField.last).onChanged!(nextDose);
    await tester.pumpAndSettle();
    expect(tester.widget<ElevatedButton>(save).onPressed, isNotNull);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(savedPayload?['reminderDays'], isEmpty);
    expect(
      savedPayload?['nextDoseDate'],
      nextDose.toIso8601String().split('T').first,
    );
    expect(savedPayload?['type'], 'EXTERNAL');
    expect(savedPayload?['productTypeId'], 'external-chewable');
    expect(savedPayload?['dose'], '0,75 Tabletas');
    expect(savedPayload?['appliedOn'], appliedOn);
    expect(savedPayload?['weight'], 7);
    expect(savedPayload?.containsKey('source'), isFalse);
    expect(savedPayload?.containsKey('origin'), isFalse);
    expect(savedPayload?['weightUnit'], 'KG');
    expect(di.sl<AnimalWeightService>().cachedHistory('animal-1'), isNull);
    await tester.pump(const Duration(seconds: 4));
  });
}
