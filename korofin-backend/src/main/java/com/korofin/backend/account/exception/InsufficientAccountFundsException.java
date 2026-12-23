package com.korofin.backend.account.exception;

/**
 * Se lanza cuando un retiro, gasto, ajuste de salida o traspaso supera el saldo de la cuenta de
 * origen. Mapeada a {@code 400 Bad Request}, igual que el cupo de tarjeta o el saldo de deuda.
 *
 * <p>La lanzan dos puntos de {@code AccountMovementService}: la verificación rápida en memoria y el
 * rechazo del {@code UPDATE} atómico cuando otro movimiento concurrente ya consumió el saldo. Son la
 * misma regla vista en distinto momento, así que comparten excepción y mensaje.
 */
public class InsufficientAccountFundsException extends RuntimeException {

    private static final String DEFAULT_MESSAGE = "La cuenta no tiene saldo suficiente para este movimiento";

    public InsufficientAccountFundsException() {
        super(DEFAULT_MESSAGE);
    }
}
