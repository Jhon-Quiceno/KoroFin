package com.korofin.backend.account.dto;

import com.korofin.backend.account.entity.AccountMovementType;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PastOrPresent;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;

import java.math.BigDecimal;
import java.time.LocalDate;

/**
 * Payload para registrar un ajuste manual del saldo de una cuenta (corrección o conciliación).
 *
 * @param type   {@code ADJUSTMENT_IN} (suma) o {@code ADJUSTMENT_OUT} (resta); cualquier otro tipo
 *               se rechaza con 400
 * @param amount monto del ajuste, estrictamente positivo; una salida no puede superar el saldo
 * @param date   fecha del ajuste; por defecto hoy cuando se omite, no puede ser futura
 * @param note   motivo del ajuste, obligatorio: queda como descripción del asiento
 */
public record AccountAdjustmentRequest(
        @NotNull(message = "El tipo de ajuste es obligatorio")
        AccountMovementType type,
        @NotNull(message = "El monto del ajuste es obligatorio")
        @Positive(message = "El monto del ajuste debe ser mayor a cero")
        @Digits(integer = 15, fraction = 2, message = "El monto no puede tener más de 2 decimales")
        BigDecimal amount,
        @PastOrPresent(message = "La fecha no puede ser futura")
        LocalDate date,
        @NotBlank(message = "La nota del ajuste es obligatoria")
        @Size(max = 255, message = "La nota no puede superar 255 caracteres")
        String note
) {
}
