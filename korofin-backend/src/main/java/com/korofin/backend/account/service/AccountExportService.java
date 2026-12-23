package com.korofin.backend.account.service;

import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.account.entity.AccountMovementType;
import com.korofin.backend.account.repository.AccountMovementRepository;
import com.korofin.backend.common.security.SecurityUtils;
import com.korofin.backend.common.util.CsvWriter;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.io.IOException;
import java.io.StringWriter;
import java.io.UncheckedIOException;
import java.time.LocalDate;
import java.util.List;

/** Exporta a CSV el libro de todas las cuentas del usuario actual. El archivo no se guarda. */
@Service
public class AccountExportService {

    private static final List<String> HEADER =
            List.of("Fecha", "Cuenta", "Tipo", "Descripción", "Entrada", "Salida");

    private final AccountMovementRepository accountMovementRepository;

    public AccountExportService(AccountMovementRepository accountMovementRepository) {
        this.accountMovementRepository = accountMovementRepository;
    }

    @Transactional(readOnly = true)
    public String exportCsv(LocalDate from, LocalDate to) {
        StringWriter out = new StringWriter();
        CsvWriter csv = new CsvWriter(out);
        try {
            csv.writeRow(HEADER);
            for (AccountMovement movement : accountMovementRepository.findLedgerByUserAndPeriod(
                    SecurityUtils.getCurrentUserId(), from, to)) {
                String amount = movement.getAmount().toPlainString();
                boolean credit = movement.getType().isCredit();
                csv.writeRow(List.of(
                        movement.getDate().toString(),
                        movement.getAccount().getName(),
                        label(movement.getType()),
                        movement.getDescription() == null ? "" : movement.getDescription(),
                        credit ? amount : "",
                        credit ? "" : amount
                ));
            }
        } catch (IOException ex) {
            throw new UncheckedIOException(ex);
        }
        return out.toString();
    }

    /** Mismos textos que muestra la app. */
    private static String label(AccountMovementType type) {
        return switch (type) {
            case DEPOSIT -> "Ingreso";
            case WITHDRAWAL -> "Gasto";
            case TRANSFER_IN -> "Traspaso recibido";
            case TRANSFER_OUT -> "Traspaso enviado";
            case ADJUSTMENT_IN -> "Ajuste a favor";
            case ADJUSTMENT_OUT -> "Ajuste en contra";
            case REVERSAL_IN -> "Gasto anulado";
            case REVERSAL_OUT -> "Ingreso anulado";
        };
    }
}
