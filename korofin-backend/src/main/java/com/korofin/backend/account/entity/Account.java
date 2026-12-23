package com.korofin.backend.account.entity;

import com.korofin.backend.user.entity.User;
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
import org.hibernate.annotations.DynamicUpdate;
import org.springframework.data.annotation.CreatedDate;
import org.springframework.data.annotation.LastModifiedDate;
import org.springframework.data.jpa.domain.support.AuditingEntityListener;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;

/**
 * Un lugar donde el usuario tiene dinero: efectivo, cuenta bancaria, tarjeta débito o ahorro (con
 * meta opcional). Espejo estructural de {@code CreditCard}/{@code Debt}.
 *
 * <p>{@link #currentBalance} es la suma cacheada de los {@link AccountMovement} de la cuenta y solo
 * cambia por los {@code UPDATE} atómicos de {@code AccountRepository}, nunca sobrescribiéndolo
 * desde Java. {@link DynamicUpdate} es parte de esa garantía: al editar el nombre o el banco, el
 * {@code UPDATE} de Hibernate solo incluye las columnas modificadas y no pisa con un valor obsoleto
 * el saldo que un movimiento concurrente acaba de mover.
 *
 * <p>{@link #targetAmount} y {@link #targetDate} (la meta) solo aplican a {@link AccountType#SAVINGS}.
 */
@Entity
@Table(name = "accounts")
@EntityListeners(AuditingEntityListener.class)
@DynamicUpdate
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
public class Account {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Column(nullable = false, length = 100)
    private String name;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private AccountType type;

    @Column(length = 100)
    private String bank;

    @Column(name = "last_four", length = 4)
    private String lastFour;

    @Column(name = "current_balance", nullable = false, precision = 15, scale = 2)
    private BigDecimal currentBalance = BigDecimal.ZERO;

    @Column(name = "target_amount", precision = 15, scale = 2)
    private BigDecimal targetAmount;

    @Column(name = "target_date")
    private LocalDate targetDate;

    @Column(nullable = false)
    private boolean archived;

    @CreatedDate
    @Column(name = "created_at", updatable = false)
    private Instant createdAt;

    @LastModifiedDate
    @Column(name = "updated_at")
    private Instant updatedAt;
}
