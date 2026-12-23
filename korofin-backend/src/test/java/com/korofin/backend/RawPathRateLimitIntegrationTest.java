package com.korofin.backend;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Validación contra un servidor real (puerto aleatorio, sin MockMvc) de la pista de auditoría "límites
 * de login comparados por URI cruda": las grafías no literales de {@code /api/users/login} no deben
 * permitir intentos de contraseña ilimitados. Requiere Docker Desktop.
 *
 * <p>Criterio: con el cupo del login agotado por la ruta literal, ninguna variante puede devolver 401
 * (señal de que llegó al controlador sin contar). Un 429, o un rechazo previo (400/403/404), es correcto.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
@TestPropertySource(properties = {
        "app.rate-limit.login.max-requests=3",
        "app.rate-limit.login.window-seconds=600"
})
class RawPathRateLimitIntegrationTest implements PostgresContainerSupport {

    @org.springframework.boot.test.web.server.LocalServerPort
    private int port;

    private static final String BODY = "{\"email\":\"nadie@korofin.dev\",\"password\":\"clave-incorrecta\"}";

    @Test
    void nonLiteralLoginSpellingsCannotBypassTheAttemptLimit() throws Exception {
        HttpClient client = HttpClient.newHttpClient();

        // Control: la ruta literal responde 401 hasta agotar el cupo y luego 429.
        for (int i = 0; i < 3; i++) {
            assertThat(post(client, "/api/users/login")).isEqualTo(401);
        }
        assertThat(post(client, "/api/users/login")).isEqualTo(429);

        List<String> variants = List.of(
                "/api/users/%6Cogin",
                "/api/users/%6cogin",
                "/api/users/login/",
                "/api/users/LOGIN",
                "/api/users//login",
                "/api/users/login;x=1",
                "/api/users/./login",
                "/api/users/x/../login");
        for (String variant : variants) {
            assertThat(post(client, variant))
                    .as("la variante %s no debe llegar al controlador sin contar", variant)
                    .isNotEqualTo(401);
        }
    }

    private int post(HttpClient client, String rawPath) throws Exception {
        HttpRequest request = HttpRequest.newBuilder(URI.create("http://localhost:" + port + rawPath))
                .header("Content-Type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(BODY))
                .build();
        return client.send(request, HttpResponse.BodyHandlers.discarding()).statusCode();
    }
}
