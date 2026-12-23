# Vínculos de movimientos y cuentas (deuda, tarjeta, ahorros)
Rama: feat/vinculos-gasto-deuda-tarjeta (fase 1) · Entrega: PR a develop, luego main · Test: `./mvnw.cmd test` (backend), `flutter analyze` + `flutter test` (app)
Diseño completo: docs/plan-evolucion.md (fases 1-4)

## Specs
- S1: "digamso que tengo una deuda, la unica manera de agregar dienro a esa deuda es a traves de la pestana de deudas, seria bueno si uno pudiera agregar desde moviemintos, ya sea un gasto, entonces asociarlo a esa deuda, lo mismo para las tarjetas."
- S2: "tambien para ahorros, seria bueno, y despues unirlo con los movimientos tambien, si el dinero que ingresa va a ahorros o se usa para gastos viene de tarjeta de credito o de ahorro y demás, poder relacionar todo eso"
- S3: Un gasto es un solo registro: el asiento de la deuda, tarjeta o cuenta se enlaza al mismo gasto, nunca se crea un segundo gasto por el mismo dinero.
- S4: Los traspasos entre cuentas no cuentan como gasto ni ingreso.
- S5 (supuesto, de una pregunta del usuario): las tarjetas de débito se registran como cuentas en la fase 2, no como tarjetas de crédito.
- S6: "Si, hazlo" (2026-12-23), en respuesta a: ¿agrego primero la opción de anular un movimiento ligado a una cuenta, deuda o tarjeta?
- S7: "si quita lo de telegram y despues fase 5" (2026-12-23).
- S8: "Después de que termines eso, haces todas las fases y dejas todo listos, Main y develop actualizado, todo en producción y listo para probarlo, y me apagas el pc" (2026-12-23).

## Contrato de la fase 1 (POST/PUT/DELETE /api/expenses)
- `ExpenseRequest` gana `cardId` (Long, opcional), `installmentCount` (Integer ≥ 2, opcional, solo con `cardId`) y `debtId` (Long, opcional).
- `cardId` y `debtId` son mutuamente excluyentes (400). `cardId` exige `paymentMethod=CREDIT_CARD` (400 si no). `debtId` no admite `CREDIT_CARD` (400).
- Con `cardId`: se crea el gasto y un `CardMovement` (PURCHASE o INSTALLMENT_PURCHASE) enlazado a ESE gasto; mismas validaciones de cupo que `POST /api/cards/{id}/purchases` (409 existente si excede).
- Con `debtId`: se crea el gasto y un `DebtPayment` (monto, fecha del gasto, nota = descripción) enlazado a ESE gasto; mismas validaciones que `POST /api/debts/{id}/payments` (409 existente si excede el saldo).
- Tarjeta o deuda de otro usuario o inexistente: mismo 404 que ya devuelven esos servicios.
- `ExpenseResponse` gana `debtPaymentId` y `cardMovementId` (nullable).
- `PUT` y `DELETE` de un gasto con `debtPaymentId` o `cardMovementId`: 409 si cambia monto, fecha o medio de pago, o si se intenta borrar; descripción y categoría siguen editables.
- Sin migración. Los endpoints `/payments` y `/purchases` existentes no cambian de comportamiento.

