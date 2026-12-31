# Sincronización de próximas vacunas y desparasitaciones con Agenda

## Objetivo

Al guardar una próxima fecha, el backend debe crear o actualizar un evento de Agenda por animal y aplicación. El evento debe aparecer en las consultas habituales de Agenda e Inicio y usar las mismas reglas de aviso que un evento manual de día completo. Guardar una fecha y activar un recordatorio son decisiones independientes.

Esta guía propone el comportamiento del servidor a partir del contrato que consume Flutter. Los campos de origen y las reglas de sincronización son propuestas para acordar con backend.

## 1. Entradas que ya envía Flutter

| Flujo | Datos que debe leer el servidor |
|---|---|
| Confirmación de vacunas en documento médico | Leer `fields.nextDoseDate` de cada vacuna en `validatedExtraction`. Usar `assignments` para determinar qué animales recibieron esa vacuna. Procesar solo registros confirmados. |
| Avisos de vacunas | Buscar en `vaccinationReminders` por `animalId` y `vaccinationId`. Cada entrada envía `enabled` y `daysBefore`. La fecha viene de la vacuna. Si falta la entrada al crear, guardar el evento sin aviso. |
| Cambio de aviso de vacuna | `PATCH /medical-documents/{documentId}/vaccination-reminders/{vaccinationId}` recibe `documentVersion` y `enabled`. Actualizar los eventos de los animales afectados y conservar los días para una futura reactivación. |
| Desparasitación | `POST /animals/{animalId}/deworming` y `PUT /animals/{animalId}/deworming/{recordId}` envían `nextDoseDate` y `reminderDays`. Una lista vacía desactiva los avisos. Una fecha nula retira el evento. |
| Eliminación | Al eliminar una aplicación, invalidar un documento o retirar una asignación, cancelar únicamente los eventos y avisos correspondientes. |

El PATCH de vacuna actual no incluye animalId. Confirmar si el cambio aplica a todos los animales asignados. Si se requiere control individual, admitir animalId y documentar el comportamiento para clientes anteriores.

## 2. Identidad y persistencia

Guardar un vínculo estable en el evento o en una tabla de relación. Aplicar una restricción única por origen activo dentro de la cuenta o ámbito propietario de Agenda.

- Vacuna — tipo, animalId, documentId y vaccinationId.
- Desparasitación — tipo, animalId y recordId.

Usar identificadores persistentes. Si la extracción cambia los IDs al editar, mantener una correspondencia con la aplicación guardada. La fecha y el título pueden cambiar y no sirven como claves. Dos aplicaciones distintas el mismo día deben poder coexistir.

Reutilizar la lógica interna de Agenda. Guardar el registro y el evento en la misma transacción cuando sea posible. Si son servicios separados, registrar la operación pendiente junto con el cambio médico y procesarla con reintentos idempotentes. Ignorar versiones antiguas y evitar que un reintento restaure un evento eliminado. Flutter no debe hacer un segundo POST para crear el evento.

## 3. Contrato propuesto de Agenda

Conservar el formato de `GET /calendar/events` y `GET /calendar/events/{id}`, incluidos filtros, paginación, animales y versión. Añadir `source` en listado y detalle. Para eventos manuales puede ser nulo o estar ausente. Ejemplo de un elemento de la respuesta:

```json
{
  "id": "evt-123",
  "version": 1,
  "name": "Próxima vacuna — Luna",
  "notes": "",
  "animalIds": ["animal-1"],
  "animals": [{"id": "animal-1", "name": "Luna"}],
  "allDay": true,
  "startDate": "2027-03-15",
  "endDate": "2027-03-16",
  "timeZone": "America/Bogota",
  "reminder": {"enabled": true, "daysBefore": [7, 1, 0]},
  "source": {
    "type": "VACCINATION",
    "animalId": "animal-1",
    "documentId": "doc-12",
    "vaccinationId": "vac-9"
  }
}
```

Para desparasitación usar el título «Próxima desparasitación — Luna» y el siguiente origen:

```json
{"type": "DEWORMING", "animalId": "animal-1", "recordId": "dew-7"}
```

