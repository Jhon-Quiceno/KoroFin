package com.korofin.backend.account.exception;

/**
 * Se lanza al intentar registrar un movimiento en una cuenta archivada. Mapeada a
 * {@code 400 Bad Request}: el request está bien formado, pero la cuenta ya no admite asientos.
 */
public class ArchivedAccountException extends RuntimeException {

    private static final String DEFAULT_MESSAGE = "La cuenta está archivada y no admite movimientos";

    public ArchivedAccountException() {
        super(DEFAULT_MESSAGE);
    }
}
