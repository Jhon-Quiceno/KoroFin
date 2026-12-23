package com.korofin.backend;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.korofin.backend.user.dto.RegisterRequest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders;

import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Fase 4: el resumen y el reporte mensual con el modelo de cuentas. Un traspaso no es gasto ni
 * ingreso, y la tasa de ahorro mide lo aportado a cuentas de ahorro. Requiere Docker corriendo.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class SavingsAwareAnalysisIntegrationTest implements PostgresContainerSupport {

    private static final LocalDate TODAY = LocalDate.now();
    private static final List<String> SUMMARY_ENDPOINTS = List.of("/api/analysis/summary", "/api/reports/monthly");

    @Autowired
    private MockMvc mockMvc;

    private final ObjectMapper objectMapper = new ObjectMapper();

    @Test
    void withoutSavingsAccountsTheRateIsStillIncomeMinusExpense() throws Exception {
        String token = registerUser();
        long bank = createAccount(token, "BANK", "0");
        addIncome(token, "1000000", TODAY, bank);
        addExpense(token, "400000", bank);

        for (String endpoint : SUMMARY_ENDPOINTS) {
            JsonNode summary = get(token, endpoint);
            assertAmount(summary.get("savingsRate"), "60");
            assertThat(summary.get("savedInAccounts").isNull()).isTrue();
        }
    }

    @Test
    void withSavingsAccountsTheRateMeasuresNetContributionsAndTransfersAreNeitherIncomeNorExpense() throws Exception {
        String token = registerUser();
        long bank = createAccount(token, "BANK", "0");
        // El saldo inicial ya existía: no es un aporte de este mes.
        long savings = createAccount(token, "SAVINGS", "9000000");
        addIncome(token, "1000000", TODAY, bank);
        transfer(token, bank, savings, "300000");
        addExpense(token, "50000", savings);

        for (String endpoint : SUMMARY_ENDPOINTS) {
            JsonNode summary = get(token, endpoint);
            assertAmount(summary.get("totalIncome"), "1000000");
            assertAmount(summary.get("totalExpense"), "50000");
            assertAmount(summary.get("totalSavings"), "950000");
            assertAmount(summary.get("savedInAccounts"), "250000");
            assertAmount(summary.get("savingsRate"), "25");
        }
    }

    @Test
    void movingMoneyBetweenSavingsAccountsOrVoidingAContributionSavesNothing() throws Exception {
        String token = registerUser();
        long trip = createAccount(token, "SAVINGS", "500000");
        long house = createAccount(token, "SAVINGS", "0");
        addIncome(token, "1000000", TODAY, null);
        transfer(token, trip, house, "200000");
        long incomeId = create(token, "/api/incomes", """
                {"amount": 70000, "date": "%s", "accountId": %d}
                """.formatted(TODAY, trip));
        mockMvc.perform(post("/api/incomes/" + incomeId + "/void").header("Authorization", "Bearer " + token))
                .andExpect(status().isNoContent());

        JsonNode summary = get(token, "/api/analysis/summary");
        assertAmount(summary.get("savedInAccounts"), "0");
        assertAmount(summary.get("savingsRate"), "0");
    }

    @Test
    void contributionsOfOtherMonthsAndOtherUsersDoNotCount() throws Exception {
        String other = registerUser();
        addIncome(other, "80000", TODAY, createAccount(other, "SAVINGS", "0"));
        String token = registerUser();
        long savings = createAccount(token, "SAVINGS", "0");
        addIncome(token, "40000", TODAY.withDayOfMonth(1).minusDays(1), savings);
        addIncome(token, "100000", TODAY, savings);

        assertAmount(get(token, "/api/analysis/summary").get("savedInAccounts"), "100000");
    }

    @Test
    void anExtremeRateIsCappedInsteadOfBreakingTheSummary() throws Exception {
        String token = registerUser();
        addIncome(token, "1", TODAY, null);
        addExpense(token, "5000000", null);

        assertAmount(get(token, "/api/analysis/summary").get("savingsRate"), "-9999.99");
    }

    // ----- Utilidades -----

    private long create(String token, String path, String json) throws Exception {
        MvcResult result = mockMvc.perform(post(path)
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json))
                .andExpect(status().isCreated())
                .andReturn();
        return read(result).get("id").asLong();
    }

    private void addIncome(String token, String amount, LocalDate date, Long accountId) throws Exception {
        create(token, "/api/incomes", """
                {"amount": %s, "date": "%s", "accountId": %s}
                """.formatted(amount, date, accountId));
    }

    private long addExpense(String token, String amount, Long accountId) throws Exception {
        return create(token, "/api/expenses", """
                {"amount": %s, "date": "%s", "paymentMethod": "CASH", "accountId": %s}
                """.formatted(amount, TODAY, accountId));
    }

    private void transfer(String token, long from, long to, String amount) throws Exception {
        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"fromAccountId": %d, "toAccountId": %d, "amount": %s, "date": "%s"}
                                """.formatted(from, to, amount, TODAY)))
                .andExpect(status().isCreated());
    }

    private JsonNode get(String token, String path) throws Exception {
        MvcResult result = mockMvc.perform(MockMvcRequestBuilders.get(path)
                        .queryParam("month", String.valueOf(TODAY.getMonthValue()))
                        .queryParam("year", String.valueOf(TODAY.getYear()))
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn();
        return read(result);
    }

    private static void assertAmount(JsonNode node, String expected) {
        assertThat(node.decimalValue()).isEqualByComparingTo(expected);
    }

    private long createAccount(String token, String type, String initialBalance) throws Exception {
        return create(token, "/api/accounts", """
                {"name": "Cuenta", "type": "%s", "initialBalance": %s}
                """.formatted(type, initialBalance));
    }

    private String registerUser() throws Exception {
        RegisterRequest request = new RegisterRequest(
                "Savings User", "savings-" + UUID.randomUUID() + "@korofin.com", "Password123");
        MvcResult result = mockMvc.perform(post("/api/users/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isCreated())
                .andReturn();
        return read(result).get("accessToken").asText();
    }

    private JsonNode read(MvcResult result) throws Exception {
        return objectMapper.readTree(result.getResponse().getContentAsString());
    }

}
