# Requisitos de backend para avisos de transferencias

## 1. Resultado esperado

La bandeja de la campanita muestra los avisos de transferencia del usuario, con su fecha y estado de lectura. **El único evento que se entrega además como push es la recepción de una nueva transferencia, dirigido al receptor.** Agenda y genealogía quedan fuera de esta entrega. Los textos de abajo usan datos de ejemplo. El backend debe producir el título destacado y el cuerpo con los datos reales, sin corchetes de plantilla.

| Evento confirmado | Destinatario | Tipo de aviso | Título o texto de ejemplo | Push |
| --- | --- | --- | --- | --- |
| Solicitud creada | Emisor | `ANIMAL_TRANSFER_PENDING` | Transferencia de 1 animal a Bárbara James. Pendiente de aceptación. | |
| Solicitud creada | Receptor | `ANIMAL_TRANSFER_RECEIVED` | ¡Te acaban de transferir 1 animal! Acéptalo y hazle seguimiento a su información. | Sí |
| Aceptación total | Emisor | `ANIMAL_TRANSFER_ACCEPTED` | Bárbara James ha aceptado la transferencia. | |
| Rechazo total | Emisor | `ANIMAL_TRANSFER_REJECTED` | Bárbara James ha rechazado la transferencia de 1 animal. Volverás a visualizarlo en «Mis animales». | |
| Aceptación total | Receptor | `ANIMAL_TRANSFER_RECIPIENT_ACCEPTED` | Aceptaste la transferencia de 1 animal de Bárbara James. Puedes visualizarlo en «Mis animales». | |
| Rechazo total | Receptor | `ANIMAL_TRANSFER_RECIPIENT_REJECTED` | Rechazaste la transferencia de 1 animal de Bárbara James. | |
| Decisión con aceptados y rechazados | Emisor | `ANIMAL_TRANSFER_MIXED_RESULT` | Bárbara aceptó [3/5] animales. Volverás a visualizar los rechazados en «Mis animales». | |
| Decisión con aceptados y rechazados | Receptor | `ANIMAL_TRANSFER_RECIPIENT_MIXED_RESULT` | Aceptaste [3/5] animales de Uberney. Consulta los animales aceptados en «Mis animales». | |
| Solicitud vencida | Emisor | `ANIMAL_TRANSFER_EXPIRED` | El tiempo de la transferencia expiró. | |

Para `PARTIALLY_ACCEPTED`, guardar un solo resumen por destinatario, con la cantidad aceptada sobre el total de la solicitud, el nombre de la contraparte y los `itemIds` de la decisión. Enviar la primera oración como `title` y la segunda como `text`. Cada destinatario tiene su propio ID de aviso y estado de lectura. Reservar los eventos de aceptación y rechazo por separado para `ACCEPTED` y `REJECTED`, respectivamente. Generar los resúmenes tras confirmar el traspaso. Probar que reintentar la decisión conserva el mismo aviso y que cada resumen pendiente aporta exactamente una unidad al contador de su destinatario. Para unificar también el contador del historial, migrar los pares antiguos a un resumen por receptor y conservarlo sin leer si cualquiera de los avisos originales estaba sin leer.

## 2. Registrar la instalación

Flutter usa estas rutas autenticadas del contrato entregado por backend.

| Ruta | Entrada | Respuesta |
| --- | --- | --- |
| `GET /notification-devices/{installationId}` | Bearer y `X-Installation-Key` | `200` con estado y revisión. `404` si no existe o la clave no coincide |
| `PUT /notification-devices/{installationId}` | Mismas cabeceras, más `If-Match`, `Idempotency-Key` y el JSON siguiente | `200` con estado de la instalación |
| `DELETE /notification-devices/{installationId}` | Mismas cabeceras del PUT, con Bearer saliente y cuerpo vacío | `200` con estado de la instalación |

```json
{
  "provider": "FCM",
  "token": "<token_fcm>",
  "platform": "IOS"
}
```

