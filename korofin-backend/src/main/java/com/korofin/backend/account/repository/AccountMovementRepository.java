package com.korofin.backend.account.repository;

import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.account.entity.AccountMovementType;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.Collection;
import java.util.List;

/**
 * Acceso a persistencia de {@link AccountMovement}. Solo lectura y alta: el libro es inmutable.
 */
public interface AccountMovementRepository extends JpaRepository<AccountMovement, Long> {

    /** Movimientos de una cuenta, el más reciente primero (el id desempata dentro de la misma fecha). */
    Page<AccountMovement> findAllByAccount_IdOrderByDateDescIdDesc(Long accountId, Pageable pageable);

    /** Libro completo del usuario en {@code [start, end]} (inclusive), lo más reciente primero, para exportar. */
    @Query("SELECT m FROM AccountMovement m JOIN FETCH m.account a WHERE a.user.id = :userId "
            + "AND m.date BETWEEN :start AND :end ORDER BY m.date DESC, m.id DESC")
    List<AccountMovement> findLedgerByUserAndPeriod(
            @Param("userId") Long userId, @Param("start") LocalDate start, @Param("end") LocalDate end);

    /** Asientos de ciertos tipos del usuario en {@code [start, end]} (inclusive), de todas sus cuentas. */
    List<AccountMovement> findAllByAccount_User_IdAndTypeInAndDateBetween(
            Long userId, Collection<AccountMovementType> types, LocalDate start, LocalDate end);

    /**
     * Lo que el usuario aportó, neto, a sus cuentas de ahorro en {@code [start, end]}: entradas menos
     * salidas. Los ajustes no cuentan (corrigen el saldo o registran dinero que ya existía), un
     * traspaso entre dos cuentas de ahorro suma cero, y un movimiento anulado se compensa con su
     * inverso, que lleva la misma fecha.
     */
    @Query("SELECT COALESCE(SUM(CASE WHEN m.type IN ("
            + "com.korofin.backend.account.entity.AccountMovementType.DEPOSIT, "
            + "com.korofin.backend.account.entity.AccountMovementType.TRANSFER_IN, "
            + "com.korofin.backend.account.entity.AccountMovementType.REVERSAL_IN) THEN m.amount ELSE (0 - m.amount) END), 0) "
            + "FROM AccountMovement m WHERE m.account.user.id = :userId "
            + "AND m.account.type = com.korofin.backend.account.entity.AccountType.SAVINGS "
            + "AND m.type NOT IN (com.korofin.backend.account.entity.AccountMovementType.ADJUSTMENT_IN, "
            + "com.korofin.backend.account.entity.AccountMovementType.ADJUSTMENT_OUT) "
            + "AND m.date BETWEEN :start AND :end")
    BigDecimal sumNetSavingsByUserAndPeriod(
            @Param("userId") Long userId, @Param("start") LocalDate start, @Param("end") LocalDate end);
}
