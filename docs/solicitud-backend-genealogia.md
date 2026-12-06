# Solicitud al backend de AnimalRecord · Genealogía

Necesitamos poder guardar una cría aunque todavía se desconozca el segundo progenitor. En Flutter ese lugar se dibuja como un círculo azul. Si después el tutor toca ese círculo y agrega un animal por ID o por formulario, todas las crías de **esa pareja** deben conservar la misma rama y quedar vinculadas a ambos progenitores. Un mismo animal puede tener varias parejas azules simultáneamente.

## Identidad persistente de cada pareja

Proponemos que el servidor asigne un `familyBranchId` estable a cada pareja, incluso cuando solo hay un progenitor identificado. Como la rama tiene un único lugar libre, el identificador de la rama permite seleccionar exactamente qué círculo azul completar. Si el modelo del servidor utiliza un identificador adicional para ese lugar, devolver también su `partnerSlotId` estable.

La referencia que se completa es la del segundo progenitor. El `familyBranchId` y los identificadores de las crías se conservan. `familyPartnerId` identifica al progenitor real cuando ya se conoce. Mientras se desconoce, su referencia queda vacía. El servidor puede distinguir un pariente de formulario de un animal registrado mediante el tipo de referencia.

| Acción en Flutter | Resultado que necesitamos del servidor |
| --- | --- |
| Agregar una cría desde el menú del animal | Crear una rama propia con el segundo lugar disponible y guardar la cría en ella en la misma operación. Devolver el ID de la rama. |
| Agregar solo una pareja | Guardar la rama sin crear ninguna cría. |
| Tocar el **+** entre dos progenitores | Recibir el `familyBranchId` elegido y añadir la cría a esa misma rama, incluso si el segundo lugar sigue azul. El mismo **+** se puede usar repetidamente. |
| Completar el círculo por formulario | Crear el pariente manual y ocupar el lugar libre en una sola operación. Aplicar el segundo vínculo parental a todas las crías de esa rama. |
| Completar el círculo con un ID del mismo tutor | Ocupar el lugar con el animal registrado y confirmar los vínculos en la misma operación, sin enviar una solicitud. |
| Completar el círculo con un ID de otro tutor | Asociar la solicitud al lugar exacto. Mientras esté pendiente, conservar la rama. Al aceptar, completar los vínculos autorizados para sus crías. Al rechazar o cancelar, devolver el lugar a azul y conservar las crías. |
| Volver a abrir el árbol | Devolver las ramas con su ID, ambos lugares, tipo e ID de sus integrantes, estado de confirmación y crías. Los árboles de ambos progenitores registrados y de la cría deben reflejar los mismos vínculos confirmados. |

## Contrato de escritura y lectura solicitado

- Admitir la referencia a la rama al crear una cría manual, vincular una cría registrada o solicitar un vínculo a otro tutor. El caso de una cría registrada con un progenitor manual también necesita una referencia inequívoca. Mantener la compatibilidad con los clientes que hoy envían `familyPartnerId` para una pareja conocida.
- Ofrecer una operación para completar el lugar libre de una rama concreta. Para `rama-A`, completar con el animal `Luna` debe actualizar las crías de `rama-A`, aunque el mismo tutor tenga otra `rama-B` todavía azul. Si una cría requiere autorización de otro tutor, devolver el estado pendiente correspondiente y activar sus vínculos al obtener esa autorización.
- Aplicar los cambios de parentesco de forma atómica e idempotente. Un reintento debe devolver el mismo resultado. Si dos dispositivos intentan ocupar el mismo lugar con animales distintos, devolver un conflicto y la rama vigente. Validar permisos, ciclos y el máximo de dos progenitores por cría.
- Devolver la identidad de la rama y los estados en la lectura del árbol y en las operaciones de escritura. Para datos anteriores, conservar los dos progenitores cuando haya evidencia explícita. Si solo se conoce uno, mantener independientes las ramas cuya pertenencia conjunta sea incierta.
- Publicar los DTO, rutas y ejemplos de respuesta en OpenAPI. En el contrato revisado, el alta manual y la solicitud entre tutores todavía no admiten `familyBranchId` como parámetro de escritura.

## Otras dos operaciones pendientes

- **Búsqueda por prefijo.** En `GET /animals/{animalId}/genealogy/registered-animals`, aceptar `q=AR-F` y `q=AR-F0` desde la primera letra, además de códigos más largos. Devolver resultados permitidos y limitados, con `id`, `code`, `name`, `sameOwner` y `profilePictureUrl` cuando exista foto. Conservar la búsqueda exacta por `code`.
- **Eliminar un familiar de formulario.** Habilitar `DELETE /animals/{animalId}/genealogy/manual-relatives/{relativeId}` para progenitores, parejas y crías. Validar que el tutor tenga permiso en ese árbol. Al eliminar los datos de un familiar, conservar las demás ramas y sus integrantes. Devolver éxito una vez persistido el cambio.

## Prueba de aceptación

1. Desde Thor crear a Lilo como cría. Guardar el ID de la rama A y dejar azul el segundo progenitor. Desde el **+** central de A agregar a Mango por ID.
2. Desde el menú de Thor crear a Mía como cría de una nueva pareja azul. La rama B debe tener un ID distinto. Cerrar la app y consultar de nuevo. A debe contener a Lilo y Mango, y B solo a Mía.
3. Completar el círculo de A con Luna. Lilo y Mango deben mostrar a Thor y Luna como progenitores. En los árboles de Thor y Luna deben figurar ambas crías. Mía debe seguir en B con su lugar azul.
4. Repetir el llenado de un lugar por formulario y por ID de otro tutor. Verificar aceptación, rechazo y reintento. El orden visual de las parejas y la reapertura desde otro dispositivo deben conservar las asociaciones guardadas.
