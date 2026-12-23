package com.korofin.backend.account.controller;

import com.korofin.backend.account.dto.AccountRequest;
import com.korofin.backend.account.dto.AccountResponse;
import com.korofin.backend.account.dto.AccountUpdateRequest;
import com.korofin.backend.account.service.AccountService;
import jakarta.validation.Valid;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.web.PageableDefault;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * Endpoints REST de las cuentas del usuario actual.
 *
 * <p>No hay {@code DELETE}: una cuenta con historial se archiva ({@code PUT} con
 * {@code archived=true}, solo con saldo cero). {@code PUT} recibe un {@link AccountUpdateRequest}
 * que no puede cambiar ni el tipo ni el saldo (ver el Javadoc del DTO).
 */
@RestController
@RequestMapping("/api/accounts")
public class AccountController {

    private final AccountService accountService;

    public AccountController(AccountService accountService) {
        this.accountService = accountService;
    }

    @GetMapping
    public ResponseEntity<Page<AccountResponse>> getAccounts(
            @RequestParam(name = "includeArchived", defaultValue = "false") boolean includeArchived,
            @PageableDefault(size = 20, sort = "createdAt", direction = Sort.Direction.DESC) Pageable pageable
    ) {
        return ResponseEntity.ok(accountService.getAccounts(includeArchived, pageable));
    }

    @GetMapping("/{id}")
    public ResponseEntity<AccountResponse> getAccount(@PathVariable("id") Long accountId) {
        return ResponseEntity.ok(accountService.getAccount(accountId));
    }

    @PostMapping
    public ResponseEntity<AccountResponse> createAccount(@Valid @RequestBody AccountRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED).body(accountService.createAccount(request));
    }

    @PutMapping("/{id}")
    public ResponseEntity<AccountResponse> updateAccount(
            @PathVariable("id") Long accountId,
            @Valid @RequestBody AccountUpdateRequest request
    ) {
        return ResponseEntity.ok(accountService.updateAccount(accountId, request));
    }
}
