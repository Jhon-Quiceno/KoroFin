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

## Fase 6 — Exportar datos

- Exportación CSV/PDF de movimientos y cuentas (la base de reportes ya existe en `ReportService`).
- Entrega con el selector de compartir del sistema; el archivo no se guarda en el servidor.

## Fase 7 — Dashboard: variación

- Insignia de variación del balance contra el mes anterior en la tarjeta héroe. Es solo presentación
  y depende de la Fase 4 para que los traspasos no la distorsionen.

## Fase 8 — IA: visión con más proveedores

- Añadir Groq y OpenCode como proveedores de visión para recibos cuando el modelo lo permita.
- Prerrequisito: que el proveedor tenga cuota gratuita estable y que `tool/ai/check_providers.py`
  confirme la lectura de un recibo real. Hoy solo Gemini cumple.

## Fase 9 — Observabilidad

- Reporte de fallos de la app (por ejemplo Sentry con cuenta gratuita), sin datos financieros en los
  eventos. Backend: logs estructurados y alerta del workflow de vigilancia ya existente.

## Fase 10 — Fiabilidad del hosting

- Hoy: Render gratis (arranque en frío de ~3 min) + Neon. El ping de keep-alive contra
  `/actuator/health/liveness` mantiene Render despierto sin encender Neon.
- Medir a 2 semanas el consumo de Neon y de horas de Render antes de decidir un plan de pago.
- Si el arranque en frío sigue molestando: plan de pago de Render o autohospedaje (documentado en
  `korofin-self-hosted-deploy`).

## Pendientes de seguridad

- Eliminar la integración con Telegram (canal descartado): ver `docs/auditoria-seguridad.md`.
- Verificar el supuesto de proxy de Render (`trusted-proxy-hops=1`).
