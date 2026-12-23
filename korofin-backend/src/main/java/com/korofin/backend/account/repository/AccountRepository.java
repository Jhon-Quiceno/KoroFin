package com.korofin.backend.account.repository;

import com.korofin.backend.account.entity.Account;
import com.korofin.backend.account.entity.AccountType;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.math.BigDecimal;
import java.util.List;
import java.util.Optional;

/**
 * Acceso a persistencia de {@link Account}, siempre delimitado por dueño.
 *
 * <p>Los {@code @Modifying} de esta interfaz son el único camino por el que
 * {@link Account#getCurrentBalance()} y {@link Account#isArchived()} cambian por un movimiento. Son
 * {@code UPDATE} atómicos condicionales (no lectura-y-luego-escritura) para cerrar la carrera de
 * "lost update" entre operaciones concurrentes sobre la misma cuenta, igual que
 * {@code DebtRepository} y {@code CreditCardRepository}. Todos exigen {@code archived = false}: una
 * cuenta archivada no recibe asientos aunque la verificación previa en memoria sea obsoleta.
 */
public interface AccountRepository extends JpaRepository<Account, Long> {

    Optional<Account> findByIdAndUser_Id(Long id, Long userId);

    Page<Account> findAllByUser_Id(Long userId, Pageable pageable);

    Page<Account> findAllByUser_IdAndArchivedFalse(Long userId, Pageable pageable);

    /** Variante sin paginar para el contexto financiero que se le pasa a la IA. */
    List<Account> findAllByUser_IdAndArchivedFalseOrderByName(Long userId);

    boolean existsByUser_IdAndType(Long userId, AccountType type);

    /**
     * Resta {@code amount} al saldo únicamente si alcanza y la cuenta no está archivada.
     *
     * @return {@code 1} si se aplicó, {@code 0} si el saldo no alcanza (o la cuenta se archivó):
     *         quien llama debe tratarlo como retiro rechazado y no persistir el asiento
     */
    @Modifying(clearAutomatically = true)
    @Query("UPDATE Account a SET a.currentBalance = a.currentBalance - :amount "
            + "WHERE a.id = :id AND a.archived = false AND a.currentBalance >= :amount")
    int decrementBalance(@Param("id") Long id, @Param("amount") BigDecimal amount);

    /**
     * Suma {@code amount} al saldo; no hay tope que validar, solo que la cuenta no esté archivada.
     *
     * @return {@code 1} si se aplicó, {@code 0} si la cuenta está archivada o ya no existe
     */
    @Modifying(clearAutomatically = true)
    @Query("UPDATE Account a SET a.currentBalance = a.currentBalance + :amount "
            + "WHERE a.id = :id AND a.archived = false")
    int incrementBalance(@Param("id") Long id, @Param("amount") BigDecimal amount);

    /**
     * Archiva la cuenta únicamente si su saldo es exactamente cero. La condición va en el
     * {@code WHERE} para que un depósito concurrente no pueda dejar una cuenta archivada con saldo:
     * si el depósito gana, esta operación ve {@code 0} filas; si gana el archivo, el depósito ve
     * {@code 0} filas ({@link #incrementBalance}).
     *
     * <p>{@code flushAutomatically} vuelca antes los cambios pendientes de la misma transacción
     * (nombre, banco, meta) para que el {@code clear} posterior no los descarte.
     *
     * @return {@code 1} si quedó archivada, {@code 0} si el saldo no es cero
     */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("UPDATE Account a SET a.archived = true WHERE a.id = :id AND a.currentBalance = 0")
    int archiveIfEmpty(@Param("id") Long id);
}
