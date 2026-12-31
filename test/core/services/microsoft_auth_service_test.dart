import 'dart:convert';
import 'dart:io';

import 'package:animal_record/core/services/microsoft_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:msal_auth/msal_auth.dart';

class _FailedInit extends MicrosoftAuthService {
  _FailedInit(this.failure) : super(logger: Logger(level: Level.off));

  final Exception failure;

  @override
  Future<void> initialize() async => throw failure;
}

void main() {
  test(
    'la inicialización informa el código sin exponer datos de la cuenta',
    () async {
      final service = _FailedInit(
        const MsalException(message: 'AADSTS50011: private@example.org'),
      );
      await expectLater(
        service.signIn(),
        throwsA(
          predicate<Object>(
            (error) =>
                error.toString().contains('MS-INIT / AADSTS50011') &&
                !error.toString().contains('private@example.org'),
          ),
        ),
      );
    },
  );

  test('una cancelación no se muestra como error', () async {
    final service = _FailedInit(
      const MsalUserCancelException(message: 'cancel', correlationId: null),
    );
    expect(await service.signIn(), isNull);
  });

  test('el retorno de MSAL admite las firmas de Play, desarrollo y subida', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final filter = manifest
        .split('com.microsoft.identity.client.BrowserTabActivity')
        .last
        .split('</intent-filter>')
        .first;
    expect(filter, contains('android:host="com.animalRecord.animal_record"'));
    for (final sha in [
      '7D3D1AEFC4A2067A20A0BE3137D50EFC910C3CA1',
      '5BF9882DC233C41BD8290FD0F76B966356CB740A',
      '38E8F2257E684A45833496EEBEA4BB978C2A0B78',
      'D9E6D02396D14FF37058FF76E9A5F1F3666962F0',
      '2B5EA1C934FE6FD2E042CA045820398C4E10862D',
    ]) {
      final bytes = [
        for (var i = 0; i < sha.length; i += 2)
          int.parse(sha.substring(i, i + 2), radix: 16),
      ];
      expect(filter, contains('android:path="/${base64Encode(bytes)}"'));
    }
  });
}
