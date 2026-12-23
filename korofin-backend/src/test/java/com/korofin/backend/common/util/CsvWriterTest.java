package com.korofin.backend.common.util;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.io.IOException;
import java.io.StringWriter;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class CsvWriterTest {

    @ParameterizedTest
    @ValueSource(strings = {"=1+1", "+1", "-1", "@SUM(A1)", "\t=1+1", "\r=1+1"})
    void aFieldThatASpreadsheetCouldRunIsNeutralized(String value) throws IOException {
        StringWriter out = new StringWriter();
        new CsvWriter(out).writeRow(List.of(value));
        assertThat(out.toString().replaceFirst("^\"", "")).startsWith("'");
    }

    @ParameterizedTest
    @ValueSource(strings = {"Mercado", "a=b", "2026-12-01", "1500.00"})
    void ordinaryTextIsUntouched(String value) throws IOException {
        StringWriter out = new StringWriter();
        new CsvWriter(out).writeRow(List.of(value));
        assertThat(out).hasToString(value + "\r\n");
    }
}