## Tasks
- T1 Fase 1 backend: enlazar gasto a tarjeta/deuda (S1,S3) — delegado (paralelo con T2, superficies disjuntas)
- T2 Fase 1 app: selectores de tarjeta/cuotas/deuda, invalidaciones, cola offline (S1) — delegado
- T3 Fase 2 backend: cuentas, libro de cuentas, V10, enlace gasto/ingreso, traspasos (S2,S4,S5) — hecho, en producción (PR #51/#52, ffbccb9)
- T4 Fase 3 app: Cuentas, selector de cuenta en formularios, traspasos (S2) — hecho, en producción (PR #53/#54, cfb6845)
- T4b Anular un movimiento ligado (S6) — hecho, en producción (PR #55/#56, b3ba50b, V11)
- T5 Fase 4: reportes, tasa de ahorro, contexto de IA y extractos con el nuevo modelo (S2,S4) — hecho, en producción (PR #57/#58, 9a8ae12)
- T6 Eliminar Telegram (S7) — hecho, en producción (PR #59/#61, V12)
- T7 Fase 5: presupuesto mensual por categoría con avisos al 80 % y 100 % (S7) — hecho, en producción (PR #60/#61, e16f09c, V13)
- T8 Fases 6 a 10 (S8) — inline, rama feat/fases-6-a-10 (V14)

## Log
- L1 (2026-12-23) Petición original del usuario: "1. digamso que tengo una deuda, la unica manera de agregar dienro a esa deuda es a traves de la pestana de deudas, seria bueno si uno pudiera agregar desde moviemintos, ya sea un gasto, entonces asociarlo a esa deuda, lo mismo para las tarjetas. 2. tambien para ahorros, seria bueno, y despues unirlo con los movimientos tambien, si el dinero que ingresa va a ahorros o se usa para gastos viene de tarjeta de credito o de ahorro y demás, poder relacionar todo eso, haz un buen plan de impelmentacion y empieza a trabajar"
- L2 Ruta T1/T2: delegadas porque son dos unidades independientes (backend y app, superficies disjuntas, varios minutos cada una) lanzadas juntas con el contrato de arriba. Riesgo T1: contrato público de /api/expenses (item 3).
- L3 (2026-12-23) T3: suite backend 1049/0; revisión independiente sin bloqueantes; V10 aplicada en Neon.
- L4 (2026-12-23) T4: el selector de cuenta arranca en "Sin cuenta", no en la última usada como decía el plan: preseleccionar una movería saldo real sin decisión del usuario y el libro no se deshace. Cola offline SQLite v4→v5 (`account_id`), probada contra un archivo v4 real.
- L5 (2026-12-23) T4b: `POST /api/expenses/{id}/void` y `POST /api/incomes/{id}/void` (204). Borra el movimiento con un DELETE condicional (de dos anulaciones simultáneas solo una gana; la otra recibe 404) y escribe el asiento inverso con la FECHA del original, para que ambos se compensen en el mismo mes. Cuenta: REVERSAL_IN/REVERSAL_OUT. Deuda: cargo compensatorio. Tarjeta: REVERSAL por el monto más el interés ya facturado de sus cuotas, que pasan a CANCELLED. V11 solo amplía CHECKs. 400 si la tarjeta ya se pagó, si el dinero del ingreso ya se gastó o si la cuenta está archivada. DELETE de un enlazado sigue en 409.
- L6 (2026-12-23) T5: los traspasos ya quedaban fuera de gastos e ingresos por diseño; se fija con test. `savingsRate` mide el aporte neto a cuentas SAVINGS (`savedInAccounts`, null si no hay ninguna), sin contar ajustes ni saldos iniciales; sin cuentas de ahorro sigue siendo ingresos menos gastos. Tope de ±9999.99 % porque el snapshot es NUMERIC(6,2) y una tasa mayor tumbaba el resumen con 500 (fallo previo). La IA recibe cuentas, metas y tarjetas, sin dígitos ni banco. Extractos: un movimiento ligado se reconoce por monto y fecha, y los traspasos propios se marcan.
- L7 (2026-12-23) T6: `telegram_links` tenía 0 filas en producción y ninguna FK entrante. Queda una línea `TELEGRAM_WEBHOOK_SECRET` en `.env.example`, archivo bloqueado para el agente.
- L8 (2026-12-23) T7: un presupuesto por categoría de gasto, igual todos los meses; lo gastado se calcula, no se guarda. Los avisos salen al crear un gasto (no al editarlo), usan OVERSPEND_ALERT y su interruptor, y vuelven a contar si cambia el monto. Las metas son las cuentas de ahorro de la fase 2: no hay entidad nueva.
- L9 (2026-12-23) Caída de ~35 min al publicar T6/T7: V12 borró la tabla en la misma entrega que dejaba de usarla; Render durmió el servicio a mitad del despliegue, mató la instancia nueva y revivió la anterior, que no arranca si falta la tabla. Se resolvió recreándola vacía a mano (V14 la borra de nuevo, ya sin versiones que la usen) y relanzando con tráfico constante.
- L10 (2026-12-23) T8: ver docs/plan-evolucion.md, fases 6 a 10.

## Contrato de la fase 2 (cuentas y ahorros, backend)
- Tablas nuevas (migración V10, aditiva): `accounts` (user_id, name ≤100, type CASH|BANK|DEBIT_CARD|SAVINGS, bank, last_four 4 dígitos, current_balance ≥ 0 con CHECK, target_amount > 0 y target_date solo SAVINGS, archived, createdAt, updatedAt) y `account_movements` (account_id, type DEPOSIT|WITHDRAWAL|TRANSFER_IN|TRANSFER_OUT|ADJUSTMENT_IN|ADJUSTMENT_OUT, amount > 0, date, description, transfer_id uuid nullable que une las dos patas de un traspaso, createdAt). Libro inmutable: sin PUT/DELETE/PATCH (405, con test como en deudas/tarjetas). `expenses.account_movement_id` e `incomes.account_movement_id` (FK ON DELETE SET NULL, índice).
- Saldo solo cambia por UPDATE atómico (`current_balance >= amount` al restar); sin saldo suficiente → mismo manejo que cupo/saldo de los otros libros (400 con mensaje en español).
- Endpoints: `POST /api/accounts` (saldo inicial opcional → ADJUSTMENT_IN), `GET /api/accounts` (sin archivadas por defecto; `?includeArchived=true`), `GET /api/accounts/{id}`, `PUT /api/accounts/{id}` (nombre, banco, lastFour, meta, archivar solo con saldo 0; no cambia tipo ni saldo), `GET /api/accounts/{id}/movements` (paginado, más reciente primero), `POST /api/accounts/{id}/adjustments` (ADJUSTMENT_IN/OUT manual con nota obligatoria), `POST /api/accounts/transfers` (fromAccountId, toAccountId distintos, amount, date, description; dos asientos con el mismo transfer_id en una transacción; ni gasto ni ingreso).
- `POST /api/expenses` acepta `accountId` (opcional; excluyente con `cardId` y `debtId`; no admite `CREDIT_CARD`) → crea el gasto y un WITHDRAWAL enlazado al MISMO gasto. `POST /api/incomes` acepta `accountId` → INGRESO + DEPOSIT enlazado al mismo ingreso. `ExpenseResponse` e `IncomeResponse` exponen `accountMovementId`.
- Gasto/ingreso enlazado a cuenta: PUT/DELETE → 409 si cambia monto/fecha(/medio) o se borra, igual que los enlazados a tarjeta/deuda.
- Cuenta ajena o inexistente: mismo 404. Cuenta archivada no recibe movimientos (400).
- Sin cambios en reportes/IA en esta fase (los traspasos no crean gasto ni ingreso, así que no distorsionan nada); la fase 4 los ajusta.
