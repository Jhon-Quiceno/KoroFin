package com.korofin.backend.account.repository;

import com.korofin.backend.PostgresContainerSupport;
import com.korofin.backend.account.entity.Account;
import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.account.entity.AccountMovementType;
import com.korofin.backend.account.entity.AccountType;
import com.korofin.backend.expense.entity.Expense;
import com.korofin.backend.expense.entity.PaymentMethodType;
import com.korofin.backend.expense.repository.ExpenseRepository;
import com.korofin.backend.income.entity.Income;
import com.korofin.backend.income.repository.IncomeRepository;
import com.korofin.backend.user.entity.User;
import com.korofin.backend.user.repository.UserRepository;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.data.jpa.test.autoconfigure.DataJpaTest;
import org.springframework.boot.jdbc.test.autoconfigure.AutoConfigureTestDatabase;
import org.springframework.boot.jpa.test.autoconfigure.TestEntityManager;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.PageRequest;
import org.springframework.test.context.ActiveProfiles;

import java.math.BigDecimal;
import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * Tests de {@link AccountRepository} y {@link AccountMovementRepository} contra Postgres real: los
 * {@code UPDATE} atómicos del saldo, los CHECK de {@code V10__create_accounts.sql} y las FKs
 * {@code account_movement_id} agregadas a {@code expenses} e {@code incomes}.
 */
@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
@ActiveProfiles("test")
class AccountRepositoryTest implements PostgresContainerSupport {

    @Autowired
    private AccountRepository accountRepository;

    @Autowired
    private AccountMovementRepository accountMovementRepository;

    @Autowired
    private ExpenseRepository expenseRepository;

    @Autowired
    private IncomeRepository incomeRepository;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private TestEntityManager entityManager;

    @Test
    void findByIdAndUserIsScopedToTheOwner() {
        User owner = userRepository.saveAndFlush(newUser("acc-owner@korofin.dev"));
        User other = userRepository.saveAndFlush(newUser("acc-other@korofin.dev"));
        Account account = accountRepository.saveAndFlush(newAccount(owner, "Banco", AccountType.BANK, "100"));

        assertThat(accountRepository.findByIdAndUser_Id(account.getId(), owner.getId())).isPresent();
        assertThat(accountRepository.findByIdAndUser_Id(account.getId(), other.getId())).isEmpty();
    }

    @Test
    void listingExcludesArchivedAccountsOnlyWhenAsked() {
        User owner = userRepository.saveAndFlush(newUser("acc-list@korofin.dev"));
        User other = userRepository.saveAndFlush(newUser("acc-list-other@korofin.dev"));
        accountRepository.saveAndFlush(newAccount(owner, "Activa", AccountType.BANK, "10"));
        Account archived = newAccount(owner, "Archivada", AccountType.CASH, "0");
        archived.setArchived(true);
        accountRepository.saveAndFlush(archived);
        accountRepository.saveAndFlush(newAccount(other, "Ajena", AccountType.BANK, "10"));

        var active = accountRepository.findAllByUser_IdAndArchivedFalse(owner.getId(), PageRequest.of(0, 20));
        var all = accountRepository.findAllByUser_Id(owner.getId(), PageRequest.of(0, 20));

        assertThat(active.getContent()).extracting(Account::getName).containsExactly("Activa");
        assertThat(all.getContent()).extracting(Account::getName).containsExactlyInAnyOrder("Activa", "Archivada");
    }

    @Test
    void decrementBalanceSubtractsOnlyWhenTheBalanceIsEnough() {
        User owner = userRepository.saveAndFlush(newUser("acc-dec@korofin.dev"));
        Account account = accountRepository.saveAndFlush(newAccount(owner, "Banco", AccountType.BANK, "100.00"));

        int applied = accountRepository.decrementBalance(account.getId(), new BigDecimal("100.00"));
        int rejected = accountRepository.decrementBalance(account.getId(), new BigDecimal("0.01"));

        assertThat(applied).isEqualTo(1);
        assertThat(rejected).isZero();
        assertThat(balanceOf(account)).isEqualByComparingTo("0");
    }

    @Test
    void decrementBalanceRejectsAnAmountOverTheBalanceAndLeavesItUntouched() {
        User owner = userRepository.saveAndFlush(newUser("acc-dec2@korofin.dev"));
        Account account = accountRepository.saveAndFlush(newAccount(owner, "Banco", AccountType.BANK, "100.00"));

        int rejected = accountRepository.decrementBalance(account.getId(), new BigDecimal("100.01"));

        assertThat(rejected).isZero();
        assertThat(balanceOf(account)).isEqualByComparingTo("100.00");
    }

    @Test
    void incrementBalanceAddsToTheBalance() {
        User owner = userRepository.saveAndFlush(newUser("acc-inc@korofin.dev"));
        Account account = accountRepository.saveAndFlush(newAccount(owner, "Banco", AccountType.BANK, "100.00"));

        int applied = accountRepository.incrementBalance(account.getId(), new BigDecimal("50.25"));

        assertThat(applied).isEqualTo(1);
        assertThat(balanceOf(account)).isEqualByComparingTo("150.25");
    }