La fecha final es exclusiva. Sumar un día de calendario a la fecha civil, sin convertir la fecha a medianoche UTC. Aplicar la zona de Agenda, cuyo valor predeterminado en Flutter es America/Bogota.

## 4. Sincronización y edición

| Acción | Resultado esperado |
|---|---|
| Guardar sin próxima fecha | No crear evento. |
| Agregar fecha sin recordatorio | Crear evento visible con avisos desactivados. |
| Cambiar fecha o días | Conservar el ID del evento, actualizar versión y sustituir los avisos pendientes. |
| Desactivar recordatorio | Mantener fecha y evento. Cancelar los avisos pendientes. |
| Quitar próxima fecha o eliminar origen | Retirar el evento vinculado y cancelar sus avisos. Conservar el resto del historial. |
| Editar desde Agenda | Propuesta: permitir fecha y recordatorios en ambos sentidos. Validar permisos y reglas médicas, actualizar ambas versiones y evitar ciclos. Mantener fijos animal, origen y modalidad de día completo. |
| Eliminar desde Agenda | Propuesta: pedir confirmación explícita en Flutter para quitar también la próxima fecha y los avisos. Nunca borrar la aplicación médica. Hasta implementar esa confirmación, rechazar la eliminación directa y dirigir al registro original. |

Validar versiones también cuando la edición nace en Agenda. Ante conflicto devolver un error identificable para recargar los datos. Si el usuario puede consultar Agenda pero no modificar el registro médico, impedir la edición vinculada en el servidor. No exponer datos del documento a usuarios sin permisos. Respetar los cambios de titularidad al consultar eventos y enviar avisos.

## 5. Notificaciones

- Usar el programador, horario, zona, preferencias y canales de Agenda. Flutter ofrece 7 días antes, 1 día antes y el mismo día. Respetar solo las opciones seleccionadas.
- Para cada evento vinculado, usar un único mecanismo de envío. Cancelar o excluir los avisos médicos equivalentes al activar la integración. Mantener los demás avisos médicos.
- Antes del envío comprobar que el evento, la fecha, el destinatario y el aviso continúan vigentes. Evitar duplicados por evento, destinatario, fecha de ocurrencia y anticipación. No reenviar avisos ya entregados por una edición sin cambio de fecha.
- Usar el mismo formato de notificación que Agenda con el ID del evento para abrir su detalle. Omitir horarios de envío que ya pasaron según las reglas de Agenda.

## 6. Migración y pruebas de aceptación

Ejecutar una migración repetible de próximas fechas vigentes de hoy en adelante. Conservar la configuración actual de avisos. Excluir borradores, registros eliminados y períodos históricos de propiedad. No modificar eventos manuales por coincidencia de título o fecha. Coordinar el cambio del programador con la migración para evitar avisos dobles.

1. Confirmar una vacuna asignada a dos animales, solo uno con aviso. Deben aparecer dos eventos y avisos únicamente para el animal configurado.
2. Guardar una desparasitación con fecha y sin días. Verificar que aparezca en Agenda y en Inicio cuando corresponda al rango.
3. Repetir el guardado y la migración. Verificar que no aumente el número de eventos ni de avisos.
4. Cambiar la fecha, desactivar y reactivar avisos. Comprobar el mismo ID y la ausencia de envíos en la fecha anterior.
5. Quitar la fecha o eliminar el origen. Comprobar que desaparezca el evento y que los trabajos pendientes no envíen avisos.
6. Probar edición concurrente, permisos insuficientes, cambio de propietario y eliminación desde Agenda. Verificar que nunca se borre el historial médico.
7. Probar un fin de mes y abrir una notificación. Comprobar el día correcto y el detalle del evento.

## Entrega esperada del backend

Compartir ejemplos reales de listado, detalle, edición, eliminación, errores de versión y notificación. Confirmar el alcance del PATCH por animal, las reglas de edición desde Agenda y el resultado de la migración. Flutter deberá refrescar Agenda e Inicio tras cambios médicos, recargar el registro tras cambios en Agenda y adaptar las acciones de eventos vinculados.
