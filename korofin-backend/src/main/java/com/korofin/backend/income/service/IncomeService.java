package com.korofin.backend.income.service;

import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.account.service.AccountMovementService;
import com.korofin.backend.income.dto.IncomeRequest;
import com.korofin.backend.income.dto.IncomeResponse;
import com.korofin.backend.expense.entity.Category;
import com.korofin.backend.income.entity.Income;
import com.korofin.backend.income.exception.LinkedIncomeModificationException;
import com.korofin.backend.common.exception.ResourceNotFoundException;
import com.korofin.backend.income.mapper.IncomeMapper;
import com.korofin.backend.expense.repository.CategoryRepository;
import com.korofin.backend.income.repository.IncomeRepository;
import com.korofin.backend.income.repository.IncomeSpecifications;
import com.korofin.backend.user.repository.UserRepository;
import com.korofin.backend.common.security.SecurityUtils;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Lógica de negocio para administrar los ingresos del usuario actual.
 *
 * <p>Toda operación resuelve al llamador vía {@link SecurityUtils#getCurrentUserId()} y limita
 * lecturas/escrituras estrictamente a ese usuario. Las mutaciones sobre un ingreso ajeno, o un
 * {@code categoryId} que referencia una categoría ajena, lanzan {@link ResourceNotFoundException}
 * (404) en vez de 403, para no filtrar su existencia a quien no es su dueño.
 */
@Service
public class IncomeService {

    private final IncomeRepository incomeRepository;
    private final CategoryRepository categoryRepository;
    private final UserRepository userRepository;
    private final IncomeMapper incomeMapper;
    private final AccountMovementService accountMovementService;

    public IncomeService(
            IncomeRepository incomeRepository,
            CategoryRepository categoryRepository,
            UserRepository userRepository,
            IncomeMapper incomeMapper,
            AccountMovementService accountMovementService
    ) {
        this.incomeRepository = incomeRepository;
        this.categoryRepository = categoryRepository;
        this.userRepository = userRepository;
        this.incomeMapper = incomeMapper;
        this.accountMovementService = accountMovementService;
    }

    @Transactional(readOnly = true)
    public Page<IncomeResponse> getIncomes(Integer month, Integer year, Pageable pageable) {
        Long userId = SecurityUtils.getCurrentUserId();
        Specification<Income> spec = IncomeSpecifications.ownedBy(userId)
                .and(IncomeSpecifications.inPeriod(month, year));

        return incomeRepository.findAll(spec, pageable)
                .map(incomeMapper::toResponse);
    }

    @Transactional
    public IncomeResponse createIncome(IncomeRequest request) {
        return createIncome(SecurityUtils.getCurrentUserId(), request);
    }

    /**
     * Igual que {@link #createIncome(IncomeRequest)} pero para un llamador que ya resolvió
     * {@code userId} por su cuenta en vez de leerlo de {@link SecurityUtils#getCurrentUserId()}.
     *
     * <p>Existe por la misma razón que {@code ExpenseService#createExpense(Long, ExpenseRequest)}:
     * el dominio {@code integration} (Telegram, fase 7) registra movimientos servidor-a-servidor,
     * sin {@code SecurityContext} poblado.
     */
    @Transactional
    public IncomeResponse createIncome(Long userId, IncomeRequest request) {
        Income income = incomeMapper.toEntity(request);
        income.setUser(userRepository.getReferenceById(userId));
        income.setCategory(resolveOwnedCategory(request.categoryId(), userId));

        Income savedIncome = incomeRepository.save(income);

        // Un solo ingreso: el depósito (cuenta propia y activa, saldo atómico) se enlaza a ESTE
        // ingreso en la misma transacción. El UPDATE de saldo limpia el contexto de persistencia,
        // por eso el ingreso se vuelve a guardar con el vínculo (merge del ingreso ya persistido).
        if (request.accountId() != null) {
            AccountMovement deposit = accountMovementService.registerDeposit(
                    userId, request.accountId(), savedIncome.getAmount(),
                    savedIncome.getDate(), savedIncome.getDescription());
            savedIncome.setAccountMovement(deposit);
            incomeRepository.save(savedIncome);
        }
        return incomeMapper.toResponse(savedIncome);
    }

    @Transactional
    public IncomeResponse updateIncome(Long incomeId, IncomeRequest request) {
        Long userId = SecurityUtils.getCurrentUserId();
        Income income = findOwnedIncome(incomeId, userId);

        // accountId del request se ignora a propósito: el vínculo se fija al crear el ingreso. En un
        // ingreso enlazado, monto y fecha son los del depósito y no se pueden cambiar.
        // compareTo y no equals: 1000 y 1000.00 son el mismo monto.
        if (income.getAccountMovement() != null
                && (income.getAmount().compareTo(request.amount()) != 0
                || !income.getDate().equals(request.date()))) {
            throw new LinkedIncomeModificationException();
        }

        incomeMapper.updateEntityFromRequest(request, income);
        income.setCategory(resolveOwnedCategory(request.categoryId(), userId));

        Income updatedIncome = incomeRepository.save(income);
        return incomeMapper.toResponse(updatedIncome);
    }

    @Transactional
    public void deleteIncome(Long incomeId) {
        Long userId = SecurityUtils.getCurrentUserId();
        Income income = findOwnedIncome(incomeId, userId);
        if (income.getAccountMovement() != null) {
            throw new LinkedIncomeModificationException();
        }
        incomeRepository.delete(income);
    }

    /**
     * Anula el ingreso: lo borra y, si entró a una cuenta, retira ese dinero con un asiento inverso
     * en la misma transacción. Se rechaza si el dinero ya se gastó.
     */
    @Transactional
    public void voidIncome(Long incomeId) {
        Long userId = SecurityUtils.getCurrentUserId();
        AccountMovement deposit = findOwnedIncome(incomeId, userId).getAccountMovement();

        if (incomeRepository.deleteOwned(incomeId, userId) == 0) {
            throw incomeNotFound();
        }
        if (deposit != null) {
            accountMovementService.reverseMovement(userId, deposit.getId());
        }
    }

    private Income findOwnedIncome(Long incomeId, Long userId) {
        return incomeRepository.findByIdAndUser_Id(incomeId, userId)
                .orElseThrow(this::incomeNotFound);
    }

    private ResourceNotFoundException incomeNotFound() {
        return new ResourceNotFoundException("Ingreso no encontrado");
    }

    private Category resolveOwnedCategory(Long categoryId, Long userId) {
        if (categoryId == null) {
            return null;
        }

        return categoryRepository.findByIdAndUser_Id(categoryId, userId)
                .orElseThrow(() -> new ResourceNotFoundException("Categoría no encontrada"));
    }
}
