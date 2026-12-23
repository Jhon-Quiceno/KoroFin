package com.korofin.backend.analysis.dto;

import java.math.BigDecimal;
import java.util.List;

/**
 * Resumen financiero completo de un mes calendario para el usuario actual, devuelto por
 * {@code FinancialAnalysisService#getSummary} — la única fuente de verdad de estas cifras
 * (ver docs/backend-plan.md sección 2.12); {@code ReportService} reordena esta misma forma en vez
 * de recalcular nada.
 *
 * @param periodYear          año calendario del período
 * @param periodMonth         mes calendario del período (1-12)
 * @param totalIncome         total de ingresos del período
 * @param totalExpense        total de gastos del período
 * @param totalSavings        {@code totalIncome - totalExpense}, puede ser negativo
 * @param savingsRate         porcentaje de ahorro sobre el ingreso; cero cuando no hubo ingresos. Con
 *                            cuentas de ahorro mide {@code savedInAccounts}; sin ellas,
 *                            {@code totalSavings}
 * @param topExpenseCategories categorías de gasto del período, ordenadas de mayor a menor total
 * @param monthlySeries       serie de los últimos 6 meses (incluido el período pedido), sin huecos
 * @param savedInAccounts     aporte neto del período a las cuentas de ahorro (puede ser negativo), o
 *                            {@code null} si el usuario no tiene ninguna
 */
public record FinancialSummaryResponse(
        int periodYear,
        int periodMonth,
        BigDecimal totalIncome,
        BigDecimal totalExpense,
        BigDecimal totalSavings,
        BigDecimal savingsRate,
        List<CategoryTotalResponse> topExpenseCategories,
        List<MonthlyTotalResponse> monthlySeries,
        BigDecimal savedInAccounts
) {
}
