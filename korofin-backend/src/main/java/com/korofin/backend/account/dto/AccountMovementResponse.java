package com.korofin.backend.account.dto;

import com.korofin.backend.account.entity.AccountMovementType;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

/**
 * Modelo de lectura de un {@link com.korofin.backend.account.entity.AccountMovement}.
 *
 * @param id                  identificador del asiento
 * @param accountId           cuenta a la que pertenece
 * @param type                tipo de asiento; determina el efecto sobre el saldo
 * @param amount              monto, siempre positivo
 * @param date                fecha del asiento
 * @param description         descripción libre opcional
 * @param transferId          identificador que une las dos patas de un traspaso; {@code null} en el resto
 * @param accountBalanceAfter saldo de la cuenta justo después del asiento. Queda {@code null} al
 *                            listar movimientos históricos: el saldo actual no representa el saldo
 *                            posterior a un asiento viejo
 * @param createdAt           marca de tiempo de creación
 */
public record AccountMovementResponse(
        Long id,
        Long accountId,
        AccountMovementType type,
        BigDecimal amount,
        LocalDate date,
        String description,
        UUID transferId,
        BigDecimal accountBalanceAfter,
        Instant createdAt
) {

    /** Copia de esta respuesta con el saldo posterior al asiento informado. */
    public AccountMovementResponse withAccountBalanceAfter(BigDecimal balanceAfter) {
        return new AccountMovementResponse(
                id, accountId, type, amount, date, description, transferId, balanceAfter, createdAt);
    }
}
