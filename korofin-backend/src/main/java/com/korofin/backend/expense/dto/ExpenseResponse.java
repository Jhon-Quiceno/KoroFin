package com.korofin.backend.expense.dto;

import com.korofin.backend.expense.entity.PaymentMethodType;

import java.math.BigDecimal;
import java.time.LocalDate;

/**
 * Modelo de lectura de un {@link com.korofin.backend.expense.entity.Expense}.
 *
 * @param id            identificador del gasto
 * @param amount        monto del gasto
 * @param description   nota libre opcional
 * @param date          fecha en la que se pagó el gasto
 * @param paymentMethod método usado para pagar el gasto
 * @param categoryId    identificador de la categoría asociada, o {@code null} si no está clasificado
 * @param categoryName  nombre de la categoría asociada, o {@code null} si no está clasificado
 * @param debtPaymentId abono a deuda enlazado a este gasto, o {@code null} si no lo hay
 * @param cardMovementId movimiento de tarjeta enlazado a este gasto, o {@code null} si no lo hay
 * @param accountMovementId retiro de cuenta enlazado a este gasto, o {@code null} si no lo hay
 */
public record ExpenseResponse(
        Long id,
        BigDecimal amount,
        String description,
        LocalDate date,
        PaymentMethodType paymentMethod,
        Long categoryId,
        String categoryName,
        Long debtPaymentId,
        Long cardMovementId,
        Long accountMovementId
) {

    /** Respuesta de la fase 1 (sin cuenta): con el abono o el movimiento de tarjeta enlazados, si los hay. */
    public ExpenseResponse(
            Long id,
            BigDecimal amount,
            String description,
            LocalDate date,
            PaymentMethodType paymentMethod,
            Long categoryId,
            String categoryName,
            Long debtPaymentId,
            Long cardMovementId
    ) {
        this(id, amount, description, date, paymentMethod, categoryId, categoryName,
                debtPaymentId, cardMovementId, null);
    }

    /** Respuesta de un gasto sin vínculos (sin abono, movimiento de tarjeta ni cuenta). */
    public ExpenseResponse(
            Long id,
            BigDecimal amount,
            String description,
            LocalDate date,
            PaymentMethodType paymentMethod,
            Long categoryId,
            String categoryName
    ) {
        this(id, amount, description, date, paymentMethod, categoryId, categoryName, null, null, null);
    }
}
