package com.korofin.backend.card.exception;

/**
 * Se lanza al anular una compra cuando el saldo de la tarjeta ya no alcanza para descontarla,
 * porque pagos posteriores la cubrieron. Mapeada a {@code 400 Bad Request}: KoroFin no maneja
 * saldos a favor en una tarjeta.
 */
public class CardReversalExceedsBalanceException extends RuntimeException {

    private static final String DEFAULT_MESSAGE =
            "No se puede anular: la tarjeta ya tiene pagos que cubren esta compra";

    public CardReversalExceedsBalanceException() {
        super(DEFAULT_MESSAGE);
    }
}
