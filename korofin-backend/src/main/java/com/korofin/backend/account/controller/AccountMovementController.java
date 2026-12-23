package com.korofin.backend.account.controller;

import com.korofin.backend.account.dto.AccountAdjustmentRequest;
import com.korofin.backend.account.dto.AccountMovementResponse;
import com.korofin.backend.account.dto.TransferRequest;
import com.korofin.backend.account.dto.TransferResponse;
import com.korofin.backend.account.service.AccountMovementService;
import jakarta.validation.Valid;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.web.PageableDefault;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Endpoints REST del libro de las cuentas del usuario actual: movimientos, ajustes manuales y
 * traspasos.
 *
 * <p>El tipo del asiento lo decide el servidor según el endpoint (un ajuste es siempre
 * {@code ADJUSTMENT_*}, un traspaso siempre {@code TRANSFER_*}); los depósitos y retiros solo nacen
 * al crear un ingreso o un gasto con {@code accountId}. No existe endpoint de actualización ni de
 * borrado: el libro es inmutable.
 */
@RestController
@RequestMapping("/api/accounts")
public class AccountMovementController {

    private final AccountMovementService accountMovementService;

    public AccountMovementController(AccountMovementService accountMovementService) {
        this.accountMovementService = accountMovementService;
    }

    @GetMapping("/{accountId}/movements")
    public ResponseEntity<Page<AccountMovementResponse>> getMovements(
            @PathVariable("accountId") Long accountId,
            @PageableDefault(size = 20) Pageable pageable
    ) {
        return ResponseEntity.ok(accountMovementService.getMovements(accountId, pageable));
    }

    @PostMapping("/{accountId}/adjustments")
    public ResponseEntity<AccountMovementResponse> createAdjustment(
            @PathVariable("accountId") Long accountId,
            @Valid @RequestBody AccountAdjustmentRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(accountMovementService.createAdjustment(accountId, request));
    }

    @PostMapping("/transfers")
    public ResponseEntity<TransferResponse> createTransfer(@Valid @RequestBody TransferRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED).body(accountMovementService.createTransfer(request));
    }
}
