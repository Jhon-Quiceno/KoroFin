package com.korofin.backend.expense.exception;

/**
 * Se lanza al intentar borrar un gasto enlazado a un abono de deuda, a un movimiento de tarjeta o a
 * un retiro de cuenta, o al cambiar su monto, fecha o medio de pago. Mapeada a {@code 409 Conflict}:
 * el gasto es la contraparte de un asiento del libro de deuda/tarjeta/cuenta, y modificarlo solo del
 * lado del gasto dejaría los saldos inconsistentes con el historial.
 */
public class LinkedExpenseModificationException extends RuntimeException {

    private static final String DEFAULT_MESSAGE =
            "Este gasto está enlazado a una deuda o tarjeta: no se puede borrar ni cambiar su monto, "
                    + "fecha o medio de pago";

    private static final String ACCOUNT_MESSAGE =
            "Este gasto está enlazado a una cuenta: no se puede borrar ni cambiar su monto, "
                    + "fecha o medio de pago";

    public LinkedExpenseModificationException() {
        super(DEFAULT_MESSAGE);
    }

    private LinkedExpenseModificationException(String message) {
        super(message);
    }

    /** Variante para un gasto enlazado a una cuenta, con el mensaje que nombra el vínculo correcto. */
    public static LinkedExpenseModificationException linkedToAccount() {
        return new LinkedExpenseModificationException(ACCOUNT_MESSAGE);
    }
}