- El UUID y `X-Installation-Key` se conservan en almacenamiento seguro. La clave contiene 32 bytes criptográficos codificados en base64url sin relleno. En el alta se envía `If-Match: "0"`. Para las siguientes operaciones se consulta la revisión y se envía entre comillas. El intento se guarda con su revisión, UUID de idempotencia y cuerpo antes del envío. Un `409` se concilia con GET.
- La respuesta incluye `installationId`, `revision`, `state`, `registeredToCurrentUser`, `provider`, `platform` y `updatedAt`. Flutter confirma `ACTIVE` y la asociación con la cuenta actual en altas o renovaciones. El cierre de sesión intenta la baja antes de descartar el Bearer y conserva el intento si su resultado queda incierto.
- Derivar la cuenta de la sesión existente y el ambiente de la configuración del servidor. Admitir `ANDROID` e `IOS`, varios dispositivos por cuenta y rotación de token. Usar el token FCM de Firebase Messaging 16.1.1.
- Un token o instalación solo puede pertenecer a una cuenta activa por ambiente. Hacer la actualización y reasignación de forma atómica. Un borrado tardío de la cuenta anterior no debe afectar a la asociación nueva. Consultar los destinos activos antes del envío.
- Flutter intenta desvincular antes de cerrar sesión. El backend debe proteger también el flujo de revocación de sesión y descartar registros inválidos u obsoletos. Si se pierde la conexión durante el cierre, la instalación puede seguir asociada hasta que su revocación, reemplazo o vencimiento se confirme. Mantener genérico el texto visible del push. Excluir tokens y credenciales de logs.
- Reutilizar la identidad y los permisos de envío al proyecto Firebase correspondiente. La app actual está configurada para `animalrecord-12904` y la clave APNs de producción ya se cargó en Firebase. [Envío desde servidor](https://firebase.google.com/docs/cloud-messaging/send/v1-api).

## 3. Persistir avisos y enviar solo el push de recepción

Guardar cada aviso junto al cambio de negocio confirmado. Encolar solo `ANIMAL_TRANSFER_RECEIVED` para entrega push con outbox o un mecanismo durable equivalente. Deduplicar por evento de negocio estable, destinatario y tipo. Una repetición de la creación conserva el mismo aviso. Una cuenta con varios dispositivos recibe el mismo ID de aviso en cada envío y un solo registro en la bandeja.

Enviar mediante FCM HTTP v1 o Admin SDK. Ejemplo del cuerpo HTTP v1 para un dispositivo.

```json
{
  "message": {
    "token": "<token_fcm>",
    "notification": {
      "title": "¡Te acaban de transferir 1 animal!",
      "body": "Acéptalo y hazle seguimiento a su información."
    },
    "data": {
      "schemaVersion": "1",
      "type": "ANIMAL_TRANSFER_RECEIVED",
      "notificationId": "11111111-1111-4111-8111-111111111111",
      "transferId": "22222222-2222-4222-8222-222222222222"
    },
    "android": {
      "priority": "HIGH",
      "notification": { "channel_id": "animal_transfers" }
    },
    "apns": {
      "headers": { "apns-push-type": "alert", "apns-priority": "10" },
      "payload": { "aps": { "sound": "default" } }
    }
  }
}
```

Todos los valores de `data` son cadenas. Los identificadores de aviso y transferencia del push son UUID. Ajustar título y cuerpo al conteo y usar solo el número de animales en la pantalla bloqueada. La bandeja autenticada devuelve el texto completo. Reintentar fallos temporales con espera progresiva y respetar `Retry-After`. Ante `UNREGISTERED`, retirar solo el token que falló. Un envío fallido conserva la transferencia y el aviso. [Mensajes por plataforma](https://firebase.google.com/docs/cloud-messaging/customize-messages/cross-platform), [errores de FCM](https://firebase.google.com/docs/cloud-messaging/error-codes).

## 4. Entregar el contrato de bandeja y lectura

Todas las rutas requieren la sesión existente. La lista, la consulta individual, la lectura y el contador están limitados al propietario del aviso. La aplicación verifica el aviso por ID antes de abrir una transferencia desde un push. Un aviso antiguo abre el estado actual, sujeto al acceso definido por el backend.

| Método y ruta | Contrato |
| --- | --- |
| `GET /notifications?limit=20&cursor=...` | `200` con `items` y `nextCursor`. Orden descendente estable por fecha e ID. Cursor opaco y `null` al terminar. |
| `GET /notifications/{id}` | `200` con el aviso directamente. `404` si no existe o pertenece a otra cuenta. |
| `GET /notifications/unread-count` | `200` con `{"count": 2}`. Total de avisos sin leer de la bandeja, incluyendo páginas no consultadas. |
| `PATCH /notifications/{id}/read` | Recibe `{}` y devuelve `200` con el aviso actualizado. Conservar la primera fecha de lectura ante reintentos. |
| `PATCH /notifications/read-all` | Recibe `{}` e `Idempotency-Key`. Responde `204` sin cuerpo. Actualiza los avisos hasta el corte del primer intento y conserva ese corte ante reintentos con la misma clave. |
| `GET /animal-transfers/{id}` | Mantener la ruta existente. Aplicar autorización de emisor o receptor y devolver el detalle y su estado actual. |

Ejemplo de respuesta de bandeja. La consulta individual devuelve directamente el objeto de `items`.

```json
{
  "items": [
    {
      "id": "11111111-1111-4111-8111-111111111111",
      "transferId": "22222222-2222-4222-8222-222222222222",
      "type": "ANIMAL_TRANSFER_RECEIVED",
      "title": "¡Te acaban de transferir 1 animal!",
      "itemIds": ["33333333-3333-4333-8333-333333333333"],
      "text": "Acéptalo y hazle seguimiento a su información.",
      "createdAt": "2026-11-26T15:00:00Z",
      "readAt": null
    }
  ],
  "nextCursor": null
}
```

- `readAt: null` significa sin leer. Usar fechas ISO 8601 en UTC. Guardar la lectura en el servidor y reflejarla en todos los dispositivos. La entrega del push deja el aviso sin leer. Flutter solicita lectura al abrir correctamente el detalle, al tocar el check o al marcar todos.
- Mantener `id`, `transferId`, `title`, `text`, `readAt`, `type` y `createdAt`. `itemIds` contiene IDs de los ítems del detalle. Al tocar un aviso, Flutter solo abre la aceptación para `ANIMAL_TRANSFER_RECEIVED` o su equivalente histórico `TRANSFER_REQUEST_RECEIVED`, después de consultar el detalle y confirmar estado `PENDING`. Los avisos informativos de pendiente del emisor, aceptación, rechazo y resultado mixto se marcan como leídos. Una invitación que ya perdió su estado pendiente también se marca como leída al tocarla. El marcado debe persistir `readAt` y actualizar el contador de avisos sin leer.
- Mantener el contador alineado con los avisos que devuelve esta bandeja. Si la misma API incorpora otras secciones, coordinar el contrato y su destino de navegación antes de activar esos tipos.
- La campanita muestra un punto naranja cuando el contador es mayor que cero. El detalle debe devolver `status`, `expiresAt` y los nombres/códigos de animales también cuando la solicitud ha vencido. Al tocar una invitación vencida, Flutter muestra el feedback de error «El tiempo de la transferencia expiró». Al tocar un pendiente o aviso vencido del emisor, verifica el estado y muestra «El tiempo de respuesta de la transferencia ha expirado. El animal [Nombre/ID] no pudo ser enviado y permanece en tu cuenta.» con los datos del detalle, y marca el aviso como leído.
- Documentar errores de autenticación, validación y paginación con el formato existente. Exponer los contratos y el ambiente de pruebas sin compartir credenciales en el documento.

## 5. Orden de entrega al frontend

La bandeja conserva en memoria la primera página y su contador durante la sesión. Reabrirla reutiliza ese estado y revalida cuando lleva un minuto sin actualizarse. La caché se limpia al salir o cambiar de cuenta y se invalida tras crear o resolver transferencias y al recibir un push. Mientras Inicio o la bandeja están visibles, la app consulta el contador cada 15 segundos y actualiza la lista si detecta cambios. También revalida al volver a primer plano. Los avisos recibidos por FCM se actualizan al llegar. Para entrega inmediata de los demás tipos, el backend tendría que exponer una señal de cambios por usuario autenticado, con eventos de creación y lectura, mediante el transporte de tiempo real que acuerde con el frontend. Actualmente esos tipos se sincronizan mediante consultas periódicas.

1. Habilitar `PUT` y `DELETE` de instalaciones y un envío manual restringido a integración. Compartir rutas efectivas, URL del ambiente, proyecto Firebase y dos cuentas de prueba por un canal seguro.
2. Confirmar los endpoints de bandeja, aviso individual y lectura global. Entregar ejemplos y documentar diferencias con los contratos anteriores.
3. Activar los eventos de la tabla. Probar que solo la recepción produce push y que va al receptor. Confirmar los textos y destinatarios, incluidos aceptación, rechazo y decisión mixta.
4. Comprobar en dos cuentas que un tercero no pueda acceder al aviso ni a la transferencia. Probar reintentos, token renovado, cierre de sesión, dos dispositivos y fallo de FCM sin pérdida del aviso.
5. Probar la campanita, paginación, lectura individual y global, avisos nuevos durante el marcado global y el contador. Enviar un push real a Android y a un IPA iOS firmado para producción. Comprobar apertura desde segundo plano y desde arranque en frío.
