package com.korofin.backend.statement.service.dedup;

import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.account.entity.AccountMovementType;
import com.korofin.backend.statement.dto.MovementType;
import com.korofin.backend.statement.dto.ParsedTransaction;
import com.korofin.backend.expense.entity.Expense;
import com.korofin.backend.income.entity.Income;
import org.springframework.stereotype.Component;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;

/**
 * Marca, dentro de una lista de {@link ParsedTransaction} extraídos de un extracto, cuáles
 * probablemente ya están registrados como {@link Expense}/{@link Income} del usuario.
 *
 * <p>Un movimiento se considera duplicado cuando coincide exactamente en monto, la fecha difiere
 * como máximo {@link #MAX_DAY_DIFFERENCE_ALLOWED} días (para tolerar la diferencia entre la fecha
 * de la transacción y la fecha de acreditación bancaria) y la descripción es similar según
 * {@link DescriptionSimilarity#isSimilar}. Las filas {@code EXPENSE} se comparan solo contra
 * gastos existentes, y las {@code INCOME} solo contra ingresos existentes — el llamador
 * ({@code StatementImportService#preview}) es responsable de traer ambas listas ya acotadas a la
 * ventana de fechas relevante.
 *
 * <p>Un movimiento ligado a una deuda, tarjeta o cuenta se reconoce solo por monto y fecha: su
 * descripción la escribió KoroFin o el usuario ("Abono a deuda: Moto") y no se parece a la del banco.
 * Es una marca para que el usuario revise la fila, no un descarte.
 */
@Component
public class DuplicateDetector {

    private static final long MAX_DAY_DIFFERENCE_ALLOWED = 3;

    /**
     * @return una lista de booleanos alineada por índice con {@code parsedTransactions}: {@code true}
     *         en la posición {@code i} si {@code parsedTransactions.get(i)} probablemente ya está
     *         registrado en {@code existingExpenses}/{@code existingIncomes}
     */
    public List<Boolean> detectDuplicates(
            List<ParsedTransaction> parsedTransactions,
            List<Expense> existingExpenses,
            List<Income> existingIncomes,
            List<AccountMovement> existingTransfers
    ) {
        List<Boolean> duplicateFlags = new ArrayList<>(parsedTransactions.size());
        for (ParsedTransaction transaction : parsedTransactions) {
            duplicateFlags.add(isDuplicate(transaction, existingExpenses, existingIncomes)
                    || matchesOwnTransfer(transaction, existingTransfers));
        }
        return duplicateFlags;
    }

    private boolean isDuplicate(
            ParsedTransaction transaction,
            List<Expense> existingExpenses,
            List<Income> existingIncomes
    ) {
        if (transaction.movementType() == MovementType.EXPENSE) {
            return existingExpenses.stream().anyMatch(expense -> isLinked(expense)
                    ? sameAmountAndDate(transaction, expense.getAmount(), expense.getDate())
                    : matches(transaction, expense.getAmount(), expense.getDate(), expense.getDescription()));
        }
        return existingIncomes.stream().anyMatch(income -> income.getAccountMovement() != null
                ? sameAmountAndDate(transaction, income.getAmount(), income.getDate())
                : matches(transaction, income.getAmount(), income.getDate(), income.getDescription()));
    }

    /**
     * El banco muestra un traspaso entre cuentas propias como un débito o un abono más; importarlo lo
     * convertiría en un gasto o ingreso que nunca existió.
     */
    private boolean matchesOwnTransfer(ParsedTransaction transaction, List<AccountMovement> transfers) {
        AccountMovementType side = transaction.movementType() == MovementType.EXPENSE
                ? AccountMovementType.TRANSFER_OUT
                : AccountMovementType.TRANSFER_IN;
        return transfers.stream().anyMatch(transfer -> transfer.getType() == side
                && sameAmountAndDate(transaction, transfer.getAmount(), transfer.getDate()));
    }

    private static boolean isLinked(Expense expense) {
        return expense.getDebtPayment() != null
                || expense.getCardMovement() != null
                || expense.getAccountMovement() != null;
    }

    private boolean matches(ParsedTransaction transaction, BigDecimal amount, LocalDate date, String description) {
        return sameAmountAndDate(transaction, amount, date)
                && DescriptionSimilarity.isSimilar(transaction.description(), description);
    }

    private static boolean sameAmountAndDate(ParsedTransaction transaction, BigDecimal amount, LocalDate date) {
        return transaction.amount().compareTo(amount) == 0
                && Math.abs(ChronoUnit.DAYS.between(transaction.date(), date)) <= MAX_DAY_DIFFERENCE_ALLOWED;
    }
}
