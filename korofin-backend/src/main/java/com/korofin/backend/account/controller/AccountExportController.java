package com.korofin.backend.account.controller;

import com.korofin.backend.account.service.AccountExportService;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;

/** Descarga en CSV del libro de las cuentas del usuario actual. */
@RestController
public class AccountExportController {

    private static final MediaType CSV = new MediaType("text", "csv", StandardCharsets.UTF_8);

    private final AccountExportService accountExportService;

    public AccountExportController(AccountExportService accountExportService) {
        this.accountExportService = accountExportService;
    }

    @GetMapping("/api/accounts/export")
    public ResponseEntity<String> export(
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to
    ) {
        return ResponseEntity.ok()
                .contentType(CSV)
                .header(HttpHeaders.CONTENT_DISPOSITION,
                        "attachment; filename=\"korofin-cuentas-" + from + "_a_" + to + ".csv\"")
                .body(accountExportService.exportCsv(from, to));
    }
}
