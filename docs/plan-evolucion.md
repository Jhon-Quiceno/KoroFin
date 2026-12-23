# Plan de evolución de KoroFin

Plan de implementación de las mejoras propuestas, ordenado por dependencias. Cada fase se entrega
con TDD estricto en el backend, pruebas en la app, PR a `develop` y release a `main`. Las fases
con riesgo alto (datos, contratos, seguridad) llevan revisión independiente antes del release.

## Principio de diseño: de dónde sale y a dónde va el dinero

Hoy un gasto solo dice "cómo se pagó" (`paymentMethod`). Falta decir **de dónde salió** y **a dónde
fue**. El modelo objetivo es que todo movimiento tenga un origen o destino explícito, sin duplicar
nunca el mismo dinero:

| Movimiento | Origen / destino | Efecto |
| --- | --- | --- |
| Gasto pagado con crédito | Tarjeta de crédito | Sube el saldo de la tarjeta (ya existe) |
| Gasto que abona una deuda | Deuda | Baja el saldo de la deuda (ya existe) |
| Gasto pagado desde una cuenta (efectivo, débito, ahorro) | Cuenta | Baja el saldo de la cuenta |
| Ingreso | Cuenta de destino | Sube el saldo de la cuenta |
| Aporte a ahorro / traspaso | Cuenta → cuenta | Mueve saldo; **no** es gasto ni ingreso |

Regla central: **un gasto es un solo registro**. El libro de la deuda, de la tarjeta o de la cuenta
se enlaza a ese mismo gasto; nunca se crea un segundo gasto por el mismo dinero. Los traspasos entre
cuentas no cuentan como gasto ni como ingreso, para no distorsionar los reportes ni la tasa de ahorro.

## Fase 1 — Vincular un gasto a una deuda o tarjeta desde Movimientos

Problema: hoy solo se puede abonar a una deuda o cargar a una tarjeta desde sus pestañas; un gasto
creado en Movimientos queda suelto y el saldo no cambia.

Backend (sin migración: `expenses.debt_payment_id` y `expenses.card_movement_id` ya existen):
- `POST /api/expenses` acepta `cardId` (+ `installmentCount`) o `debtId`, mutuamente excluyentes.
  `cardId` exige `paymentMethod=CREDIT_CARD`; `debtId` no admite `CREDIT_CARD`.
- Crea el gasto y su asiento (compra de tarjeta o abono de deuda) **enlazados al mismo gasto**,
  reutilizando los `UPDATE` atómicos existentes (cupo disponible, saldo de la deuda). Sin segundo gasto.
- `ExpenseResponse` expone `debtPaymentId` y `cardMovementId`.
- Un gasto enlazado no se puede borrar ni cambiar de monto, fecha, medio o enlace (409): el libro es
  inmutable y hoy borrarlo deja el saldo desfasado. Descripción y categoría siguen editables.
- Los endpoints `/payments` y `/purchases` actuales no cambian.

App:
- En el formulario de gasto: si el medio es crédito, selector de tarjeta (y cuotas); selector opcional
  "Aplicar a deuda". Al guardar se invalidan deudas, tarjetas y sus detalles.
- Al abonar o comprar desde Deudas/Tarjetas se invalida Movimientos (hoy el gasto derivado no aparece
  hasta refrescar).
- Cola sin conexión: el borrador guarda `cardId`, `installmentCount` y `debtId`.

Riesgo: contrato público de `POST/PUT/DELETE /api/expenses` (campos nuevos opcionales, 409 nuevo).

## Fase 2 — Cuentas (incluye ahorros)

Una **cuenta** es un lugar donde hay dinero: efectivo, cuenta bancaria o tarjeta débito, y ahorro
(con meta opcional). Las tarjetas de débito se registran aquí, como cuenta con banco y últimos dígitos.

Backend (migración V10, aditiva):
- `accounts`: `user_id`, `name`, `type` (CASH, BANK, DEBIT_CARD, SAVINGS), `bank`, `last_four`,
  `current_balance`, `target_amount` y `target_date` (solo ahorro), `archived`.
- `account_movements`: libro inmutable (DEPOSIT, WITHDRAWAL, TRANSFER_IN, TRANSFER_OUT, ADJUSTMENT),
  con el mismo patrón de los libros de deuda y tarjeta: saldo con `UPDATE` atómico, sin PUT/DELETE.
