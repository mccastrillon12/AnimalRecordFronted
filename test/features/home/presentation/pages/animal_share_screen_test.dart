import 'dart:async';
import 'dart:convert';

import 'package:animal_record/core/widgets/buttons/app_back_button.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/home/data/services/animal_share_service.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/animal_share_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_share_info_screen.dart';
import 'package:animal_record/features/home/presentation/pages/vaccination_card_screen.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_action_button.dart';
import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAnimalShareService extends Mock implements AnimalShareService {}

void main() {
  testWidgets(
    'keeps the QR actions available while preferences are saved',
    (tester) async {
      final service = _MockAnimalShareService();
      const animal = AnimalModel(
        id: 'animal-1',
        name: 'Brownie',
        code: 'AR-C012',
        family: 'Canino',
        ownerId: 'owner-1',
      );
      const url = 'https://example.com/shared/Brownie';
      const phoneUrl = 'https://example.com/shared/Brownie-with-phone';
      const initial = AnimalShareSettings(url: url);
      final save = Completer<AnimalShareSettings>();
      when(() => service.read(animal.id)).thenAnswer((_) async => initial);
      when(
        () => service.update(animal.id, showPhone: true, showEmail: false),
      ).thenAnswer((_) => save.future);
      when(
        () => service.update(animal.id, showPhone: false, showEmail: false),
      ).thenAnswer((_) async => initial);

      final platform = tester.binding.defaultBinaryMessenger;
      final clipboard = <Object?>[];
      platform.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') clipboard.add(call.arguments);
        return null;
      });
      addTearDown(() {
        platform.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.binding.setSurfaceSize(const Size(375, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final qrUrls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: AnimalShareScreen(
            animal: animal,
            service: service,
            owner: UserEntity.empty().copyWith(
              id: 'owner-1',
              name: 'John Doe',
              email: 'john@example.com',
              cellPhone: '+573124567890',
            ),
            createQr: (url) async {
              qrUrls.add(url);
              return base64Decode(
                'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Desactivar enlace'), findsNothing);

      await tester.binding.setSurfaceSize(const Size(844, 375));
      await tester.pumpAndSettle();
      final qr = find.byType(Image).first;
      final qrRect = tester.getRect(qr);
      expect(qrRect.center.dx, closeTo(422, 1));
      expect(qrRect.bottom, lessThan(375));
      expect(
        tester.getTopLeft(find.text('Copiar enlace')).dy,
        greaterThan(qrRect.bottom),
      );
      await tester.ensureVisible(find.byType(CupertinoSwitch).last);
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoSwitch).last.hitTestable(), findsOneWidget);
      await tester.binding.setSurfaceSize(const Size(375, 900));
      await tester.pumpAndSettle();

      final phoneSwitch = find.byType(CupertinoSwitch).first;
      await tester.ensureVisible(phoneSwitch);
      await tester.tap(phoneSwitch);
      await tester.pump();

      final actions = find.byType(AnimalActionButton);
      expect(actions, findsNWidgets(3));
      for (final button in tester.widgetList<AnimalActionButton>(actions)) {
        expect(button.onTap, isNotNull, reason: button.label);
      }
      final info = find.ancestor(
        of: find.text('Ver Info.'),
        matching: find.byWidgetPredicate((widget) => widget is TextButton),
      );
      expect(tester.widget<TextButton>(info).onPressed, isNotNull);
      final title = find.text('Compartir').first;
      expect(tester.getTopLeft(title).dy - tester.getBottomLeft(info).dy, 24);
      expect(tester.widget<CupertinoSwitch>(phoneSwitch).value, isFalse);

      final copy = find.text('Copiar enlace');
      await tester.ensureVisible(copy);
      await tester.tap(copy);
      await tester.pump();
      expect(clipboard, isEmpty);

      save.complete(const AnimalShareSettings(url: phoneUrl, showPhone: true));
      await tester.pumpAndSettle();
      expect(clipboard, [
        {'text': phoneUrl},
      ]);
      expect(tester.widget<CupertinoSwitch>(phoneSwitch).value, isTrue);
      expect(qrUrls, [url, phoneUrl]);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      await tester.tap(info);
      await tester.pumpAndSettle();
      expect(find.byType(AnimalShareInfoScreen), findsOneWidget);
      expect(find.text('Información del animal'), findsOneWidget);
      expect(find.byType(CertificateAnimalPhoto), findsOneWidget);
      expect(find.byType(CertificateInformationCard), findsOneWidget);
      expect(find.text('AR-C012'), findsOneWidget);
      final phone = find.text('+573124567890');
      await tester.scrollUntilVisible(phone, 200);
      expect(
        find.text('Propietario John Doe', findRichText: true),
        findsOneWidget,
      );
      expect(phone, findsOneWidget);
      expect(find.text('john@example.com'), findsNothing);

      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();
      await tester.ensureVisible(phoneSwitch);
      await tester.tap(phoneSwitch);
      await tester.pumpAndSettle();
      expect(tester.widget<CupertinoSwitch>(phoneSwitch).value, isFalse);
      expect(qrUrls, [url, phoneUrl, url]);
    },
    variant: TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}
