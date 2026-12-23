-- Anulación de un gasto o ingreso ligado a un libro: el movimiento se borra y el libro recibe un
-- asiento inverso. Solo amplía los valores permitidos; no toca ninguna fila existente.
-- Las deudas no cambian: su asiento inverso es un cargo (debt_charges), que ya existe.

ALTER TABLE account_movements DROP CONSTRAINT chk_account_movements_type;
ALTER TABLE account_movements ADD CONSTRAINT chk_account_movements_type CHECK (type IN
    ('DEPOSIT', 'WITHDRAWAL', 'TRANSFER_IN', 'TRANSFER_OUT', 'ADJUSTMENT_IN', 'ADJUSTMENT_OUT',
     'REVERSAL_IN', 'REVERSAL_OUT'));

ALTER TABLE card_movements DROP CONSTRAINT chk_card_movements_type;
ALTER TABLE card_movements ADD CONSTRAINT chk_card_movements_type CHECK (type IN
    ('PURCHASE', 'INSTALLMENT_PURCHASE', 'PAYMENT', 'INTEREST', 'FEE', 'REVERSAL'));

-- CANCELLED: cuota de una compra anulada; el cierre de ciclo solo factura las PENDING.
ALTER TABLE installments DROP CONSTRAINT chk_installments_status;
ALTER TABLE installments ADD CONSTRAINT chk_installments_status
    CHECK (status IN ('PENDING', 'BILLED', 'CANCELLED'));
