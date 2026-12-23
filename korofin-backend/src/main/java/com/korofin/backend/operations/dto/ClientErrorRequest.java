package com.korofin.backend.operations.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/**
 * Fallo inesperado de la app. A propósito no lleva el mensaje de la excepción: podría contener datos
 * financieros del usuario.
 *
 * @param type  clase de la excepción
 * @param stack traza de llamadas, recortada por la app
 */
public record ClientErrorRequest(
        @NotBlank @Size(max = 120) String type,
        @Size(max = 8000) String stack,
        @Size(max = 40) String appVersion,
        @Size(max = 40) String platform
) {
}
