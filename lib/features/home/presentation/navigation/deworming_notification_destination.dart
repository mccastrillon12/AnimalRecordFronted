import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/features/home/data/services/animal_deworming_service.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/usecases/get_animal_by_id_usecase.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/animal_deworming_screen.dart';

const dewormingCertificateUnavailable =
    'El certificado ya no está disponible para esta cuenta.';

Future<DewormingCertificate?> loadDewormingNotificationDestination(
  NotificationItem item,
) async {
  final animalId = item.animalId;
  final recordId = item.dewormingRecordId;
  if (animalId == null || recordId == null || recordId.isEmpty) return null;
  return loadDewormingPreview(animalId, recordId);
}

Future<DewormingCertificate?> loadDewormingPreview(
  String animalId,
  String recordId,
) async {
  final service = AnimalDewormingService(di.sl<ApiClient>());
  try {
    final record = await service.detail(animalId, recordId);
    final result = await di.sl<GetAnimalByIdUseCase>()(animalId);
    return result.fold(
      (_) => null,
      (animal) => DewormingCertificate(
        animal: AnimalModel.fromEntity(animal),
        record: record,
        service: service,
      ),
    );
  } on ApiException catch (error) {
    if (error.statusCode == 403 || error.statusCode == 404) return null;
    rethrow;
  }
}
