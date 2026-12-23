package com.korofin.backend.budget.dto;

import java.math.BigDecimal;

/**
 * Presupuesto de una categoría con su avance en el mes en curso.
 *
 * @param spent lo gastado en la categoría en el mes en curso; puede superar {@code monthlyAmount}
 */
public record BudgetResponse(
        Long categoryId,
        String categoryName,
        BigDecimal monthlyAmount,
        BigDecimal spent
) {
}
