import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/animal_medical_documents_cubit.dart';
import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:animal_record/features/medical_documents/domain/usecases/medical_document_usecases.dart';
import 'package:animal_record/features/medical_documents/presentation/mappers/vaccination_group_mapper.dart';
import '../../domain/entities/agenda_event.dart';
import '../../domain/usecases/get_animal_by_id_usecase.dart';
import '../models/animal_model.dart';
import '../widgets/vaccination_groups_view.dart';
import 'deworming_notification_destination.dart';

Future<Widget?> loadAgendaDoseDestination(DoseSource source) async {
  switch (source.type) {
    case 'VACCINATION':
      final document = source.documentId;
      final dose = source.vaccinationId;
      if (document == null || dose == null) return null;
      const category = MedicalDocumentCategory.vaccinationCard;
      final getDocuments = di.sl<GetAnimalMedicalDocumentsUseCase>();
      final documents = await getDocuments(
        source.animalId,
        category: category,
        forceRefresh: true,
      );
      final catalog = await di.sl<GetMedicalFieldCatalogUseCase>()(
        category: category,
      );
      final groups = groupVaccinations(
        documents
            .where((item) => !isOverriddenVaccinationDocument(item))
            .toList(),
        catalog,
      );
      final group = groups
          .where(
            (group) => group.applications.any(
              (item) =>
                  item.document.id == document &&
                  item.document.animalIds.contains(source.animalId) &&
                  item.vaccination.id == dose,
            ),
          )
          .firstOrNull;
      if (group == null) return null;
      final result = await di.sl<GetAnimalByIdUseCase>()(source.animalId);
      return result.fold(
        (_) => null,
        (animal) => BlocProvider(
          create: (_) => AnimalMedicalDocumentsCubit.loaded(
            getDocumentsUseCase: getDocuments,
            animalId: source.animalId,
            initial: AnimalMedicalDocumentsLoaded(
              documents,
              category: category,
            ),
          ),
          child: vaccinationDetail(AnimalModel.fromEntity(animal), group),
        ),
      );
    case 'DEWORMING':
      final record = source.recordId;
      if (record == null) return null;
      final preview = await loadDewormingPreview(source.animalId, record);
      return preview?.agendaDestination();
  }
  return null;
}
