package com.korofin.backend.expense.service;

import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.card.entity.CardMovement;
import com.korofin.backend.debt.entity.DebtPayment;
import com.korofin.backend.account.service.AccountMovementService;
import com.korofin.backend.card.service.CardMovementService;
import com.korofin.backend.debt.service.DebtPaymentService;
import com.korofin.backend.expense.dto.ExpenseRequest;
import com.korofin.backend.expense.dto.ExpenseResponse;
import com.korofin.backend.expense.entity.Category;
import com.korofin.backend.expense.entity.Expense;
import com.korofin.backend.expense.entity.PaymentMethodType;
import com.korofin.backend.expense.event.ExpenseCreatedEvent;
import com.korofin.backend.expense.exception.LinkedExpenseModificationException;
import com.korofin.backend.common.exception.ResourceNotFoundException;
import com.korofin.backend.expense.mapper.ExpenseMapper;
import com.korofin.backend.expense.repository.CategoryRepository;
import com.korofin.backend.expense.repository.ExpenseRepository;
import com.korofin.backend.expense.repository.ExpenseSpecifications;
import com.korofin.backend.user.repository.UserRepository;
import com.korofin.backend.common.security.SecurityUtils;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;

/**
 * Lógica de negocio para administrar los gastos del usuario actual.
 *
 * <p>Toda operación resuelve al llamador vía {@link SecurityUtils#getCurrentUserId()} y limita
 * lecturas/escrituras estrictamente a ese usuario. Las mutaciones sobre un gasto ajeno, o un
 * {@code categoryId} que referencia una categoría ajena, lanzan {@link ResourceNotFoundException}
 * (404) en vez de 403, para no filtrar su existencia a quien no es su dueño.
 *
 * <p>{@link #createExpense} también publica {@link ExpenseCreatedEvent} después de guardar
 * exitosamente — todavía sin listeners en esta fase (ver Javadoc del evento). Solo la creación lo
 * publica; {@link #updateExpense} no, aunque cambien el monto o la fecha.
 */
@Service
public class ExpenseService {

    private final ExpenseRepository expenseRepository;
    private final CategoryRepository categoryRepository;
    private final UserRepository userRepository;
    private final ExpenseMapper expenseMapper;
    private final ApplicationEventPublisher eventPublisher;
    private final CardMovementService cardMovementService;
    private final DebtPaymentService debtPaymentService;
    private final AccountMovementService accountMovementService;

    public ExpenseService(
            ExpenseRepository expenseRepository,
            CategoryRepository categoryRepository,
            UserRepository userRepository,
            ExpenseMapper expenseMapper,
            ApplicationEventPublisher eventPublisher,
            CardMovementService cardMovementService,
            DebtPaymentService debtPaymentService,
            AccountMovementService accountMovementService
    ) {
        this.expenseRepository = expenseRepository;
        this.categoryRepository = categoryRepository;
        this.userRepository = userRepository;
        this.expenseMapper = expenseMapper;
        this.eventPublisher = eventPublisher;
        this.cardMovementService = cardMovementService;
        this.debtPaymentService = debtPaymentService;
        this.accountMovementService = accountMovementService;
    }

    @Transactional(readOnly = true)
    public Page<ExpenseResponse> getExpenses(
            Long categoryId,
            LocalDate from,
            LocalDate to,
            PaymentMethodType paymentMethod,
            Pageable pageable
    ) {
        Long userId = SecurityUtils.getCurrentUserId();
        Specification<Expense> spec = ExpenseSpecifications.ownedBy(userId)
                .and(ExpenseSpecifications.hasCategory(categoryId))
                .and(ExpenseSpecifications.dateFrom(from))
                .and(ExpenseSpecifications.dateTo(to))
                .and(ExpenseSpecifications.hasPaymentMethod(paymentMethod));

        return expenseRepository.findAll(spec, pageable)
                .map(expenseMapper::toResponse);
    }

    @Transactional
    public ExpenseResponse createExpense(ExpenseRequest request) {
        return createExpense(SecurityUtils.getCurrentUserId(), request);
    }

