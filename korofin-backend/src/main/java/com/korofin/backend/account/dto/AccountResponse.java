package com.korofin.backend.account.dto;

import com.korofin.backend.account.entity.AccountType;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;

/**
 * Modelo de lectura de una {@link com.korofin.backend.account.entity.Account}.
 *
 * @param id             identificador de la cuenta
 * @param name           nombre
 * @param type           tipo de cuenta
 * @param bank           banco o entidad, o {@code null}
 * @param lastFour       últimos 4 dígitos, o {@code null}
 * @param currentBalance saldo actual, derivado del libro de movimientos
 * @param targetAmount   meta de ahorro, o {@code null}
 * @param targetDate     fecha objetivo de la meta, o {@code null}
 * @param archived       si la cuenta está archivada (no recibe movimientos)
 * @param createdAt      marca de tiempo de creación
 */
public record AccountResponse(
        Long id,
        String name,
        AccountType type,
        String bank,
        String lastFour,
        BigDecimal currentBalance,
        BigDecimal targetAmount,
        LocalDate targetDate,
        boolean archived,
        Instant createdAt
) {
}
