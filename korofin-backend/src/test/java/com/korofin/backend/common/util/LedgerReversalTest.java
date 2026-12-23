package com.korofin.backend.common.util;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class LedgerReversalTest {

    @Test
    void namesTheOriginalMovement() {
        assertThat(LedgerReversal.describe("Mercado")).isEqualTo("Anulación: Mercado");
    }

    @Test
    void worksWithoutDescription() {
        assertThat(LedgerReversal.describe(null)).isEqualTo("Anulación");
        assertThat(LedgerReversal.describe("  ")).isEqualTo("Anulación");
    }

    @Test
    void fitsTheColumnEvenWithTheLongestDescription() {
        assertThat(LedgerReversal.describe("x".repeat(255))).hasSize(255).startsWith("Anulación: x");
    }
}
