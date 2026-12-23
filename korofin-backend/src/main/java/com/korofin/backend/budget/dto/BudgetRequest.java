package com.korofin.backend.budget.dto;

import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;

import java.math.BigDecimal;

/** Cuerpo de {@code PUT /api/budgets/{categoryId}}. */
public record BudgetRequest(
        @NotNull(message = "El monto del presupuesto es obligatorio")
        @Positive(message = "El presupuesto debe ser mayor a cero")
        @Digits(integer = 13, fraction = 2, message = "El presupuesto no puede tener más de 2 decimales")
        BigDecimal monthlyAmount
) {
}
