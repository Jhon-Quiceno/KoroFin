package com.korofin.backend.budget.repository;

import com.korofin.backend.budget.entity.Budget;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.math.BigDecimal;
import java.util.List;
import java.util.Optional;

/** Acceso a persistencia de {@link Budget}; la propiedad se valida por la categoría. */
public interface BudgetRepository extends JpaRepository<Budget, Long> {

    /** Una categoría que pasó a ser de ingreso conserva su presupuesto, pero no se muestra. */
    @Query("SELECT b FROM Budget b JOIN FETCH b.category c WHERE c.user.id = :userId "
            + "AND c.type = com.korofin.backend.expense.entity.CategoryType.EXPENSE ORDER BY c.name")
    List<Budget> findAllByUser(@Param("userId") Long userId);

    Optional<Budget> findByCategory_Id(Long categoryId);

    /** Crea o reemplaza en una sola sentencia: dos guardados simultáneos no chocan con el UNIQUE. */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query(nativeQuery = true, value = "INSERT INTO budgets (category_id, monthly_amount, created_at, updated_at) "
            + "VALUES (:categoryId, :amount, now(), now()) "
            + "ON CONFLICT (category_id) DO UPDATE SET monthly_amount = :amount, updated_at = now()")
    void upsert(@Param("categoryId") Long categoryId, @Param("amount") BigDecimal amount);

    int deleteByCategory_Id(Long categoryId);
}
