import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/presentation/pages/vaccination_group_detail_screen.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:animal_record/features/medical_documents/domain/usecases/medical_document_usecases.dart';
import 'package:animal_record/features/medical_documents/presentation/mappers/vaccination_group_mapper.dart';

const vaccinationDocumentUnavailable =
    'El carné ya no está disponible para esta cuenta';

Future<VaccinationGroupDetailScreen?> loadVaccinationNotificationDestination(
  NotificationItem item,
) async {
  final reminder = item.vaccinationReminder;
  final animalId = item.animalId;
  if (reminder == null || animalId == null) return null;
  return loadVaccinationPreview(
    animalId,
    reminder.documentId,
    reminder.vaccinationId,
  );
}

Future<VaccinationGroupDetailScreen?> loadVaccinationPreview(
  String animalId,
  String documentId,
  String vaccinationId,
) async {
  final MedicalDocumentEntity document;
  try {
    document = await di.sl<GetMedicalDocumentUseCase>()(documentId);
  } on ApiException catch (error) {
    if (error.statusCode == 403 || error.statusCode == 404) return null;
    rethrow;
  }
  if (!document.animalIds.contains(animalId)) return null;
  final catalog = await di.sl<GetMedicalFieldCatalogUseCase>()(
    category: MedicalDocumentCategory.vaccinationCard,
  );
  for (final group in groupVaccinations([document], catalog)) {
    final applications = group.applications
        .where((application) => application.vaccination.id == vaccinationId)
        .toList();
    if (applications.isEmpty) continue;
    return VaccinationGroupDetailScreen(
      animalId: animalId,
      documentsLoaded: true,
      group: VaccinationGroupViewData(
        key: group.key,
        title: group.title,
        applications: applications,
      ),
    );
  }
  return null;
}
