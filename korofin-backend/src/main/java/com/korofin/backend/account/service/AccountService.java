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
import com.korofin.backend.common.security.SecurityUtils;
import com.korofin.backend.user.repository.UserRepository;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.LocalDate;

/**
 * Lógica de negocio para administrar las cuentas del usuario actual.
 *
 * <p>Toda operación resuelve al llamador vía {@link SecurityUtils#getCurrentUserId()}; una cuenta
 * ajena lanza {@link AccountNotFoundException} (404), igual que una inexistente. El saldo no se
 * edita desde acá: el saldo inicial se registra como un movimiento
 * ({@link AccountMovementService#recordOpeningBalance}) y {@link #updateAccount} no puede cambiar
 * ni el tipo ni el saldo.
 */
@Service
public class AccountService {

    private final AccountRepository accountRepository;
    private final UserRepository userRepository;
    private final AccountMapper accountMapper;
    private final AccountMovementService accountMovementService;

    public AccountService(
            AccountRepository accountRepository,
            UserRepository userRepository,
            AccountMapper accountMapper,
            AccountMovementService accountMovementService
    ) {
        this.accountRepository = accountRepository;
        this.userRepository = userRepository;
        this.accountMapper = accountMapper;
        this.accountMovementService = accountMovementService;
    }

    @Transactional(readOnly = true)
    public Page<AccountResponse> getAccounts(boolean includeArchived, Pageable pageable) {
        Long userId = SecurityUtils.getCurrentUserId();
        Page<Account> accounts = includeArchived
                ? accountRepository.findAllByUser_Id(userId, pageable)
                : accountRepository.findAllByUser_IdAndArchivedFalse(userId, pageable);
        return accounts.map(accountMapper::toResponse);
    }

    @Transactional(readOnly = true)
    public AccountResponse getAccount(Long accountId) {
        return accountMapper.toResponse(findOwnedAccount(accountId, SecurityUtils.getCurrentUserId()));
    }

    @Transactional
    public AccountResponse createAccount(AccountRequest request) {
        Long userId = SecurityUtils.getCurrentUserId();
        validateTarget(request.type(), request.targetAmount(), request.targetDate());

        Account account = accountMapper.toEntity(request);
        account.setUser(userRepository.getReferenceById(userId));
        account.setCurrentBalance(BigDecimal.ZERO);
        account.setArchived(false);
        Account saved = accountRepository.save(account);

        BigDecimal initialBalance = request.initialBalance();
        if (initialBalance != null && initialBalance.signum() > 0) {
            accountMovementService.recordOpeningBalance(userId, saved.getId(), initialBalance);
        }

        // Relectura: el UPDATE atómico del saldo inicial limpió el contexto de persistencia.
        return accountMapper.toResponse(reload(saved.getId()));
    }

    @Transactional
    public AccountResponse updateAccount(Long accountId, AccountUpdateRequest request) {
        Account account = findOwnedAccount(accountId, SecurityUtils.getCurrentUserId());
        validateTarget(account.getType(), request.targetAmount(), request.targetDate());

        accountMapper.updateEntityFromRequest(request, account);

        if (Boolean.TRUE.equals(request.archived()) && !account.isArchived()) {
            // El UPDATE atómico vuelca antes los cambios pendientes de arriba. Si el saldo no es
            // cero (o un depósito concurrente lo cambió), se rechaza y se revierte toda la edición.
            if (accountRepository.archiveIfEmpty(accountId) == 0) {
                throw new AccountNotEmptyException();
            }
        } else if (Boolean.FALSE.equals(request.archived()) && account.isArchived()) {
            account.setArchived(false);
        }

        return accountMapper.toResponse(reload(accountId));
    }

    private void validateTarget(AccountType type, BigDecimal targetAmount, LocalDate targetDate) {
        if (type != AccountType.SAVINGS && (targetAmount != null || targetDate != null)) {
            throw new IllegalArgumentException("La meta de ahorro solo aplica a cuentas de tipo SAVINGS");
        }
    }

    private Account reload(Long accountId) {
        return accountRepository.findById(accountId).orElseThrow(AccountNotFoundException::new);
    }

    private Account findOwnedAccount(Long accountId, Long userId) {
        return accountRepository.findByIdAndUser_Id(accountId, userId)
                .orElseThrow(AccountNotFoundException::new);
    }
}
