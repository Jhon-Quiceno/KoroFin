package com.korofin.backend.expense.dto;

import com.korofin.backend.expense.entity.PaymentMethodType;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PastOrPresent;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;

import java.math.BigDecimal;
import java.time.LocalDate;

/**
 * Payload para crear o actualizar un {@link com.korofin.backend.expense.entity.Expense}.
 *
 * <p>{@link #date} usa {@link PastOrPresent} por la misma razón que
 * {@link com.korofin.backend.income.dto.IncomeRequest#date()}: esta fase modela el gasto como
 * dinero ya pagado, no un gasto planeado/programado.
 *
 * @param amount        monto del gasto, debe ser estrictamente positivo
 * @param description   nota libre opcional
 * @param date          fecha en la que se pagó el gasto, no puede ser futura
 * @param paymentMethod método usado para pagar el gasto
 * @param categoryId    identificador opcional de una categoría existente del usuario actual
 * @param cardId        tarjeta de crédito del usuario a la que se carga el gasto (solo con
 *                      {@code paymentMethod=CREDIT_CARD}); crea un movimiento de tarjeta enlazado a
 *                      este mismo gasto. Se ignora en {@code PUT}: los vínculos no se editan
 * @param installmentCount número de cuotas (entre 2 y 48), solo junto con {@code cardId}
 * @param debtId        deuda del usuario a la que abona el gasto (no admite
 *                      {@code CREDIT_CARD}); crea un abono enlazado a este mismo gasto. Se ignora
 *                      en {@code PUT}. Excluyente con {@code cardId}
 */
public record ExpenseRequest(
        @NotNull(message = "El monto es obligatorio")
        @Positive(message = "El monto debe ser mayor a cero")
        @Digits(integer = 15, fraction = 2, message = "El monto no puede tener más de 2 decimales")
        BigDecimal amount,
        @Size(max = 255, message = "La descripción no puede superar 255 caracteres")
        String description,
        @NotNull(message = "La fecha es obligatoria")
        @PastOrPresent(message = "La fecha no puede ser futura")
        LocalDate date,
        @NotNull(message = "El método de pago es obligatorio")
        PaymentMethodType paymentMethod,
        Long categoryId,
        Long cardId,
        @Min(value = 2, message = "El número de cuotas debe ser al menos 2")
        @Max(value = 48, message = "El número de cuotas no puede superar 48")
        Integer installmentCount,
        Long debtId
) {

    /**
     * Constructor de gasto manual, sin vínculos: lo usan los llamadores que nunca asocian el gasto
     * a una tarjeta o deuda (Telegram, importación de extractos).
     */
    public ExpenseRequest(
            BigDecimal amount,
            String description,
            LocalDate date,
            PaymentMethodType paymentMethod,
            Long categoryId
    ) {
        this(amount, description, date, paymentMethod, categoryId, null, null, null);
    }
}
