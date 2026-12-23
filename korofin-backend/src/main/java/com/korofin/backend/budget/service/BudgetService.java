package com.korofin.backend.budget.service;

import com.korofin.backend.budget.dto.BudgetRequest;
import com.korofin.backend.budget.dto.BudgetResponse;
import com.korofin.backend.budget.entity.Budget;
import com.korofin.backend.budget.repository.BudgetRepository;
import com.korofin.backend.common.exception.ResourceNotFoundException;
import com.korofin.backend.common.security.SecurityUtils;
import com.korofin.backend.expense.entity.Category;
import com.korofin.backend.expense.entity.CategoryType;
import com.korofin.backend.expense.repository.CategoryRepository;
import com.korofin.backend.expense.repository.CategoryTotalProjection;
import com.korofin.backend.expense.repository.ExpenseRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.LocalDate;
import java.time.YearMonth;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

/**
 * Presupuestos mensuales del usuario actual. Una categoría ajena o inexistente responde el mismo 404.
 * Los avisos al 80 % y al 100 % los emite {@code BudgetAlertListener} al registrar un gasto.
 */
@Service
public class BudgetService {

    private final BudgetRepository budgetRepository;
    private final CategoryRepository categoryRepository;
    private final ExpenseRepository expenseRepository;
    private final Clock clock;

    public BudgetService(
            BudgetRepository budgetRepository,
            CategoryRepository categoryRepository,
            ExpenseRepository expenseRepository,
            Clock clock
    ) {
        this.budgetRepository = budgetRepository;
        this.categoryRepository = categoryRepository;
        this.expenseRepository = expenseRepository;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public List<BudgetResponse> getBudgets() {
        Long userId = SecurityUtils.getCurrentUserId();
        YearMonth month = YearMonth.from(LocalDate.now(clock));
        Map<Long, BigDecimal> spentByCategory = expenseRepository
                .findTopCategoriesByUserAndPeriod(userId, month.atDay(1), month.atEndOfMonth())
                .stream()
                .filter(row -> row.getCategoryId() != null)
                .collect(Collectors.toMap(CategoryTotalProjection::getCategoryId, CategoryTotalProjection::getTotal));
        return budgetRepository.findAllByUser(userId).stream()
                .map(budget -> toResponse(
                        budget.getCategory(), budget,
                        spentByCategory.getOrDefault(budget.getCategory().getId(), BigDecimal.ZERO)))
                .toList();
    }

    @Transactional
    public BudgetResponse saveBudget(Long categoryId, BudgetRequest request) {
        Category category = findOwnedCategory(categoryId);
        if (category.getType() != CategoryType.EXPENSE) {
            throw new IllegalArgumentException("Solo las categorías de gasto pueden tener presupuesto");
        }
        budgetRepository.upsert(categoryId, request.monthlyAmount());
        Budget budget = budgetRepository.findByCategory_Id(categoryId).orElseThrow(BudgetService::budgetNotFound);
        YearMonth month = YearMonth.from(LocalDate.now(clock));
        return toResponse(category, budget, expenseRepository.sumAmountByCategoryAndPeriod(
                categoryId, month.atDay(1), month.atEndOfMonth()));
    }

    @Transactional
    public void deleteBudget(Long categoryId) {
        findOwnedCategory(categoryId);
        if (budgetRepository.deleteByCategory_Id(categoryId) == 0) {
            throw budgetNotFound();
        }
    }

    private Category findOwnedCategory(Long categoryId) {
        return categoryRepository.findByIdAndUser_Id(categoryId, SecurityUtils.getCurrentUserId())
                .orElseThrow(() -> new ResourceNotFoundException("Categoría no encontrada"));
    }

    private static ResourceNotFoundException budgetNotFound() {
        return new ResourceNotFoundException("Presupuesto no encontrado");
    }

    private static BudgetResponse toResponse(Category category, Budget budget, BigDecimal spent) {
        return new BudgetResponse(category.getId(), category.getName(), budget.getMonthlyAmount(), spent);
    }
}
