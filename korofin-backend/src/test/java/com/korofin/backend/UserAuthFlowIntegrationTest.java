package com.korofin.backend;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.korofin.backend.user.dto.LoginRequest;
import com.korofin.backend.user.dto.RefreshRequest;
import com.korofin.backend.user.dto.RegisterRequest;
import com.korofin.backend.user.entity.User;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Test de integración de punta a punta (controller -> service -> repository -> DB real vía
 * Testcontainers) del flujo crítico registro + login + refresh + acceso autenticado, según el
 * plan del backend (sección 15.1) — la única capa que detecta errores de wiring que las capas
 * aisladas (unit tests con mocks) no ven. Requiere Docker Desktop corriendo.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class UserAuthFlowIntegrationTest implements PostgresContainerSupport {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private org.springframework.jdbc.core.JdbcTemplate jdbcTemplate;

    @Autowired
    private com.korofin.backend.common.security.JwtService jwtService;

    private final ObjectMapper objectMapper = new ObjectMapper();

    @Test
    void registerThenLoginThenRefreshThenAccessProtectedEndpoint() throws Exception {
        RegisterRequest registerRequest = new RegisterRequest("Ana", "ana-flow@korofin.dev", "secret123");

        String registerBody = mockMvc.perform(post("/api/users/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(registerRequest)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.accessToken").exists())
                .andExpect(jsonPath("$.refreshToken").exists())
                .andReturn().getResponse().getContentAsString();

        JsonNode registerJson = objectMapper.readTree(registerBody);
        String registerRefreshToken = registerJson.get("refreshToken").asText();

        // El login debe funcionar de forma independiente con las mismas credenciales.
        LoginRequest loginRequest = new LoginRequest("ana-flow@korofin.dev", "secret123", true);
        String loginBody = mockMvc.perform(post("/api/users/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(loginRequest)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.email").value("ana-flow@korofin.dev"))
                .andReturn().getResponse().getContentAsString();

        JsonNode loginJson = objectMapper.readTree(loginBody);
        String accessToken = loginJson.get("accessToken").asText();
        String loginRefreshToken = loginJson.get("refreshToken").asText();
        assertThat(loginRefreshToken).isNotEqualTo(registerRefreshToken);

        // El access token recién emitido debe permitir acceder a un endpoint protegido.
        mockMvc.perform(get("/api/users/preferences").header("Authorization", "Bearer " + accessToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.theme").value("SYSTEM"));

        // El refresh token rota: se emite uno nuevo y el viejo deja de servir.
        String refreshBody = mockMvc.perform(post("/api/users/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RefreshRequest(loginRefreshToken))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        JsonNode refreshJson = objectMapper.readTree(refreshBody);
        assertThat(refreshJson.get("refreshToken").asText()).isNotEqualTo(loginRefreshToken);

        mockMvc.perform(post("/api/users/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RefreshRequest(loginRefreshToken))))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void reusingARotatedRefreshTokenRevokesTheWholeFamilyAndPersistsAfterThe401() throws Exception {
        String registerBody = mockMvc.perform(post("/api/users/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(
                                new RegisterRequest("Dani", "dani-reuse@korofin.dev", "secret123"))))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        String originalToken = objectMapper.readTree(registerBody).get("refreshToken").asText();

        // Rotación legítima: el original queda revocado y el rotado es el token activo de la familia.
        String rotatedBody = mockMvc.perform(post("/api/users/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RefreshRequest(originalToken))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        String rotatedToken = objectMapper.readTree(rotatedBody).get("refreshToken").asText();

        // Fuera del margen de gracia: se simula que la rotación ocurrió hace un minuto.
        backdateRotations();

        // Reuso del token ya rotado (posible robo): 401...
        mockMvc.perform(post("/api/users/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RefreshRequest(originalToken))))
                .andExpect(status().isUnauthorized());

        // ...y la revocación de la familia debe haberse confirmado pese a la excepción: el token
        // rotado (que antes seguía activo por el rollback) ya no sirve.
        mockMvc.perform(post("/api/users/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RefreshRequest(rotatedToken))))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void reusingATokenDoesNotRevokeAnotherSessionOfTheSameUser() throws Exception {
        RegisterRequest registerRequest = new RegisterRequest("Eli", "eli-sessions@korofin.dev", "secret123");
        String registerBody = mockMvc.perform(post("/api/users/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(registerRequest)))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        String sessionA = objectMapper.readTree(registerBody).get("refreshToken").asText();

        String loginBody = mockMvc.perform(post("/api/users/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(
                                new LoginRequest("eli-sessions@korofin.dev", "secret123", true))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        String sessionB = objectMapper.readTree(loginBody).get("refreshToken").asText();

        mockMvc.perform(post("/api/users/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RefreshRequest(sessionA))))
                .andExpect(status().isOk());
        backdateRotations();
        mockMvc.perform(post("/api/users/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RefreshRequest(sessionA))))
                .andExpect(status().isUnauthorized());

        // La familia es la sesión de login: la otra sesión del mismo usuario sigue viva.
        mockMvc.perform(post("/api/users/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RefreshRequest(sessionB))))
                .andExpect(status().isOk());
    }

    @Test
    void reusingATokenWithinTheGraceWindowReturns401ButKeepsTheSessionAlive() throws Exception {
        String registerBody = register("Fran", "fran-grace@korofin.dev");
        String original = objectMapper.readTree(registerBody).get("refreshToken").asText();

        String rotated = objectMapper.readTree(refresh(original, 200)).get("refreshToken").asText();
        refresh(original, 401); // reintento inmediato: dentro del margen

        // La sesión nueva no fue revocada.
        refresh(rotated, 200);
    }

    @Test
    void everyRefreshFailureReturnsTheSameBody() throws Exception {
        String registerBody = register("Gina", "gina-oracle@korofin.dev");
        String original = objectMapper.readTree(registerBody).get("refreshToken").asText();
        refresh(original, 200);
        backdateRotations();

        String reused = refresh(original, 401);
        String malformed = refresh("no-es-un-jwt", 401);
        String unknown = refresh(unknownButValidlySignedToken(), 401);

        assertThat(messageOf(reused)).isEqualTo("Refresh token inválido");
        assertThat(messageOf(malformed)).isEqualTo(messageOf(reused));
        assertThat(messageOf(unknown)).isEqualTo(messageOf(reused));
    }

    @Test
    void twoConcurrentRotationsOfTheSameTokenIssueOnlyOneNewTokenAndDoNotLogOutTheWinner() throws Exception {
        String registerBody = register("Hugo", "hugo-race@korofin.dev");
        String original = objectMapper.readTree(registerBody).get("refreshToken").asText();

        java.util.concurrent.CountDownLatch start = new java.util.concurrent.CountDownLatch(1);
        java.util.concurrent.ExecutorService pool = java.util.concurrent.Executors.newFixedThreadPool(2);
        try {
            java.util.concurrent.Callable<org.springframework.mock.web.MockHttpServletResponse> call = () -> {
                start.await();
                return mockMvc.perform(post("/api/users/refresh")
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(objectMapper.writeValueAsString(new RefreshRequest(original))))
                        .andReturn().getResponse();
            };
            var first = pool.submit(call);
            var second = pool.submit(call);
            start.countDown();
            var responses = java.util.List.of(first.get(30, java.util.concurrent.TimeUnit.SECONDS),
                    second.get(30, java.util.concurrent.TimeUnit.SECONDS));

            var winners = responses.stream().filter(r -> r.getStatus() == 200).toList();
            var losers = responses.stream().filter(r -> r.getStatus() == 401).toList();
            assertThat(winners).hasSize(1);
            assertThat(losers).hasSize(1);

            // El perdedor no cerró la sesión del ganador.
            String winnerToken = objectMapper.readTree(winners.get(0).getContentAsString())
                    .get("refreshToken").asText();
            refresh(winnerToken, 200);
        } finally {
            pool.shutdownNow();
        }
    }

    private String register(String name, String email) throws Exception {
        return mockMvc.perform(post("/api/users/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RegisterRequest(name, email, "secret123"))))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
    }

    private String refresh(String token, int expectedStatus) throws Exception {
        return mockMvc.perform(post("/api/users/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RefreshRequest(token))))
                .andExpect(status().is(expectedStatus))
                .andReturn().getResponse().getContentAsString();
    }

    private String messageOf(String body) throws Exception {
        return objectMapper.readTree(body).get("message").asText();
    }

    /** Un refresh token con firma válida pero cuyo jti no existe en la base. */
    private String unknownButValidlySignedToken() {
        User ghost = new User();
        ghost.setId(999_999L);
        return jwtService.generateRefreshToken(ghost, java.util.UUID.randomUUID());
    }

    /** Simula que las rotaciones ocurrieron hace un minuto (fuera del margen de gracia). */
    private void backdateRotations() {
        jdbcTemplate.update("UPDATE refresh_tokens SET rotated_at = rotated_at - interval '60 seconds'"
                + " WHERE rotated_at IS NOT NULL");
    }

    @Test
    void registeringTheSameEmailTwiceReturns409() throws Exception {
        RegisterRequest request = new RegisterRequest("Bob", "duplicado@korofin.dev", "secret123");

        mockMvc.perform(post("/api/users/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isCreated());

        mockMvc.perform(post("/api/users/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isConflict());
    }

    @Test
    void changingPasswordRevokesOtherRefreshTokens() throws Exception {
        RegisterRequest registerRequest = new RegisterRequest("Carla", "carla-flow@korofin.dev", "secret123");
        String registerBody = mockMvc.perform(post("/api/users/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(registerRequest)))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        JsonNode registerJson = objectMapper.readTree(registerBody);
        String accessToken = registerJson.get("accessToken").asText();
        String refreshToken = registerJson.get("refreshToken").asText();

        mockMvc.perform(put("/api/users/password")
                        .header("Authorization", "Bearer " + accessToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"currentPassword\":\"secret123\",\"newPassword\":\"newSecret456\"}"))
                .andExpect(status().isNoContent());

        mockMvc.perform(post("/api/users/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RefreshRequest(refreshToken))))
                .andExpect(status().isUnauthorized());
    }
}
