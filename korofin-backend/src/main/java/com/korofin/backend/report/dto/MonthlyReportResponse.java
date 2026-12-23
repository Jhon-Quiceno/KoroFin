package com.korofin.backend.report.dto;

import com.korofin.backend.analysis.dto.CategoryTotalResponse;

import java.math.BigDecimal;
import java.util.List;

/**
 * Cifras del mes para {@code GET /api/reports/monthly}. Reordena exactamente la misma forma que
 * {@code FinancialAnalysisService#getSummary} devuelve — {@code ReportService} no recalcula nada
 * (ver docs/backend-plan.md sección 7).
 *
 * @param periodYear          año calendario del período
 * @param periodMonth         mes calendario del período (1-12)
 * @param totalIncome         total de ingresos del período
 * @param totalExpense        total de gastos del período
 * @param totalSavings        {@code totalIncome - totalExpense}
 * @param savingsRate         porcentaje de ahorro sobre el ingreso; cero cuando no hubo ingresos. Con
 *                            cuentas de ahorro mide {@code savedInAccounts}; sin ellas,
 *                            {@code totalSavings}
 * @param topExpenseCategories categorías de gasto del período, ordenadas de mayor a menor total
 * @param savedInAccounts     aporte neto del período a las cuentas de ahorro (puede ser negativo), o
 *                            {@code null} si el usuario no tiene ninguna
 */
public record MonthlyReportResponse(
        int periodYear,
        int periodMonth,
        BigDecimal totalIncome,
        BigDecimal totalExpense,
        BigDecimal totalSavings,
        BigDecimal savingsRate,
        List<CategoryTotalResponse> topExpenseCategories,
        BigDecimal savedInAccounts
) {
}
