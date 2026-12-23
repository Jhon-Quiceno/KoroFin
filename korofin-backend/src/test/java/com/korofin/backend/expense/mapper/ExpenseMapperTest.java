package com.korofin.backend.expense.mapper;

import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.card.entity.CardMovement;
import com.korofin.backend.debt.entity.DebtPayment;
import com.korofin.backend.expense.dto.ExpenseRequest;
import com.korofin.backend.expense.dto.ExpenseResponse;
import com.korofin.backend.expense.entity.Category;
import com.korofin.backend.expense.entity.Expense;
import com.korofin.backend.expense.entity.PaymentMethodType;
import org.junit.jupiter.api.Test;
import org.mapstruct.factory.Mappers;

import java.math.BigDecimal;
import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;

class ExpenseMapperTest {

    private final ExpenseMapper mapper = Mappers.getMapper(ExpenseMapper.class);

    @Test
    void toResponseMapsCategoryIdAndNameFromNestedCategory() {
        Category category = new Category();
        category.setId(2L);
        category.setName("Comida");

        Expense expense = new Expense();
        expense.setId(1L);
        expense.setAmount(new BigDecimal("15000"));
        expense.setDescription("Almuerzo");
        expense.setDate(LocalDate.of(2026, 1, 10));
        expense.setPaymentMethod(PaymentMethodType.CASH);
        expense.setCategory(category);

        ExpenseResponse response = mapper.toResponse(expense);

        assertThat(response).isEqualTo(new ExpenseResponse(
                1L, new BigDecimal("15000"), "Almuerzo", LocalDate.of(2026, 1, 10),
                PaymentMethodType.CASH, 2L, "Comida"
        ));
    }

    @Test
    void toResponseLeavesCategoryFieldsNullWhenUnclassified() {
        Expense expense = new Expense();
        expense.setId(1L);
        expense.setAmount(new BigDecimal("5000"));
        expense.setDate(LocalDate.of(2026, 1, 10));
        expense.setPaymentMethod(PaymentMethodType.CASH);

        ExpenseResponse response = mapper.toResponse(expense);

        assertThat(response.categoryId()).isNull();
        assertThat(response.categoryName()).isNull();
    }

    @Test
    void toResponseExposesDebtPaymentIdAndCardMovementIdWhenLinked() {
        DebtPayment payment = new DebtPayment();
        payment.setId(40L);
        CardMovement movement = new CardMovement();
        movement.setId(30L);

        Expense debtExpense = new Expense();
        debtExpense.setId(1L);
        debtExpense.setAmount(new BigDecimal("100"));
        debtExpense.setDate(LocalDate.of(2026, 1, 10));
        debtExpense.setPaymentMethod(PaymentMethodType.OTHER);
        debtExpense.setDebtPayment(payment);

        Expense cardExpense = new Expense();
        cardExpense.setId(2L);
        cardExpense.setAmount(new BigDecimal("100"));
        cardExpense.setDate(LocalDate.of(2026, 1, 10));
        cardExpense.setPaymentMethod(PaymentMethodType.CREDIT_CARD);
        cardExpense.setCardMovement(movement);

        ExpenseResponse debtResponse = mapper.toResponse(debtExpense);
        ExpenseResponse cardResponse = mapper.toResponse(cardExpense);

        assertThat(debtResponse.debtPaymentId()).isEqualTo(40L);
        assertThat(debtResponse.cardMovementId()).isNull();
        assertThat(cardResponse.cardMovementId()).isEqualTo(30L);
        assertThat(cardResponse.debtPaymentId()).isNull();
    }

    @Test
    void toResponseLeavesLinkIdsNullForAManualExpense() {
        Expense expense = new Expense();
        expense.setId(1L);
        expense.setAmount(new BigDecimal("5000"));
        expense.setDate(LocalDate.of(2026, 1, 10));
        expense.setPaymentMethod(PaymentMethodType.CASH);

        ExpenseResponse response = mapper.toResponse(expense);

        assertThat(response.debtPaymentId()).isNull();
        assertThat(response.cardMovementId()).isNull();
    }

    @Test
    void toEntityIgnoresTheLinkFieldsOfTheRequest() {
        ExpenseRequest request = new ExpenseRequest(
                new BigDecimal("1000"), "Nota", LocalDate.of(2026, 1, 1), PaymentMethodType.CREDIT_CARD, null,
                7L, 3, null
        );

        Expense expense = mapper.toEntity(request);

        assertThat(expense.getCardMovement()).isNull();
        assertThat(expense.getDebtPayment()).isNull();
        assertThat(expense.getAmount()).isEqualTo(new BigDecimal("1000"));
    }

    @Test
    void toEntityIgnoresIdUserCategoryAndTimestamps() {
        ExpenseRequest request = new ExpenseRequest(
                new BigDecimal("1000"), "Nota", LocalDate.of(2026, 1, 1), PaymentMethodType.TRANSFER, 9L
        );

        Expense expense = mapper.toEntity(request);

        assertThat(expense.getId()).isNull();
        assertThat(expense.getUser()).isNull();
        assertThat(expense.getCategory()).isNull();
        assertThat(expense.getCreatedAt()).isNull();
        assertThat(expense.getAmount()).isEqualTo(new BigDecimal("1000"));
        assertThat(expense.getPaymentMethod()).isEqualTo(PaymentMethodType.TRANSFER);
    }

    @Test
    void updateEntityFromRequestOverwritesScalarFieldsOnly() {
        Expense expense = new Expense();
        expense.setId(3L);
        expense.setAmount(new BigDecimal("100"));
        expense.setPaymentMethod(PaymentMethodType.CASH);
        Category existingCategory = new Category();
        existingCategory.setId(4L);
        expense.setCategory(existingCategory);

        mapper.updateEntityFromRequest(
                new ExpenseRequest(new BigDecimal("200"), "Actualizado", LocalDate.of(2026, 2, 1), PaymentMethodType.OTHER, null),
                expense
        );

        assertThat(expense.getId()).isEqualTo(3L);
        assertThat(expense.getAmount()).isEqualTo(new BigDecimal("200"));
        assertThat(expense.getDescription()).isEqualTo("Actualizado");
        assertThat(expense.getPaymentMethod()).isEqualTo(PaymentMethodType.OTHER);
        // La categoría se ignora en el mapper: sigue intacta, ExpenseService la reasigna aparte.
        assertThat(expense.getCategory()).isEqualTo(existingCategory);
    }

    @Test
    void toResponseExposesAccountMovementIdWhenLinkedToAnAccount() {
        AccountMovement movement = new AccountMovement();
        movement.setId(77L);
        Expense expense = new Expense();
        expense.setId(3L);
        expense.setAmount(new BigDecimal("100"));
        expense.setDate(LocalDate.of(2026, 1, 10));
        expense.setPaymentMethod(PaymentMethodType.DEBIT_CARD);
        expense.setAccountMovement(movement);

        ExpenseResponse response = mapper.toResponse(expense);

        assertThat(response.accountMovementId()).isEqualTo(77L);
        assertThat(response.debtPaymentId()).isNull();
        assertThat(response.cardMovementId()).isNull();
    }

    @Test
    void toEntityNeverSetsTheAccountMovementFromTheRequest() {
        ExpenseRequest request = new ExpenseRequest(
                new BigDecimal("100"), "x", LocalDate.of(2026, 1, 10), PaymentMethodType.CASH,
                null, null, null, null, 12L);

        Expense expense = mapper.toEntity(request);

        assertThat(expense.getAccountMovement()).isNull();
    }
}
