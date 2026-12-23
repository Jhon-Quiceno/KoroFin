package com.korofin.backend.common.util;

import java.io.IOException;
import java.io.Writer;
import java.util.List;
import java.util.stream.Collectors;

/**
 * Escribe filas CSV sin librería de terceros, con dos protecciones:
 * <ul>
 *   <li>Escapado RFC4180: comillas dobladas cuando el valor tiene coma, comilla o salto de línea.</li>
 *   <li><b>Neutralización de CSV injection (CWE-1236):</b> a un campo que empieza con {@code =},
 *       {@code +}, {@code -}, {@code @}, tabulador o retorno se le antepone una comilla simple, para que Excel/Sheets no lo
 *       ejecute como fórmula. Por eso las cifras deben escribirse sin signo.</li>
 * </ul>
 */
public final class CsvWriter {

    private final Writer writer;

    public CsvWriter(Writer writer) {
        this.writer = writer;
    }

    public void writeRow(List<String> fields) throws IOException {
        writer.write(fields.stream().map(CsvWriter::escape).collect(Collectors.joining(",")));
        writer.write("\r\n");
    }

    private static String escape(String rawValue) {
        String value = neutralizeFormula(rawValue == null ? "" : rawValue);
        if (value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r")) {
            return "\"" + value.replace("\"", "\"\"") + "\"";
        }
        return value;
    }

    private static String neutralizeFormula(String value) {
        return !value.isEmpty() && "=+-@\t\r".indexOf(value.charAt(0)) >= 0 ? "'" + value : value;
    }
}
