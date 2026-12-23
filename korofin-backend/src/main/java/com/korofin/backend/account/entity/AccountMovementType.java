package com.korofin.backend.account.entity;

/**
 * Tipo de asiento del libro de una {@link Account}. El monto siempre se guarda positivo; el
 * efecto sobre el saldo lo determina el tipo (ver {@link #isCredit()}).
 *
 * <p>{@link #DEPOSIT} y {@link #WITHDRAWAL} son las contrapartes de un ingreso y de un gasto;
 * {@link #TRANSFER_IN}/{@link #TRANSFER_OUT} son las dos patas de un traspaso (no son ni ingreso ni
 * gasto); {@link #ADJUSTMENT_IN}/{@link #ADJUSTMENT_OUT} son correcciones manuales y el saldo
 * inicial; {@link #REVERSAL_IN}/{@link #REVERSAL_OUT} devuelven un retiro o un depósito cuyo gasto o
 * ingreso se anuló, con la fecha del asiento original.
 */
public enum AccountMovementType {
    DEPOSIT(true),
    WITHDRAWAL(false),
    TRANSFER_IN(true),
    TRANSFER_OUT(false),
    ADJUSTMENT_IN(true),
    ADJUSTMENT_OUT(false),
    REVERSAL_IN(true),
    REVERSAL_OUT(false);

    private final boolean credit;

    AccountMovementType(boolean credit) {
        this.credit = credit;
    }

    /** {@code true} si el asiento suma al saldo de la cuenta, {@code false} si resta. */
    public boolean isCredit() {
        return credit;
    }
}
