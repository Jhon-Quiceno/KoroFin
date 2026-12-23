# Vínculos de movimientos y cuentas (deuda, tarjeta, ahorros)
Rama: feat/vinculos-gasto-deuda-tarjeta (fase 1) · Entrega: PR a develop, luego main · Test: `./mvnw.cmd test` (backend), `flutter analyze` + `flutter test` (app)
Diseño completo: docs/plan-evolucion.md (fases 1-4)

## Specs
- S1: "digamso que tengo una deuda, la unica manera de agregar dienro a esa deuda es a traves de la pestana de deudas, seria bueno si uno pudiera agregar desde moviemintos, ya sea un gasto, entonces asociarlo a esa deuda, lo mismo para las tarjetas."
- S2: "tambien para ahorros, seria bueno, y despues unirlo con los movimientos tambien, si el dinero que ingresa va a ahorros o se usa para gastos viene de tarjeta de credito o de ahorro y demás, poder relacionar todo eso"
- S3: Un gasto es un solo registro: el asiento de la deuda, tarjeta o cuenta se enlaza al mismo gasto, nunca se crea un segundo gasto por el mismo dinero.
- S4: Los traspasos entre cuentas no cuentan como gasto ni ingreso.
- S5 (supuesto, de una pregunta del usuario): las tarjetas de débito se registran como cuentas en la fase 2, no como tarjetas de crédito.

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
- T3 Fase 2 backend: cuentas, libro de cuentas, V10, enlace gasto/ingreso, traspasos (S2,S4,S5)
- T4 Fase 3 app: Cuentas, selector de cuenta en formularios, traspasos (S2)
- T5 Fase 4: reportes, tasa de ahorro, contexto de IA y extractos con el nuevo modelo (S2,S4)

## Log
- L1 (2026-12-23) Petición original del usuario: "1. digamso que tengo una deuda, la unica manera de agregar dienro a esa deuda es a traves de la pestana de deudas, seria bueno si uno pudiera agregar desde moviemintos, ya sea un gasto, entonces asociarlo a esa deuda, lo mismo para las tarjetas. 2. tambien para ahorros, seria bueno, y despues unirlo con los movimientos tambien, si el dinero que ingresa va a ahorros o se usa para gastos viene de tarjeta de credito o de ahorro y demás, poder relacionar todo eso, haz un buen plan de impelmentacion y empieza a trabajar"
- L2 Ruta T1/T2: delegadas porque son dos unidades independientes (backend y app, superficies disjuntas, varios minutos cada una) lanzadas juntas con el contrato de arriba. Riesgo T1: contrato público de /api/expenses (item 3).
