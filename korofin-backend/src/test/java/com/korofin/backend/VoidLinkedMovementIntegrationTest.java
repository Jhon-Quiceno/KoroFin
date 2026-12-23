package com.korofin.backend;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.korofin.backend.card.service.CycleCloseService;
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
import org.springframework.test.web.servlet.ResultActions;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Anular un gasto o ingreso ligado a un libro: el movimiento desaparece (y con él, de reportes y
 * totales), el saldo vuelve a su valor y el libro conserva el asiento original más el inverso.
 * Todo en una transacción. Requiere Docker corriendo.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class VoidLinkedMovementIntegrationTest implements PostgresContainerSupport {

    private static final String TODAY = LocalDate.now().toString();
    private static final String TEN_DAYS_AGO = LocalDate.now().minusDays(10).toString();

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private JwtService jwtService;

    @Autowired
    private CycleCloseService cycleCloseService;

    private final ObjectMapper objectMapper = new ObjectMapper();

    // ----- Cuentas -----

    @Test
    void voidingAnAccountExpenseReturnsTheMoneyAndKeepsBothLedgerEntries() throws Exception {
        String token = registerUser();
        long accountId = createAccount(token, "BANK", "100000");
        long expenseId = create(token, "/api/expenses",
                expense("30000", "Mercado", TEN_DAYS_AGO, "CASH", "\"accountId\": " + accountId));

        voidIt(token, "/api/expenses/" + expenseId).andExpect(status().isNoContent());

        assertThat(accountBalance(accountId)).isEqualByComparingTo("100000");
        assertThat(count("SELECT count(*) FROM expenses WHERE id = ?", expenseId)).isZero();
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ? AND type = 'WITHDRAWAL'",
                accountId)).isEqualTo(1);
        // El inverso lleva la fecha del original: así ambos se compensan dentro del mismo mes.
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ? AND type = 'REVERSAL_IN' "
                        + "AND amount = 30000 AND movement_date = ? AND description = 'Anulación: Mercado'",
                accountId, LocalDate.parse(TEN_DAYS_AGO))).isEqualTo(1);
    }

    @Test
    void voidingAnAccountIncomeTakesTheMoneyBack() throws Exception {
        String token = registerUser();
        long accountId = createAccount(token, "SAVINGS", "1000");
        long incomeId = create(token, "/api/incomes", income("50000", "\"accountId\": " + accountId));

        voidIt(token, "/api/incomes/" + incomeId).andExpect(status().isNoContent());

        assertThat(accountBalance(accountId)).isEqualByComparingTo("1000");
        assertThat(count("SELECT count(*) FROM incomes WHERE id = ?", incomeId)).isZero();
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ? AND type = 'REVERSAL_OUT'",
                accountId)).isEqualTo(1);
    }

    @Test
    void voidingAnIncomeAlreadySpentIsRejectedAndChangesNothing() throws Exception {
        String token = registerUser();
        long accountId = createAccount(token, "BANK", "0");
        long incomeId = create(token, "/api/incomes", income("50000", "\"accountId\": " + accountId));
        create(token, "/api/expenses", expense("20000", "x", TODAY, "CASH", "\"accountId\": " + accountId));

        voidIt(token, "/api/incomes/" + incomeId).andExpect(status().isBadRequest());

        assertThat(accountBalance(accountId)).isEqualByComparingTo("30000");
        assertThat(count("SELECT count(*) FROM incomes WHERE id = ?", incomeId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ?", accountId)).isEqualTo(2);
    }

    @Test
    void voidingAgainstAnArchivedAccountIsRejectedAndKeepsTheExpense() throws Exception {
        String token = registerUser();
        long accountId = createAccount(token, "BANK", "5000");
        long expenseId = create(token, "/api/expenses",
                expense("5000", "x", TODAY, "CASH", "\"accountId\": " + accountId));
        jdbc.update("UPDATE accounts SET archived = true WHERE id = ?", accountId);

        voidIt(token, "/api/expenses/" + expenseId).andExpect(status().isBadRequest());

        assertThat(count("SELECT count(*) FROM expenses WHERE id = ?", expenseId)).isEqualTo(1);
        assertThat(accountBalance(accountId)).isEqualByComparingTo("0");
    }

    // ----- Deudas -----

    @Test
    void voidingADebtPaymentRaisesTheDebtBackWithACompensatingCharge() throws Exception {
        String token = registerUser();
        long debtId = createDebt(token, "1000000");
        long expenseId = create(token, "/api/expenses",
                expense("200000", "Cuota", TEN_DAYS_AGO, "TRANSFER", "\"debtId\": " + debtId));

        voidIt(token, "/api/expenses/" + expenseId).andExpect(status().isNoContent());

        assertThat(number("SELECT remaining_amount FROM debts WHERE id = ?", debtId)).isEqualByComparingTo("1000000");
        assertThat(count("SELECT count(*) FROM expenses WHERE id = ?", expenseId)).isZero();
        assertThat(count("SELECT count(*) FROM debt_payments WHERE debt_id = ?", debtId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM debt_charges WHERE debt_id = ? AND amount = 200000 "
                        + "AND charge_date = ? AND description = 'Anulación: Cuota'",
                debtId, LocalDate.parse(TEN_DAYS_AGO))).isEqualTo(1);
    }

    @Test
    void aPaymentRegisteredFromTheDebtCanAlsoBeVoided() throws Exception {
        String token = registerUser();
        long debtId = createDebt(token, "1000");
        create(token, "/api/debts/" + debtId + "/payments", "{\"amount\": 400}");
        long expenseId = jdbc.queryForObject("SELECT id FROM expenses WHERE user_id = ?", Long.class, userIdOf(token));

        voidIt(token, "/api/expenses/" + expenseId).andExpect(status().isNoContent());

        assertThat(number("SELECT remaining_amount FROM debts WHERE id = ?", debtId)).isEqualByComparingTo("1000");
    }

    // ----- Tarjetas -----

    @Test
    void voidingACardPurchaseFreesTheLimit() throws Exception {
        String token = registerUser();
        long cardId = createCard(token);
        long expenseId = create(token, "/api/expenses",
                expense("250000", "TV", TODAY, "CREDIT_CARD", "\"cardId\": " + cardId));

        voidIt(token, "/api/expenses/" + expenseId).andExpect(status().isNoContent());

        assertThat(cardBalance(cardId)).isEqualByComparingTo("0");
        assertThat(count("SELECT count(*) FROM expenses WHERE id = ?", expenseId)).isZero();
        assertThat(count("SELECT count(*) FROM card_movements WHERE card_id = ? AND type = 'PURCHASE'", cardId))
                .isEqualTo(1);
        assertThat(count("SELECT count(*) FROM card_movements WHERE card_id = ? AND type = 'REVERSAL' "
                + "AND amount = 250000", cardId)).isEqualTo(1);
    }

    @Test
    void voidingAnInstallmentPurchaseReturnsBilledInterestAndStopsFutureInterest() throws Exception {
        String token = registerUser();
        long cardId = createCard(token);
        long expenseId = create(token, "/api/expenses",
                expense("300000", "TV", TODAY, "CREDIT_CARD", "\"cardId\": " + cardId + ", \"installmentCount\": 3"));
        // La primera cuota vence y el cierre le cobra interés.
        jdbc.update("UPDATE installments SET due_date = ? WHERE number = 1 AND plan_id IN (SELECT p.id FROM "
                        + "installment_plans p JOIN card_movements m ON m.id = p.movement_id WHERE m.card_id = ?)",
                LocalDate.now().minusDays(1), cardId);
        cycleCloseService.closeCycle(cardId);
        BigDecimal withInterest = cardBalance(cardId);
        assertThat(withInterest).isGreaterThan(new BigDecimal("300000"));

        voidIt(token, "/api/expenses/" + expenseId).andExpect(status().isNoContent());

        assertThat(cardBalance(cardId)).isEqualByComparingTo("0");
        assertThat(count("SELECT count(*) FROM installments i JOIN installment_plans p ON p.id = i.plan_id "
                + "JOIN card_movements m ON m.id = p.movement_id WHERE m.card_id = ? AND i.status <> 'CANCELLED'",
                cardId)).isZero();

        // Un cierre posterior no vuelve a cobrar nada de una compra anulada.
        jdbc.update("UPDATE installments SET due_date = ? WHERE plan_id IN (SELECT p.id FROM installment_plans p "
                        + "JOIN card_movements m ON m.id = p.movement_id WHERE m.card_id = ?)",
                LocalDate.now().minusDays(1), cardId);
        jdbc.update("UPDATE credit_cards SET last_cutoff_date = NULL WHERE id = ?", cardId);
        cycleCloseService.closeCycle(cardId);
        assertThat(cardBalance(cardId)).isEqualByComparingTo("0");
    }

    @Test
    void voidingAPurchaseAlreadyPaidIsRejectedWithAClearMessage() throws Exception {
        String token = registerUser();
        long cardId = createCard(token);
        long expenseId = create(token, "/api/expenses",
                expense("100000", "TV", TODAY, "CREDIT_CARD", "\"cardId\": " + cardId));
        create(token, "/api/cards/" + cardId + "/payments", "{\"amount\": 60000}");

        voidIt(token, "/api/expenses/" + expenseId)
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(
                        "No se puede anular: la tarjeta ya tiene pagos que cubren esta compra"));

        assertThat(cardBalance(cardId)).isEqualByComparingTo("40000");
        assertThat(count("SELECT count(*) FROM expenses WHERE id = ?", expenseId)).isEqualTo(1);
    }

    // ----- Reglas generales -----

    @Test
    void anUnlinkedExpenseIsSimplyRemoved() throws Exception {
        String token = registerUser();
        long expenseId = create(token, "/api/expenses", expense("10", "x", TODAY, "CASH", null));

        voidIt(token, "/api/expenses/" + expenseId).andExpect(status().isNoContent());

        assertThat(count("SELECT count(*) FROM expenses WHERE id = ?", expenseId)).isZero();
    }

    @Test
    void aForeignMovementAndANonexistentOneReturnTheSame404() throws Exception {
        String owner = registerUser();
        String intruder = registerUser();
        long accountId = createAccount(owner, "BANK", "1000");
        long expenseId = create(owner, "/api/expenses",
                expense("100", "x", TODAY, "CASH", "\"accountId\": " + accountId));
        long incomeId = create(owner, "/api/incomes", income("50", "\"accountId\": " + accountId));

        for (String path : List.of("/api/expenses/" + expenseId, "/api/expenses/999999999")) {
            voidIt(intruder, path).andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.message").value("Gasto no encontrado"));
        }
        for (String path : List.of("/api/incomes/" + incomeId, "/api/incomes/999999999")) {
            voidIt(intruder, path).andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.message").value("Ingreso no encontrado"));
        }
        assertThat(accountBalance(accountId)).isEqualByComparingTo("950");
    }

    @Test
    void simultaneousVoidsReturnTheMoneyOnlyOnce() throws Exception {
        String token = registerUser();
        long accountId = createAccount(token, "BANK", "100000");
        long expenseId = create(token, "/api/expenses",
                expense("30000", "x", TODAY, "CASH", "\"accountId\": " + accountId));

        int threads = 6;
        CountDownLatch start = new CountDownLatch(1);
        ExecutorService pool = Executors.newFixedThreadPool(threads);
        List<Future<Integer>> results = new ArrayList<>();
        for (int i = 0; i < threads; i++) {
            results.add(pool.submit(() -> {
                start.await();
                return voidIt(token, "/api/expenses/" + expenseId).andReturn().getResponse().getStatus();
            }));
        }
        start.countDown();
        List<Integer> statuses = new ArrayList<>();
        for (Future<Integer> result : results) {
            statuses.add(result.get());
        }
        pool.shutdown();

        assertThat(statuses).containsOnlyOnce(204);
        assertThat(statuses.stream().filter(s -> s == 404)).hasSize(threads - 1);
        assertThat(accountBalance(accountId)).isEqualByComparingTo("100000");
    }

    // ----- Utilidades -----

    private ResultActions voidIt(String token, String path) throws Exception {
        return mockMvc.perform(post(path + "/void").header("Authorization", "Bearer " + token));
    }

    private long create(String token, String path, String json) throws Exception {
        MvcResult result = mockMvc.perform(post(path)
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json))
                .andExpect(status().isCreated())
                .andReturn();
        return read(result).get("id").asLong();
    }

    private String expense(String amount, String description, String date, String method, String extra) {
        return """
                {"amount": %s, "description": "%s", "date": "%s", "paymentMethod": "%s"%s}
                """.formatted(amount, description, date, method, extra == null ? "" : ", " + extra);
    }

    private String income(String amount, String extra) {
        return """
                {"amount": %s, "description": "Pago", "date": "%s", %s}
                """.formatted(amount, TODAY, extra);
    }

    private long createAccount(String token, String type, String initialBalance) throws Exception {
        return create(token, "/api/accounts", """
                {"name": "Cuenta", "type": "%s", "initialBalance": %s}
                """.formatted(type, initialBalance));
    }

    private long createDebt(String token, String total) throws Exception {
        return create(token, "/api/debts", """
                {"name": "Moto", "totalAmount": %s}
                """.formatted(total));
    }

    private long createCard(String token) throws Exception {
        return create(token, "/api/cards", """
                {"name": "Visa", "franchise": "VISA", "creditLimit": 5000000, "monthlyRate": 0.02,
                 "cutoffDay": 15, "paymentDueDay": 5}
                """);
    }

    private String registerUser() throws Exception {
        RegisterRequest request = new RegisterRequest(
                "Void User", "void-" + UUID.randomUUID() + "@korofin.com", "Password123");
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

    private long userIdOf(String token) {
        return Long.parseLong(jwtService.parseAccessToken(token).getSubject());
    }

    private BigDecimal accountBalance(long id) {
        return number("SELECT current_balance FROM accounts WHERE id = ?", id);
    }

    private BigDecimal cardBalance(long id) {
        return number("SELECT current_balance FROM credit_cards WHERE id = ?", id);
    }

    private BigDecimal number(String sql, Object... args) {
        return jdbc.queryForObject(sql, BigDecimal.class, args);
    }

    private long count(String sql, Object... args) {
        return jdbc.queryForObject(sql, Long.class, args);
    }
}
