package com.korofin.backend.account.controller;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import com.korofin.backend.account.dto.AccountAdjustmentRequest;
import com.korofin.backend.account.dto.AccountMovementResponse;
import com.korofin.backend.account.dto.TransferRequest;
import com.korofin.backend.account.dto.TransferResponse;
import com.korofin.backend.account.entity.AccountMovementType;
import com.korofin.backend.account.exception.AccountNotFoundException;
import com.korofin.backend.account.exception.ArchivedAccountException;
import com.korofin.backend.account.exception.InsufficientAccountFundsException;
import com.korofin.backend.account.service.AccountMovementService;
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
import java.util.UUID;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Libro de una cuenta: listado, ajustes y traspasos. Comparten test porque comparten la superficie
 * inmutable (crear + listar, sin actualizar ni borrar). Se carga también {@link AccountController}
 * porque {@code /api/accounts/transfers} convive con su {@code /{id}}.
 */
@WebMvcTest({AccountController.class, AccountMovementController.class})
@Import(SecurityConfig.class)
class AccountMovementControllerTest {

    private static final String AUTH_HEADER = "Bearer test-token";

    @Autowired
    private MockMvc mockMvc;

    private final ObjectMapper objectMapper = new ObjectMapper().registerModule(new JavaTimeModule());

