package com.korofin.backend.account.service;

import com.korofin.backend.account.dto.AccountRequest;
import com.korofin.backend.account.dto.AccountResponse;
import com.korofin.backend.account.dto.AccountUpdateRequest;
import com.korofin.backend.account.entity.Account;
import com.korofin.backend.account.entity.AccountType;
import com.korofin.backend.account.exception.AccountNotEmptyException;
import com.korofin.backend.account.exception.AccountNotFoundException;
import com.korofin.backend.account.mapper.AccountMapper;
import com.korofin.backend.account.repository.AccountRepository;
import com.korofin.backend.user.entity.User;
import com.korofin.backend.user.repository.UserRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mapstruct.factory.Mappers;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class AccountServiceTest {

    @Mock
    private AccountRepository accountRepository;

    @Mock
    private UserRepository userRepository;

    @Mock
    private AccountMovementService accountMovementService;

    private final AccountMapper accountMapper = Mappers.getMapper(AccountMapper.class);

    private AccountService service;

    @BeforeEach
    void setUp() {
        service = new AccountService(accountRepository, userRepository, accountMapper, accountMovementService);
        SecurityContextHolder.getContext().setAuthentication(
                new UsernamePasswordAuthenticationToken(1L, null, List.of()));
    }

    @AfterEach
    void clearContext() {
        SecurityContextHolder.clearContext();
    }

    // --- listado y detalle ------------------------------------------------------------------

    @Test
    void getAccountsExcludesArchivedByDefault() {
        Pageable pageable = PageRequest.of(0, 20);
        when(accountRepository.findAllByUser_IdAndArchivedFalse(1L, pageable))
                .thenReturn(new PageImpl<>(List.of(account(10L, AccountType.BANK, "100", false)), pageable, 1));

        var page = service.getAccounts(false, pageable);

        assertThat(page.getContent()).extracting(AccountResponse::id).containsExactly(10L);
        verify(accountRepository, never()).findAllByUser_Id(anyLong(), any());
    }

    @Test
    void getAccountsIncludesArchivedWhenAsked() {
        Pageable pageable = PageRequest.of(0, 20);
        when(accountRepository.findAllByUser_Id(1L, pageable)).thenReturn(new PageImpl<>(List.of(
                account(10L, AccountType.BANK, "100", false),
                account(11L, AccountType.CASH, "0", true)), pageable, 2));

        var page = service.getAccounts(true, pageable);

        assertThat(page.getContent()).extracting(AccountResponse::archived).containsExactly(false, true);
        verify(accountRepository, never()).findAllByUser_IdAndArchivedFalse(anyLong(), any());
    }

    @Test
    void getAccountReturnsTheOwnedAccount() {
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, AccountType.SAVINGS, "250", false)));

        AccountResponse response = service.getAccount(10L);

        assertThat(response.id()).isEqualTo(10L);
        assertThat(response.type()).isEqualTo(AccountType.SAVINGS);
        assertThat(response.currentBalance()).isEqualByComparingTo("250");
    }

    @Test
    void getAccountOfAnotherUserIsNotFound() {
        when(accountRepository.findByIdAndUser_Id(99L, 1L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.getAccount(99L))
                .isInstanceOf(AccountNotFoundException.class)
                .hasMessage("Cuenta no encontrada");
    }

    // --- creación ---------------------------------------------------------------------------

    @Test
    void createAccountWithoutInitialBalanceStartsAtZeroAndCreatesNoMovement() {
        when(userRepository.getReferenceById(1L)).thenReturn(user(1L));
        when(accountRepository.save(any(Account.class))).thenAnswer(inv -> {
            Account saved = inv.getArgument(0);
            saved.setId(10L);
            return saved;
        });
        when(accountRepository.findById(10L)).thenAnswer(inv -> Optional.of(account(10L, AccountType.CASH, "0", false)));

        AccountResponse response = service.createAccount(new AccountRequest(
                "Billetera", AccountType.CASH, null, null, null, null, null));

        ArgumentCaptor<Account> captor = ArgumentCaptor.forClass(Account.class);
        verify(accountRepository).save(captor.capture());
        assertThat(captor.getValue().getUser().getId()).isEqualTo(1L);
        assertThat(captor.getValue().getName()).isEqualTo("Billetera");
        assertThat(captor.getValue().getCurrentBalance()).isEqualByComparingTo("0");
        assertThat(captor.getValue().isArchived()).isFalse();
        assertThat(response.currentBalance()).isEqualByComparingTo("0");
        verify(accountMovementService, never()).recordOpeningBalance(anyLong(), anyLong(), any());
    }

    @Test
    void createAccountWithZeroInitialBalanceCreatesNoMovement() {
        stubCreate(AccountType.BANK, "0");

        service.createAccount(new AccountRequest(
                "Banco", AccountType.BANK, "Bancolombia", "1234", BigDecimal.ZERO, null, null));

        verify(accountMovementService, never()).recordOpeningBalance(anyLong(), anyLong(), any());
    }

    @Test
    void createAccountWithInitialBalanceRecordsItAsAnOpeningAdjustmentAndReturnsTheNewBalance() {
        stubCreate(AccountType.BANK, "500000");

        AccountResponse response = service.createAccount(new AccountRequest(
                "Banco", AccountType.BANK, "Bancolombia", "1234", new BigDecimal("500000"), null, null));

        verify(accountMovementService).recordOpeningBalance(1L, 10L, new BigDecimal("500000"));
        assertThat(response.currentBalance()).isEqualByComparingTo("500000");
    }

    @Test
    void createSavingsAccountKeepsTheTarget() {
        stubCreate(AccountType.SAVINGS, "0");

        service.createAccount(new AccountRequest(
                "Viaje", AccountType.SAVINGS, null, null, null, new BigDecimal("3000000"), LocalDate.of(2027, 12, 1)));

        ArgumentCaptor<Account> captor = ArgumentCaptor.forClass(Account.class);
        verify(accountRepository).save(captor.capture());
        assertThat(captor.getValue().getTargetAmount()).isEqualByComparingTo("3000000");
        assertThat(captor.getValue().getTargetDate()).isEqualTo(LocalDate.of(2027, 12, 1));
    }

    @Test
    void createNonSavingsAccountWithATargetIsRejected() {
        assertThatThrownBy(() -> service.createAccount(new AccountRequest(
                "Banco", AccountType.BANK, null, null, null, new BigDecimal("1000"), null)))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("La meta de ahorro solo aplica a cuentas de tipo SAVINGS");

        verify(accountRepository, never()).save(any());
    }

    // --- edición ----------------------------------------------------------------------------

    @Test
    void updateChangesNameBankLastFourAndTargetButNeverTypeNorBalance() {
        Account existing = account(10L, AccountType.SAVINGS, "900", false);
        when(accountRepository.findByIdAndUser_Id(10L, 1L)).thenReturn(Optional.of(existing));
        when(accountRepository.findById(10L)).thenReturn(Optional.of(existing));

        service.updateAccount(10L, new AccountUpdateRequest(
                "Fondo de emergencia", "Nu", "9999", new BigDecimal("5000000"), LocalDate.of(2028, 1, 1), null));

        assertThat(existing.getName()).isEqualTo("Fondo de emergencia");
        assertThat(existing.getBank()).isEqualTo("Nu");
        assertThat(existing.getLastFour()).isEqualTo("9999");
        assertThat(existing.getTargetAmount()).isEqualByComparingTo("5000000");
        assertThat(existing.getTargetDate()).isEqualTo(LocalDate.of(2028, 1, 1));
        assertThat(existing.getType()).isEqualTo(AccountType.SAVINGS);
        assertThat(existing.getCurrentBalance()).isEqualByComparingTo("900");
        verify(accountRepository, never()).archiveIfEmpty(anyLong());
    }

    @Test
    void updateWithATargetOnANonSavingsAccountIsRejected() {
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, AccountType.BANK, "0", false)));

        assertThatThrownBy(() -> service.updateAccount(10L, new AccountUpdateRequest(
                "Banco", null, null, new BigDecimal("1000"), null, null)))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("La meta de ahorro solo aplica a cuentas de tipo SAVINGS");
    }

    @Test
    void updateOfAnotherUsersAccountIsNotFound() {
        when(accountRepository.findByIdAndUser_Id(99L, 1L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.updateAccount(99L, new AccountUpdateRequest(
                "x", null, null, null, null, null)))
                .isInstanceOf(AccountNotFoundException.class);
    }

    @Test
    void archivingAnEmptyAccountUsesTheAtomicArchive() {
        Account existing = account(10L, AccountType.CASH, "0", false);
        when(accountRepository.findByIdAndUser_Id(10L, 1L)).thenReturn(Optional.of(existing));
        when(accountRepository.archiveIfEmpty(10L)).thenReturn(1);
        when(accountRepository.findById(10L))
                .thenReturn(Optional.of(account(10L, AccountType.CASH, "0", true)));

        AccountResponse response = service.updateAccount(10L, new AccountUpdateRequest(
                "Efectivo", null, null, null, null, true));

        verify(accountRepository).archiveIfEmpty(10L);
        assertThat(response.archived()).isTrue();
    }

    @Test
    void archivingAnAccountWithBalanceIsRejected() {
        when(accountRepository.findByIdAndUser_Id(10L, 1L))
                .thenReturn(Optional.of(account(10L, AccountType.CASH, "5", false)));
        when(accountRepository.archiveIfEmpty(10L)).thenReturn(0);

        assertThatThrownBy(() -> service.updateAccount(10L, new AccountUpdateRequest(
                "Efectivo", null, null, null, null, true)))
                .isInstanceOf(AccountNotEmptyException.class)
                .hasMessage("Solo se puede archivar una cuenta con saldo cero");
    }

    @Test
    void unarchivingAnArchivedAccountClearsTheFlag() {
        Account existing = account(10L, AccountType.CASH, "0", true);
        when(accountRepository.findByIdAndUser_Id(10L, 1L)).thenReturn(Optional.of(existing));
        when(accountRepository.findById(10L)).thenReturn(Optional.of(existing));

        service.updateAccount(10L, new AccountUpdateRequest("Efectivo", null, null, null, null, false));

        assertThat(existing.isArchived()).isFalse();
        verify(accountRepository, never()).archiveIfEmpty(anyLong());
    }

    @Test
    void updateWithoutTheArchivedFlagKeepsTheCurrentState() {
        Account existing = account(10L, AccountType.CASH, "0", true);
        when(accountRepository.findByIdAndUser_Id(10L, 1L)).thenReturn(Optional.of(existing));
        when(accountRepository.findById(10L)).thenReturn(Optional.of(existing));

        service.updateAccount(10L, new AccountUpdateRequest("Efectivo", null, null, null, null, null));

        assertThat(existing.isArchived()).isTrue();
        verify(accountRepository, never()).archiveIfEmpty(anyLong());
    }

    // --- helpers ----------------------------------------------------------------------------

    private void stubCreate(AccountType type, String balanceAfter) {
        when(userRepository.getReferenceById(1L)).thenReturn(user(1L));
        when(accountRepository.save(any(Account.class))).thenAnswer(inv -> {
            Account saved = inv.getArgument(0);
            saved.setId(10L);
            return saved;
        });
        when(accountRepository.findById(10L))
                .thenAnswer(inv -> Optional.of(account(10L, type, balanceAfter, false)));
    }

    private Account account(long id, AccountType type, String balance, boolean archived) {
        Account account = new Account();
        account.setId(id);
        account.setName("Cuenta " + id);
        account.setType(type);
        account.setCurrentBalance(new BigDecimal(balance));
        account.setArchived(archived);
        return account;
    }

    private User user(long id) {
        User user = new User();
        user.setId(id);
        return user;
    }
}
