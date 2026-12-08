# Animal Record · Guía de cambios de genealogía para backend

El `familyBranchId` identifica la familia seleccionada en el árbol. El círculo azul representa el espacio disponible para la pareja y el «+» central permite agregar crías a esa rama.

## 1. Crear primero la cría y completar la pareja después

| Acción | Comportamiento esperado |
| --- | --- |
| Agregar una cría manual o registrada propia | Guardarla en una rama con `partner: null` y devolver su `familyBranchId`. |
| Agregar una cría registrada de otro tutor | Asociar la solicitud a la rama y confirmar la cría allí cuando su tutor apruebe. |
| Completar el círculo azul por detalles o ID | Usar la operación de pareja de la misma rama. Si el registrado pertenece a otro tutor, asociar la solicitud a ese espacio y reservarlo mientras se resuelve. |
| Recuperar una cría aceptada como vínculo individual | Permitir asociarla a una rama conservando su identificador y su filiación confirmada. |

**Motivo.** Flutter necesita el identificador de la rama para que la pareja ocupe el círculo seleccionado y conserve la cría en esa misma familia.

## 2. Agregar más crías desde el «+» central

Todas las altas desde el «+» deben usar el `familyBranchId` seleccionado. Determinar las aprobaciones para cada cría nueva.

| Pareja en la rama | Cría manual o propia | Cría registrada de otro tutor |
| --- | --- | --- |
| Círculo azul | Alta directa | Solicitud al tutor de la cría |
| Manual | Alta directa | Solicitud al tutor de la cría |
| Registrada propia | Alta directa | Solicitud al tutor de la cría |
| Registrada de otro tutor | Solicitud al tutor de la pareja | Solicitud al tutor de la pareja y al de la cría |

Si ambos animales pertenecen a la misma cuenta externa, esa cuenta recibe una sola solicitud por cría. Mantener la cría pendiente en la rama hasta reunir todas las aprobaciones. Si la propuesta se rechaza, cancela o vence, conservar los integrantes confirmados.

**Motivo.** El «+» selecciona una familia concreta. Cada alta requiere la decisión de los tutores externos involucrados en esa cría.

## 3. Retirar y reemplazar la pareja conservando las crías

Al retirar una pareja, conservar el `familyBranchId`, las crías y sus filiaciones confirmadas. El espacio debe quedar disponible para otra pareja por detalles o ID y el «+» debe seguir admitiendo crías. Permitir estas operaciones en las ramas que hoy quedan bloqueadas con `partnershipEnded: true`, cuando corresponda.

Si la incorporación de la pareja cambia la filiación de alguna cría, aplicar las aprobaciones correspondientes y respetar el máximo de dos progenitores por cría.

**Motivo.** Actualmente el servidor puede cerrar la rama al retirar una pareja registrada con crías. Flutter necesita poder reutilizar el mismo espacio y conservar la familia.

## 4. Lectura y verificación

La lectura del árbol debe conservar el `familyBranchId` y devolver el estado de la pareja, las crías confirmadas y las solicitudes pendientes. Los reintentos con la misma clave de idempotencia deben recuperar el resultado original.

| Caso | Resultado esperado |
| --- | --- |
| Crear primero una cría de otro tutor y aceptar | La rama conserva su ID. El círculo azul se puede completar por detalles o ID. |
| Agregar dos crías desde el mismo «+» | Ambas quedan en la rama seleccionada. Cada cría tiene sus propias aprobaciones cuando corresponden. |
| Retirar una pareja registrada con crías | Las crías permanecen en la rama. Se puede completar de nuevo el círculo azul y agregar otra cría. |
| Recargar el árbol o reintentar el alta | Los integrantes confirmados y pendientes aparecen en su rama sin duplicados. |
