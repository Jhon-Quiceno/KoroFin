package com.korofin.backend.operations.controller;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

/**
 * Qué commit está respondiendo. Es pública y no toca la base de datos: la usa el workflow que
 * comprueba cada despliegue, porque Render puede marcar uno como publicado y seguir sirviendo el
 * anterior. {@code RENDER_GIT_COMMIT} lo define Render.
 */
@RestController
public class VersionController {

    private static final int SHORT_LENGTH = 7;

    private final String commit;

    public VersionController(@Value("${RENDER_GIT_COMMIT:desconocido}") String commit) {
        this.commit = commit.length() > SHORT_LENGTH && !"desconocido".equals(commit)
                ? commit.substring(0, SHORT_LENGTH)
                : commit;
    }

    @GetMapping("/api/version")
    public Map<String, String> version() {
        return Map.of("commit", commit);
    }
}
