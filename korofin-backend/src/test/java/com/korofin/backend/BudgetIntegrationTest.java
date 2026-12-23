package com.korofin.backend;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.korofin.backend.common.security.JwtService;
import com.korofin.backend.user.dto.RegisterRequest;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Fase 5: presupuesto mensual por categoría, su avance y sus avisos. Requiere Docker corriendo. */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class BudgetIntegrationTest implements PostgresContainerSupport {

    private static final LocalDate TODAY = LocalDate.now();

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private JwtService jwtService;

    private final ObjectMapper objectMapper = new ObjectMapper();

    private String token;
    private long food;

    @BeforeEach
    void setUp() throws Exception {
        token = registerUser();
        food = createCategory("Comida prueba", "EXPENSE");
    }

    @Test
    void aBudgetShowsWhatWasSpentThisMonthInItsCategoryOnly() throws Exception {
        long other = createCategory("Otra prueba", "EXPENSE");
        setBudget(food, "1000").andExpect(status().isOk())
                .andExpect(jsonPath("$.categoryId").value(food))
                .andExpect(jsonPath("$.categoryName").value("Comida prueba"))
                .andExpect(jsonPath("$.monthlyAmount").value(1000))
                .andExpect(jsonPath("$.spent").value(0));
        addExpense("250", TODAY, food);
        addExpense("999", TODAY, other);
        addExpense("999", TODAY.withDayOfMonth(1).minusDays(1), food);

        call(get("/api/budgets")).andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].spent").value(250));
    }

    @Test
    void savingAgainReplacesTheAmountAndDeletingRemovesIt() throws Exception {
        setBudget(food, "1000").andExpect(status().isOk());
        setBudget(food, "2500.50").andExpect(status().isOk()).andExpect(jsonPath("$.monthlyAmount").value(2500.5));
        call(get("/api/budgets")).andExpect(jsonPath("$.length()").value(1));

        call(delete("/api/budgets/" + food)).andExpect(status().isNoContent());
        call(get("/api/budgets")).andExpect(jsonPath("$.length()").value(0));
        call(delete("/api/budgets/" + food)).andExpect(status().isNotFound());
    }

    @Test
    void invalidAmountsAndIncomeCategoriesAreRejected() throws Exception {
        for (String amount : List.of("0", "-5", "1.234", "null")) {
            setBudget(food, amount).andExpect(status().isBadRequest());
        }
        long salary = createCategory("Sueldo prueba", "INCOME");
        setBudget(salary, "1000").andExpect(status().isBadRequest());
        call(get("/api/budgets")).andExpect(jsonPath("$.length()").value(0));
    }

    @Test
    void anotherUserCannotSeeChangeNorDeleteTheBudget() throws Exception {
        setBudget(food, "1000").andExpect(status().isOk());
        String owner = token;
        token = registerUser();

        call(get("/api/budgets")).andExpect(jsonPath("$.length()").value(0));
        setBudget(food, "1").andExpect(status().isNotFound());
        setBudget(999_999_999L, "1").andExpect(status().isNotFound());
        call(delete("/api/budgets/" + food)).andExpect(status().isNotFound());

        token = owner;
        call(get("/api/budgets")).andExpect(jsonPath("$[0].monthlyAmount").value(1000));
    }

    @Test
    void deletingTheCategoryDeletesItsBudget() throws Exception {
        setBudget(food, "1000").andExpect(status().isOk());
        call(delete("/api/categories/" + food)).andExpect(status().isNoContent());
        call(get("/api/budgets")).andExpect(jsonPath("$.length()").value(0));
    }

    @Test
    void warnsOnceAtEightyPercentAndOnceAtTheLimit() throws Exception {
        setBudget(food, "1000").andExpect(status().isOk());

        addExpense("799", TODAY, food);
        assertThat(budgetAlerts()).isEmpty();
        addExpense("1", TODAY, food);
        assertThat(budgetAlerts()).containsExactly("Vas en el 80 % de tu presupuesto de Comida prueba");
        addExpense("100", TODAY, food);
        assertThat(budgetAlerts()).hasSize(1);
        addExpense("100", TODAY, food);
        assertThat(budgetAlerts()).hasSize(2).contains("Llegaste al límite de tu presupuesto de Comida prueba");
        addExpense("500", TODAY, food);
        assertThat(budgetAlerts()).hasSize(2);
    }

    @Test
    void jumpingPastTheLimitWarnsOnlyAboutTheLimitAndRaisingTheBudgetWarnsAgain() throws Exception {
        setBudget(food, "1000").andExpect(status().isOk());
        addExpense("1500", TODAY, food);
        assertThat(budgetAlerts()).containsExactly("Llegaste al límite de tu presupuesto de Comida prueba");

        setBudget(food, "2000").andExpect(status().isOk());
        addExpense("399", TODAY, food);
        assertThat(budgetAlerts()).hasSize(2).contains("Vas en el 94 % de tu presupuesto de Comida prueba");
    }

    @Test
    void anExpenseOfAPastMonthOrWithoutBudgetNeverWarns() throws Exception {
        addExpense("5000", TODAY, food);
        setBudget(food, "1000").andExpect(status().isOk());
        addExpense("5000", TODAY.withDayOfMonth(1).minusDays(1), food);
        addExpense("5000", TODAY, null);

        assertThat(budgetAlerts()).isEmpty();
    }

    private List<String> budgetAlerts() {
        long userId = Long.parseLong(jwtService.parseAccessToken(token).getSubject());
        return jdbc.queryForList("SELECT title FROM notifications WHERE user_id = ? AND dedupe_key LIKE 'budget:%'",
                String.class, userId);
    }

    private ResultActions setBudget(long categoryId, String amount) throws Exception {
        return call(put("/api/budgets/" + categoryId).contentType(MediaType.APPLICATION_JSON)
                .content("{\"monthlyAmount\": " + amount + "}"));
    }

    private void addExpense(String amount, LocalDate date, Long categoryId) throws Exception {
        call(post("/api/expenses").contentType(MediaType.APPLICATION_JSON).content("""
                {"amount": %s, "date": "%s", "paymentMethod": "CASH", "categoryId": %s}
                """.formatted(amount, date, categoryId))).andExpect(status().isCreated());
    }

    private long createCategory(String name, String type) throws Exception {
        return read(call(post("/api/categories").contentType(MediaType.APPLICATION_JSON)
                .content("{\"name\": \"" + name + "\", \"type\": \"" + type + "\"}"))
                .andExpect(status().isCreated())).get("id").asLong();
    }

    private ResultActions call(MockHttpServletRequestBuilder request) throws Exception {
        return mockMvc.perform(request.header("Authorization", "Bearer " + token));
    }

    private String registerUser() throws Exception {
        RegisterRequest request = new RegisterRequest(
                "Budget User", "budget-" + UUID.randomUUID() + "@korofin.com", "Password123");
        return read(mockMvc.perform(post("/api/users/register").contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isCreated())).get("accessToken").asText();
    }

    private JsonNode read(ResultActions actions) throws Exception {
        return objectMapper.readTree(actions.andReturn().getResponse().getContentAsString());
    }
}
