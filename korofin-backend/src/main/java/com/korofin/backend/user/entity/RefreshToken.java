package com.korofin.backend.user.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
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

import java.time.Instant;
import java.util.UUID;

/**
 * Refresh token emitido a un usuario. Se rota en cada uso ({@code RefreshTokenService#rotate}):
 * el token presentado se revoca y se crea uno nuevo, identificado por {@link #tokenId} (el claim
 * {@code jti} del JWT).
 */
@Entity
@Table(name = "refresh_tokens")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
public class RefreshToken {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "token_id", nullable = false, unique = true)
    private UUID tokenId;

    /**
     * Identifica la cadena de rotación de una sesión de login: el primer token de una sesión
     * genera un {@code familyId} nuevo (ver {@code RefreshTokenService#createForUser}) y cada
     * rotación posterior lo propaga al token nuevo. Permite invalidar toda la sesión de una sola
     * vez si se detecta reuso de un token ya rotado (indicio de robo).
     */
    @Column(name = "family_id", nullable = false)
    private UUID familyId;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Column(name = "token_hash", nullable = false, unique = true, length = 120)
    private String tokenHash;

    @Column(name = "expires_at", nullable = false)
    private Instant expiresAt;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "revoked_at")
    private Instant revokedAt;

    /**
     * Momento en que este token fue revocado específicamente por una rotación (no por logout ni
     * por revocación de familia); habilita el margen de gracia ante reintentos concurrentes.
     */
    @Column(name = "rotated_at")
    private Instant rotatedAt;

    /**
     * Si {@code true}, la sesión se considera "recordada" por el usuario (opt-in explícito al
     * hacer login) y se propaga al token rotado en cada refresh, para que la elección hecha al
     * loguearse sobreviva toda la cadena de rotaciones.
     */
    @Column(name = "remember_me", nullable = false)
    private boolean rememberMe;
}
