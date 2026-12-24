import 'package:flutter/material.dart';
import '../../domain/entities/agenda_event.dart';
import 'vaccination_notification_destination.dart';
import 'deworming_notification_destination.dart';

Future<Widget?> loadAgendaDoseDestination(DoseSource source) async {
  switch (source.type) {
    case 'VACCINATION':
      final document = source.documentId;
      final dose = source.vaccinationId;
      if (document != null && dose != null) {
        return loadVaccinationPreview(source.animalId, document, dose);
      }
    case 'DEWORMING':
      final record = source.recordId;
      if (record == null) return null;
      final preview = await loadDewormingPreview(source.animalId, record);
      return preview?.agendaDestination();
  }
  return null;
}
