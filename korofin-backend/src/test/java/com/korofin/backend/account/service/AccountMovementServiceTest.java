package com.korofin.backend.account.service;

import com.korofin.backend.account.dto.AccountAdjustmentRequest;
import com.korofin.backend.account.dto.AccountMovementResponse;
import com.korofin.backend.account.dto.TransferRequest;
import com.korofin.backend.account.dto.TransferResponse;
import com.korofin.backend.account.entity.Account;
import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.account.entity.AccountMovementType;
import com.korofin.backend.account.entity.AccountType;
import com.korofin.backend.account.exception.AccountNotFoundException;
import com.korofin.backend.account.exception.ArchivedAccountException;
import com.korofin.backend.account.exception.InsufficientAccountFundsException;
import com.korofin.backend.account.mapper.AccountMovementMapper;
import com.korofin.backend.account.repository.AccountMovementRepository;
import com.korofin.backend.account.repository.AccountRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mapstruct.factory.Mappers;
import org.mockito.ArgumentCaptor;
import org.mockito.InOrder;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoMoreInteractions;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class AccountMovementServiceTest {

    private static final LocalDate TODAY = LocalDate.of(2026, 6, 10);
    private static final Clock FIXED_CLOCK =
            Clock.fixed(Instant.parse("2026-06-10T12:00:00Z"), ZoneOffset.UTC);

    @Mock
    private AccountMovementRepository accountMovementRepository;

    @Mock
    private AccountRepository accountRepository;

    private final AccountMovementMapper accountMovementMapper = Mappers.getMapper(AccountMovementMapper.class);

    private AccountMovementService service;

    @BeforeEach
    void setUp() {
        service = new AccountMovementService(
                accountMovementRepository, accountRepository, accountMovementMapper, FIXED_CLOCK);
    }

    @AfterEach
    void clearContext() {
        SecurityContextHolder.clearContext();
    }

    // --- registerWithdrawal / registerDeposit (enlace con gastos e ingresos) -----------------

    @Test
    void registerWithdrawalDecrementsTheBalanceAtomicallyAndSavesALinkedWithdrawal() {
        Account account = account(10L, "100000", false);
        when(accountRepository.findByIdAndUser_Id(10L, 1L)).thenReturn(Optional.of(account));
        when(accountRepository.decrementBalance(10L, new BigDecimal("30000"))).thenReturn(1);
        stubSave();

        AccountMovement movement = service.registerWithdrawal(
                1L, 10L, new BigDecimal("30000"), LocalDate.of(2026, 6, 1), "Mercado");

        assertThat(movement.getType()).isEqualTo(AccountMovementType.WITHDRAWAL);
        assertThat(movement.getAmount()).isEqualByComparingTo("30000");
        assertThat(movement.getDate()).isEqualTo(LocalDate.of(2026, 6, 1));
        assertThat(movement.getDescription()).isEqualTo("Mercado");
        assertThat(movement.getAccount().getId()).isEqualTo(10L);
        assertThat(movement.getTransferId()).isNull();
        verify(accountRepository, never()).incrementBalance(anyLong(), any());
    }

    @Test
    void registerWithdrawalRejectsWhenTheBalanceIsNotEnoughWithoutTouchingAnything() {
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "1000", false)));

        assertThatThrownBy(() -> service.registerWithdrawal(
                1L, 10L, new BigDecimal("1000.01"), TODAY, "x"))
                .isInstanceOf(InsufficientAccountFundsException.class);

        verify(accountRepository, never()).decrementBalance(anyLong(), any());
        verify(accountMovementRepository, never()).save(any());
    }

    @Test
    void registerWithdrawalRejectsWhenAConcurrentWithdrawalConsumedTheBalance() {
        // La lectura dice que alcanza, pero el UPDATE atomico condicional no aplica (carrera).
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "1000", false)));
        when(accountRepository.decrementBalance(10L, new BigDecimal("800"))).thenReturn(0);

        assertThatThrownBy(() -> service.registerWithdrawal(1L, 10L, new BigDecimal("800"), TODAY, "x"))
                .isInstanceOf(InsufficientAccountFundsException.class)
                .hasMessage("La cuenta no tiene saldo suficiente para este movimiento");

        verify(accountMovementRepository, never()).save(any());
    }

    @Test
    void registerWithdrawalOnAnotherUsersAccountIsNotFound() {
        when(accountRepository.findByIdAndUser_Id(99L, 1L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.registerWithdrawal(1L, 99L, BigDecimal.TEN, TODAY, "x"))
                .isInstanceOf(AccountNotFoundException.class)
                .hasMessage("Cuenta no encontrada");

        verify(accountRepository, never()).decrementBalance(anyLong(), any());
        verify(accountMovementRepository, never()).save(any());
    }

    @Test
    void registerWithdrawalOnAnArchivedAccountIsRejected() {
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "0", true)));

        assertThatThrownBy(() -> service.registerWithdrawal(1L, 10L, BigDecimal.TEN, TODAY, "x"))
                .isInstanceOf(ArchivedAccountException.class)
                .hasMessage("La cuenta está archivada y no admite movimientos");

        verify(accountRepository, never()).decrementBalance(anyLong(), any());
        verify(accountMovementRepository, never()).save(any());
    }

    @Test
    void registerDepositIncrementsTheBalanceAtomicallyAndSavesALinkedDeposit() {
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "0", false)));
        when(accountRepository.incrementBalance(10L, new BigDecimal("2500000"))).thenReturn(1);
        stubSave();

        AccountMovement movement = service.registerDeposit(
                1L, 10L, new BigDecimal("2500000"), LocalDate.of(2026, 6, 5), "Salario");

        assertThat(movement.getType()).isEqualTo(AccountMovementType.DEPOSIT);
        assertThat(movement.getAmount()).isEqualByComparingTo("2500000");
        assertThat(movement.getDate()).isEqualTo(LocalDate.of(2026, 6, 5));
        assertThat(movement.getDescription()).isEqualTo("Salario");
        assertThat(movement.getAccount().getId()).isEqualTo(10L);
        verify(accountRepository, never()).decrementBalance(anyLong(), any());
    }

    @Test
    void registerDepositOnAnArchivedAccountIsRejected() {
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "0", true)));

        assertThatThrownBy(() -> service.registerDeposit(1L, 10L, BigDecimal.TEN, TODAY, "x"))
                .isInstanceOf(ArchivedAccountException.class);

        verify(accountRepository, never()).incrementBalance(anyLong(), any());
        verify(accountMovementRepository, never()).save(any());
    }

    @Test
    void registerDepositRejectsWhenTheAccountWasArchivedConcurrently() {
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "0", false)));
        when(accountRepository.incrementBalance(10L, BigDecimal.TEN)).thenReturn(0);

        assertThatThrownBy(() -> service.registerDeposit(1L, 10L, BigDecimal.TEN, TODAY, "x"))
                .isInstanceOf(ArchivedAccountException.class);

        verify(accountMovementRepository, never()).save(any());
    }

    @Test
    void registerDepositOnAnotherUsersAccountIsNotFound() {
        when(accountRepository.findByIdAndUser_Id(99L, 1L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.registerDeposit(1L, 99L, BigDecimal.TEN, TODAY, "x"))
                .isInstanceOf(AccountNotFoundException.class);

        verify(accountRepository, never()).incrementBalance(anyLong(), any());
    }

    // --- saldo inicial ----------------------------------------------------------------------

    @Test
    void recordOpeningBalanceCreatesAnAdjustmentInDatedToday() {
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "0", false)));
        when(accountRepository.incrementBalance(10L, new BigDecimal("500000"))).thenReturn(1);
        stubSave();

        service.recordOpeningBalance(1L, 10L, new BigDecimal("500000"));

        ArgumentCaptor<AccountMovement> captor = ArgumentCaptor.forClass(AccountMovement.class);
        verify(accountMovementRepository).save(captor.capture());
        assertThat(captor.getValue().getType()).isEqualTo(AccountMovementType.ADJUSTMENT_IN);
        assertThat(captor.getValue().getAmount()).isEqualByComparingTo("500000");
        assertThat(captor.getValue().getDate()).isEqualTo(TODAY);
        assertThat(captor.getValue().getDescription()).isEqualTo("Saldo inicial");
    }

    // --- ajustes manuales -------------------------------------------------------------------

    @Test
    void adjustmentInIncrementsTheBalanceAndReturnsTheBalanceAfter() {
        authenticate(1L);
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "100", false)));
        when(accountRepository.incrementBalance(10L, new BigDecimal("50"))).thenReturn(1);
        when(accountRepository.findById(10L)).thenReturn(Optional.of(account(10L, "150", false)));
        stubSave();

        AccountMovementResponse response = service.createAdjustment(10L, new AccountAdjustmentRequest(
                AccountMovementType.ADJUSTMENT_IN, new BigDecimal("50"), null, "Corrección de saldo"));

        assertThat(response.type()).isEqualTo(AccountMovementType.ADJUSTMENT_IN);
        assertThat(response.amount()).isEqualByComparingTo("50");
        assertThat(response.date()).isEqualTo(TODAY);
        assertThat(response.description()).isEqualTo("Corrección de saldo");
        assertThat(response.accountId()).isEqualTo(10L);
        assertThat(response.accountBalanceAfter()).isEqualByComparingTo("150");
        verify(accountRepository, never()).decrementBalance(anyLong(), any());
    }

    @Test
    void adjustmentOutDecrementsTheBalanceAndKeepsTheGivenDate() {
        authenticate(1L);
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "100", false)));
        when(accountRepository.decrementBalance(10L, new BigDecimal("40"))).thenReturn(1);
        when(accountRepository.findById(10L)).thenReturn(Optional.of(account(10L, "60", false)));
        stubSave();

        AccountMovementResponse response = service.createAdjustment(10L, new AccountAdjustmentRequest(
                AccountMovementType.ADJUSTMENT_OUT, new BigDecimal("40"), LocalDate.of(2026, 6, 1), "Gasto no registrado"));

        assertThat(response.type()).isEqualTo(AccountMovementType.ADJUSTMENT_OUT);
        assertThat(response.date()).isEqualTo(LocalDate.of(2026, 6, 1));
        assertThat(response.accountBalanceAfter()).isEqualByComparingTo("60");
        verify(accountRepository, never()).incrementBalance(anyLong(), any());
    }

    @Test
    void adjustmentOutThatExceedsTheBalanceIsRejected() {
        authenticate(1L);
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "10", false)));

        assertThatThrownBy(() -> service.createAdjustment(10L, new AccountAdjustmentRequest(
                AccountMovementType.ADJUSTMENT_OUT, new BigDecimal("11"), null, "x")))
                .isInstanceOf(InsufficientAccountFundsException.class);

        verify(accountMovementRepository, never()).save(any());
    }

    @Test
    void adjustmentRejectsATypeThatIsNotAnAdjustment() {
        authenticate(1L);

        assertThatThrownBy(() -> service.createAdjustment(10L, new AccountAdjustmentRequest(
                AccountMovementType.DEPOSIT, BigDecimal.TEN, null, "x")))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("El ajuste debe ser de tipo ADJUSTMENT_IN o ADJUSTMENT_OUT");

        verify(accountRepository, never()).incrementBalance(anyLong(), any());
        verify(accountMovementRepository, never()).save(any());
    }

    // --- listado ----------------------------------------------------------------------------

    @Test
    void getMovementsReturnsTheNewestFirstPageOfAnOwnedAccount() {
        authenticate(1L);
        Pageable pageable = PageRequest.of(0, 20);
        Account account = account(10L, "100", false);
        AccountMovement movement = movement(5L, account, AccountMovementType.DEPOSIT, "100");
        when(accountRepository.findByIdAndUser_Id(10L, 1L)).thenReturn(Optional.of(account));
        when(accountMovementRepository.findAllByAccount_IdOrderByDateDescIdDesc(10L, pageable))
                .thenReturn(new PageImpl<>(List.of(movement), pageable, 1));

        var page = service.getMovements(10L, pageable);

        assertThat(page.getContent()).hasSize(1);
        assertThat(page.getContent().get(0).id()).isEqualTo(5L);
        assertThat(page.getContent().get(0).accountBalanceAfter()).isNull();
    }

    @Test
    void getMovementsOfAnotherUsersAccountIsNotFound() {
        authenticate(1L);
        when(accountRepository.findByIdAndUser_Id(99L, 1L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.getMovements(99L, PageRequest.of(0, 20)))
                .isInstanceOf(AccountNotFoundException.class);

        verify(accountMovementRepository, never()).findAllByAccount_IdOrderByDateDescIdDesc(anyLong(), any());
    }

    // --- traspasos --------------------------------------------------------------------------

    @Test
    void transferMovesTheMoneyWithTwoMovementsSharingTheSameTransferId() {
        authenticate(1L);
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "1000", false)));
        when(accountRepository.findByIdAndUser_Id(20L, 1L))
                .thenReturn(Optional.of(account(20L, "0", false)));
        when(accountRepository.decrementBalance(10L, new BigDecimal("400"))).thenReturn(1);
        when(accountRepository.incrementBalance(20L, new BigDecimal("400"))).thenReturn(1);
        when(accountRepository.findById(10L)).thenReturn(Optional.of(account(10L, "600", false)));
        when(accountRepository.findById(20L)).thenReturn(Optional.of(account(20L, "400", false)));
        stubSave();

        TransferResponse response = service.createTransfer(new TransferRequest(
                10L, 20L, new BigDecimal("400"), LocalDate.of(2026, 6, 2), "Ahorro del mes"));

        ArgumentCaptor<AccountMovement> captor = ArgumentCaptor.forClass(AccountMovement.class);
        verify(accountMovementRepository, org.mockito.Mockito.times(2)).save(captor.capture());
        AccountMovement out = captor.getAllValues().stream()
                .filter(m -> m.getType() == AccountMovementType.TRANSFER_OUT).findFirst().orElseThrow();
        AccountMovement in = captor.getAllValues().stream()
                .filter(m -> m.getType() == AccountMovementType.TRANSFER_IN).findFirst().orElseThrow();

        assertThat(out.getAccount().getId()).isEqualTo(10L);
        assertThat(in.getAccount().getId()).isEqualTo(20L);
        assertThat(out.getAmount()).isEqualByComparingTo("400");
        assertThat(in.getAmount()).isEqualByComparingTo("400");
        assertThat(out.getDate()).isEqualTo(LocalDate.of(2026, 6, 2));
        assertThat(in.getDescription()).isEqualTo("Ahorro del mes");
        assertThat(out.getTransferId()).isNotNull().isEqualTo(in.getTransferId());

        assertThat(response.transferId()).isEqualTo(out.getTransferId());
        assertThat(response.from().type()).isEqualTo(AccountMovementType.TRANSFER_OUT);
        assertThat(response.from().accountBalanceAfter()).isEqualByComparingTo("600");
        assertThat(response.to().type()).isEqualTo(AccountMovementType.TRANSFER_IN);
        assertThat(response.to().accountBalanceAfter()).isEqualByComparingTo("400");
    }

    @Test
    void transferLocksTheLowerAccountIdFirstWhenTheOriginIsTheLowerOne() {
        authenticate(1L);
        stubTransferAccounts(10L, "1000", 20L, "0");
        when(accountRepository.decrementBalance(10L, new BigDecimal("5"))).thenReturn(1);
        when(accountRepository.incrementBalance(20L, new BigDecimal("5"))).thenReturn(1);
        stubTransferReadback();
        stubSave();

        service.createTransfer(new TransferRequest(10L, 20L, new BigDecimal("5"), TODAY, null));

        InOrder order = inOrder(accountRepository);
        order.verify(accountRepository).decrementBalance(10L, new BigDecimal("5"));
        order.verify(accountRepository).incrementBalance(20L, new BigDecimal("5"));
    }

    @Test
    void transferLocksTheLowerAccountIdFirstWhenTheDestinationIsTheLowerOne() {
        // Dos traspasos opuestos (A->B y B->A) toman los bloqueos de fila en el mismo orden y no
        // pueden quedar en deadlock: siempre primero la cuenta de id menor.
        authenticate(1L);
        stubTransferAccounts(20L, "1000", 10L, "0");
        when(accountRepository.decrementBalance(20L, new BigDecimal("5"))).thenReturn(1);
        when(accountRepository.incrementBalance(10L, new BigDecimal("5"))).thenReturn(1);
        stubTransferReadback();
        stubSave();

        service.createTransfer(new TransferRequest(20L, 10L, new BigDecimal("5"), TODAY, null));

        InOrder order = inOrder(accountRepository);
        order.verify(accountRepository).incrementBalance(10L, new BigDecimal("5"));
        order.verify(accountRepository).decrementBalance(20L, new BigDecimal("5"));
    }

    @Test
    void transferDefaultsTheDateToToday() {
        authenticate(1L);
        stubTransferAccounts(10L, "1000", 20L, "0");
        when(accountRepository.decrementBalance(10L, BigDecimal.ONE)).thenReturn(1);
        when(accountRepository.incrementBalance(20L, BigDecimal.ONE)).thenReturn(1);
        stubTransferReadback();
        stubSave();

        TransferResponse response = service.createTransfer(new TransferRequest(10L, 20L, BigDecimal.ONE, null, null));

        assertThat(response.from().date()).isEqualTo(TODAY);
        assertThat(response.to().date()).isEqualTo(TODAY);
    }

    @Test
    void transferBetweenTheSameAccountIsRejectedBeforeTouchingAnything() {
        authenticate(1L);

        assertThatThrownBy(() -> service.createTransfer(
                new TransferRequest(10L, 10L, BigDecimal.TEN, null, null)))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("La cuenta de origen y la de destino deben ser distintas");

        verifyNoMoreInteractions(accountRepository, accountMovementRepository);
    }

    @Test
    void transferFromAnotherUsersAccountIsNotFoundAndChangesNothing() {
        authenticate(1L);
        when(accountRepository.findByIdAndUser_Id(99L, 1L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.createTransfer(
                new TransferRequest(99L, 20L, BigDecimal.TEN, null, null)))
                .isInstanceOf(AccountNotFoundException.class);

        verify(accountRepository, never()).decrementBalance(anyLong(), any());
        verify(accountRepository, never()).incrementBalance(anyLong(), any());
        verify(accountMovementRepository, never()).save(any());
    }

    @Test
    void transferToAnotherUsersAccountIsNotFoundAndChangesNothing() {
        authenticate(1L);
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, "1000", false)));
        when(accountRepository.findByIdAndUser_Id(99L, 1L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.createTransfer(
                new TransferRequest(10L, 99L, BigDecimal.TEN, null, null)))
                .isInstanceOf(AccountNotFoundException.class);

        verify(accountRepository, never()).decrementBalance(anyLong(), any());
        verify(accountRepository, never()).incrementBalance(anyLong(), any());
        verify(accountMovementRepository, never()).save(any());
    }

    @Test
    void transferInvolvingAnArchivedAccountIsRejected() {
        authenticate(1L);
        stubTransferAccounts(10L, "1000", 20L, "0");
        when(accountRepository.findByIdAndUser_Id(20L, 1L))
                .thenReturn(Optional.of(account(20L, "0", true)));

        assertThatThrownBy(() -> service.createTransfer(
                new TransferRequest(10L, 20L, BigDecimal.TEN, null, null)))
                .isInstanceOf(ArchivedAccountException.class);

        verify(accountRepository, never()).decrementBalance(anyLong(), any());
        verify(accountMovementRepository, never()).save(any());
    }

    @Test
    void transferWithoutEnoughBalanceIsRejectedAndSavesNoMovement() {
        authenticate(1L);
        stubTransferAccounts(10L, "5", 20L, "0");

        assertThatThrownBy(() -> service.createTransfer(
                new TransferRequest(10L, 20L, BigDecimal.TEN, null, null)))
                .isInstanceOf(InsufficientAccountFundsException.class);

        verify(accountRepository, never()).decrementBalance(anyLong(), any());
        verify(accountRepository, never()).incrementBalance(anyLong(), any());
        verify(accountMovementRepository, never()).save(any());
    }

    @Test
    void transferWhoseAtomicDebitLosesTheRaceIsRejectedBeforeSavingMovements() {
        authenticate(1L);
        stubTransferAccounts(10L, "1000", 20L, "0");
        when(accountRepository.decrementBalance(10L, new BigDecimal("900"))).thenReturn(0);

        assertThatThrownBy(() -> service.createTransfer(
                new TransferRequest(10L, 20L, new BigDecimal("900"), null, null)))
                .isInstanceOf(InsufficientAccountFundsException.class);

        verify(accountMovementRepository, never()).save(any());
    }

    // --- helpers ----------------------------------------------------------------------------

    private void stubTransferAccounts(long fromId, String fromBalance, long toId, String toBalance) {
        when(accountRepository.findByIdAndUser_Id(fromId, 1L))
                .thenReturn(Optional.of(account(fromId, fromBalance, false)));
        when(accountRepository.findByIdAndUser_Id(toId, 1L))
                .thenReturn(Optional.of(account(toId, toBalance, false)));
    }

    private void stubTransferReadback() {
        when(accountRepository.findById(anyLong())).thenAnswer(inv ->
                Optional.of(account(inv.getArgument(0), "0", false)));
    }

    private void stubSave() {
        when(accountMovementRepository.save(any(AccountMovement.class))).thenAnswer(inv -> {
            AccountMovement saved = inv.getArgument(0);
            saved.setId(saved.getId() != null ? saved.getId() : 500L);
            return saved;
        });
    }

    private Account account(long id, String balance, boolean archived) {
        Account account = new Account();
        account.setId(id);
        account.setName("Cuenta " + id);
        account.setType(AccountType.BANK);
        account.setCurrentBalance(new BigDecimal(balance));
        account.setArchived(archived);
        return account;
    }

    private AccountMovement movement(long id, Account account, AccountMovementType type, String amount) {
        AccountMovement movement = new AccountMovement();
        movement.setId(id);
        movement.setAccount(account);
        movement.setType(type);
        movement.setAmount(new BigDecimal(amount));
        movement.setDate(TODAY);
        return movement;
    }

    private void authenticate(Long userId) {
        SecurityContextHolder.getContext().setAuthentication(
                new UsernamePasswordAuthenticationToken(userId, null, List.of()));
    }
}
