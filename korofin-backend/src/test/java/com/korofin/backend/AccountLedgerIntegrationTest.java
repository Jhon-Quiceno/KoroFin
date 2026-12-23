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
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Integración de punta a punta (controller -> service -> repository -> Postgres real) del dominio de
 * cuentas de la fase 2: el gasto/ingreso con {@code accountId} es un solo registro enlazado a su
 * asiento, los traspasos no son gasto ni ingreso, un saldo insuficiente no deja nada a medias, y los
 * movimientos concurrentes no pueden dejar el saldo negativo ni quedar en deadlock. Requiere Docker.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class AccountLedgerIntegrationTest implements PostgresContainerSupport {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JdbcTemplate jdbcTemplate;

    @Autowired
    private JwtService jwtService;

    private final ObjectMapper objectMapper = new ObjectMapper();

    // --- creación y saldo inicial -----------------------------------------------------------

    @Test
    void creatingAnAccountWithInitialBalanceRecordsOneOpeningAdjustmentAndNoExpenseNorIncome() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);

        mockMvc.perform(post("/api/accounts")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"Bancolombia\", \"type\": \"BANK\", \"bank\": \"Bancolombia\","
                                + " \"lastFour\": \"4321\", \"initialBalance\": 500000}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.currentBalance").value(500000))
                .andExpect(jsonPath("$.type").value("BANK"))
                .andExpect(jsonPath("$.lastFour").value("4321"))
                .andExpect(jsonPath("$.archived").value(false));

        long accountId = singleAccountId(userId);
        assertThat(balanceOf(accountId)).isEqualByComparingTo("500000");
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ? AND type = 'ADJUSTMENT_IN'"
                + " AND amount = 500000 AND description = 'Saldo inicial'", accountId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ?", accountId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isZero();
        assertThat(count("SELECT count(*) FROM incomes WHERE user_id = ?", userId)).isZero();
    }

    @Test
    void creatingAnAccountWithoutInitialBalanceStartsAtZeroWithAnEmptyLedger() throws Exception {
        String token = registerUser();

        long accountId = createAccount(token, "Efectivo", "CASH", null);

        assertThat(balanceOf(accountId)).isEqualByComparingTo("0");
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ?", accountId)).isZero();
    }

    @Test
    void aTargetOnANonSavingsAccountIsRejectedWithNothingCreated() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);

        mockMvc.perform(post("/api/accounts")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"Banco\", \"type\": \"BANK\", \"targetAmount\": 1000}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La meta de ahorro solo aplica a cuentas de tipo SAVINGS"));

        assertThat(count("SELECT count(*) FROM accounts WHERE user_id = ?", userId)).isZero();
    }

    // --- gasto enlazado ---------------------------------------------------------------------

    @Test
    void expenseWithAccountIdLowersTheBalanceAndCreatesOneWithdrawalLinkedToTheSingleExpense() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long accountId = createAccount(token, "Débito", "DEBIT_CARD", "100000");

        MvcResult result = mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("30000", "Mercado", "DEBIT_CARD", "\"accountId\": " + accountId)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.accountMovementId").isNumber())
                .andExpect(jsonPath("$.cardMovementId").doesNotExist())
                .andExpect(jsonPath("$.debtPaymentId").doesNotExist())
                .andReturn();
        JsonNode body = objectMapper.readTree(result.getResponse().getContentAsString());
        long movementId = body.get("accountMovementId").asLong();

        assertThat(balanceOf(accountId)).isEqualByComparingTo("70000");
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ? AND type = 'WITHDRAWAL'"
                + " AND amount = 30000 AND id = ?", accountId, movementId)).isEqualTo(1);
        // Un solo gasto del usuario y es el enlazado al retiro (no un segundo gasto por el mismo dinero).
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ? AND id = ? AND account_movement_id = ?",
                userId, body.get("id").asLong(), movementId)).isEqualTo(1);
    }

    @Test
    void expenseOverTheBalanceIsRejectedWith400AndLeavesNoOrphanExpenseNorMovement() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long accountId = createAccount(token, "Débito", "DEBIT_CARD", "1000");

        mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("1000.01", "TV", "DEBIT_CARD", "\"accountId\": " + accountId)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La cuenta no tiene saldo suficiente para este movimiento"));

        assertThat(balanceOf(accountId)).isEqualByComparingTo("1000");
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ?", accountId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isZero();
    }

    @Test
    void expenseForTheExactBalanceLeavesTheAccountAtZero() throws Exception {
        String token = registerUser();
        long accountId = createAccount(token, "Efectivo", "CASH", "5000");

        mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("5000", "Todo", "CASH", "\"accountId\": " + accountId)))
                .andExpect(status().isCreated());

        assertThat(balanceOf(accountId)).isEqualByComparingTo("0");
    }

    @Test
    void accountOfAnotherUserAndNonexistentAccountReturnTheSame404AndLeaveNoExpense() throws Exception {
        String owner = registerUser();
        String intruder = registerUser();
        long intruderId = userIdOf(intruder);
        long accountId = createAccount(owner, "Ajena", "BANK", "50000");
        long nonexistent = accountId + 100000;

        String foreign = mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(intruder))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("1000", "x", "CASH", "\"accountId\": " + accountId)))
                .andExpect(status().isNotFound())
                .andReturn().getResponse().getContentAsString();
        String missing = mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(intruder))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("1000", "x", "CASH", "\"accountId\": " + nonexistent)))
                .andExpect(status().isNotFound())
                .andReturn().getResponse().getContentAsString();

        assertThat(objectMapper.readTree(foreign).get("message").asText())
                .isEqualTo(objectMapper.readTree(missing).get("message").asText())
                .isEqualTo("Cuenta no encontrada");
        assertThat(balanceOf(accountId)).isEqualByComparingTo("50000");
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", intruderId)).isZero();

        // Mismo 404 en lectura, movimientos y ajustes de una cuenta ajena.
        mockMvc.perform(get("/api/accounts/" + accountId).header("Authorization", bearer(intruder)))
                .andExpect(status().isNotFound());
        mockMvc.perform(get("/api/accounts/" + nonexistent).header("Authorization", bearer(intruder)))
                .andExpect(status().isNotFound());
        mockMvc.perform(get("/api/accounts/" + accountId + "/movements").header("Authorization", bearer(intruder)))
                .andExpect(status().isNotFound());
        mockMvc.perform(post("/api/accounts/" + accountId + "/adjustments")
                        .header("Authorization", bearer(intruder))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"type\": \"ADJUSTMENT_IN\", \"amount\": 5, \"note\": \"x\"}"))
                .andExpect(status().isNotFound());
        assertThat(balanceOf(accountId)).isEqualByComparingTo("50000");
    }

    @Test
    void expenseWithAccountIdAndCardOrDebtOrCreditCardIsRejectedWithNothingPersisted() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long accountId = createAccount(token, "Débito", "DEBIT_CARD", "100000");

        mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("1000", "x", "CREDIT_CARD", "\"accountId\": " + accountId)))
                .andExpect(status().isBadRequest());
        mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("1000", "x", "CASH", "\"accountId\": " + accountId + ", \"debtId\": 1")))
                .andExpect(status().isBadRequest());
        mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("1000", "x", "CREDIT_CARD", "\"accountId\": " + accountId + ", \"cardId\": 1")))
                .andExpect(status().isBadRequest());

        assertThat(balanceOf(accountId)).isEqualByComparingTo("100000");
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isZero();
    }

    @Test
    void expenseWithoutAccountIdBehavesExactlyAsBefore() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long accountId = createAccount(token, "Débito", "DEBIT_CARD", "100000");

        mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("2500", "Legacy", "DEBIT_CARD", null)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.accountMovementId").doesNotExist());

        assertThat(balanceOf(accountId)).isEqualByComparingTo("100000");
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ? AND account_movement_id IS NULL", userId))
                .isEqualTo(1);
    }

    @Test
    void deletingOrChangingTheAmountOfAnAccountLinkedExpenseReturns409ButTheDescriptionIsEditable() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long accountId = createAccount(token, "Débito", "DEBIT_CARD", "100000");
        long expenseId = createAccountExpense(token, accountId, "30000");

        mockMvc.perform(delete("/api/expenses/" + expenseId).header("Authorization", bearer(token)))
                .andExpect(status().isConflict());
        mockMvc.perform(put("/api/expenses/" + expenseId)
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("999", "Mercado", "DEBIT_CARD", null)))
                .andExpect(status().isConflict());
        mockMvc.perform(put("/api/expenses/" + expenseId)
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("30000", "Mercado editado", "DEBIT_CARD", "\"accountId\": 999999")))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.description").value("Mercado editado"))
                .andExpect(jsonPath("$.accountMovementId").isNumber());

        assertThat(balanceOf(accountId)).isEqualByComparingTo("70000");
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ? AND type = 'WITHDRAWAL'", accountId))
                .isEqualTo(1);
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isEqualTo(1);
    }

    // --- ingreso enlazado -------------------------------------------------------------------

    @Test
    void incomeWithAccountIdRaisesTheBalanceAndCreatesOneDepositLinkedToTheSingleIncome() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long accountId = createAccount(token, "Banco", "BANK", "1000");

        MvcResult result = mockMvc.perform(post("/api/incomes")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(incomeJson("2500000", "Salario", "\"accountId\": " + accountId)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.accountMovementId").isNumber())
                .andReturn();
        JsonNode body = objectMapper.readTree(result.getResponse().getContentAsString());

        assertThat(balanceOf(accountId)).isEqualByComparingTo("2501000");
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ? AND type = 'DEPOSIT'"
                + " AND amount = 2500000 AND id = ?", accountId, body.get("accountMovementId").asLong())).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM incomes WHERE user_id = ?", userId)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM incomes WHERE user_id = ? AND id = ? AND account_movement_id = ?",
                userId, body.get("id").asLong(), body.get("accountMovementId").asLong())).isEqualTo(1);
        // Un ingreso a una cuenta no genera ningún gasto.
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isZero();
    }

    @Test
    void incomeOnAnotherUsersAccountReturns404AndLeavesNoIncome() throws Exception {
        String owner = registerUser();
        String intruder = registerUser();
        long intruderId = userIdOf(intruder);
        long accountId = createAccount(owner, "Ajena", "BANK", "1000");

        mockMvc.perform(post("/api/incomes")
                        .header("Authorization", bearer(intruder))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(incomeJson("500", "x", "\"accountId\": " + accountId)))
                .andExpect(status().isNotFound());

        assertThat(balanceOf(accountId)).isEqualByComparingTo("1000");
        assertThat(count("SELECT count(*) FROM incomes WHERE user_id = ?", intruderId)).isZero();
    }

    @Test
    void deletingOrChangingTheAmountOfAnAccountLinkedIncomeReturns409ButTheDescriptionIsEditable() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long accountId = createAccount(token, "Banco", "BANK", null);
        String body = mockMvc.perform(post("/api/incomes")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(incomeJson("800", "Freelance", "\"accountId\": " + accountId)))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        long incomeId = objectMapper.readTree(body).get("id").asLong();

        mockMvc.perform(delete("/api/incomes/" + incomeId).header("Authorization", bearer(token)))
                .andExpect(status().isConflict());
        mockMvc.perform(put("/api/incomes/" + incomeId)
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(incomeJson("999", "Freelance", null)))
                .andExpect(status().isConflict());
        mockMvc.perform(put("/api/incomes/" + incomeId)
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(incomeJson("800", "Freelance mayo", null)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.description").value("Freelance mayo"))
                .andExpect(jsonPath("$.accountMovementId").isNumber());

        assertThat(balanceOf(accountId)).isEqualByComparingTo("800");
        assertThat(count("SELECT count(*) FROM incomes WHERE user_id = ?", userId)).isEqualTo(1);
    }

    @Test
    void incomeWithoutAccountIdBehavesExactlyAsBefore() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);

        mockMvc.perform(post("/api/incomes")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(incomeJson("1000", "Legacy", null)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.accountMovementId").doesNotExist());

        assertThat(count("SELECT count(*) FROM incomes WHERE user_id = ? AND account_movement_id IS NULL", userId))
                .isEqualTo(1);
        // Un ingreso sin cuenta puede editarse y borrarse como siempre.
    }

    // --- traspasos --------------------------------------------------------------------------

    @Test
    void transferMovesTheBalanceWithTwoLinkedMovementsAndCreatesNeitherExpenseNorIncome() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long bank = createAccount(token, "Banco", "BANK", "1000000");
        long savings = createAccount(token, "Ahorro", "SAVINGS", null);

        MvcResult result = mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fromAccountId\": " + bank + ", \"toAccountId\": " + savings
                                + ", \"amount\": 400000, \"description\": \"Ahorro del mes\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.from.type").value("TRANSFER_OUT"))
                .andExpect(jsonPath("$.from.accountBalanceAfter").value(600000))
                .andExpect(jsonPath("$.to.type").value("TRANSFER_IN"))
                .andExpect(jsonPath("$.to.accountBalanceAfter").value(400000))
                .andReturn();
        String transferId = objectMapper.readTree(result.getResponse().getContentAsString()).get("transferId").asText();

        assertThat(balanceOf(bank)).isEqualByComparingTo("600000");
        assertThat(balanceOf(savings)).isEqualByComparingTo("400000");
        assertThat(count("SELECT count(*) FROM account_movements WHERE transfer_id = ?::uuid", transferId)).isEqualTo(2);
        assertThat(count("SELECT count(*) FROM account_movements WHERE transfer_id = ?::uuid AND account_id = ?"
                + " AND type = 'TRANSFER_OUT' AND amount = 400000", transferId, bank)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM account_movements WHERE transfer_id = ?::uuid AND account_id = ?"
                + " AND type = 'TRANSFER_IN' AND amount = 400000", transferId, savings)).isEqualTo(1);
        // S4: un traspaso no cuenta como gasto ni ingreso.
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isZero();
        assertThat(count("SELECT count(*) FROM incomes WHERE user_id = ?", userId)).isZero();
    }

    @Test
    void transferWithoutEnoughBalanceReturns400AndChangesNothing() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long bank = createAccount(token, "Banco", "BANK", "1000");
        long savings = createAccount(token, "Ahorro", "SAVINGS", "50");

        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fromAccountId\": " + bank + ", \"toAccountId\": " + savings + ", \"amount\": 1000.01}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La cuenta no tiene saldo suficiente para este movimiento"));

        assertThat(balanceOf(bank)).isEqualByComparingTo("1000");
        assertThat(balanceOf(savings)).isEqualByComparingTo("50");
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id IN (?, ?)", bank, savings)).isEqualTo(2);
        assertThat(count("SELECT count(*) FROM account_movements WHERE transfer_id IS NOT NULL AND account_id IN (?, ?)",
                bank, savings)).isZero();
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isZero();
        assertThat(count("SELECT count(*) FROM incomes WHERE user_id = ?", userId)).isZero();
    }

    @Test
    void transferToTheSameAccountOrToAnotherUsersAccountChangesNothing() throws Exception {
        String owner = registerUser();
        String other = registerUser();
        long mine = createAccount(owner, "Mía", "BANK", "1000");
        long theirs = createAccount(other, "Ajena", "BANK", "1000");

        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", bearer(owner))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fromAccountId\": " + mine + ", \"toAccountId\": " + mine + ", \"amount\": 10}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La cuenta de origen y la de destino deben ser distintas"));
        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", bearer(owner))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fromAccountId\": " + mine + ", \"toAccountId\": " + theirs + ", \"amount\": 10}"))
                .andExpect(status().isNotFound());
        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", bearer(owner))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fromAccountId\": " + theirs + ", \"toAccountId\": " + mine + ", \"amount\": 10}"))
                .andExpect(status().isNotFound());

        assertThat(balanceOf(mine)).isEqualByComparingTo("1000");
        assertThat(balanceOf(theirs)).isEqualByComparingTo("1000");
        assertThat(count("SELECT count(*) FROM account_movements WHERE transfer_id IS NOT NULL AND account_id IN (?, ?)",
                mine, theirs)).isZero();
    }

    // --- ajustes, listado y libro inmutable -------------------------------------------------

    @Test
    void adjustmentsMoveTheBalanceAndTheMovementsAreListedNewestFirst() throws Exception {
        String token = registerUser();
        long accountId = createAccount(token, "Efectivo", "CASH", "100");

        mockMvc.perform(post("/api/accounts/" + accountId + "/adjustments")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"type\": \"ADJUSTMENT_IN\", \"amount\": 50, \"note\": \"Encontré dinero\","
                                + " \"date\": \"" + LocalDate.now().minusDays(1) + "\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.accountBalanceAfter").value(150));
        mockMvc.perform(post("/api/accounts/" + accountId + "/adjustments")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"type\": \"ADJUSTMENT_OUT\", \"amount\": 20, \"note\": \"Se perdió\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.accountBalanceAfter").value(130));
        mockMvc.perform(post("/api/accounts/" + accountId + "/adjustments")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"type\": \"ADJUSTMENT_OUT\", \"amount\": 5000, \"note\": \"Demasiado\"}"))
                .andExpect(status().isBadRequest());
        mockMvc.perform(post("/api/accounts/" + accountId + "/adjustments")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"type\": \"DEPOSIT\", \"amount\": 5, \"note\": \"Tipo inválido\"}"))
                .andExpect(status().isBadRequest());

        assertThat(balanceOf(accountId)).isEqualByComparingTo("130");
        mockMvc.perform(get("/api/accounts/" + accountId + "/movements").header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(3))
                // Hoy primero (el ajuste de salida y el saldo inicial son de hoy; el id mayor va antes).
                .andExpect(jsonPath("$.content[0].type").value("ADJUSTMENT_OUT"))
                .andExpect(jsonPath("$.content[1].description").value("Saldo inicial"))
                .andExpect(jsonPath("$.content[2].description").value("Encontré dinero"));
    }

    @Test
    void thereIsNoUpdateNorDeleteEndpointForTheLedger() throws Exception {
        String token = registerUser();
        long accountId = createAccount(token, "Banco", "BANK", "100");

        mockMvc.perform(put("/api/accounts/" + accountId + "/movements")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{}"))
                .andExpect(status().isMethodNotAllowed());
        mockMvc.perform(delete("/api/accounts/" + accountId + "/movements").header("Authorization", bearer(token)))
                .andExpect(status().isMethodNotAllowed());
        mockMvc.perform(patch("/api/accounts/" + accountId + "/movements")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{}"))
                .andExpect(status().isMethodNotAllowed());
        mockMvc.perform(delete("/api/accounts/" + accountId).header("Authorization", bearer(token)))
                .andExpect(status().isMethodNotAllowed());

        assertThat(balanceOf(accountId)).isEqualByComparingTo("100");
    }

    // --- archivado --------------------------------------------------------------------------

    @Test
    void anAccountCanOnlyBeArchivedWithZeroBalanceAndThenReceivesNoMovements() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long accountId = createAccount(token, "Vieja", "CASH", "100");
        long other = createAccount(token, "Otra", "CASH", "100");

        mockMvc.perform(put("/api/accounts/" + accountId)
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"Vieja renombrada\", \"archived\": true}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("Solo se puede archivar una cuenta con saldo cero"));
        // El rechazo revierte toda la edición, también el nombre.
        assertThat(jdbcTemplate.queryForObject("SELECT name FROM accounts WHERE id = ?", String.class, accountId))
                .isEqualTo("Vieja");
        assertThat(isArchived(accountId)).isFalse();

        mockMvc.perform(post("/api/accounts/" + accountId + "/adjustments")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"type\": \"ADJUSTMENT_OUT\", \"amount\": 100, \"note\": \"Vaciar\"}"))
                .andExpect(status().isCreated());
        mockMvc.perform(put("/api/accounts/" + accountId)
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"Vieja renombrada\", \"archived\": true}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.archived").value(true))
                .andExpect(jsonPath("$.name").value("Vieja renombrada"));
        assertThat(isArchived(accountId)).isTrue();

        // Una cuenta archivada no recibe movimientos (400) y no sale en el listado por defecto.
        mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("1", "x", "CASH", "\"accountId\": " + accountId)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La cuenta está archivada y no admite movimientos"));
        mockMvc.perform(post("/api/incomes")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(incomeJson("1", "x", "\"accountId\": " + accountId)))
                .andExpect(status().isBadRequest());
        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fromAccountId\": " + other + ", \"toAccountId\": " + accountId + ", \"amount\": 10}"))
                .andExpect(status().isBadRequest());
        assertThat(balanceOf(accountId)).isEqualByComparingTo("0");
        assertThat(balanceOf(other)).isEqualByComparingTo("100");
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isZero();
        assertThat(count("SELECT count(*) FROM incomes WHERE user_id = ?", userId)).isZero();

        mockMvc.perform(get("/api/accounts").header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(1));
        mockMvc.perform(get("/api/accounts?includeArchived=true").header("Authorization", bearer(token)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(2));
    }

    @Test
    void updatingAnAccountNeverChangesItsTypeNorItsBalance() throws Exception {
        String token = registerUser();
        long accountId = createAccount(token, "Banco", "BANK", "777");

        mockMvc.perform(put("/api/accounts/" + accountId)
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"Banco 2\", \"bank\": \"Nu\", \"lastFour\": \"0001\","
                                + " \"type\": \"SAVINGS\", \"currentBalance\": 1}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.type").value("BANK"))
                .andExpect(jsonPath("$.currentBalance").value(777))
                .andExpect(jsonPath("$.bank").value("Nu"));

        assertThat(balanceOf(accountId)).isEqualByComparingTo("777");
    }

    // --- concurrencia -----------------------------------------------------------------------

    @Test
    void twoSimultaneousWithdrawalsThatTogetherExceedTheBalanceOnlyOnePasses() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long accountId = createAccount(token, "Débito", "DEBIT_CARD", "100");

        List<Integer> statuses = runConcurrently(2, i -> mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("70", "Retiro " + i, "DEBIT_CARD", "\"accountId\": " + accountId)))
                .andReturn().getResponse().getStatus());

        assertThat(statuses).containsExactlyInAnyOrder(201, 400);
        assertThat(balanceOf(accountId)).isEqualByComparingTo("30");
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ? AND type = 'WITHDRAWAL'", accountId))
                .isEqualTo(1);
        // El rechazado no dejó un gasto huérfano: un gasto por retiro aplicado.
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isEqualTo(1);
    }

    @Test
    void manySimultaneousWithdrawalsNeverOverdrawTheAccount() throws Exception {
        String token = registerUser();
        long userId = userIdOf(token);
        long accountId = createAccount(token, "Débito", "DEBIT_CARD", "100");

        List<Integer> statuses = runConcurrently(8, i -> mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson("30", "Retiro " + i, "DEBIT_CARD", "\"accountId\": " + accountId)))
                .andReturn().getResponse().getStatus());

        // 100 alcanza para exactamente 3 retiros de 30; los otros 5 se rechazan con 400.
        assertThat(statuses.stream().filter(s -> s == 201).count()).isEqualTo(3);
        assertThat(statuses.stream().filter(s -> s == 400).count()).isEqualTo(5);
        assertThat(balanceOf(accountId)).isEqualByComparingTo("10");
        assertThat(count("SELECT count(*) FROM expenses WHERE user_id = ?", userId)).isEqualTo(3);
        assertThat(count("SELECT count(*) FROM account_movements WHERE account_id = ? AND type = 'WITHDRAWAL'", accountId))
                .isEqualTo(3);
    }

    @Test
    void oppositeSimultaneousTransfersNeitherDeadlockNorLoseMoney() throws Exception {
        String token = registerUser();
        long a = createAccount(token, "A", "BANK", "100000");
        long b = createAccount(token, "B", "BANK", "100000");

        List<Integer> statuses = runConcurrently(12, i -> {
            long from = i % 2 == 0 ? a : b;
            long to = i % 2 == 0 ? b : a;
            return mockMvc.perform(post("/api/accounts/transfers")
                            .header("Authorization", bearer(token))
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"fromAccountId\": " + from + ", \"toAccountId\": " + to + ", \"amount\": 10}"))
                    .andReturn().getResponse().getStatus();
        });

        // Mismo numero de traspasos en cada sentido: ninguno falla (ni 500 por deadlock) y la suma se conserva.
        assertThat(statuses).containsOnly(201);
        assertThat(balanceOf(a)).isEqualByComparingTo("100000");
        assertThat(balanceOf(b)).isEqualByComparingTo("100000");
        assertThat(count("SELECT count(*) FROM account_movements WHERE transfer_id IS NOT NULL AND account_id IN (?, ?)",
                a, b)).isEqualTo(24);
    }

    // --- helpers ----------------------------------------------------------------------------

    /** Lanza {@code threads} tareas que arrancan a la vez (latch) y devuelve el código HTTP de cada una. */
    private List<Integer> runConcurrently(int threads, IndexedCall call) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(threads);
        try {
            CountDownLatch ready = new CountDownLatch(threads);
            CountDownLatch go = new CountDownLatch(1);
            List<Future<Integer>> futures = new ArrayList<>();
            for (int i = 0; i < threads; i++) {
                final int index = i;
                Callable<Integer> task = () -> {
                    ready.countDown();
                    go.await();
                    return call.run(index);
                };
                futures.add(pool.submit(task));
            }
            assertThat(ready.await(30, TimeUnit.SECONDS)).isTrue();
            go.countDown();
            List<Integer> statuses = new ArrayList<>();
            for (Future<Integer> future : futures) {
                statuses.add(future.get(60, TimeUnit.SECONDS));
            }
            return statuses;
        } finally {
            pool.shutdownNow();
        }
    }

    @FunctionalInterface
    private interface IndexedCall {
        int run(int index) throws Exception;
    }

    private long createAccount(String token, String name, String type, String initialBalance) throws Exception {
        String body = mockMvc.perform(post("/api/accounts")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"" + name + "\", \"type\": \"" + type + "\""
                                + (initialBalance != null ? ", \"initialBalance\": " + initialBalance : "") + "}"))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return objectMapper.readTree(body).get("id").asLong();
    }

    private long createAccountExpense(String token, long accountId, String amount) throws Exception {
        String body = mockMvc.perform(post("/api/expenses")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(expenseJson(amount, "Mercado", "DEBIT_CARD", "\"accountId\": " + accountId)))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return objectMapper.readTree(body).get("id").asLong();
    }

    private String expenseJson(String amount, String description, String method, String extra) {
        return "{\"amount\": " + amount + ", \"description\": \"" + description + "\", \"date\": \""
                + LocalDate.now() + "\", \"paymentMethod\": \"" + method + "\""
                + (extra != null ? ", " + extra : "") + "}";
    }

    private String incomeJson(String amount, String description, String extra) {
        return "{\"amount\": " + amount + ", \"description\": \"" + description + "\", \"date\": \""
                + LocalDate.now() + "\"" + (extra != null ? ", " + extra : "") + "}";
    }

    /** Registra un usuario con correo único y devuelve su access token. */
    private String registerUser() throws Exception {
        String email = "acct-" + UUID.randomUUID() + "@korofin.dev";
        String body = mockMvc.perform(post("/api/users/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(new RegisterRequest("Acct", email, "secret123"))))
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

    private long singleAccountId(long userId) {
        Long id = jdbcTemplate.queryForObject("SELECT id FROM accounts WHERE user_id = ?", Long.class, userId);
        return id == null ? 0 : id;
    }

    private BigDecimal balanceOf(long accountId) {
        return jdbcTemplate.queryForObject("SELECT current_balance FROM accounts WHERE id = ?", BigDecimal.class, accountId);
    }

    private boolean isArchived(long accountId) {
        Boolean archived = jdbcTemplate.queryForObject("SELECT archived FROM accounts WHERE id = ?", Boolean.class, accountId);
        return Boolean.TRUE.equals(archived);
    }

    private long count(String sql, Object... args) {
        Long result = jdbcTemplate.queryForObject(sql, Long.class, args);
        return result == null ? 0 : result;
    }
}
