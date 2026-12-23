package com.korofin.backend.account.entity;

/**
 * Tipo de {@link Account}. Las tarjetas de débito se registran como cuenta ({@link #DEBIT_CARD}),
 * no como tarjeta de crédito: su dinero sale directo del saldo de la cuenta.
 */
public enum AccountType {
    CASH,
    BANK,
    DEBIT_CARD,
    SAVINGS
}
