# Captura de pagos de Nequi

## Qué se puede y qué no

- **Totalmente automático (crear el movimiento sin preguntar): no se implementó.** Es técnicamente posible, pero se descartó a propósito (ver "Registro sin preguntar").
- **Apertura automática del formulario: sí**, con el permiso "Mostrar sobre otras apps". Al llegar un pago, el listener abre KoroFin y aparece el formulario "Agregar movimiento" prellenado (hoja modal sobre la app, no una ventana flotante sobre la app actual).
- **Respaldo**: si ese permiso no está o el sistema bloquea el lanzamiento, se publica una notificación de alta prioridad ("KoroFin: ¿agregar este movimiento?") con acción "Agregar" y `fullScreenIntent`, que abre el mismo formulario.

Una ventana realmente flotante sobre otra app (actividad translúcida con un segundo motor de Flutter) no se hizo: exigiría un segundo entrypoint de Dart con sesión, repositorios y cola offline, imposible de validar sin dispositivo.

## Cómo funciona

1. `NequiListenerService` (Kotlin, `android/app/src/main/kotlin/.../`) es un `NotificationListenerService` propio. Lo vincula Android aunque la app esté cerrada. Lee título, `BIG_TEXT`, texto y `TEXT_LINES` (notificaciones expandidas/agrupadas), ignora resúmenes de grupo y pide re-enlazarse (`requestRebind`) si el sistema lo desvincula.
2. `NequiBridge` filtra por palabras clave (promociones no abren la app), descarta repeticiones, guarda el pago en memoria y, si Dart escucha, le avisa por el canal `korofin/nequi`. Si la app no está en primer plano: publica el aviso de respaldo y, con el permiso de superposición, abre la app. Desde Android 15 se exige una ventana de superposición visible para ese lanzamiento: se agrega una vista de 1x1 px transparente mientras arranca.
3. En Dart, `AndroidNequiNotificationGateway` recoge lo pendiente (`takePending`) al suscribirse y cuando el nativo avisa. `NequiNotificationParser` decide si es un movimiento (monto es_CO, ingreso/gasto, contraparte limpia). `NequiCaptureController` deduplica (misma notificación, o mismo tipo+monto+contraparte en 2 min) y deja el movimiento en su estado; `ScaffoldWithNav` abre `showTransactionForm`. La fecha es la hora en que Android recibió la notificación.
4. Al abrir o reanudar la app también se revisa la bandeja (`getActiveNotifications`) por si algo llegó con el listener desconectado.

El plugin `notification_listener_service` ya no se usa (su servicio se quita del manifiesto con `tools:node="remove"`); sigue en `pubspec.yaml` y se puede eliminar con `flutter pub get`.

## Permisos

| Permiso | Para qué | Cómo se concede |
| --- | --- | --- |
| Acceso a notificaciones | Leer los avisos de Nequi (obligatorio) | Ajustes > Acceso a notificaciones. En Android 13+ con APK: primero "Permitir ajustes restringidos" en Información de la app |
| Mostrar sobre otras apps (`SYSTEM_ALERT_WINDOW`) | Abrir el formulario solo desde segundo plano | Ajustes > Mostrar sobre otras apps |
| Batería sin restricciones | Que el sistema no mate/desvincule el listener | Ajustes > Optimización de batería |
| Notificaciones (`POST_NOTIFICATIONS`) | Aviso de respaldo (Android 13+) | Diálogo al abrir la app |
| `USE_FULL_SCREEN_INTENT` | Aviso de respaldo en pantalla completa con la pantalla apagada | Manifiesto; en Android 14+ es solo para apps de llamadas/alarmas en Play (en APK propio se concede) |

La pantalla guiada está en Ajustes > Captura automática de pagos (Nequi): muestra el estado de cada permiso y abre su pantalla de ajustes.

## Registro sin preguntar (descartado)

No se incluyó "registrar automáticamente" porque: (1) la redacción de los textos de Nequi es en parte supuesta y un parseo equivocado ensuciaría datos financieros sin que nadie lo vea; (2) en segundo plano puede no haber sesión desbloqueada (token solo en memoria, bloqueo biométrico); (3) `MovementsController.add` no devuelve el id del movimiento creado, así que "Deshacer" no sería fiable (y si queda en la cola offline no hay id aún). Reconsiderar cuando haya textos reales validados y `add` devuelva el id.

## Límites conocidos de Android

- Android 10+ bloquea abrir actividades desde segundo plano; la excepción usada es `SYSTEM_ALERT_WINDOW` (más la ventana visible en Android 15+). Algunos fabricantes (Xiaomi/MIUI, Oppo, Huawei) añaden su propio permiso "Abrir ventanas emergentes en segundo plano" o "Inicio automático", que no se puede pedir desde código.
- `fullScreenIntent` solo lanza la pantalla completa con el dispositivo bloqueado o la pantalla apagada; con el teléfono en uso se ve como notificación emergente.
- Con la app forzada a detener ("Forzar detención") Android no vincula el listener hasta que el usuario abra la app.
- Si el proceso muere antes de que Dart recoja el pago, se pierde lo guardado en memoria; se recupera al abrir la app solo si la notificación de Nequi sigue en la bandeja.
- La fecha del movimiento es la de la notificación; Nequi no incluye fecha en el texto.

## No verificado sin dispositivo

Todo lo nativo se comprobó solo por compilación: apertura automática de la app desde segundo plano (incluido el truco de la ventana de 1x1 px en Android 15), `fullScreenIntent`, re-enlace del listener, lectura de BIG_TEXT/TEXT_LINES de Nequi reales y el comportamiento por fabricante. Las redacciones del parser marcadas como "supuestos" en `test/core/nequi_notification_parser_test.dart` no son capturas reales; los formatos "Envío ... te envió 1000", "Envío exitoso" y "Transfiya" sí fueron observados antes. Texto de Nequi sobre Bre-B/llaves: supuesto.
