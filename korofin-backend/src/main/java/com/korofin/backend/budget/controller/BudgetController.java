package com.korofin.backend.budget.controller;

import com.korofin.backend.budget.dto.BudgetRequest;
import com.korofin.backend.budget.dto.BudgetResponse;
import com.korofin.backend.budget.service.BudgetService;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/** Presupuestos mensuales por categoría. Se identifican por su categoría: hay uno por cada una. */
@RestController
@RequestMapping("/api/budgets")
public class BudgetController {

    private final BudgetService budgetService;

    public BudgetController(BudgetService budgetService) {
        this.budgetService = budgetService;
    }

    @GetMapping
    public ResponseEntity<List<BudgetResponse>> getBudgets() {
        return ResponseEntity.ok(budgetService.getBudgets());
    }

    @PutMapping("/{categoryId}")
    public ResponseEntity<BudgetResponse> saveBudget(
            @PathVariable("categoryId") Long categoryId,
            @Valid @RequestBody BudgetRequest request
    ) {
        return ResponseEntity.ok(budgetService.saveBudget(categoryId, request));
    }

    @DeleteMapping("/{categoryId}")
    public ResponseEntity<Void> deleteBudget(@PathVariable("categoryId") Long categoryId) {
        budgetService.deleteBudget(categoryId);
        return ResponseEntity.noContent().build();
    }
}