    @MockitoBean
    private AccountMovementService accountMovementService;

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
    void getMovementsReturns200WithPagedResults() throws Exception {
        Pageable pageable = PageRequest.of(0, 20);
        when(accountMovementService.getMovements(eq(10L), any(Pageable.class))).thenReturn(
                new PageImpl<>(List.of(movement(5L, AccountMovementType.DEPOSIT, null)), pageable, 1));

        mockMvc.perform(get("/api/accounts/10/movements").header("Authorization", AUTH_HEADER))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(1))
                .andExpect(jsonPath("$.content[0].type").value("DEPOSIT"))
                .andExpect(jsonPath("$.content[0].accountId").value(10));
    }

    @Test
    void getMovementsReturns404ForAnotherUsersAccount() throws Exception {
        when(accountMovementService.getMovements(eq(99L), any(Pageable.class)))
                .thenThrow(new AccountNotFoundException());

        mockMvc.perform(get("/api/accounts/99/movements").header("Authorization", AUTH_HEADER))
                .andExpect(status().isNotFound());
    }

    @Test
    void createAdjustmentReturns201WithTheBalanceAfter() throws Exception {
        AccountAdjustmentRequest request = new AccountAdjustmentRequest(
                AccountMovementType.ADJUSTMENT_OUT, new BigDecimal("40"), null, "Gasto no registrado");
        when(accountMovementService.createAdjustment(eq(10L), any(AccountAdjustmentRequest.class)))
                .thenReturn(movement(7L, AccountMovementType.ADJUSTMENT_OUT, null)
                        .withAccountBalanceAfter(new BigDecimal("60")));

        mockMvc.perform(post("/api/accounts/10/adjustments")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(7))
                .andExpect(jsonPath("$.type").value("ADJUSTMENT_OUT"))
                .andExpect(jsonPath("$.accountBalanceAfter").value(60));
    }

    @Test
    void createAdjustmentReturns400WhenTheNoteIsMissing() throws Exception {
        AccountAdjustmentRequest request = new AccountAdjustmentRequest(
                AccountMovementType.ADJUSTMENT_IN, new BigDecimal("40"), null, " ");

        mockMvc.perform(post("/api/accounts/10/adjustments")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La nota del ajuste es obligatoria"));

        verifyNoInteractions(accountMovementService);
    }

    @Test
    void createAdjustmentReturns400WhenTheAmountIsNotPositive() throws Exception {
        AccountAdjustmentRequest request = new AccountAdjustmentRequest(
                AccountMovementType.ADJUSTMENT_IN, BigDecimal.ZERO, null, "x");

        mockMvc.perform(post("/api/accounts/10/adjustments")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("El monto del ajuste debe ser mayor a cero"));
    }

    @Test
    void createAdjustmentReturns400WhenTheTypeIsMissing() throws Exception {
        mockMvc.perform(post("/api/accounts/10/adjustments")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"amount\": 5, \"note\": \"x\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("El tipo de ajuste es obligatorio"));
    }

    @Test
    void createAdjustmentReturns400WhenTheBalanceIsNotEnough() throws Exception {
        when(accountMovementService.createAdjustment(eq(10L), any(AccountAdjustmentRequest.class)))
                .thenThrow(new InsufficientAccountFundsException());

        mockMvc.perform(post("/api/accounts/10/adjustments")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"type\": \"ADJUSTMENT_OUT\", \"amount\": 999999, \"note\": \"x\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La cuenta no tiene saldo suficiente para este movimiento"));
    }

    @Test
    void createAdjustmentReturns400ForAnArchivedAccount() throws Exception {
        when(accountMovementService.createAdjustment(eq(10L), any(AccountAdjustmentRequest.class)))
                .thenThrow(new ArchivedAccountException());

        mockMvc.perform(post("/api/accounts/10/adjustments")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"type\": \"ADJUSTMENT_IN\", \"amount\": 5, \"note\": \"x\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La cuenta está archivada y no admite movimientos"));
    }

    @Test
    void createAdjustmentReturns404ForAnotherUsersAccount() throws Exception {
        when(accountMovementService.createAdjustment(eq(99L), any(AccountAdjustmentRequest.class)))
                .thenThrow(new AccountNotFoundException());

        mockMvc.perform(post("/api/accounts/99/adjustments")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"type\": \"ADJUSTMENT_IN\", \"amount\": 5, \"note\": \"x\"}"))
                .andExpect(status().isNotFound());
    }

    @Test
    void createTransferReturns201WithBothLegs() throws Exception {
        TransferRequest request = new TransferRequest(
                10L, 20L, new BigDecimal("400"), LocalDate.of(2026, 6, 2), "Ahorro");
        UUID transferId = UUID.randomUUID();
        when(accountMovementService.createTransfer(any(TransferRequest.class))).thenReturn(new TransferResponse(
                transferId,
                movement(1L, AccountMovementType.TRANSFER_OUT, transferId).withAccountBalanceAfter(new BigDecimal("600")),
                movement(2L, AccountMovementType.TRANSFER_IN, transferId).withAccountBalanceAfter(new BigDecimal("400"))));

        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(request)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.transferId").value(transferId.toString()))
                .andExpect(jsonPath("$.from.type").value("TRANSFER_OUT"))
                .andExpect(jsonPath("$.from.accountBalanceAfter").value(600))
                .andExpect(jsonPath("$.to.type").value("TRANSFER_IN"))
                .andExpect(jsonPath("$.to.accountBalanceAfter").value(400));
    }

    @Test
    void createTransferReturns400WhenTheOriginIsMissing() throws Exception {
        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"toAccountId\": 20, \"amount\": 5}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La cuenta de origen es obligatoria"));

        verifyNoInteractions(accountMovementService);
    }

    @Test
    void createTransferReturns400WhenTheAmountIsNegative() throws Exception {
        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fromAccountId\": 10, \"toAccountId\": 20, \"amount\": -5}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("El monto del traspaso debe ser mayor a cero"));
    }

    @Test
    void createTransferReturns400WhenTheDateIsInTheFuture() throws Exception {
        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fromAccountId\": 10, \"toAccountId\": 20, \"amount\": 5, \"date\": \"2099-01-01\"}"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void createTransferReturns400WhenTheOriginHasNoFunds() throws Exception {
        when(accountMovementService.createTransfer(any(TransferRequest.class)))
                .thenThrow(new InsufficientAccountFundsException());

        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fromAccountId\": 10, \"toAccountId\": 20, \"amount\": 999999}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La cuenta no tiene saldo suficiente para este movimiento"));
    }

    @Test
    void createTransferReturns400ForTheSameAccount() throws Exception {
        when(accountMovementService.createTransfer(any(TransferRequest.class)))
                .thenThrow(new IllegalArgumentException("La cuenta de origen y la de destino deben ser distintas"));

        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fromAccountId\": 10, \"toAccountId\": 10, \"amount\": 5}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("La cuenta de origen y la de destino deben ser distintas"));
    }

    @Test
    void createTransferReturns404WhenAnAccountBelongsToAnotherUser() throws Exception {
        when(accountMovementService.createTransfer(any(TransferRequest.class)))
                .thenThrow(new AccountNotFoundException());

        mockMvc.perform(post("/api/accounts/transfers")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"fromAccountId\": 99, \"toAccountId\": 20, \"amount\": 5}"))
                .andExpect(status().isNotFound());
    }

    /**
     * El libro es inmutable: sobre las rutas del libro solo existen GET (listar) y POST (crear). Un
     * PUT, PATCH o DELETE devuelven 405 porque ningún handler los mapea.
     */
    @Test
    void thereIsNoUpdateNorDeleteEndpointForMovementsAdjustmentsNorTransfers() throws Exception {
        mockMvc.perform(put("/api/accounts/10/movements")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"amount\": 1}"))
                .andExpect(status().isMethodNotAllowed());
        mockMvc.perform(delete("/api/accounts/10/movements").header("Authorization", AUTH_HEADER))
                .andExpect(status().isMethodNotAllowed());
        mockMvc.perform(patch("/api/accounts/10/movements")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"amount\": 1}"))
                .andExpect(status().isMethodNotAllowed());

        mockMvc.perform(put("/api/accounts/10/adjustments")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"amount\": 1}"))
                .andExpect(status().isMethodNotAllowed());
        mockMvc.perform(delete("/api/accounts/10/adjustments").header("Authorization", AUTH_HEADER))
                .andExpect(status().isMethodNotAllowed());

        mockMvc.perform(delete("/api/accounts/transfers").header("Authorization", AUTH_HEADER))
                .andExpect(status().isMethodNotAllowed());
        mockMvc.perform(patch("/api/accounts/transfers")
                        .header("Authorization", AUTH_HEADER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"amount\": 1}"))
                .andExpect(status().isMethodNotAllowed());

        verifyNoInteractions(accountMovementService);
    }

    @Test
    void getMovementsReturns403WithoutAuthToken() throws Exception {
        mockMvc.perform(get("/api/accounts/10/movements"))
                .andExpect(status().isForbidden());
    }

    private AccountMovementResponse movement(long id, AccountMovementType type, UUID transferId) {
        return new AccountMovementResponse(id, 10L, type, new BigDecimal("100"),
                LocalDate.of(2026, 6, 2), null, transferId, null, null);
    }
}