    @Test
    void anArchivedAccountRejectsBothBalanceUpdates() {
        User owner = userRepository.saveAndFlush(newUser("acc-arch@korofin.dev"));
        Account account = newAccount(owner, "Vieja", AccountType.BANK, "100.00");
        account.setArchived(true);
        account = accountRepository.saveAndFlush(account);

        assertThat(accountRepository.incrementBalance(account.getId(), BigDecimal.TEN)).isZero();
        assertThat(accountRepository.decrementBalance(account.getId(), BigDecimal.TEN)).isZero();
        assertThat(balanceOf(account)).isEqualByComparingTo("100.00");
    }

    @Test
    void archiveIfEmptyOnlyArchivesAZeroBalanceAccount() {
        User owner = userRepository.saveAndFlush(newUser("acc-empty@korofin.dev"));
        Account empty = accountRepository.saveAndFlush(newAccount(owner, "Vacía", AccountType.CASH, "0"));
        Account funded = accountRepository.saveAndFlush(newAccount(owner, "Con saldo", AccountType.CASH, "1"));

        assertThat(accountRepository.archiveIfEmpty(empty.getId())).isEqualTo(1);
        assertThat(accountRepository.archiveIfEmpty(funded.getId())).isZero();

        entityManager.clear();
        assertThat(accountRepository.findById(empty.getId()).orElseThrow().isArchived()).isTrue();
        assertThat(accountRepository.findById(funded.getId()).orElseThrow().isArchived()).isFalse();
    }

    @Test
    void editingTheNameDoesNotOverwriteTheBalanceMovedByAnAtomicUpdate() {
        // @DynamicUpdate: la edicion de campos descriptivos no debe pisar con un saldo obsoleto el
        // que movio un UPDATE atomico concurrente.
        User owner = userRepository.saveAndFlush(newUser("acc-dyn@korofin.dev"));
        Account stale = accountRepository.saveAndFlush(newAccount(owner, "Original", AccountType.BANK, "100.00"));

        // Un movimiento concurrente cambia el saldo (el clear deja "stale" desvinculada con 100).
        accountRepository.incrementBalance(stale.getId(), new BigDecimal("900.00"));
        Account managed = accountRepository.findById(stale.getId()).orElseThrow();
        managed.setName("Renombrada");
        accountRepository.saveAndFlush(managed);

        entityManager.clear();
        Account reloaded = accountRepository.findById(stale.getId()).orElseThrow();
        assertThat(reloaded.getName()).isEqualTo("Renombrada");
        assertThat(reloaded.getCurrentBalance()).isEqualByComparingTo("1000.00");
    }

    @Test
    void movementsAreListedNewestFirstAndScopedToTheirAccount() {
        User owner = userRepository.saveAndFlush(newUser("acc-mov@korofin.dev"));
        Account account = accountRepository.saveAndFlush(newAccount(owner, "Banco", AccountType.BANK, "0"));
        Account other = accountRepository.saveAndFlush(newAccount(owner, "Otra", AccountType.BANK, "0"));
        accountMovementRepository.saveAndFlush(newMovement(account, AccountMovementType.DEPOSIT, "100", LocalDate.of(2026, 1, 10)));
        accountMovementRepository.saveAndFlush(newMovement(account, AccountMovementType.WITHDRAWAL, "30", LocalDate.of(2026, 3, 5)));
        accountMovementRepository.saveAndFlush(newMovement(account, AccountMovementType.DEPOSIT, "7", LocalDate.of(2026, 3, 5)));
        accountMovementRepository.saveAndFlush(newMovement(other, AccountMovementType.DEPOSIT, "999", LocalDate.of(2026, 4, 1)));

        var page = accountMovementRepository.findAllByAccount_IdOrderByDateDescIdDesc(
                account.getId(), PageRequest.of(0, 20));

        // Misma fecha: el id mayor (el mas reciente) va primero.
        assertThat(page.getContent()).extracting(AccountMovement::getAmount).satisfiesExactly(
                first -> assertThat(first).isEqualByComparingTo("7"),
                second -> assertThat(second).isEqualByComparingTo("30"),
                third -> assertThat(third).isEqualByComparingTo("100"));
    }