    /**
     * Igual que {@link #createExpense(ExpenseRequest)} pero para un llamador que ya resolvió
     * {@code userId} por su cuenta en vez de leerlo de {@link SecurityUtils#getCurrentUserId()}.
     *
     * <p>Existe para el dominio {@code integration} (Telegram, fase 7): un webhook de n8n es
     * servidor-a-servidor, sin {@code SecurityContext} poblado por {@code JwtAuthenticationFilter}
     * — {@code TelegramExpenseService} resuelve el {@code userId} del chat vinculado por su cuenta
     * y necesita pasarlo explícito acá. Fase 2 omitió este overload a propósito (YAGNI, ningún
     * dominio lo necesitaba todavía) — ver docs/backend-plan.md sección 2.5.
     */
    @Transactional
    public ExpenseResponse createExpense(Long userId, ExpenseRequest request) {
        validateLinks(request);

        Expense expense = expenseMapper.toEntity(request);
        expense.setUser(userRepository.getReferenceById(userId));
        expense.setCategory(resolveOwnedCategory(request.categoryId(), userId));

        Expense savedExpense = expenseRepository.save(expense);

        // Un solo gasto: el asiento de tarjeta/deuda se enlaza a ESTE gasto dentro de la misma
        // transacción. Si el cupo o el saldo no alcanzan, la excepción revierte también el gasto.
        if (request.cardId() != null) {
            cardMovementService.registerPurchaseForExpense(
                    userId, request.cardId(), savedExpense, request.installmentCount());
        } else if (request.debtId() != null) {
            debtPaymentService.createPaymentForExpense(userId, request.debtId(), savedExpense);
        } else if (request.accountId() != null) {
            // Mismo criterio con la cuenta: el retiro (saldo atómico, cuenta propia y activa) se
            // enlaza a ESTE gasto. El UPDATE de saldo limpia el contexto de persistencia, por eso el
            // gasto se vuelve a guardar con el vínculo (merge del gasto ya persistido).
            AccountMovement withdrawal = accountMovementService.registerWithdrawal(
                    userId, request.accountId(), savedExpense.getAmount(),
                    savedExpense.getDate(), savedExpense.getDescription());
            savedExpense.setAccountMovement(withdrawal);
            expenseRepository.save(savedExpense);
        }

        eventPublisher.publishEvent(new ExpenseCreatedEvent(userId, savedExpense.getId()));
        return expenseMapper.toResponse(savedExpense);
    }

    @Transactional
    public ExpenseResponse updateExpense(Long expenseId, ExpenseRequest request) {
        Long userId = SecurityUtils.getCurrentUserId();
        Expense expense = findOwnedExpense(expenseId, userId);

        // cardId/debtId/accountId/installmentCount del request se ignoran a propósito: los vínculos
        // se fijan al crear el gasto y no se editan.
        if (isLinked(expense) && changesLockedFields(expense, request)) {
            throw linkedModification(expense);
        }

        expenseMapper.updateEntityFromRequest(request, expense);
        expense.setCategory(resolveOwnedCategory(request.categoryId(), userId));

        Expense updatedExpense = expenseRepository.save(expense);
        return expenseMapper.toResponse(updatedExpense);
    }

    @Transactional
    public void deleteExpense(Long expenseId) {
        Long userId = SecurityUtils.getCurrentUserId();
        Expense expense = findOwnedExpense(expenseId, userId);
        if (isLinked(expense)) {
            throw linkedModification(expense);
        }
        expenseRepository.delete(expense);
    }

