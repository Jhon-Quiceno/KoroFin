package com.korofin.backend.account.dto;

import com.korofin.backend.account.entity.AccountType;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.PositiveOrZero;
import jakarta.validation.constraints.Size;

import java.math.BigDecimal;
import java.time.LocalDate;

/**
 * Payload para crear una {@link com.korofin.backend.account.entity.Account}.
 *
 * @param name           nombre de la cuenta
 * @param type           tipo; no se puede cambiar después
 * @param bank           banco o entidad, opcional
 * @param lastFour       últimos 4 dígitos de la cuenta o tarjeta, opcional
 * @param initialBalance saldo inicial opcional; si es mayor a cero se registra como un movimiento
 *                       {@code ADJUSTMENT_IN} ("Saldo inicial"), no como un campo editable
 * @param targetAmount   meta de ahorro opcional; solo para cuentas {@code SAVINGS}
 * @param targetDate     fecha objetivo de la meta, opcional; solo para cuentas {@code SAVINGS}
 */
public record AccountRequest(
        @NotBlank(message = "El nombre de la cuenta es obligatorio")
        @Size(max = 100, message = "El nombre no puede superar 100 caracteres")
        String name,
        @NotNull(message = "El tipo de cuenta es obligatorio")
        AccountType type,
        @Size(max = 100, message = "El banco no puede superar 100 caracteres")
        String bank,
        @Pattern(regexp = "\\d{4}", message = "Los últimos dígitos deben ser exactamente 4 números")
        String lastFour,
        @PositiveOrZero(message = "El saldo inicial no puede ser negativo")
        @Digits(integer = 15, fraction = 2, message = "El saldo inicial no puede tener más de 2 decimales")
        BigDecimal initialBalance,
        @Positive(message = "La meta debe ser mayor a cero")
        @Digits(integer = 15, fraction = 2, message = "La meta no puede tener más de 2 decimales")
        BigDecimal targetAmount,
        LocalDate targetDate
) {
}
