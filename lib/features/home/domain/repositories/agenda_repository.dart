import '../entities/agenda_event.dart';

abstract interface class AgendaRepository {
  Future<List<AgendaEvent>> list(AgendaRange range);
  Future<AgendaEvent> get(String id);
  Future<AgendaEvent> create(AgendaEventDraft draft, String idempotencyKey);
  Future<AgendaEvent> update(String id, int version, AgendaEventDraft draft);
  Future<void> delete(String id, int version);
}
