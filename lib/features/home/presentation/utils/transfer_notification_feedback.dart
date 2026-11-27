import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';

abstract final class TransferNotificationFeedback {
  static String? expirationMessage(
    TransferDetail detail, {
    required bool incoming,
  }) {
    final request = detail.request;
    final expired =
        request.status == 'EXPIRED' ||
        (request.status == 'PENDING' &&
            request.expiresAt != null &&
            !request.expiresAt!.isAfter(DateTime.now()));
    if (!expired) return null;
    if (incoming) return 'El tiempo de la transferencia expiró';
    final animals = detail.page.items
        .map((item) {
          final name = item.animalName.trim();
          final code = item.animalCode.trim();
          if (name.isEmpty) return code.isEmpty ? item.animalId : code;
          return code.isEmpty ? name : '$name/$code';
        })
        .join(', ');
    if (request.animalCount > 1) {
      return 'El tiempo de respuesta de la transferencia ha expirado. Los animales '
          '$animals no pudieron ser enviados y permanecen en tu cuenta.';
    }
    return 'El tiempo de respuesta de la transferencia ha expirado. El animal '
        '$animals no pudo ser enviado y permanece en tu cuenta.';
  }
}
