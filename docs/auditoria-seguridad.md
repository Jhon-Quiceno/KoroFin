# Auditoría de seguridad — cierre

Auditoría `run-1` (informe fuera del repo). Estado final de las 6 pistas que quedaron "por validar":

| # | Pista | Resultado | Cómo se cerró |
| --- | --- | --- | --- |
| 1 | Secreto del webhook de Telegram comparado sobre la URI cruda | **Corregida** (y sin objeto si se elimina Telegram) | `RequestPaths` canonicaliza la ruta (decodifica, quita `;params`, `.`/`..`, barras repetidas, minúsculas); `TelegramWebhookFilterTest` cubre las grafías. Telegram se descartó como canal: ver "Pendiente". |
| 2 | Límites de login/registro comparados por URI cruda | **Refutada con servidor real** | `RawPathRateLimitIntegrationTest` (puerto aleatorio, sin MockMvc): con el cupo agotado por la ruta literal, ninguna de 8 variantes (`%6Cogin`, `/login/`, `LOGIN`, `//`, `;x=1`, `./`, `x/../`) llega al controlador sin contar. |
| 3 | La revocación de la familia de refresh tokens se deshacía por rollback | **Confirmada y corregida** | `noRollbackFor` en `UserService.refresh` y `RefreshTokenService.rotate`, bloqueo pesimista, margen de gracia de 10 s y columna `rotated_at` (V9). Test de integración `UserAuthFlowIntegrationTest`. El 401 es idéntico para todo fallo de refresh. |
| 4 | Contador de límite compartido detrás del proxy | **Corregida** | `ClientIpResolver`: IP real por `X-Forwarded-For` según saltos de confianza (`app.rate-limit.trusted-proxy-hops`), sin DNS, IPv6 agrupada por /64; el limitador purga y acota su memoria. Supuesto no verificado: Render añade la IP del cliente al final de `X-Forwarded-For` (1 salto). |
| 5 | Fuerza bruta del código de vinculación de Telegram | **Sin objeto** | Telegram se descartó como canal. Si se elimina el código, desaparece la superficie. |
| 6 | Datos del usuario anterior tras cerrar sesión en la app | **Confirmada y corregida** | Reinicio central de providers al cambiar el id de usuario (`session_data_providers.dart`), test que falla si aparece un provider sin clasificar, y limpieza de la cola offline. |

## Pendiente

- **Eliminar la integración con Telegram.** Hoy deja tres rutas públicas sin JWT
  (`/api/integrations/telegram/confirm-link`, `expenses`, `receipts`) protegidas solo por un secreto
  compartido. Si el canal está descartado, es superficie de ataque sin uso.
- **Verificar el supuesto de Render** (`trusted-proxy-hops=1`) con una petición real; si el límite de
  peticiones bloquea a usuarios distintos a la vez, ponerlo en 0 y revisar.
