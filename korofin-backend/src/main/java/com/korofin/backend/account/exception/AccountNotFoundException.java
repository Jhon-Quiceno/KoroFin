package com.korofin.backend.account.exception;

import com.korofin.backend.common.exception.ResourceNotFoundException;

/**
 * Se lanza cuando la cuenta pedida no existe <b>o</b> pertenece a otro usuario. Ambos casos
 * comparten excepción y {@code 404} a propósito: un {@code 403} confirmaría la existencia de una
 * cuenta ajena. Extiende {@link ResourceNotFoundException} para reusar su mapeo en
 * {@code GlobalExceptionHandler}.
 */
public class AccountNotFoundException extends ResourceNotFoundException {

    private static final String DEFAULT_MESSAGE = "Cuenta no encontrada";

    public AccountNotFoundException() {
        super(DEFAULT_MESSAGE);
    }
}