    /**
     * Anula el gasto: lo borra y, si está ligado a una tarjeta, deuda o cuenta, revierte su efecto
     * en el saldo con un asiento inverso, todo en la misma transacción. Es la salida que
     * {@link #deleteExpense} no ofrece para un gasto enlazado.
     */
    @Transactional
    public void voidExpense(Long expenseId) {
        Long userId = SecurityUtils.getCurrentUserId();
        Expense expense = findOwnedExpense(expenseId, userId);
        CardMovement purchase = expense.getCardMovement();
        DebtPayment payment = expense.getDebtPayment();
        AccountMovement withdrawal = expense.getAccountMovement();

        if (expenseRepository.deleteOwned(expenseId, userId) == 0) {
            throw expenseNotFound();
        }
        if (purchase != null) {
            cardMovementService.reversePurchase(purchase.getId());
        }
        if (payment != null) {
            debtPaymentService.reversePayment(payment.getId());
        }
        if (withdrawal != null) {
            accountMovementService.reverseMovement(userId, withdrawal.getId());
        }
    }

    private boolean isLinked(Expense expense) {
        return expense.getDebtPayment() != null
                || expense.getCardMovement() != null
                || expense.getAccountMovement() != null;
    }

    /** El mensaje nombra la cuenta cuando ese es el vínculo; deuda/tarjeta conservan el suyo. */
    private LinkedExpenseModificationException linkedModification(Expense expense) {
        boolean onlyAccount = expense.getAccountMovement() != null
                && expense.getDebtPayment() == null
                && expense.getCardMovement() == null;
        return onlyAccount
                ? LinkedExpenseModificationException.linkedToAccount()
                : new LinkedExpenseModificationException();
    }

    /** Monto, fecha y medio de pago están bloqueados en un gasto enlazado; el resto es editable. */
    private boolean changesLockedFields(Expense expense, ExpenseRequest request) {
        // compareTo y no equals: 1000 y 1000.00 son el mismo monto.
        return expense.getAmount().compareTo(request.amount()) != 0
                || !expense.getDate().equals(request.date())
                || expense.getPaymentMethod() != request.paymentMethod();
    }

    /** Reglas del contrato de vínculos; se validan antes de persistir nada. */
    private void validateLinks(ExpenseRequest request) {
        boolean hasCard = request.cardId() != null;
        boolean hasDebt = request.debtId() != null;
        boolean hasAccount = request.accountId() != null;

        if (hasCard && hasDebt) {
            throw new IllegalArgumentException("No se puede asociar un gasto a una tarjeta y a una deuda a la vez");
        }
        if (hasAccount && (hasCard || hasDebt)) {
            throw new IllegalArgumentException(
                    "Un gasto no puede asociarse a una cuenta y a una tarjeta o deuda a la vez");
        }
        if (hasAccount && request.paymentMethod() == PaymentMethodType.CREDIT_CARD) {
            throw new IllegalArgumentException(
                    "Un gasto pagado desde una cuenta no puede usar tarjeta de crédito");
        }
        if (hasCard && request.paymentMethod() != PaymentMethodType.CREDIT_CARD) {
            throw new IllegalArgumentException("Un gasto asociado a una tarjeta debe pagarse con tarjeta de crédito");
        }
        if (hasDebt && request.paymentMethod() == PaymentMethodType.CREDIT_CARD) {
            throw new IllegalArgumentException("Un abono a una deuda no puede pagarse con tarjeta de crédito");
        }
        if (request.installmentCount() != null) {
            if (!hasCard) {
                throw new IllegalArgumentException("Las cuotas solo aplican a un gasto asociado a una tarjeta");
            }
            if (request.installmentCount() < 2) {
                throw new IllegalArgumentException("El número de cuotas debe ser al menos 2");
            }
        }
    }

    private Expense findOwnedExpense(Long expenseId, Long userId) {
        return expenseRepository.findByIdAndUser_Id(expenseId, userId)
                .orElseThrow(this::expenseNotFound);
    }

    private ResourceNotFoundException expenseNotFound() {
        return new ResourceNotFoundException("Gasto no encontrado");
    }

    private Category resolveOwnedCategory(Long categoryId, Long userId) {
        if (categoryId == null) {
            return null;
        }

        return categoryRepository.findByIdAndUser_Id(categoryId, userId)
                .orElseThrow(() -> new ResourceNotFoundException("Categoría no encontrada"));
    }
}
