package com.korofin.backend.income.exception;

/**
 * Se lanza al intentar borrar un ingreso enlazado a un depósito de cuenta, o al cambiar su monto o
 * fecha. Mapeada a {@code 409 Conflict}: el ingreso es la contraparte de un asiento del libro de la
 * cuenta, y modificarlo solo del lado del ingreso dejaría el saldo inconsistente con el historial.
 * La descripción y la categoría siguen siendo editables.
 */
public class LinkedIncomeModificationException extends RuntimeException {

    private static final String DEFAULT_MESSAGE =
            "Este ingreso está enlazado a una cuenta: no se puede borrar ni cambiar su monto o fecha";

    public LinkedIncomeModificationException() {
        super(DEFAULT_MESSAGE);
    }
}
