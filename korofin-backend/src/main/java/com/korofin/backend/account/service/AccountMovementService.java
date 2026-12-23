package com.korofin.backend.account.service;

import com.korofin.backend.account.dto.AccountAdjustmentRequest;
import com.korofin.backend.account.dto.AccountMovementResponse;
import com.korofin.backend.account.dto.TransferRequest;
import com.korofin.backend.account.dto.TransferResponse;
import com.korofin.backend.account.entity.Account;
import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.account.entity.AccountMovementType;
import com.korofin.backend.account.exception.AccountNotFoundException;
import com.korofin.backend.account.exception.ArchivedAccountException;
import com.korofin.backend.account.exception.InsufficientAccountFundsException;
import com.korofin.backend.account.mapper.AccountMovementMapper;
import com.korofin.backend.account.repository.AccountMovementRepository;
import com.korofin.backend.account.repository.AccountRepository;
import com.korofin.backend.common.security.SecurityUtils;
import com.korofin.backend.common.util.LedgerReversal;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.LocalDate;
import java.util.UUID;

/**
 * Libro de movimientos ({@link AccountMovement}) de las cuentas del usuario actual.
 *
 * <p>Es el único lugar donde {@link Account#getCurrentBalance()} cambia por un movimiento:
 * {@link #applyMovement} mueve el saldo con un {@code UPDATE} atómico condicional
 * ({@link AccountRepository#decrementBalance}/{@link AccountRepository#incrementBalance}) y recién
 * después persiste el asiento, de modo que dos retiros concurrentes no puedan validar ambos contra
 * el mismo saldo obsoleto. Mismo patrón que {@code DebtPaymentService}/{@code CardMovementService}.
 *
 * <p><b>Un gasto o ingreso enlazado es un solo registro</b>: {@link #registerWithdrawal} y
 * {@link #registerDeposit} reciben los datos de un gasto/ingreso que {@code ExpenseService}/
 * {@code IncomeService} ya guardó en la misma transacción, y devuelven el asiento para que ellos lo
 * enlacen. Este servicio nunca crea un gasto ni un ingreso, y <b>un traspaso tampoco</b>: mover dinero
 * entre cuentas propias no es gastar ni ganar.
 */
@Service
public class AccountMovementService {

    private static final String OPENING_BALANCE_DESCRIPTION = "Saldo inicial";

    private final AccountMovementRepository accountMovementRepository;
    private final AccountRepository accountRepository;
    private final AccountMovementMapper accountMovementMapper;
    private final Clock clock;

