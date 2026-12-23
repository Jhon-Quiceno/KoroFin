package com.korofin.backend;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.korofin.backend.common.security.JwtService;
import com.korofin.backend.user.dto.RegisterRequest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Integración de punta a punta (controller -> service -> repository -> Postgres real) del vínculo
 * gasto <-> tarjeta/deuda de la fase 1: el asiento se enlaza al MISMO gasto, nunca se crea un
 * segundo, y una falla de cupo/saldo revierte también el gasto (transacción única). Requiere
 * Docker corriendo.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class ExpenseLedgerLinkIntegrationTest implements PostgresContainerSupport {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JdbcTemplate jdbcTemplate;

    @Autowired
    private JwtService jwtService;

    private final ObjectMapper objectMapper = new ObjectMapper();

    @Test
    void expenseWithCardIdRaisesTheBalanceAndCreatesOneMovementLinkedToTheSingleExpense() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long cardId = createCard(token, "5000000");
        String date = LocalDate.now().toString();

        MvcResult result = mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("300000", "TV", date, "CREDIT_CARD", "\"cardId\": " + cardId + ", \"installmentCount\": 3")))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.cardMovementId").isNumber())
                .andExpect(jsonPath("$.debtPaymentId").doesNotExist())
                .andReturn();
        JsonNode body = objectMapper.readTree(result.getResponse().getContentAsString());

        assertThat(balanceOf(cardId)).isEqualByComparingTo("300000");
        assertThat(count("SELECT count(*) FROM card_movements WHERE card_id = ?", cardId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM installment_plans p JOIN card_movements m ON m.id = p.movement_id WHERE m.card_id = ?", cardId))
                .isEqualTo(1);
        // Un solo gasto del usuario y es el enlazado al movimiento.
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ? AND card_movement_id = ?",
                userId, body.get("cardMovementId").asLong())).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ? AND id = ?", userId, body.get("id").asLong()))
                .isEqualTo(1);
    }

    @Test
    void expenseWithDebtIdLowersTheDebtAndCreatesOnePaymentLinkedToTheSingleExpense() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long debtId = createDebt(token, "1000000");

        MvcResult result = mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("200000", "Cuota", LocalDate.now().toString(), "TRANSFER", "\"debtId\": " + debtId)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.debtPaymentId").isNumber())
                .andExpect(jsonPath("$.cardMovementId").doesNotExist())
                .andReturn();
        JsonNode body = objectMapper.readTree(result.getResponse().getContentAsString());

        assertThat(remainingOf(debtId)).isEqualByComparingTo("800000");
        assertThat(count("SELECT count(*) FROM debt_payments WHERE debt_id = ?", debtId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ? AND debt_payment_id = ?",
                userId, body.get("debtPaymentId").asLong())).isEqualTo(1);
    }

    @Test
    void expenseOverTheCardLimitIsRejectedAndLeavesNoOrphanExpense() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long cardId = createCard(token, "100000");

        mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("900000", "TV", LocalDate.now().toString(), "CREDIT_CARD", "\"cardId\": " + cardId)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La compra supera el cupo disponible de la tarjeta"));

        assertThat(balanceOf(cardId)).isEqualByComparingTo("0");
        assertThat(count("SELECT count(*) FROM card_movements WHERE card_id = ?", cardId)).isZero();
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isZero();
    }

    @Test
    void expenseOverTheDebtBalanceIsRejectedAndLeavesNoOrphanExpense() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long debtId = createDebt(token, "100000");

        mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("500000", "Cuota", LocalDate.now().toString(), "CASH", "\"debtId\": " + debtId)))
                .andExpect(status().isBadRequest());

        assertThat(remainingOf(debtId)).isEqualByComparingTo("100000");
        assertThat(count("SELECT count(*) FROM debt_payments WHERE debt_id = ?", debtId)).isZero();
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isZero();
    }

    @Test
    void cardOfAnotherUserReturns404AndLeavesNoExpense() throws Exception {
        String owner = registerUser();
        String intruder = registerUser();
        long intruderId = userIdOf(intruder);
        long cardId = createCard(owner, "5000000");

        mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(intruder))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("1000", "x", LocalDate.now().toString(), "CREDIT_CARD", "\"cardId\": " + cardId)))
                .andExpect(status().isNotFound());

        assertThat(balanceOf(cardId)).isEqualByComparingTo("0");
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", intruderId)).isZero();
    }

    @Test
    void deletingALinkedExpenseReturns409AndKeepsBalanceAndRows() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long cardId = createCard(token, "5000000");
        long expenseId = createCardExpense(token, cardId, "250000");

        mockMvc.perform(delete("/api/expenses/" + expenseId).header("Authorization", bearer(token)))
                .andExpect(status().isConflict());

        assertThat(balanceOf(cardId)).isEqualByComparingTo("250000");
        assertThat(count("SELECT count(*) FROM card_movements WHERE card_id = ?", cardId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isEqualTo(1);
    }

    @Test
    void updatingTheAmountOfALinkedExpenseReturns409ButTheDescriptionIsEditable() throws Exception {
        String token = registerUser();
        long cardId = createCard(token, "5000000");
        long expenseId = createCardExpense(token, cardId, "250000");
        String date = LocalDate.now().toString();

        mockMvc.perform(put("/api/expenses/" + expenseId)
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("999", "Mercado", date, "CREDIT_CARD", "\"cardId\": " + cardId)))
                .andExpect(status().isConflict());

        // Misma cantidad: solo cambia la descripcion; el cardId del PUT se ignora (no crea otro asiento).
        mockMvc.perform(put("/api/expenses/" + expenseId)
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("250000", "Mercado editado", date, "CREDIT_CARD", "\"cardId\": " + cardId)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.description").value("Mercado editado"))
                .andExpect(jsonPath("$.cardMovementId").isNumber());

        assertThat(balanceOf(cardId)).isEqualByComparingTo("250000");
        assertThat(count("SELECT count(*) FROM card_movements WHERE card_id = ?", cardId)).isEqualTo(1);
    }

    @Test
    void creditCardExpenseWithoutCardIdRemainsAnOrdinaryExpense() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);

        mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("5000", "Legacy", LocalDate.now().toString(), "CREDIT_CARD", null)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.cardMovementId").doesNotExist());

        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isEqualTo(1);
    }

    @Test
    void theLegacyPurchaseEndpointStillCreatesItsOwnSingleDerivedExpense() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long cardId = createCard(token, "5000000");

        mockMvc.perform(post("/api/cards/" + cardId + "/purchases")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"amount\": 40000, \"description\": \"Mercado\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.expenseId").isNumber());

        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ? AND card_movement_id IS NOT NULL", userId))
                .isEqualTo(1);
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isEqualTo(1);
        assertThat(balanceOf(cardId)).isEqualByComparingTo("40000");
    }

    private long createCardExpense(String token, long cardId, String amount) throws Exception {
        String body = mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson(amount, "Mercado", LocalDate.now().toString(), "CREDIT_CARD", "\"cardId\": " + cardId)))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return objectMapper.readTree(body).get("id").asLong();
    }

    private long createCard(String token, String limit) throws Exception {
        String body = mockMvc.perform(post("/api/cards")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"Visa\", \"franchise\": \"VISA\", \"creditLimit\": " + limit
                                + ", \"monthlyRate\": 0.02, \"cutoffDay\": 15, \"paymentDueDay\": 5}"))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return objectMapper.readTree(body).get("id").asLong();
    }

    private long createDebt(String token, String total) throws Exception {
        String body = mockMvc.perform(post("/api/debts")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"Préstamo\", \"totalAmount\": " + total + "}"))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return objectMapper.readTree(body).get("id").asLong();
    }

    private String expenseJson(String amount, String description, String date, String method, String extra) {
        return "{\"amount\": " + amount + ", \"description\": \"" + description + "\", \"date\": \"" + date
                + "\", \"paymentMethod\": \"" + method + "\"" + (extra != null ? ", " + extra : "") + "}";
    }

    /** Registra un usuario con correo único y devuelve su access token. */
    private String registerUser() throws Exception {
        String email = "link-" + UUID.randomUUID() + "@korofin.dev";
        String body = mockMvc.perform(post("/api/users/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RegisterRequest("Link", email, "secret123"))))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return objectMapper.readTree(body).get("accessToken").asText();
    }

    private long userIdOf(String accessToken) {
        return Long.parseLong(jwtService.parseAccessToken(accessToken).getSubject());
    }

    private String bearer(String token) {
        return "Bearer " + token;
    }

    private BigDecimal balanceOf(long cardId) {
        return jdbcTemplate.queryForObject("SELECT current_balance FROM credit_cards WHERE id = ?", BigDecimal.class, cardId);
    }

    private BigDecimal remainingOf(long debtId) {
        return jdbcTemplate.queryForObject("SELECT remaining_amount FROM debts WHERE id = ?", BigDecimal.class, debtId);
    }

    private long count(String sql, Object... args) {
        Long result = jdbcTemplate.queryForObject(sql, Long.class, args);
        return result == null ? 0 : result;
    }
}
