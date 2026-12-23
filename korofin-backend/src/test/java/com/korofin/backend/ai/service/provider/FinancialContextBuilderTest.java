package com.korofin.backend.ai.service.provider;

import com.korofin.backend.account.entity.Account;
import com.korofin.backend.account.entity.AccountType;
import com.korofin.backend.account.repository.AccountMovementRepository;
import com.korofin.backend.account.repository.AccountRepository;
import com.korofin.backend.card.entity.CreditCard;
import com.korofin.backend.card.repository.CreditCardRepository;
import com.korofin.backend.debt.entity.Debt;
import com.korofin.backend.expense.entity.Category;
import com.korofin.backend.expense.entity.Expense;
import com.korofin.backend.expense.entity.PaymentMethodType;
import com.korofin.backend.income.entity.Income;
import com.korofin.backend.common.repository.MonthlyTotalProjection;
import com.korofin.backend.debt.repository.DebtRepository;
import com.korofin.backend.expense.repository.CategoryTotalProjection;
import com.korofin.backend.expense.repository.ExpenseRepository;
import com.korofin.backend.income.repository.IncomeRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class FinancialContextBuilderTest {

    /** "Ahora" fijo: julio 2026, UTC — mismo período que {@code AiChatServiceTest}. */
    private static final Clock FIXED_CLOCK = Clock.fixed(Instant.parse("2026-07-09T12:00:00Z"), ZoneOffset.UTC);

    @Mock
    private ExpenseRepository expenseRepository;

    @Mock
    private IncomeRepository incomeRepository;

    @Mock
    private DebtRepository debtRepository;

    @Mock
    private AccountRepository accountRepository;

    @Mock
    private AccountMovementRepository accountMovementRepository;

    @Mock
    private CreditCardRepository creditCardRepository;

    private FinancialContextBuilder contextBuilder;

    @org.junit.jupiter.api.BeforeEach
    void setUp() {
        contextBuilder = new FinancialContextBuilder(
                expenseRepository, incomeRepository, debtRepository,
                accountRepository, accountMovementRepository, creditCardRepository, FIXED_CLOCK);
    }

    @AfterEach
    void clearContext() {
        SecurityContextHolder.clearContext();
    }

    @Test
    void buildSystemPromptShouldIncludeSummaryTopCategoriesTransactionsAndActiveDebtsOnly() {
        setAuthenticatedUser(1L);
        when(incomeRepository.sumAmountByUserGroupedByMonth(any(), any(), any()))
                .thenReturn(List.of(monthlyTotal(2026, 7, BigDecimal.valueOf(5_000_000))));
        when(expenseRepository.sumAmountByUserGroupedByMonth(any(), any(), any()))
                .thenReturn(List.of(monthlyTotal(2026, 7, BigDecimal.valueOf(3_000_000))));
        when(debtRepository.sumRemainingAmountByUser(1L)).thenReturn(BigDecimal.valueOf(1_000_000));
        when(expenseRepository.findTopCategoriesByUserAndPeriod(any(), any(), any()))
                .thenReturn(List.of(categoryTotal(10L, "Comida", BigDecimal.valueOf(800_000))));

        Debt activeDebt = new Debt();
        activeDebt.setName("Tarjeta de crédito");
        activeDebt.setRemainingAmount(BigDecimal.valueOf(500_000));
        activeDebt.setDueDate(LocalDate.of(2026, 7, 15));
        Debt paidOffDebt = new Debt();
        paidOffDebt.setName("Préstamo pagado");
        paidOffDebt.setRemainingAmount(BigDecimal.ZERO);
        when(debtRepository.findAllByUser_Id(1L)).thenReturn(List.of(activeDebt, paidOffDebt));

        Expense expense = new Expense();
        expense.setDate(LocalDate.of(2026, 7, 1));
        expense.setAmount(BigDecimal.valueOf(50_000));
        expense.setDescription("Almuerzo");
        Category comida = new Category();
        comida.setName("Comida");
        expense.setCategory(comida);
        expense.setPaymentMethod(PaymentMethodType.CASH);
        when(expenseRepository.findAll(any(Specification.class), any(Pageable.class))).thenReturn(expensePage(List.of(expense)));
        when(incomeRepository.findAll(any(Specification.class), any(Pageable.class))).thenReturn(incomePage(List.of()));

        String prompt = contextBuilder.buildSystemPrompt();

        Assertions.assertTrue(prompt.contains("Responde siempre en español"));
        Assertions.assertTrue(prompt.contains(
                "Solo puedo ayudarte con preguntas sobre tu situación financiera registrada en KoroFin"));
        Assertions.assertTrue(prompt.contains("5.000.000"), prompt);
        Assertions.assertTrue(prompt.contains("3.000.000"), prompt);
        Assertions.assertTrue(prompt.contains("Comida"));
        Assertions.assertTrue(prompt.contains("Almuerzo"));
        Assertions.assertTrue(prompt.contains("Tarjeta de crédito"));
        Assertions.assertTrue(prompt.contains("500.000"));
        Assertions.assertFalse(prompt.contains("Préstamo pagado"), "las deudas ya saldadas deben excluirse");
        Assertions.assertTrue(prompt.contains("2026-07-15"));
    }

    @Test
    void buildSystemPromptShouldHandleEmptyDataGracefully() {
        setAuthenticatedUser(2L);
        when(incomeRepository.sumAmountByUserGroupedByMonth(any(), any(), any())).thenReturn(List.of());
        when(expenseRepository.sumAmountByUserGroupedByMonth(any(), any(), any())).thenReturn(List.of());
        when(debtRepository.sumRemainingAmountByUser(2L)).thenReturn(BigDecimal.ZERO);
        when(expenseRepository.findTopCategoriesByUserAndPeriod(any(), any(), any())).thenReturn(List.of());
        when(debtRepository.findAllByUser_Id(2L)).thenReturn(List.of());
        when(expenseRepository.findAll(any(Specification.class), any(Pageable.class))).thenReturn(expensePage(List.of()));
        when(incomeRepository.findAll(any(Specification.class), any(Pageable.class))).thenReturn(incomePage(List.of()));

        String prompt = contextBuilder.buildSystemPrompt();

        Assertions.assertTrue(prompt.contains("no tiene deudas activas"));
        Assertions.assertTrue(prompt.contains("no tiene cuentas registradas"));
        Assertions.assertTrue(prompt.contains("no tiene tarjetas de crédito registradas"));
        Assertions.assertTrue(prompt.contains("No hay movimientos recientes"));
        Assertions.assertTrue(prompt.contains("No hay datos de categorías"));
    }

    @Test
    void buildSystemPromptShouldDescribeAccountsSavingsAndCardsWithoutTheirNumbers() {
        setAuthenticatedUser(4L);
        when(debtRepository.sumRemainingAmountByUser(4L)).thenReturn(BigDecimal.ZERO);
        when(expenseRepository.findAll(any(Specification.class), any(Pageable.class))).thenReturn(expensePage(List.of()));
        when(incomeRepository.findAll(any(Specification.class), any(Pageable.class))).thenReturn(incomePage(List.of()));
        Account bank = new Account();
        bank.setName("Nómina");
        bank.setType(AccountType.BANK);
        bank.setLastFour("4821");
        bank.setCurrentBalance(BigDecimal.valueOf(2_350_000));
        Account savings = new Account();
        savings.setName("Viaje");
        savings.setType(AccountType.SAVINGS);
        savings.setCurrentBalance(BigDecimal.valueOf(1_200_000));
        savings.setTargetAmount(BigDecimal.valueOf(3_000_000));
        savings.setTargetDate(LocalDate.of(2026, 12, 20));
        when(accountRepository.findAllByUser_IdAndArchivedFalseOrderByName(4L)).thenReturn(List.of(bank, savings));
        when(accountMovementRepository.sumNetSavingsByUserAndPeriod(
                4L, LocalDate.of(2026, 7, 1), LocalDate.of(2026, 7, 31))).thenReturn(BigDecimal.valueOf(250_000));
        CreditCard card = new CreditCard();
        card.setName("Visa Oro");
        card.setCurrentBalance(BigDecimal.valueOf(400_000));
        card.setCreditLimit(BigDecimal.valueOf(5_000_000));
        card.setPaymentDueDay(5);
        when(creditCardRepository.findAllByUser_IdOrderByName(4L)).thenReturn(List.of(card));

        String prompt = contextBuilder.buildSystemPrompt();

        Assertions.assertTrue(prompt.contains("- Nómina (cuenta bancaria): saldo $2.350.000\n"), prompt);
        Assertions.assertTrue(prompt.contains(
                "- Viaje (ahorro): saldo $1.200.000, meta $3.000.000 para el 2026-12-20\n"), prompt);
        Assertions.assertTrue(prompt.contains("Aporte neto a ahorros este periodo: $250.000"), prompt);
        Assertions.assertTrue(prompt.contains(
                "- Visa Oro: saldo por pagar $400.000 de un cupo de $5.000.000, se paga el día 5 de cada mes"), prompt);
        Assertions.assertFalse(prompt.contains("4821"), "los dígitos de la cuenta no deben salir hacia la IA");
    }

    @Test
    void buildSystemPromptShouldMergeRecentExpensesAndIncomesSortedByDateDescending() {
        setAuthenticatedUser(3L);
        when(incomeRepository.sumAmountByUserGroupedByMonth(any(), any(), any())).thenReturn(List.of());
        when(expenseRepository.sumAmountByUserGroupedByMonth(any(), any(), any())).thenReturn(List.of());
        when(debtRepository.sumRemainingAmountByUser(3L)).thenReturn(BigDecimal.ZERO);
        when(expenseRepository.findTopCategoriesByUserAndPeriod(any(), any(), any())).thenReturn(List.of());
        when(debtRepository.findAllByUser_Id(3L)).thenReturn(List.of());

        Expense olderExpense = new Expense();
        olderExpense.setDate(LocalDate.of(2026, 7, 1));
        olderExpense.setAmount(BigDecimal.valueOf(10_000));
        olderExpense.setPaymentMethod(PaymentMethodType.CASH);
        Income newerIncome = new Income();
        newerIncome.setDate(LocalDate.of(2026, 7, 5));
        newerIncome.setAmount(BigDecimal.valueOf(2_000_000));
        newerIncome.setDescription("Salario");
        when(expenseRepository.findAll(any(Specification.class), any(Pageable.class))).thenReturn(expensePage(List.of(olderExpense)));
        when(incomeRepository.findAll(any(Specification.class), any(Pageable.class))).thenReturn(incomePage(List.of(newerIncome)));

        String prompt = contextBuilder.buildSystemPrompt();

        int incomeIndex = prompt.indexOf("Salario");
        int expenseIndex = prompt.indexOf("2026-07-01");
        Assertions.assertTrue(incomeIndex >= 0 && expenseIndex >= 0);
        Assertions.assertTrue(incomeIndex < expenseIndex, "el ingreso más reciente debe listarse antes que el gasto más viejo");
        Assertions.assertTrue(prompt.contains("Ingreso"));
    }

    private void setAuthenticatedUser(Long userId) {
        SecurityContextHolder.getContext().setAuthentication(
                new UsernamePasswordAuthenticationToken(userId, null)
        );
    }

    private static MonthlyTotalProjection monthlyTotal(int year, int month, BigDecimal total) {
        return new MonthlyTotalProjection() {
            @Override
            public Integer getPeriodYear() {
                return year;
            }

            @Override
            public Integer getPeriodMonth() {
                return month;
            }

            @Override
            public BigDecimal getTotal() {
                return total;
            }
        };
    }

    private static Page<Expense> expensePage(List<Expense> content) {
        return new PageImpl<>(content);
    }

    private static Page<Income> incomePage(List<Income> content) {
        return new PageImpl<>(content);
    }

    private static CategoryTotalProjection categoryTotal(Long categoryId, String categoryName, BigDecimal total) {
        return new CategoryTotalProjection() {
            @Override
            public Long getCategoryId() {
                return categoryId;
            }

            @Override
            public String getCategoryName() {
                return categoryName;
            }

            @Override
            public BigDecimal getTotal() {
                return total;
            }
        };
    }
}
