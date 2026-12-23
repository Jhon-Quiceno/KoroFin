package com.korofin.backend.account.controller;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import com.korofin.backend.account.dto.AccountRequest;
import com.korofin.backend.account.dto.AccountResponse;
import com.korofin.backend.account.dto.AccountUpdateRequest;
import com.korofin.backend.account.entity.AccountType;
import com.korofin.backend.account.exception.AccountNotEmptyException;
import com.korofin.backend.account.exception.AccountNotFoundException;
import com.korofin.backend.account.service.AccountService;
import com.korofin.backend.common.config.JwtProperties;
import com.korofin.backend.common.config.SecurityConfig;
import com.korofin.backend.common.security.JwtService;
import com.korofin.backend.user.repository.UserRepository;
import io.jsonwebtoken.Claims;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.mapping.JpaMetamodelMappingContext;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@WebMvcTest(AccountController.class)
@Import(SecurityConfig.class)
class AccountControllerTest {

    private static final String AUTH_HEADER = "Bearer test-token";

    @Autowired
    private MockMvc mockMvc;

    private final ObjectMapper objectMapper = new ObjectMapper().registerModule(new JavaTimeModule());

    @MockitoBean
    private AccountService accountService;

    @MockitoBean
    private JwtProperties jwtProperties;

    @MockitoBean
    private JwtService jwtService;

    @MockitoBean
    private UserRepository userRepository;

    @MockitoBean
    private JpaMetamodelMappingContext jpaMetamodelMappingContext;

    @BeforeEach
    void setUp() {
        Claims mockClaims = org.mockito.Mockito.mock(Claims.class);
        when(mockClaims.getSubject()).thenReturn("1");
        when(jwtService.parseAccessToken(any())).thenReturn(mockClaims);
        when(userRepository.existsById(1L)).thenReturn(true);
    }