    public AccountMovementService(
            AccountMovementRepository accountMovementRepository,
            AccountRepository accountRepository,
            AccountMovementMapper accountMovementMapper,
            Clock clock
    ) {
        this.accountMovementRepository = accountMovementRepository;
        this.accountRepository = accountRepository;
        this.accountMovementMapper = accountMovementMapper;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public Page<AccountMovementResponse> getMovements(Long accountId, Pageable pageable) {
        findOwnedAccount(accountId, SecurityUtils.getCurrentUserId());

        // accountBalanceAfter queda null en el listado: el saldo actual no es el saldo posterior a
        // un asiento histórico.
        return accountMovementRepository.findAllByAccount_IdOrderByDateDescIdDesc(accountId, pageable)
                .map(accountMovementMapper::toResponse);
    }

    @Transactional
    public AccountMovementResponse createAdjustment(Long accountId, AccountAdjustmentRequest request) {
        if (request.type() != AccountMovementType.ADJUSTMENT_IN
                && request.type() != AccountMovementType.ADJUSTMENT_OUT) {
            throw new IllegalArgumentException("El ajuste debe ser de tipo ADJUSTMENT_IN o ADJUSTMENT_OUT");
        }
        Long userId = SecurityUtils.getCurrentUserId();
        LocalDate date = request.date() != null ? request.date() : LocalDate.now(clock);

        AccountMovement movement = applyMovement(
                userId, accountId, request.type(), request.amount(), date, request.note(), null);

        return accountMovementMapper.toResponse(movement)
                .withAccountBalanceAfter(currentBalanceOf(accountId));
    }

    /**
     * Mueve dinero entre dos cuentas del usuario con dos asientos que comparten {@code transferId},
     * en una sola transacción. No crea ningún gasto ni ingreso.
     */
    @Transactional
    public TransferResponse createTransfer(TransferRequest request) {
        if (request.fromAccountId().equals(request.toAccountId())) {
            throw new IllegalArgumentException("La cuenta de origen y la de destino deben ser distintas");
        }
        Long userId = SecurityUtils.getCurrentUserId();
        LocalDate date = request.date() != null ? request.date() : LocalDate.now(clock);
        UUID transferId = UUID.randomUUID();

        Account from = findOwnedAccount(request.fromAccountId(), userId);
        Account to = findOwnedAccount(request.toAccountId(), userId);
        ensureActive(from);
        ensureActive(to);

        // Los UPDATE toman un bloqueo de fila; si dos traspasos opuestos (A->B y B->A) los tomaran en
        // orden inverso quedarían en deadlock. Siempre se aplica primero la cuenta de id menor. Si
        // el débito falla después de haber acreditado el destino, la excepción revierte todo.
        AccountMovement out;
        AccountMovement in;
        if (from.getId() < to.getId()) {
            out = applyMovement(userId, from.getId(), AccountMovementType.TRANSFER_OUT,
                    request.amount(), date, request.description(), transferId);
            in = applyMovement(userId, to.getId(), AccountMovementType.TRANSFER_IN,
                    request.amount(), date, request.description(), transferId);
        } else {
            in = applyMovement(userId, to.getId(), AccountMovementType.TRANSFER_IN,
                    request.amount(), date, request.description(), transferId);
            out = applyMovement(userId, from.getId(), AccountMovementType.TRANSFER_OUT,
                    request.amount(), date, request.description(), transferId);
        }

        return new TransferResponse(
                transferId,
                accountMovementMapper.toResponse(out).withAccountBalanceAfter(currentBalanceOf(from.getId())),
                accountMovementMapper.toResponse(in).withAccountBalanceAfter(currentBalanceOf(to.getId()))
        );
    }

    /**
     * Retiro enlazado a un gasto que YA existe (creado por {@code POST /api/expenses} con
     * {@code accountId}). Debe invocarse dentro de la misma transacción que guardó el gasto, para
     * que un rechazo (saldo insuficiente, cuenta archivada o ajena) revierta también el gasto.
     */
    @Transactional
    public AccountMovement registerWithdrawal(
            Long userId, Long accountId, BigDecimal amount, LocalDate date, String description) {
        return applyMovement(userId, accountId, AccountMovementType.WITHDRAWAL, amount, date, description, null);
    }

    /** Depósito enlazado a un ingreso que YA existe; mismo contrato transaccional que {@link #registerWithdrawal}. */
    @Transactional
    public AccountMovement registerDeposit(
            Long userId, Long accountId, BigDecimal amount, LocalDate date, String description) {
        return applyMovement(userId, accountId, AccountMovementType.DEPOSIT, amount, date, description, null);
    }

    /**
     * Revierte el retiro o depósito {@code movementId} porque su gasto o ingreso se anuló, con un
     * asiento inverso de la misma fecha: así ambos se compensan dentro del mismo mes. Se rechaza si
     * la cuenta está archivada o si el dinero de un depósito ya se gastó.
     */
    @Transactional
    public void reverseMovement(Long userId, Long movementId) {
        AccountMovement original = accountMovementRepository.findById(movementId)
                .orElseThrow(AccountNotFoundException::new);
        AccountMovementType inverse = original.getType().isCredit()
                ? AccountMovementType.REVERSAL_OUT
                : AccountMovementType.REVERSAL_IN;
        applyMovement(userId, original.getAccount().getId(), inverse, original.getAmount(),
                original.getDate(), LedgerReversal.describe(original.getDescription()), null);
    }

    /** Saldo inicial de una cuenta recién creada: un ajuste de entrada, no un campo editable. */
    @Transactional
    public AccountMovement recordOpeningBalance(Long userId, Long accountId, BigDecimal amount) {
        return applyMovement(userId, accountId, AccountMovementType.ADJUSTMENT_IN, amount,
                LocalDate.now(clock), OPENING_BALANCE_DESCRIPTION, null);
    }

    /**
     * Cuerpo común: valida propiedad y estado de la cuenta, mueve el saldo con el {@code UPDATE}
     * atómico y persiste el asiento. Si el {@code UPDATE} no aplica, no se persiste nada.
     */
    private AccountMovement applyMovement(
            Long userId, Long accountId, AccountMovementType type, BigDecimal amount,
            LocalDate date, String description, UUID transferId) {
        Account account = findOwnedAccount(accountId, userId);
        ensureActive(account);

        if (type.isCredit()) {
            if (accountRepository.incrementBalance(accountId, amount) == 0) {
                // La cuenta se archivó entre la lectura de arriba y este UPDATE atómico.
                throw new ArchivedAccountException();
            }
        } else {
            // Verificación rápida para un error claro en el caso común. NO es la validación real: el
            // saldo leído puede quedar obsoleto, que es la carrera que cierra el UPDATE de abajo.
            if (amount.compareTo(account.getCurrentBalance()) > 0
                    || accountRepository.decrementBalance(accountId, amount) == 0) {
                throw new InsufficientAccountFundsException();
            }
        }

        // "account" quedó desvinculada por el clear del UPDATE masivo, pero para la FK del asiento
        // solo importa su id.
        AccountMovement movement = new AccountMovement();
        movement.setAccount(account);
        movement.setType(type);
        movement.setAmount(amount);
        movement.setDate(date);
        movement.setDescription(description);
        movement.setTransferId(transferId);
        return accountMovementRepository.save(movement);
    }

    private void ensureActive(Account account) {
        if (account.isArchived()) {
            throw new ArchivedAccountException();
        }
    }

    private BigDecimal currentBalanceOf(Long accountId) {
        return accountRepository.findById(accountId)
                .map(Account::getCurrentBalance)
                .orElseThrow(AccountNotFoundException::new);
    }

    private Account findOwnedAccount(Long accountId, Long userId) {
        return accountRepository.findByIdAndUser_Id(accountId, userId)
                .orElseThrow(AccountNotFoundException::new);
    }
}
