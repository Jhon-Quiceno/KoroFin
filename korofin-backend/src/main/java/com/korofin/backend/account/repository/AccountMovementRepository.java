package com.korofin.backend.account.repository;

import com.korofin.backend.account.entity.AccountMovement;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

/**
 * Acceso a persistencia de {@link AccountMovement}. Solo lectura y alta: el libro es inmutable.
 */
public interface AccountMovementRepository extends JpaRepository<AccountMovement, Long> {

    /** Movimientos de una cuenta, el más reciente primero (el id desempata dentro de la misma fecha). */
    Page<AccountMovement> findAllByAccount_IdOrderByDateDescIdDesc(Long accountId, Pageable pageable);
}