    @Test
    void getAccountsReturns200WithAPageAndExcludesArchivedByDefault() throws Exception {
        Pageable pageable = PageRequest.of(0, 20);
        when(accountService.getAccounts(eq(false), any(Pageable.class)))
                .thenReturn(new PageImpl<>(List.of(response(10L, AccountType.BANK, "100")), pageable, 1));

        mockMvc.perform(get("/api/accounts").header("Authorization", AUTH_HEADER))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(1))
                .andExpect(jsonPath("$.content[0].id").value(10))
                .andExpect(jsonPath("$.content[0].currentBalance").value(100))
                .andExpect(jsonPath("$.content[0].type").value("BANK"));
    }

    @Test
    void getAccountsHonorsIncludeArchivedTrue() throws Exception {
        when(accountService.getAccounts(eq(true), any(Pageable.class)))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 20), 0));

        mockMvc.perform(get("/api/accounts?includeArchived=true").header("Authorization", AUTH_HEADER))
                .andExpect(status().isOk());

        verify(accountService).getAccounts(eq(true), any(Pageable.class));
    }

    @Test
    void getAccountReturns200() throws Exception {
        when(accountService.getAccount(10L)).thenReturn(response(10L, AccountType.SAVINGS, "250"));

        mockMvc.perform(get("/api/accounts/10").header("Authorization", AUTH_HEADER))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.name").value("Cuenta 10"))
                .andExpect(jsonPath("$.archived").value(false));
    }

    @Test
    void getAccountReturns404WhenItBelongsToAnotherUser() throws Exception {
        when(accountService.getAccount(99L)).thenThrow(new AccountNotFoundException());

        mockMvc.perform(get("/api/accounts/99").header("Authorization", AUTH_HEADER))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").value("Cuenta no encontrada"));
    }

    @Test
    void createAccountReturns201WithTheBody() throws Exception {
        AccountRequest request = new AccountRequest(
                "Bancolombia", AccountType.BANK, "Bancolombia", "1234", new BigDecimal("500000"), null, null);
        when(accountService.createAccount(any(AccountRequest.class)))
                .thenReturn(response(10L, AccountType.BANK, "500000"));

        mockMvc.perform(post("/api/accounts")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(10))
                .andExpect(jsonPath("$.currentBalance").value(500000));
    }

    @Test
    void createAccountReturns400WhenTheNameIsBlank() throws Exception {
        AccountRequest request = new AccountRequest(" ", AccountType.CASH, null, null, null, null, null);

        mockMvc.perform(post("/api/accounts")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("El nombre de la cuenta es obligatorio"));

        verifyNoInteractions(accountService);
    }

    @Test
    void createAccountReturns400WhenTheTypeIsMissing() throws Exception {
        mockMvc.perform(post("/api/accounts")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"Banco\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("El tipo de cuenta es obligatorio"));
    }

    @Test
    void createAccountReturns400WhenTheInitialBalanceIsNegative() throws Exception {
        AccountRequest request = new AccountRequest(
                "Banco", AccountType.BANK, null, null, new BigDecimal("-1"), null, null);

        mockMvc.perform(post("/api/accounts")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("El saldo inicial no puede ser negativo"));
    }

    @Test
    void createAccountReturns400WhenTheInitialBalanceHasMoreThanTwoDecimals() throws Exception {
        AccountRequest request = new AccountRequest(
                "Banco", AccountType.BANK, null, null, new BigDecimal("10.999"), null, null);

        mockMvc.perform(post("/api/accounts")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isBadRequest());
    }

    @Test
    void createAccountReturns400WhenLastFourIsNotFourDigits() throws Exception {
        AccountRequest request = new AccountRequest(
                "Debito", AccountType.DEBIT_CARD, null, "12345", null, null, null);

        mockMvc.perform(post("/api/accounts")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("Los últimos dígitos deben ser exactamente 4 números"));
    }

    @Test
    void createAccountReturns400WhenTheTargetIsNotPositive() throws Exception {
        AccountRequest request = new AccountRequest(
                "Viaje", AccountType.SAVINGS, null, null, null, BigDecimal.ZERO, LocalDate.of(2027, 1, 1));

        mockMvc.perform(post("/api/accounts")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La meta debe ser mayor a cero"));
    }

    @Test
    void createAccountReturns400WhenTheServiceRejectsATargetOnANonSavingsAccount() throws Exception {
        when(accountService.createAccount(any(AccountRequest.class)))
                .thenThrow(new IllegalArgumentException("La meta de ahorro solo aplica a cuentas de tipo SAVINGS"));

        mockMvc.perform(post("/api/accounts")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"Banco\", \"type\": \"BANK\", \"targetAmount\": 100}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La meta de ahorro solo aplica a cuentas de tipo SAVINGS"));
    }

    @Test
    void updateAccountReturns200() throws Exception {
        AccountUpdateRequest request = new AccountUpdateRequest("Nuevo", "Nu", "9999", null, null, null);
        when(accountService.updateAccount(eq(10L), any(AccountUpdateRequest.class)))
                .thenReturn(response(10L, AccountType.BANK, "0"));

        mockMvc.perform(put("/api/accounts/10")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(10));
    }

    @Test
    void updateAccountReturns400WhenArchivingAnAccountWithBalance() throws Exception {
        when(accountService.updateAccount(eq(10L), any(AccountUpdateRequest.class)))
                .thenThrow(new AccountNotEmptyException());

        mockMvc.perform(put("/api/accounts/10")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"Banco\", \"archived\": true}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("Solo se puede archivar una cuenta con saldo cero"));
    }

    @Test
    void updateAccountReturns404WhenItBelongsToAnotherUser() throws Exception {
        when(accountService.updateAccount(eq(99L), any(AccountUpdateRequest.class)))
                .thenThrow(new AccountNotFoundException());

        mockMvc.perform(put("/api/accounts/99")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"Banco\"}"))
                .andExpect(status().isNotFound());
    }

    @Test
    void updateAccountReturns400WhenTheNameIsBlank() throws Exception {
        mockMvc.perform(put("/api/accounts/10")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\": \"\"}"))
                .andExpect(status().isBadRequest());

        verifyNoInteractions(accountService);
    }

    @Test
    void thereIsNoDeleteNorPatchEndpointForAccounts() throws Exception {
        mockMvc.perform(delete("/api/accounts/10").header("Authorization", AUTH_HEADER))
                .andExpect(status().isMethodNotAllowed());
        mockMvc.perform(patch("/api/accounts/10")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{}"))
                .andExpect(status().isMethodNotAllowed());

        verifyNoInteractions(accountService);
    }

    @Test
    void getAccountsReturns403WithoutAuthToken() throws Exception {
        mockMvc.perform(get("/api/accounts"))
                .andExpect(status().isForbidden());
    }

    private AccountResponse response(long id, AccountType type, String balance) {
        return new AccountResponse(id, "Cuenta " + id, type, null, null,
                new BigDecimal(balance), null, null, false, null);
    }
}
