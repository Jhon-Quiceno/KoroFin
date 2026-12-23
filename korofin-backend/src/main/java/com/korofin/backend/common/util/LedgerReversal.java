package com.korofin.backend.common.util;

/** Texto común de los asientos inversos que escribe una anulación en cualquier libro. */
public final class LedgerReversal {

    private static final int MAX_LENGTH = 255;

    private LedgerReversal() {
    }

    /** "Anulación: {descripción original}", recortado al largo de la columna. */
    public static String describe(String original) {
        String text = original == null || original.isBlank() ? "Anulación" : "Anulación: " + original;
        return text.length() <= MAX_LENGTH ? text : text.substring(0, MAX_LENGTH);
    }
}