- `expenses.account_movement_id` e `incomes.account_movement_id` (FK `ON DELETE SET NULL`).
- `POST /api/expenses` y `POST /api/incomes` aceptan `accountId` opcional; el gasto desde una cuenta
  no puede dejar el saldo negativo (409), salvo cuentas de tipo efectivo si se decide permitirlo.
- `POST /api/accounts/transfers` mueve dinero entre cuentas (no crea gasto ni ingreso).
- Saldo inicial al crear la cuenta = un movimiento de ajuste, no un campo editable.

Riesgo: migración de datos nueva y cambio de contrato; revisión independiente antes del release.

## Fase 3 — Cuentas en la app

- Sección **Cuentas y ahorros**, con acceso desde Inicio (lista con saldo total, meta con barra de progreso en ahorros).
- Formularios de gasto e ingreso: selector "Desde la cuenta" / "A la cuenta" (opcional, "Sin cuenta" por
  defecto: preseleccionar una movería saldo real sin que el usuario lo decida).
- Traspaso entre cuentas ("Mover a ahorros") y detalle de cuenta con su libro.
- Regla anti-olvido ya vigente: todo provider con datos de usuario se registra en
  `session_data_providers.dart`.

## Fase 4 — Reportes, IA y análisis con el nuevo modelo

- Los traspasos se excluyen de gastos e ingresos en `FinancialAnalysisService`, la predicción de fin
  de mes, el contexto de IA y los reportes.
- Tasa de ahorro real: aportes netos a cuentas de ahorro, no solo ingresos menos gastos.
- El contexto de IA incluye cuentas, ahorros y tarjetas (hoy solo deudas).
- La deduplicación de extractos (`StatementImportService`) reconoce los gastos enlazados.

## Fase 5 — Presupuestos y metas

- Presupuesto mensual por categoría con avance y alerta al 80 % y 100 % (reutiliza notificaciones).
- Metas = cuentas de ahorro con `target_amount`/`target_date`; no se crea una entidad aparte.

## Fase 6 — Exportar datos (hecha)

- Desde Reportes: PDF del mes, y CSV de movimientos o de cuentas (`GET /api/accounts/export`) por mes
  o por año. El PDF se arma en el teléfono. Nada se guarda en el servidor.

## Fase 7 — Dashboard: variación (hecha)

- La tarjeta de balance dice cuánto más o menos que el mes anterior. En dinero y no en porcentaje: con
  balances negativos o cercanos a cero un porcentaje no significa nada.

## Fase 8 — IA: visión con más proveedores (hecha en parte)

- Groq (`qwen/qwen3.8-27b`) es el respaldo de Gemini para recibos: leyó bien uno de prueba en 0,6 s.
- OpenCode queda fuera: su cuota gratuita responde 429 y no cumple el prerrequisito. NVIDIA y
  OpenRouter tienen visión configurada, pero el 2026-12-23 respondían 503 o 429.

## Fase 9 — Observabilidad (hecha)

- La app manda sus fallos a `POST /api/client-errors` (clase y traza, nunca el mensaje) y quedan en el
  log de Render: buscar `client_error`. Se prefirió a Sentry: sin cuenta ni terceros con datos.
- En producción cada línea del log es JSON (formato ECS). Los 429 dejan `rate_limited` con la IP
  recortada.

## Fase 10 — Fiabilidad del hosting

- Hecho: `backend-deploy-watch.yml` mantiene tráfico durante cada despliegue y falla si en 20 min no
  responde el commit nuevo (`GET /api/version`). Evita que Render duerma el servicio a mitad de un
  despliegue, como en la caída del 2026-12-23.
- Regla: borrar una tabla o columna va en una entrega **posterior** a la que deja de usarla.
- Pendiente (necesita tiempo): medir a 2 semanas el consumo de Neon y las horas de Render antes de
  decidir un plan de pago o autohospedaje.

## Pendientes de seguridad

- ~~Eliminar la integración con Telegram (canal descartado).~~ Hecho (V12).
- Verificar el supuesto de proxy de Render (`trusted-proxy-hops=1`).
