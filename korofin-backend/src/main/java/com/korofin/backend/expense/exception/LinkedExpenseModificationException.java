package com.korofin.backend.expense.exception;

/**
 * Se lanza al intentar borrar un gasto enlazado a un abono de deuda o a un movimiento de tarjeta,
 * o al cambiar su monto, fecha o medio de pago. Mapeada a {@code 409 Conflict}: el gasto es la
 * contraparte de un asiento de deuda/tarjeta, y modificarlo solo del lado del gasto dejaría los
 * saldos inconsistentes con el historial.
 */
public class LinkedExpenseModificationException extends RuntimeException {

    private static final String DEFAULT_MESSAGE =
            "Este gasto está enlazado a una deuda o tarjeta: no se puede borrar ni cambiar su monto, "
                    + "fecha o medio de pago";

    public LinkedExpenseModificationException() {
        super(DEFAULT_MESSAGE);
    }
}
