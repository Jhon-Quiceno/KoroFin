package com.korofin.backend.account.exception;

/**
 * Se lanza al archivar una cuenta cuyo saldo no es cero. Mapeada a {@code 400 Bad Request}: archivar
 * con saldo dejaría dinero invisible que ningún movimiento puede mover (una cuenta archivada no
 * recibe asientos).
 */
public class AccountNotEmptyException extends RuntimeException {

    private static final String DEFAULT_MESSAGE = "Solo se puede archivar una cuenta con saldo cero";

    public AccountNotEmptyException() {
        super(DEFAULT_MESSAGE);
    }
}
