package com.korofin.backend.account.dto;

import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;

import java.math.BigDecimal;
import java.time.LocalDate;

/**
 * Payload para editar una {@link com.korofin.backend.account.entity.Account}.
 *
 * <p>Excluye deliberadamente {@code type} y {@code currentBalance}: el saldo solo cambia por
 * movimientos del libro y el tipo es fijo. Un cliente que igual los incluya los ve ignorados sin
 * efecto. Los campos opcionales ({@code bank}, {@code lastFour}, {@code targetAmount},
 * {@code targetDate}) reemplazan el valor actual: omitirlos los borra.
 *
 * @param name         nombre de la cuenta
 * @param bank         banco o entidad
 * @param lastFour     últimos 4 dígitos
 * @param targetAmount meta de ahorro (solo {@code SAVINGS})
 * @param targetDate   fecha objetivo de la meta (solo {@code SAVINGS})
 * @param archived     {@code true} archiva la cuenta (solo con saldo cero), {@code false} la
 *                     reactiva, {@code null} deja el estado como está
 */
public record AccountUpdateRequest(
        @NotBlank(message = "El nombre de la cuenta es obligatorio")
        @Size(max = 100, message = "El nombre no puede superar 100 caracteres")
        String name,
        @Size(max = 100, message = "El banco no puede superar 100 caracteres")
        String bank,
        @Pattern(regexp = "\\d{4}", message = "Los últimos dígitos deben ser exactamente 4 números")
        String lastFour,
        @Positive(message = "La meta debe ser mayor a cero")
        @Digits(integer = 15, fraction = 2, message = "La meta no puede tener más de 2 decimales")
        BigDecimal targetAmount,
        LocalDate targetDate,
        Boolean archived
) {
}
