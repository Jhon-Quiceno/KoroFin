package com.korofin.backend;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.korofin.backend.user.dto.RegisterRequest;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

import java.time.LocalDate;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.containsString;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Fases 6, 9 y 10: exportar cuentas, reportar fallos de la app y saber qué versión está publicada. */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@TestPropertySource(properties = "RENDER_GIT_COMMIT=0123456789abcdef")
@ExtendWith(OutputCaptureExtension.class)
class OperationsIntegrationTest implements PostgresContainerSupport {

    private static final LocalDate TODAY = LocalDate.now();

    @Autowired
    private MockMvc mockMvc;

    private final ObjectMapper objectMapper = new ObjectMapper();

    @Test
    void theDeployedCommitIsPublicSoADeployCanBeVerified() throws Exception {
        mockMvc.perform(get("/api/version")).andExpect(status().isOk())
                .andExpect(jsonPath("$.commit").value("0123456"));
    }

    @Test
    void theAccountLedgerIsExportedForTheRangeAndOnlyForItsOwner() throws Exception {
        String token = registerUser();
        long bank = createAccount(token, "Nómina, principal", "1000");
        long savings = createAccount(token, "=Ahorro", "0");
        call(token, "/api/accounts/transfers", """
                {"fromAccountId": %d, "toAccountId": %d, "amount": 250.5, "date": "%s", "description": "Mes"}
                """.formatted(bank, savings, TODAY)).andExpect(status().isCreated());
        createAccount(registerUser(), "Cuenta ajena", "77777");

        String csv = export(token, TODAY, TODAY)
                .andExpect(status().isOk())
                .andExpect(header().string("Content-Disposition", containsString("korofin-cuentas-")))
                .andExpect(content().contentTypeCompatibleWith("text/csv"))
                .andReturn().getResponse().getContentAsString();

        assertThat(csv).startsWith("Fecha,Cuenta,Tipo,Descripción,Entrada,Salida\r\n");
        assertThat(csv).contains(TODAY + ",\"Nómina, principal\",Ajuste a favor,Saldo inicial,1000.00,\r\n");
        assertThat(csv).contains(TODAY + ",\"Nómina, principal\",Traspaso enviado,Mes,,250.50\r\n");
        assertThat(csv).contains(TODAY + ",'=Ahorro,Traspaso recibido,Mes,250.50,\r\n");
        assertThat(csv).doesNotContain("Cuenta ajena");

        String yesterday = export(token, TODAY.minusDays(2), TODAY.minusDays(1))
                .andReturn().getResponse().getContentAsString();
        assertThat(yesterday).isEqualTo("Fecha,Cuenta,Tipo,Descripción,Entrada,Salida\r\n");
    }

    @Test
    void aClientErrorIsLoggedOnOneLineAndNeedsASession(CapturedOutput output) throws Exception {
        String body = """
                {"type": "RangeError", "stack": "#0 main\\n2026 FALSO ERROR inyectado", "appVersion": "1.0.0", "platform": "android"}
                """;
        mockMvc.perform(post("/api/client-errors").contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isForbidden());

        call(registerUser(), "/api/client-errors", body).andExpect(status().isNoContent());

        assertThat(output.getOut().lines().filter(line -> line.contains("client_error")))
                .singleElement().asString()
                .contains("RangeError", "#0 main | 2026 FALSO ERROR inyectado", "android");
    }

    @Test
    void aClientErrorWithoutTypeOrTooLongIsRejected() throws Exception {
        String token = registerUser();
        call(token, "/api/client-errors", "{\"stack\": \"x\"}").andExpect(status().isBadRequest());
        call(token, "/api/client-errors", "{\"type\": \"E\", \"stack\": \"" + "x".repeat(8001) + "\"}")
                .andExpect(status().isBadRequest());
    }

    private ResultActions export(String token, LocalDate from, LocalDate to) throws Exception {
        return mockMvc.perform(get("/api/accounts/export")
                .queryParam("from", from.toString()).queryParam("to", to.toString())
                .header("Authorization", "Bearer " + token));
    }

    private long createAccount(String token, String name, String balance) throws Exception {
        return objectMapper.readTree(call(token, "/api/accounts", """
                {"name": "%s", "type": "BANK", "initialBalance": %s}
                """.formatted(name, balance)).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString()).get("id").asLong();
    }

    private ResultActions call(String token, String path, String json) throws Exception {
        return mockMvc.perform(post(path).header("Authorization", "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON).content(json));
    }

    private String registerUser() throws Exception {
        RegisterRequest request = new RegisterRequest("Ops", "ops-" + UUID.randomUUID() + "@korofin.com", "Password123");
        return objectMapper.readTree(mockMvc.perform(post("/api/users/register")
                        .contentType(MediaType.APPLICATION_JSON).content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString()).get("accessToken").asText();
    }
}
