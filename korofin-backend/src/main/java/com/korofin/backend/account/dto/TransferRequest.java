package com.korofin.backend.account.dto;

import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PastOrPresent;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;

import java.math.BigDecimal;
import java.time.LocalDate;

/**
 * Payload para mover dinero entre dos cuentas del usuario. Un traspaso no es ni gasto ni ingreso.
 *
 * @param fromAccountId cuenta de origen; debe ser del usuario y no estar archivada
 * @param toAccountId   cuenta de destino; debe ser del usuario, no estar archivada y ser distinta
 *                      de la de origen
 * @param amount        monto a mover, estrictamente positivo y no mayor al saldo de la cuenta de origen
 * @param date          fecha del traspaso; por defecto hoy cuando se omite, no puede ser futura
 * @param description  nota libre opcional, se copia a las dos patas del traspaso
 */
public record TransferRequest(
        @NotNull(message = "La cuenta de origen es obligatoria")
        Long fromAccountId,
        @NotNull(message = "La cuenta de destino es obligatoria")
        Long toAccountId,
        @NotNull(message = "El monto del traspaso es obligatorio")
        @Positive(message = "El monto del traspaso debe ser mayor a cero")
        @Digits(integer = 15, fraction = 2, message = "El monto no puede tener más de 2 decimales")
        BigDecimal amount,
        @PastOrPresent(message = "La fecha no puede ser futura")
        LocalDate date,
        @Size(max = 255, message = "La descripción no puede superar 255 caracteres")
        String description
) {
}
