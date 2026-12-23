package com.korofin.backend.account.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EntityListeners;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import lombok.AllArgsConstructor;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.annotation.CreatedDate;
import org.springframework.data.jpa.domain.support.AuditingEntityListener;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

/**
 * Un asiento individual e inmutable del libro de una {@link Account}: la fuente de verdad de la
 * que se deriva {@link Account#getCurrentBalance()}.
 *
 * <p><b>Libro inmutable:</b> nunca se expone un endpoint de actualización ni de borrado, mismo
 * principio que {@code CardMovement}/{@code DebtPayment}. Corregir un error se hace con un ajuste
 * ({@link AccountMovementType#ADJUSTMENT_IN}/{@link AccountMovementType#ADJUSTMENT_OUT}).
 *
 * <p>{@link #transferId} une las dos patas de un traspaso entre cuentas; es {@code null} en el resto
 * de los tipos. Un traspaso no genera ningún gasto ni ingreso.
 */
@Entity
@Table(name = "account_movements")
@EntityListeners(AuditingEntityListener.class)
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
public class AccountMovement {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "account_id", nullable = false)
    private Account account;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private AccountMovementType type;

    @Column(nullable = false, precision = 15, scale = 2)
    private BigDecimal amount;

    @Column(name = "movement_date", nullable = false)
    private LocalDate date;

    @Column(length = 255)
    private String description;

    @Column(name = "transfer_id")
    private UUID transferId;

    @CreatedDate
    @Column(name = "created_at", updatable = false)
    private Instant createdAt;
}
