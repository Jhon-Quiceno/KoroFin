package com.korofin.backend.operations.controller;

import com.korofin.backend.common.security.SecurityUtils;
import com.korofin.backend.operations.dto.ClientErrorRequest;
import jakarta.validation.Valid;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/**
 * Recibe los fallos de la app y los deja en el log del servidor, que es donde se consultan (buscar
 * {@code client_error}). No se guardan en la base de datos. Limitada por usuario en
 * {@code RateLimitFilter}.
 */
@RestController
public class ClientErrorController {

    private static final Logger log = LoggerFactory.getLogger(ClientErrorController.class);

    @PostMapping("/api/client-errors")
    public ResponseEntity<Void> report(@Valid @RequestBody ClientErrorRequest request) {
        log.warn("client_error userId={} type={} version={} platform={} stack={}",
                SecurityUtils.getCurrentUserId(), oneLine(request.type()), oneLine(request.appVersion()),
                oneLine(request.platform()), oneLine(request.stack()));
        return ResponseEntity.noContent().build();
    }

    /** Sin saltos de línea ni caracteres de control, para que nadie pueda falsificar otra línea del log. */
    private static String oneLine(String value) {
        return value == null ? "-" : value.strip().replaceAll("\\R", " | ").replaceAll("\\p{Cntrl}", " ");
    }
}
