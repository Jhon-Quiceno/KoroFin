package com.korofin.backend.report.controller;

import com.korofin.backend.common.util.CsvWriter;
import com.korofin.backend.report.dto.MonthlyReportResponse;
import com.korofin.backend.report.dto.MovementResponse;
import com.korofin.backend.report.service.ReportService;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.io.Writer;
import java.time.LocalDate;
import java.time.YearMonth;
import java.util.List;
import java.util.Locale;

/**
 * Endpoints REST de reportes del usuario actual.
 *
 * <p>{@link #export} escribe el CSV con {@link CsvWriter}, que escapa los campos y neutraliza fórmulas.
 */
@RestController
@RequestMapping("/api/reports")
public class ReportController {

    private static final List<String> CSV_HEADER = List.of("Fecha", "Tipo", "Descripción", "Categoría", "Monto");

    private final ReportService reportService;
    private final ObjectMapper objectMapper;

    public ReportController(ReportService reportService, ObjectMapper objectMapper) {
        this.reportService = reportService;
        this.objectMapper = objectMapper;
    }

    @GetMapping("/monthly")
    public ResponseEntity<MonthlyReportResponse> getMonthly(
            @RequestParam(required = false) Integer year,
            @RequestParam(required = false) Integer month
    ) {
        return ResponseEntity.ok(reportService.getMonthlyReport(resolvePeriod(year, month)));
    }

    @GetMapping("/movements")
    public ResponseEntity<List<MovementResponse>> getMovements(
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to
    ) {
        return ResponseEntity.ok(reportService.getMovements(from, to));
    }

    @GetMapping("/export")
    public void export(
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @RequestParam(defaultValue = "csv") String format,
            HttpServletResponse response
    ) throws IOException {
        List<MovementResponse> movements = reportService.getMovements(from, to);
        boolean isJson = "json".equalsIgnoreCase(format);

        response.setHeader("Content-Disposition", buildContentDisposition(isJson ? "json" : "csv", from, to));

        if (isJson) {
            response.setContentType("application/json;charset=UTF-8");
            objectMapper.writeValue(response.getWriter(), movements);
        } else {
            response.setContentType("text/csv;charset=UTF-8");
            writeCsv(movements, response.getWriter());
        }
    }

    private static YearMonth resolvePeriod(Integer year, Integer month) {
        if (year == null || month == null) {
            return YearMonth.now();
        }
        return YearMonth.of(year, month);
    }

    private static String buildContentDisposition(String extension, LocalDate from, LocalDate to) {
        String filename = String.format(Locale.ROOT, "korofin-movimientos-%s_a_%s.%s", from, to, extension);
        return "attachment; filename=\"" + filename + "\"";
    }

    private static void writeCsv(List<MovementResponse> movements, Writer writer) throws IOException {
        CsvWriter csv = new CsvWriter(writer);
        csv.writeRow(CSV_HEADER);
        for (MovementResponse movement : movements) {
            csv.writeRow(List.of(
                    movement.date().toString(),
                    movement.type().name(),
                    movement.description() == null ? "" : movement.description(),
                    movement.categoryName(),
                    movement.amount().toPlainString()
            ));
        }
        writer.flush();
    }
}
