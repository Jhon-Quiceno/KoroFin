package com.korofin.backend.scheduling;

import com.korofin.backend.budget.entity.Budget;
import com.korofin.backend.budget.repository.BudgetRepository;
import com.korofin.backend.expense.entity.Category;
import com.korofin.backend.expense.entity.Expense;
import com.korofin.backend.expense.event.ExpenseCreatedEvent;
import com.korofin.backend.expense.repository.ExpenseRepository;
import com.korofin.backend.notification.entity.NotificationType;
import com.korofin.backend.notification.service.channel.NotificationDispatcher;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.event.TransactionPhase;
import org.springframework.transaction.event.TransactionalEventListener;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.Clock;
import java.time.LocalDate;
import java.time.YearMonth;

/**
 * Avisa cuando un gasto nuevo lleva el presupuesto de su categoría al 80 % o al 100 % en el mes en
 * curso. Un gasto que salta directo al límite solo avisa del límite.
 *
 * <p>Corre después del commit y en su propia transacción por lo mismo que
 * {@link OverspendAlertListener}. Usa su mismo tipo de notificación, así que lo gobierna el mismo
 * interruptor ("Alertas de sobregasto").
 */
@Component
public class BudgetAlertListener {

    private static final int WARNING_PERCENT = 80;
    private static final int LIMIT_PERCENT = 100;

    private final BudgetRepository budgetRepository;
    private final ExpenseRepository expenseRepository;
    private final NotificationDispatcher notificationDispatcher;
    private final Clock clock;

    public BudgetAlertListener(
            BudgetRepository budgetRepository,
            ExpenseRepository expenseRepository,
            NotificationDispatcher notificationDispatcher,
            Clock clock
    ) {
        this.budgetRepository = budgetRepository;
        this.expenseRepository = expenseRepository;
        this.notificationDispatcher = notificationDispatcher;
        this.clock = clock;
    }

    @TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT)
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void onExpenseCreated(ExpenseCreatedEvent event) {
        YearMonth month = YearMonth.from(LocalDate.now(clock));
        Category category = expenseRepository.findByIdAndUser_Id(event.expenseId(), event.userId())
                .filter(expense -> YearMonth.from(expense.getDate()).equals(month))
                .map(Expense::getCategory)
                .orElse(null);
        if (category == null) {
            return;
        }
        budgetRepository.findByCategory_Id(category.getId())
                .ifPresent(budget -> warnIfNeeded(event.userId(), category, budget, month));
    }

    private void warnIfNeeded(Long userId, Category category, Budget budget, YearMonth month) {
        BigDecimal limit = budget.getMonthlyAmount();
        BigDecimal spent = expenseRepository.sumAmountByCategoryAndPeriod(
                category.getId(), month.atDay(1), month.atEndOfMonth());

        int reached;
        String title;
        if (reaches(spent, limit, LIMIT_PERCENT)) {
            reached = LIMIT_PERCENT;
            title = "Llegaste al límite de tu presupuesto de " + category.getName();
        } else if (reaches(spent, limit, WARNING_PERCENT)) {
            reached = WARNING_PERCENT;
            int percent = spent.multiply(BigDecimal.valueOf(100)).divide(limit, 0, RoundingMode.DOWN).intValue();
            title = "Vas en el " + percent + " % de tu presupuesto de " + category.getName();
        } else {
            return;
        }
        String message = "Llevas $" + NotificationMessageFormatter.formatAmount(spent)
                + " de $" + NotificationMessageFormatter.formatAmount(limit) + " este mes.";
        // El monto va en la clave: si el usuario sube el presupuesto, los avisos vuelven a contar.
        String dedupeKey = "budget:%d:%s:%s:%d".formatted(
                budget.getId(), month, limit.stripTrailingZeros().toPlainString(), reached);
        notificationDispatcher.dispatch(userId, NotificationType.OVERSPEND_ALERT, title, message, dedupeKey);
    }

    private static boolean reaches(BigDecimal spent, BigDecimal limit, int percent) {
        return spent.multiply(BigDecimal.valueOf(100)).compareTo(limit.multiply(BigDecimal.valueOf(percent))) >= 0;
    }
}