    @Test
    void theDatabaseRejectsANegativeBalance() {
        User owner = userRepository.saveAndFlush(newUser("acc-neg@korofin.dev"));

        assertThatThrownBy(() -> accountRepository.saveAndFlush(newAccount(owner, "Mala", AccountType.BANK, "-1")))
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void theDatabaseRejectsATargetOnANonSavingsAccount() {
        User owner = userRepository.saveAndFlush(newUser("acc-target@korofin.dev"));
        Account account = newAccount(owner, "Banco", AccountType.BANK, "0");
        account.setTargetAmount(new BigDecimal("1000"));

        assertThatThrownBy(() -> accountRepository.saveAndFlush(account))
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void theDatabaseAcceptsATargetOnASavingsAccount() {
        User owner = userRepository.saveAndFlush(newUser("acc-target-ok@korofin.dev"));
        Account account = newAccount(owner, "Viaje", AccountType.SAVINGS, "0");
        account.setTargetAmount(new BigDecimal("1000"));
        account.setTargetDate(LocalDate.of(2027, 1, 1));

        Account saved = accountRepository.saveAndFlush(account);

        assertThat(saved.getId()).isNotNull();
    }

    @Test
    void theDatabaseRejectsAMalformedLastFour() {
        User owner = userRepository.saveAndFlush(newUser("acc-last4@korofin.dev"));
        Account account = newAccount(owner, "Debito", AccountType.DEBIT_CARD, "0");
        account.setLastFour("12a4");

        assertThatThrownBy(() -> accountRepository.saveAndFlush(account))
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void theDatabaseRejectsAMovementWithANonPositiveAmount() {
        User owner = userRepository.saveAndFlush(newUser("acc-amt@korofin.dev"));
        Account account = accountRepository.saveAndFlush(newAccount(owner, "Banco", AccountType.BANK, "0"));

        assertThatThrownBy(() -> accountMovementRepository.saveAndFlush(
                newMovement(account, AccountMovementType.DEPOSIT, "0", LocalDate.of(2026, 1, 1))))
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    /** La FK {@code expenses.account_movement_id} es {@code ON DELETE SET NULL}: el gasto sobrevive. */
    @Test
    void expenseKeepsItsRowWhenTheLinkedMovementIsDeleted() {
        User owner = userRepository.saveAndFlush(newUser("acc-fk-exp@korofin.dev"));
        Account account = accountRepository.saveAndFlush(newAccount(owner, "Banco", AccountType.BANK, "100"));
        AccountMovement movement = accountMovementRepository.saveAndFlush(
                newMovement(account, AccountMovementType.WITHDRAWAL, "40", LocalDate.of(2026, 1, 10)));

        Expense expense = new Expense();
        expense.setUser(owner);
        expense.setAmount(new BigDecimal("40"));
        expense.setDate(LocalDate.of(2026, 1, 10));
        expense.setPaymentMethod(PaymentMethodType.DEBIT_CARD);
        expense.setAccountMovement(movement);
        Expense saved = expenseRepository.saveAndFlush(expense);
        entityManager.clear();

        accountMovementRepository.delete(accountMovementRepository.findById(movement.getId()).orElseThrow());
        accountMovementRepository.flush();
        entityManager.clear();

        Expense reloaded = expenseRepository.findById(saved.getId()).orElseThrow();
        assertThat(reloaded.getAccountMovement()).isNull();
        assertThat(reloaded.getAmount()).isEqualByComparingTo("40");
    }

    /** Igual para {@code incomes.account_movement_id}. */
    @Test
    void incomeKeepsItsRowWhenTheLinkedMovementIsDeleted() {
        User owner = userRepository.saveAndFlush(newUser("acc-fk-inc@korofin.dev"));
        Account account = accountRepository.saveAndFlush(newAccount(owner, "Banco", AccountType.BANK, "100"));
        AccountMovement movement = accountMovementRepository.saveAndFlush(
                newMovement(account, AccountMovementType.DEPOSIT, "500", LocalDate.of(2026, 1, 10)));

        Income income = new Income();
        income.setUser(owner);
        income.setAmount(new BigDecimal("500"));
        income.setDate(LocalDate.of(2026, 1, 10));
        income.setAccountMovement(movement);
        Income saved = incomeRepository.saveAndFlush(income);
        entityManager.clear();

        accountMovementRepository.delete(accountMovementRepository.findById(movement.getId()).orElseThrow());
        accountMovementRepository.flush();
        entityManager.clear();

        Income reloaded = incomeRepository.findById(saved.getId()).orElseThrow();
        assertThat(reloaded.getAccountMovement()).isNull();
        assertThat(reloaded.getAmount()).isEqualByComparingTo("500");
    }

    private BigDecimal balanceOf(Account account) {
        entityManager.clear();
        return accountRepository.findById(account.getId()).orElseThrow().getCurrentBalance();
    }

    private Account newAccount(User owner, String name, AccountType type, String balance) {
        Account account = new Account();
        account.setUser(owner);
        account.setName(name);
        account.setType(type);
        account.setCurrentBalance(new BigDecimal(balance));
        return account;
    }

    private AccountMovement newMovement(Account account, AccountMovementType type, String amount, LocalDate date) {
        AccountMovement movement = new AccountMovement();
        movement.setAccount(account);
        movement.setType(type);
        movement.setAmount(new BigDecimal(amount));
        movement.setDate(date);
        return movement;
    }

    private User newUser(String email) {
        User user = new User();
        user.setName("Test");
        user.setEmail(email);
        user.setPasswordHash("hash");
        user.setActive(true);
        return user;
    }
}
