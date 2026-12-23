package com.korofin.backend.statement.service.dedup;

import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.account.entity.AccountMovementType;
import com.korofin.backend.card.entity.CardMovement;
import com.korofin.backend.debt.entity.DebtPayment;
import com.korofin.backend.statement.dto.MovementType;
import com.korofin.backend.statement.dto.ParsedTransaction;
import com.korofin.backend.expense.entity.Expense;
import com.korofin.backend.income.entity.Income;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class DuplicateDetectorTest {

    private final DuplicateDetector detector = new DuplicateDetector();

    @Test
    void detectsExactMatchAsDuplicate() {
        ParsedTransaction transaction = new ParsedTransaction(
                LocalDate.of(2026, 6, 5), "Supermercado Exito", BigDecimal.valueOf(187500),
                MovementType.EXPENSE, null, null
        );
        Expense existing = buildExpense(BigDecimal.valueOf(187500), LocalDate.of(2026, 6, 5), "Supermercado Exito");

        List<Boolean> flags = detector.detectDuplicates(List.of(transaction), List.of(existing), List.of(), List.of());

        assertThat(flags).containsExactly(true);
    }

    @Test
    void detectsDuplicateWithinDateToleranceWindow() {
        ParsedTransaction transaction = new ParsedTransaction(
                LocalDate.of(2026, 6, 5), "Uber", BigDecimal.valueOf(18900),
                MovementType.EXPENSE, null, null
        );
        Expense existing = buildExpense(BigDecimal.valueOf(18900), LocalDate.of(2026, 6, 7), "Uber");

        List<Boolean> flags = detector.detectDuplicates(List.of(transaction), List.of(existing), List.of(), List.of());

        assertThat(flags).containsExactly(true);
    }

    @Test
    void doesNotFlagWhenDateDifferenceExceedsWindow() {
        ParsedTransaction transaction = new ParsedTransaction(
                LocalDate.of(2026, 6, 5), "Uber", BigDecimal.valueOf(18900),
                MovementType.EXPENSE, null, null
        );
        Expense existing = buildExpense(BigDecimal.valueOf(18900), LocalDate.of(2026, 6, 10), "Uber");

        List<Boolean> flags = detector.detectDuplicates(List.of(transaction), List.of(existing), List.of(), List.of());

        assertThat(flags).containsExactly(false);
    }

    @Test
    void doesNotFlagWhenAmountDiffers() {
        ParsedTransaction transaction = new ParsedTransaction(
                LocalDate.of(2026, 6, 5), "Uber", BigDecimal.valueOf(18900),
                MovementType.EXPENSE, null, null
        );
        Expense existing = buildExpense(BigDecimal.valueOf(19900), LocalDate.of(2026, 6, 5), "Uber");

        List<Boolean> flags = detector.detectDuplicates(List.of(transaction), List.of(existing), List.of(), List.of());

        assertThat(flags).containsExactly(false);
    }

    @Test
    void doesNotFlagWhenDescriptionIsUnrelated() {
        ParsedTransaction transaction = new ParsedTransaction(
                LocalDate.of(2026, 6, 5), "Netflix suscripcion", BigDecimal.valueOf(44900),
                MovementType.EXPENSE, null, null
        );
        Expense existing = buildExpense(BigDecimal.valueOf(44900), LocalDate.of(2026, 6, 5), "Farmacia La Rebaja");

        List<Boolean> flags = detector.detectDuplicates(List.of(transaction), List.of(existing), List.of(), List.of());

        assertThat(flags).containsExactly(false);
    }

    @Test
    void expenseRowsAreOnlyComparedAgainstExpensesNeverIncomes() {
        ParsedTransaction transaction = new ParsedTransaction(
                LocalDate.of(2026, 6, 5), "Salario", BigDecimal.valueOf(4200000),
                MovementType.EXPENSE, null, null
        );
        Income coincidentalIncome = buildIncome(BigDecimal.valueOf(4200000), LocalDate.of(2026, 6, 5), "Salario");

        List<Boolean> flags = detector.detectDuplicates(List.of(transaction), List.of(), List.of(coincidentalIncome), List.of());

        assertThat(flags).containsExactly(false);
    }

    @Test
    void incomeRowsAreDetectedAgainstExistingIncomes() {
        ParsedTransaction transaction = new ParsedTransaction(
                LocalDate.of(2026, 6, 1), "Salario agosto", BigDecimal.valueOf(4200000),
                MovementType.INCOME, null, null
        );
        Income existing = buildIncome(BigDecimal.valueOf(4200000), LocalDate.of(2026, 6, 1), "Salario agosto");

        List<Boolean> flags = detector.detectDuplicates(List.of(transaction), List.of(), List.of(existing), List.of());

        assertThat(flags).containsExactly(true);
    }

    @Test
    void returnsEmptyListForEmptyTransactionList() {
        assertThat(detector.detectDuplicates(List.of(), List.of(), List.of(), List.of())).isEmpty();
    }

    @Test
    void aLinkedExpenseIsRecognizedByAmountAndDateDespiteItsDescription() {
        ParsedTransaction transaction = parsed("PAGO PSE BANCO XYZ", MovementType.EXPENSE);
        Expense debt = buildExpense(AMOUNT, DATE.plusDays(1), "Abono a deuda: Moto");
        debt.setDebtPayment(new DebtPayment());
        Expense card = buildExpense(AMOUNT, DATE, "Compra con tarjeta: Visa");
        card.setCardMovement(new CardMovement());
        Expense account = buildExpense(AMOUNT, DATE, "Mercado");
        account.setAccountMovement(new AccountMovement());
        Expense unlinked = buildExpense(AMOUNT, DATE, "Mercado");

        for (Expense linked : List.of(debt, card, account)) {
            assertThat(detector.detectDuplicates(List.of(transaction), List.of(linked), List.of(), List.of()))
                    .containsExactly(true);
        }
        assertThat(detector.detectDuplicates(List.of(transaction), List.of(unlinked), List.of(), List.of()))
                .containsExactly(false);
    }

    @Test
    void aLinkedExpenseWithAnotherAmountOrDateIsNotADuplicate() {
        ParsedTransaction transaction = parsed("PAGO PSE", MovementType.EXPENSE);
        Expense otherAmount = buildExpense(AMOUNT.add(BigDecimal.ONE), DATE, "Abono");
        otherAmount.setDebtPayment(new DebtPayment());
        Expense otherDate = buildExpense(AMOUNT, DATE.plusDays(4), "Abono");
        otherDate.setDebtPayment(new DebtPayment());

        assertThat(detector.detectDuplicates(
                List.of(transaction), List.of(otherAmount, otherDate), List.of(), List.of()))
                .containsExactly(false);
    }

    @Test
    void aLinkedIncomeIsRecognizedByAmountAndDate() {
        Income income = buildIncome(AMOUNT, DATE, "Quincena");
        income.setAccountMovement(new AccountMovement());

        assertThat(detector.detectDuplicates(
                List.of(parsed("ABONO NOMINA ACME", MovementType.INCOME)), List.of(), List.of(income), List.of()))
                .containsExactly(true);
    }

    @Test
    void ownTransfersAreFlaggedOnlyOnTheirSide() {
        ParsedTransaction debit = parsed("TRANSFERENCIA A NU", MovementType.EXPENSE);
        ParsedTransaction credit = parsed("TRANSFERENCIA RECIBIDA", MovementType.INCOME);

        assertThat(detector.detectDuplicates(List.of(debit, credit), List.of(), List.of(),
                List.of(transfer(AccountMovementType.TRANSFER_OUT)))).containsExactly(true, false);
        assertThat(detector.detectDuplicates(List.of(debit, credit), List.of(), List.of(),
                List.of(transfer(AccountMovementType.TRANSFER_IN)))).containsExactly(false, true);
    }

    private static final BigDecimal AMOUNT = BigDecimal.valueOf(300000);
    private static final LocalDate DATE = LocalDate.of(2026, 6, 5);

    private static ParsedTransaction parsed(String description, MovementType type) {
        return new ParsedTransaction(DATE, description, AMOUNT, type, null, null);
    }

    private static AccountMovement transfer(AccountMovementType type) {
        AccountMovement movement = new AccountMovement();
        movement.setType(type);
        movement.setAmount(AMOUNT);
        movement.setDate(DATE);
        return movement;
    }

    private static Expense buildExpense(BigDecimal amount, LocalDate date, String description) {
        Expense expense = new Expense();
        expense.setAmount(amount);
        expense.setDate(date);
        expense.setDescription(description);
        return expense;
    }

    private static Income buildIncome(BigDecimal amount, LocalDate date, String description) {
        Income income = new Income();
        income.setAmount(amount);
        income.setDate(date);
        income.setDescription(description);
        return income;
    }
}
