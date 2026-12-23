package com.korofin.backend.expense.service;

import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.account.exception.InsufficientAccountFundsException;
import com.korofin.backend.account.service.AccountMovementService;
import com.korofin.backend.card.dto.CardMovementResponse;
import com.korofin.backend.card.entity.CardMovement;
import com.korofin.backend.card.exception.CardPurchaseOverLimitException;
import com.korofin.backend.card.service.CardMovementService;
import com.korofin.backend.debt.dto.DebtPaymentResponse;
import com.korofin.backend.debt.entity.DebtPayment;
import com.korofin.backend.debt.service.DebtPaymentService;
import com.korofin.backend.expense.exception.LinkedExpenseModificationException;
import com.korofin.backend.expense.dto.ExpenseRequest;
import com.korofin.backend.expense.dto.ExpenseResponse;
import com.korofin.backend.expense.entity.Category;
import com.korofin.backend.expense.entity.Expense;
import com.korofin.backend.expense.entity.PaymentMethodType;
import com.korofin.backend.user.entity.User;
import com.korofin.backend.expense.event.ExpenseCreatedEvent;
import com.korofin.backend.common.exception.ResourceNotFoundException;
import com.korofin.backend.expense.mapper.ExpenseMapper;
import com.korofin.backend.expense.repository.CategoryRepository;
import com.korofin.backend.expense.repository.ExpenseRepository;
import com.korofin.backend.user.repository.UserRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class ExpenseServiceTest {

    @Mock
    private ExpenseRepository expenseRepository;

    @Mock
    private CategoryRepository categoryRepository;

    @Mock
    private UserRepository userRepository;

    @Mock
    private ExpenseMapper expenseMapper;

    @Mock
    private ApplicationEventPublisher eventPublisher;

    @Mock
    private CardMovementService cardMovementService;

    @Mock
    private DebtPaymentService debtPaymentService;

    @Mock
    private AccountMovementService accountMovementService;

    @InjectMocks
    private ExpenseService expenseService;

    @AfterEach
    void clearContext() {
        SecurityContextHolder.clearContext();
    }

    @Test
    void createExpenseShouldSaveExpenseForCurrentUserWithoutCategory() {
        setAuthenticatedUser(1L);
        ExpenseRequest request = new ExpenseRequest(
                BigDecimal.valueOf(200), "Super", LocalDate.now(), PaymentMethodType.CASH, null
        );
        Expense mappedExpense = new Expense();
        Expense savedExpense = new Expense();
        savedExpense.setId(10L);
        ExpenseResponse response = new ExpenseResponse(
                10L, BigDecimal.valueOf(200), "Super", LocalDate.now(), PaymentMethodType.CASH, null, null
        );

        when(expenseMapper.toEntity(request)).thenReturn(mappedExpense);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(expenseRepository.save(mappedExpense)).thenReturn(savedExpense);
        when(expenseMapper.toResponse(savedExpense)).thenReturn(response);

        ExpenseResponse createdExpense = expenseService.createExpense(request);

        Assertions.assertEquals(10L, createdExpense.id());
        Assertions.assertNull(mappedExpense.getCategory());
        Assertions.assertEquals(1L, mappedExpense.getUser().getId());
    }

    @Test
    void createExpenseShouldPublishExpenseCreatedEventWithOwnerAndSavedId() {
        setAuthenticatedUser(1L);
        ExpenseRequest request = new ExpenseRequest(
                BigDecimal.valueOf(200), "Super", LocalDate.now(), PaymentMethodType.CASH, null
        );
        Expense mappedExpense = new Expense();
        Expense savedExpense = new Expense();
        savedExpense.setId(42L);

        when(expenseMapper.toEntity(request)).thenReturn(mappedExpense);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(expenseRepository.save(mappedExpense)).thenReturn(savedExpense);
        when(expenseMapper.toResponse(savedExpense)).thenReturn(
                new ExpenseResponse(42L, BigDecimal.valueOf(200), "Super", LocalDate.now(), PaymentMethodType.CASH, null, null)
        );

        expenseService.createExpense(request);

        ArgumentCaptor<ExpenseCreatedEvent> captor = ArgumentCaptor.forClass(ExpenseCreatedEvent.class);
        verify(eventPublisher).publishEvent(captor.capture());
        Assertions.assertEquals(1L, captor.getValue().userId());
        Assertions.assertEquals(42L, captor.getValue().expenseId());
    }

    @Test
    void updateExpenseShouldNotPublishExpenseCreatedEvent() {
        setAuthenticatedUser(1L);
        ExpenseRequest request = new ExpenseRequest(
                BigDecimal.valueOf(100), "Renta", LocalDate.now(), PaymentMethodType.CASH, null
        );
        Expense existing = new Expense();
        existing.setId(20L);
        existing.setUser(buildUser(1L));
        when(expenseRepository.findByIdAndUser_Id(20L, 1L)).thenReturn(Optional.of(existing));
        when(expenseRepository.save(existing)).thenReturn(existing);
        when(expenseMapper.toResponse(existing)).thenReturn(
                new ExpenseResponse(20L, BigDecimal.valueOf(100), "Renta", LocalDate.now(), PaymentMethodType.CASH, null, null)
        );

        expenseService.updateExpense(20L, request);

        verify(eventPublisher, never()).publishEvent(any(ExpenseCreatedEvent.class));
    }

    @Test
    void createExpenseShouldResolveOwnedCategoryWhenCategoryIdProvided() {
        setAuthenticatedUser(1L);
        ExpenseRequest request = new ExpenseRequest(
                BigDecimal.valueOf(200), "Super", LocalDate.now(), PaymentMethodType.DEBIT_CARD, 4L
        );
        Expense mappedExpense = new Expense();
        Category category = new Category();
        category.setId(4L);
        category.setName("Alimentación");

        when(expenseMapper.toEntity(request)).thenReturn(mappedExpense);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(categoryRepository.findByIdAndUser_Id(4L, 1L)).thenReturn(Optional.of(category));
        when(expenseRepository.save(mappedExpense)).thenReturn(mappedExpense);
        when(expenseMapper.toResponse(mappedExpense)).thenReturn(
                new ExpenseResponse(1L, BigDecimal.valueOf(200), "Super", LocalDate.now(),
                        PaymentMethodType.DEBIT_CARD, 4L, "Alimentación")
        );

        ExpenseResponse createdExpense = expenseService.createExpense(request);

        Assertions.assertEquals(4L, createdExpense.categoryId());
        Assertions.assertEquals(category, mappedExpense.getCategory());
    }

    @Test
    void createExpenseShouldThrowNotFoundWhenCategoryBelongsToAnotherUser() {
        setAuthenticatedUser(1L);
        ExpenseRequest request = new ExpenseRequest(
                BigDecimal.valueOf(200), "Super", LocalDate.now(), PaymentMethodType.CASH, 99L
        );
        Expense mappedExpense = new Expense();

        when(expenseMapper.toEntity(request)).thenReturn(mappedExpense);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(categoryRepository.findByIdAndUser_Id(99L, 1L)).thenReturn(Optional.empty());

        Assertions.assertThrows(ResourceNotFoundException.class, () -> expenseService.createExpense(request));
    }

    @Test
    void updateExpenseShouldThrowNotFoundWhenExpenseBelongsToAnotherUser() {
        setAuthenticatedUser(1L);
        ExpenseRequest request = new ExpenseRequest(
                BigDecimal.valueOf(100), null, LocalDate.now(), PaymentMethodType.CASH, null
        );
        when(expenseRepository.findByIdAndUser_Id(20L, 1L)).thenReturn(Optional.empty());

        Assertions.assertThrows(ResourceNotFoundException.class, () -> expenseService.updateExpense(20L, request));
    }

    @Test
    void deleteExpenseShouldDeleteWhenOwnedByCurrentUser() {
        setAuthenticatedUser(3L);
        Expense expense = new Expense();
        expense.setId(55L);
        expense.setUser(buildUser(3L));
        when(expenseRepository.findByIdAndUser_Id(55L, 3L)).thenReturn(Optional.of(expense));

        expenseService.deleteExpense(55L);

        verify(expenseRepository).delete(expense);
    }

    @Test
    void deleteExpenseShouldThrowNotFoundWhenOwnedByAnotherUser() {
        setAuthenticatedUser(3L);
        when(expenseRepository.findByIdAndUser_Id(55L, 3L)).thenReturn(Optional.empty());

        Assertions.assertThrows(ResourceNotFoundException.class, () -> expenseService.deleteExpense(55L));
    }

    @Test
    void getExpensesShouldApplyCategoryDateRangeAndPaymentMethodFilters() {
        setAuthenticatedUser(1L);
        Pageable pageable = PageRequest.of(0, 20);
        Expense expense = new Expense();
        Page<Expense> page = new PageImpl<>(List.of(expense), pageable, 1);
        ExpenseResponse response = new ExpenseResponse(
                1L, BigDecimal.TEN, null, LocalDate.now(), PaymentMethodType.CASH, 4L, "Alimentación"
        );
        LocalDate from = LocalDate.of(2026, 1, 1);
        LocalDate to = LocalDate.of(2026, 1, 31);

        when(expenseRepository.findAll(any(Specification.class), any(Pageable.class)))
                .thenReturn(page);
        when(expenseMapper.toResponse(expense)).thenReturn(response);

        Page<ExpenseResponse> result = expenseService.getExpenses(4L, from, to, PaymentMethodType.CASH, pageable);

        Assertions.assertEquals(1, result.getTotalElements());
        Assertions.assertEquals(PaymentMethodType.CASH, result.getContent().get(0).paymentMethod());
    }

    @Test
    void getExpensesShouldAllowNullFilters() {
        setAuthenticatedUser(1L);
        Pageable pageable = PageRequest.of(0, 20);
        Page<Expense> page = new PageImpl<>(List.of(), pageable, 0);

        when(expenseRepository.findAll(any(Specification.class), any(Pageable.class)))
                .thenReturn(page);

        Page<ExpenseResponse> result = expenseService.getExpenses(null, null, null, null, pageable);

        Assertions.assertTrue(result.isEmpty());
    }

    @Test
    void createExpenseWithExplicitUserIdDoesNotReadSecurityContext() {
        ExpenseRequest request = new ExpenseRequest(
                BigDecimal.valueOf(50), "Uber", LocalDate.now(), PaymentMethodType.OTHER, null
        );
        Expense mappedExpense = new Expense();
        Expense savedExpense = new Expense();
        savedExpense.setId(77L);

        when(expenseMapper.toEntity(request)).thenReturn(mappedExpense);
        when(userRepository.getReferenceById(9L)).thenReturn(buildUser(9L));
        when(expenseRepository.save(mappedExpense)).thenReturn(savedExpense);
        when(expenseMapper.toResponse(savedExpense)).thenReturn(
                new ExpenseResponse(77L, BigDecimal.valueOf(50), "Uber", LocalDate.now(), PaymentMethodType.OTHER, null, null)
        );

        ExpenseResponse response = expenseService.createExpense(9L, request);

        Assertions.assertEquals(77L, response.id());
        Assertions.assertEquals(9L, mappedExpense.getUser().getId());
    }

    // --- Fase 1: vinculo gasto <-> tarjeta/deuda -------------------------------------------

    @Test
    void createExpenseWithCardIdLinksThePurchaseToTheSameExpenseAndPublishesOneEvent() {
        ExpenseRequest request = cardRequest(8L, 3, PaymentMethodType.CREDIT_CARD);
        Expense mapped = new Expense();
        Expense saved = new Expense();
        saved.setId(50L);
        ExpenseResponse mappedResponse = new ExpenseResponse(
                50L, BigDecimal.valueOf(300000), "TV", LocalDate.now(), PaymentMethodType.CREDIT_CARD,
                null, null, null, 31L);

        when(expenseMapper.toEntity(request)).thenReturn(mapped);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(expenseRepository.save(mapped)).thenReturn(saved);
        when(cardMovementService.registerPurchaseForExpense(1L, 8L, saved, 3))
                .thenReturn(org.mockito.Mockito.mock(CardMovementResponse.class));
        when(expenseMapper.toResponse(saved)).thenReturn(mappedResponse);

        ExpenseResponse response = expenseService.createExpense(1L, request);

        verify(cardMovementService).registerPurchaseForExpense(1L, 8L, saved, 3);
        verifyNoInteractions(debtPaymentService);
        // Un solo gasto: el servicio de tarjeta enlaza el existente, ExpenseService no guarda otro.
        verify(expenseRepository, times(1)).save(any(Expense.class));
        ArgumentCaptor<ExpenseCreatedEvent> eventCaptor = ArgumentCaptor.forClass(ExpenseCreatedEvent.class);
        verify(eventPublisher, times(1)).publishEvent(eventCaptor.capture());
        assertThat(eventCaptor.getValue().expenseId()).isEqualTo(50L);
        assertThat(response.cardMovementId()).isEqualTo(31L);
    }

    @Test
    void createExpenseWithDebtIdLinksThePaymentToTheSameExpenseAndPublishesOneEvent() {
        ExpenseRequest request = debtRequest(3L, PaymentMethodType.TRANSFER);
        Expense mapped = new Expense();
        Expense saved = new Expense();
        saved.setId(51L);

        when(expenseMapper.toEntity(request)).thenReturn(mapped);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(expenseRepository.save(mapped)).thenReturn(saved);
        when(debtPaymentService.createPaymentForExpense(1L, 3L, saved))
                .thenReturn(org.mockito.Mockito.mock(DebtPaymentResponse.class));
        when(expenseMapper.toResponse(saved)).thenReturn(new ExpenseResponse(
                51L, BigDecimal.valueOf(200000), "Cuota", LocalDate.now(), PaymentMethodType.TRANSFER,
                null, null, 40L, null));

        ExpenseResponse response = expenseService.createExpense(1L, request);

        verify(debtPaymentService).createPaymentForExpense(1L, 3L, saved);
        verifyNoInteractions(cardMovementService);
        verify(expenseRepository, times(1)).save(any(Expense.class));
        verify(eventPublisher, times(1)).publishEvent(any(ExpenseCreatedEvent.class));
        assertThat(response.debtPaymentId()).isEqualTo(40L);
    }

    @Test
    void createExpenseRejectedByTheCardServiceDoesNotPublishTheEvent() {
        ExpenseRequest request = cardRequest(8L, null, PaymentMethodType.CREDIT_CARD);
        Expense mapped = new Expense();
        Expense saved = new Expense();
        saved.setId(50L);

        when(expenseMapper.toEntity(request)).thenReturn(mapped);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(expenseRepository.save(mapped)).thenReturn(saved);
        when(cardMovementService.registerPurchaseForExpense(1L, 8L, saved, null))
                .thenThrow(new CardPurchaseOverLimitException());

        assertThatThrownBy(() -> expenseService.createExpense(1L, request))
                .isInstanceOf(CardPurchaseOverLimitException.class);

        verify(eventPublisher, never()).publishEvent(any(Object.class));
    }

    @Test
    void createExpenseWithCardIdAndDebtIdIsRejectedBeforeSavingAnything() {
        ExpenseRequest request = new ExpenseRequest(
                BigDecimal.TEN, "x", LocalDate.now(), PaymentMethodType.CREDIT_CARD, null, 8L, null, 3L);

        assertThatThrownBy(() -> expenseService.createExpense(1L, request))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("No se puede asociar un gasto a una tarjeta y a una deuda a la vez");

        assertNothingPersisted();
    }

    @Test
    void createExpenseWithCardIdRequiresCreditCardPaymentMethod() {
        ExpenseRequest request = cardRequest(8L, null, PaymentMethodType.CASH);

        assertThatThrownBy(() -> expenseService.createExpense(1L, request))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("Un gasto asociado a una tarjeta debe pagarse con tarjeta de crédito");

        assertNothingPersisted();
    }

    @Test
    void createExpenseWithDebtIdDoesNotAllowCreditCardPaymentMethod() {
        ExpenseRequest request = debtRequest(3L, PaymentMethodType.CREDIT_CARD);

        assertThatThrownBy(() -> expenseService.createExpense(1L, request))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("Un abono a una deuda no puede pagarse con tarjeta de crédito");

        assertNothingPersisted();
    }

    @Test
    void createExpenseWithInstallmentsButWithoutCardIdIsRejected() {
        ExpenseRequest request = new ExpenseRequest(
                BigDecimal.TEN, "x", LocalDate.now(), PaymentMethodType.CREDIT_CARD, null, null, 3, null);

        assertThatThrownBy(() -> expenseService.createExpense(1L, request))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("Las cuotas solo aplican a un gasto asociado a una tarjeta");

        assertNothingPersisted();
    }

    @Test
    void createExpenseWithFewerThanTwoInstallmentsIsRejected() {
        ExpenseRequest request = cardRequest(8L, 1, PaymentMethodType.CREDIT_CARD);

        assertThatThrownBy(() -> expenseService.createExpense(1L, request))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("El número de cuotas debe ser al menos 2");

        assertNothingPersisted();
    }

    /** Compatibilidad con datos existentes: CREDIT_CARD sin cardId sigue siendo un gasto manual. */
    @Test
    void createExpenseWithCreditCardMethodButNoCardIdIsAnOrdinaryExpense() {
        ExpenseRequest request = new ExpenseRequest(
                BigDecimal.TEN, "x", LocalDate.now(), PaymentMethodType.CREDIT_CARD, null);
        Expense mapped = new Expense();
        Expense saved = new Expense();
        saved.setId(60L);

        when(expenseMapper.toEntity(request)).thenReturn(mapped);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(expenseRepository.save(mapped)).thenReturn(saved);
        when(expenseMapper.toResponse(saved)).thenReturn(new ExpenseResponse(
                60L, BigDecimal.TEN, "x", LocalDate.now(), PaymentMethodType.CREDIT_CARD, null, null, null, null));

        ExpenseResponse response = expenseService.createExpense(1L, request);

        assertThat(response.id()).isEqualTo(60L);
        verifyNoInteractions(cardMovementService, debtPaymentService);
        verify(eventPublisher, times(1)).publishEvent(any(ExpenseCreatedEvent.class));
    }

    @Test
    void updateLinkedExpenseRejectsAmountChange() {
        setAuthenticatedUser(1L);
        Expense linked = linkedByCardExpense();
        when(expenseRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));
        ExpenseRequest request = updateRequest("99999", linked.getDate(), PaymentMethodType.CREDIT_CARD);

        assertThatThrownBy(() -> expenseService.updateExpense(5L, request))
                .isInstanceOf(LinkedExpenseModificationException.class);

        verify(expenseMapper, never()).updateEntityFromRequest(any(), any());
        verify(expenseRepository, never()).save(any());
    }

    @Test
    void updateLinkedExpenseRejectsDateChange() {
        setAuthenticatedUser(1L);
        Expense linked = linkedByDebtExpense();
        when(expenseRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));
        ExpenseRequest request = updateRequest("1000", linked.getDate().minusDays(1), PaymentMethodType.TRANSFER);

        assertThatThrownBy(() -> expenseService.updateExpense(5L, request))
                .isInstanceOf(LinkedExpenseModificationException.class);

        verify(expenseRepository, never()).save(any());
    }

    @Test
    void updateLinkedExpenseRejectsPaymentMethodChange() {
        setAuthenticatedUser(1L);
        Expense linked = linkedByDebtExpense();
        when(expenseRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));
        ExpenseRequest request = updateRequest("1000", linked.getDate(), PaymentMethodType.CASH);

        assertThatThrownBy(() -> expenseService.updateExpense(5L, request))
                .isInstanceOf(LinkedExpenseModificationException.class);

        verify(expenseRepository, never()).save(any());
    }

    /**
     * Descripcion y categoria siguen editables en un gasto enlazado; un monto igual con distinta
     * escala ("1000.00" vs "1000") no cuenta como cambio. cardId/debtId del PUT se ignoran.
     */
    @Test
    void updateLinkedExpenseAllowsDescriptionAndCategoryAndIgnoresLinkFields() {
        setAuthenticatedUser(1L);
        Expense linked = linkedByCardExpense();
        Category category = new Category();
        category.setId(4L);
        ExpenseRequest request = new ExpenseRequest(
                new BigDecimal("1000.00"), "Nueva descripcion", linked.getDate(),
                PaymentMethodType.CREDIT_CARD, 4L, 99L, 6, null);

        when(expenseRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));
        when(categoryRepository.findByIdAndUser_Id(4L, 1L)).thenReturn(Optional.of(category));
        when(expenseRepository.save(linked)).thenReturn(linked);
        when(expenseMapper.toResponse(linked)).thenReturn(new ExpenseResponse(
                5L, new BigDecimal("1000"), "Nueva descripcion", linked.getDate(),
                PaymentMethodType.CREDIT_CARD, 4L, null, null, 30L));

        ExpenseResponse response = expenseService.updateExpense(5L, request);

        verify(expenseMapper).updateEntityFromRequest(request, linked);
        verify(expenseRepository).save(linked);
        assertThat(linked.getCategory()).isSameAs(category);
        assertThat(response.cardMovementId()).isEqualTo(30L);
        verifyNoInteractions(cardMovementService, debtPaymentService);
    }

    @Test
    void deleteLinkedExpenseIsRejected() {
        setAuthenticatedUser(1L);
        Expense linked = linkedByDebtExpense();
        when(expenseRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));

        assertThatThrownBy(() -> expenseService.deleteExpense(5L))
                .isInstanceOf(LinkedExpenseModificationException.class);

        verify(expenseRepository, never()).delete(any(Expense.class));
    }

    @Test
    void deleteUnlinkedExpenseStillWorks() {
        setAuthenticatedUser(1L);
        Expense manual = new Expense();
        manual.setId(5L);
        when(expenseRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(manual));

        expenseService.deleteExpense(5L);

        verify(expenseRepository).delete(manual);
    }

    // --- Fase 2: vinculo gasto <-> cuenta --------------------------------------------------

    @Test
    void createExpenseWithAccountIdLinksTheWithdrawalToTheSameExpenseAndPublishesOneEvent() {
        ExpenseRequest request = accountRequest(12L, PaymentMethodType.DEBIT_CARD);
        Expense mapped = new Expense();
        Expense saved = new Expense();
        saved.setId(60L);
        saved.setAmount(BigDecimal.valueOf(45000));
        saved.setDate(LocalDate.of(2026, 6, 1));
        saved.setDescription("Mercado");
        AccountMovement withdrawal = new AccountMovement();
        withdrawal.setId(77L);

        when(expenseMapper.toEntity(request)).thenReturn(mapped);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(expenseRepository.save(any(Expense.class))).thenReturn(saved);
        when(accountMovementService.registerWithdrawal(
                1L, 12L, BigDecimal.valueOf(45000), LocalDate.of(2026, 6, 1), "Mercado"))
                .thenReturn(withdrawal);
        when(expenseMapper.toResponse(saved)).thenReturn(new ExpenseResponse(
                60L, BigDecimal.valueOf(45000), "Mercado", LocalDate.of(2026, 6, 1),
                PaymentMethodType.DEBIT_CARD, null, null, null, null, 77L));

        ExpenseResponse response = expenseService.createExpense(1L, request);

        // El retiro se enlaza al MISMO gasto y se vuelve a guardar el gasto con el vinculo.
        assertThat(saved.getAccountMovement()).isSameAs(withdrawal);
        verify(expenseRepository, times(2)).save(any(Expense.class));
        verify(accountMovementService).registerWithdrawal(
                1L, 12L, BigDecimal.valueOf(45000), LocalDate.of(2026, 6, 1), "Mercado");
        verifyNoInteractions(cardMovementService, debtPaymentService);
        ArgumentCaptor<ExpenseCreatedEvent> eventCaptor = ArgumentCaptor.forClass(ExpenseCreatedEvent.class);
        verify(eventPublisher, times(1)).publishEvent(eventCaptor.capture());
        assertThat(eventCaptor.getValue().expenseId()).isEqualTo(60L);
        assertThat(response.accountMovementId()).isEqualTo(77L);
    }

    @Test
    void createExpenseRejectedByTheAccountServiceDoesNotPublishTheEvent() {
        ExpenseRequest request = accountRequest(12L, PaymentMethodType.CASH);
        Expense mapped = new Expense();
        Expense saved = new Expense();
        saved.setId(61L);
        saved.setAmount(BigDecimal.valueOf(45000));

        when(expenseMapper.toEntity(request)).thenReturn(mapped);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(expenseRepository.save(mapped)).thenReturn(saved);
        when(accountMovementService.registerWithdrawal(eq(1L), eq(12L), any(), any(), any()))
                .thenThrow(new InsufficientAccountFundsException());

        assertThatThrownBy(() -> expenseService.createExpense(1L, request))
                .isInstanceOf(InsufficientAccountFundsException.class);

        verify(eventPublisher, never()).publishEvent(any(Object.class));
    }

    @Test
    void createExpenseWithAccountIdAndCardIdIsRejectedBeforeSavingAnything() {
        ExpenseRequest request = new ExpenseRequest(BigDecimal.TEN, "x", LocalDate.now(),
                PaymentMethodType.CREDIT_CARD, null, 8L, null, null, 12L);

        assertThatThrownBy(() -> expenseService.createExpense(1L, request))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("Un gasto no puede asociarse a una cuenta y a una tarjeta o deuda a la vez");

        assertNothingPersisted();
    }

    @Test
    void createExpenseWithAccountIdAndDebtIdIsRejectedBeforeSavingAnything() {
        ExpenseRequest request = new ExpenseRequest(BigDecimal.TEN, "x", LocalDate.now(),
                PaymentMethodType.CASH, null, null, null, 3L, 12L);

        assertThatThrownBy(() -> expenseService.createExpense(1L, request))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("Un gasto no puede asociarse a una cuenta y a una tarjeta o deuda a la vez");

        assertNothingPersisted();
    }

    @Test
    void createExpenseWithAccountIdDoesNotAllowCreditCardPaymentMethod() {
        ExpenseRequest request = accountRequest(12L, PaymentMethodType.CREDIT_CARD);

        assertThatThrownBy(() -> expenseService.createExpense(1L, request))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("Un gasto pagado desde una cuenta no puede usar tarjeta de crédito");

        assertNothingPersisted();
    }

    @Test
    void createExpenseWithInstallmentsAndAccountIdIsRejected() {
        ExpenseRequest request = new ExpenseRequest(BigDecimal.TEN, "x", LocalDate.now(),
                PaymentMethodType.CASH, null, null, 3, null, 12L);

        assertThatThrownBy(() -> expenseService.createExpense(1L, request))
                .isInstanceOf(IllegalArgumentException.class);

        assertNothingPersisted();
    }

    @Test
    void createExpenseWithoutAccountIdNeverTouchesTheAccountService() {
        ExpenseRequest request = new ExpenseRequest(
                BigDecimal.TEN, "x", LocalDate.now(), PaymentMethodType.DEBIT_CARD, null);
        Expense saved = new Expense();
        saved.setId(62L);
        when(expenseMapper.toEntity(request)).thenReturn(new Expense());
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(expenseRepository.save(any(Expense.class))).thenReturn(saved);
        when(expenseMapper.toResponse(saved)).thenReturn(new ExpenseResponse(
                62L, BigDecimal.TEN, "x", LocalDate.now(), PaymentMethodType.DEBIT_CARD, null, null));

        expenseService.createExpense(1L, request);

        verifyNoInteractions(accountMovementService);
        verify(expenseRepository, times(1)).save(any(Expense.class));
    }

    @Test
    void updateAccountLinkedExpenseRejectsAmountChangeWithTheAccountMessage() {
        setAuthenticatedUser(1L);
        Expense linked = linkedByAccountExpense();
        when(expenseRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));
        ExpenseRequest request = updateRequest("99999", linked.getDate(), PaymentMethodType.DEBIT_CARD);

        assertThatThrownBy(() -> expenseService.updateExpense(5L, request))
                .isInstanceOf(LinkedExpenseModificationException.class)
                .hasMessage("Este gasto está enlazado a una cuenta: no se puede borrar ni cambiar su monto, "
                        + "fecha o medio de pago");

        verify(expenseMapper, never()).updateEntityFromRequest(any(), any());
        verify(expenseRepository, never()).save(any());
    }

    @Test
    void updateAccountLinkedExpenseRejectsDateAndPaymentMethodChange() {
        setAuthenticatedUser(1L);
        Expense linked = linkedByAccountExpense();
        when(expenseRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));

        assertThatThrownBy(() -> expenseService.updateExpense(
                5L, updateRequest("1000", linked.getDate().minusDays(1), PaymentMethodType.DEBIT_CARD)))
                .isInstanceOf(LinkedExpenseModificationException.class);
        assertThatThrownBy(() -> expenseService.updateExpense(
                5L, updateRequest("1000", linked.getDate(), PaymentMethodType.CASH)))
                .isInstanceOf(LinkedExpenseModificationException.class);

        verify(expenseRepository, never()).save(any());
    }

    @Test
    void updateAccountLinkedExpenseAllowsDescriptionAndCategoryAndIgnoresAccountId() {
        setAuthenticatedUser(1L);
        Expense linked = linkedByAccountExpense();
        ExpenseRequest request = new ExpenseRequest(new BigDecimal("1000.00"), "Nueva descripcion",
                linked.getDate(), PaymentMethodType.DEBIT_CARD, null, null, null, null, 99L);
        when(expenseRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));
        when(expenseRepository.save(linked)).thenReturn(linked);
        when(expenseMapper.toResponse(linked)).thenReturn(new ExpenseResponse(
                5L, new BigDecimal("1000"), "Nueva descripcion", linked.getDate(),
                PaymentMethodType.DEBIT_CARD, null, null, null, null, 70L));

        ExpenseResponse response = expenseService.updateExpense(5L, request);

        verify(expenseMapper).updateEntityFromRequest(request, linked);
        verify(expenseRepository).save(linked);
        assertThat(response.accountMovementId()).isEqualTo(70L);
        verifyNoInteractions(accountMovementService);
    }

    @Test
    void deleteAccountLinkedExpenseIsRejected() {
        setAuthenticatedUser(1L);
        Expense linked = linkedByAccountExpense();
        when(expenseRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));

        assertThatThrownBy(() -> expenseService.deleteExpense(5L))
                .isInstanceOf(LinkedExpenseModificationException.class);

        verify(expenseRepository, never()).delete(any(Expense.class));
    }

    private ExpenseRequest accountRequest(Long accountId, PaymentMethodType method) {
        return new ExpenseRequest(BigDecimal.valueOf(45000), "Mercado", LocalDate.of(2026, 6, 1),
                method, null, null, null, null, accountId);
    }

    private Expense linkedByAccountExpense() {
        Expense expense = baseLinkedExpense(PaymentMethodType.DEBIT_CARD);
        AccountMovement movement = new AccountMovement();
        movement.setId(70L);
        expense.setAccountMovement(movement);
        return expense;
    }

    private void assertNothingPersisted() {
        verify(expenseRepository, never()).save(any(Expense.class));
        verify(eventPublisher, never()).publishEvent(any(Object.class));
        verifyNoInteractions(cardMovementService, debtPaymentService, accountMovementService);
    }

    private ExpenseRequest cardRequest(Long cardId, Integer installments, PaymentMethodType method) {
        return new ExpenseRequest(
                BigDecimal.valueOf(300000), "TV", LocalDate.now(), method, null, cardId, installments, null);
    }

    private ExpenseRequest debtRequest(Long debtId, PaymentMethodType method) {
        return new ExpenseRequest(
                BigDecimal.valueOf(200000), "Cuota", LocalDate.now(), method, null, null, null, debtId);
    }

    private ExpenseRequest updateRequest(String amount, LocalDate date, PaymentMethodType method) {
        return new ExpenseRequest(new BigDecimal(amount), "x", date, method, null);
    }

    private Expense linkedByCardExpense() {
        Expense expense = baseLinkedExpense(PaymentMethodType.CREDIT_CARD);
        CardMovement movement = new CardMovement();
        movement.setId(30L);
        expense.setCardMovement(movement);
        return expense;
    }

    private Expense linkedByDebtExpense() {
        Expense expense = baseLinkedExpense(PaymentMethodType.TRANSFER);
        DebtPayment payment = new DebtPayment();
        payment.setId(40L);
        expense.setDebtPayment(payment);
        return expense;
    }

    private Expense baseLinkedExpense(PaymentMethodType method) {
        Expense expense = new Expense();
        expense.setId(5L);
        expense.setAmount(new BigDecimal("1000"));
        expense.setDate(LocalDate.of(2026, 6, 1));
        expense.setPaymentMethod(method);
        return expense;
    }

    private void setAuthenticatedUser(Long userId) {
        SecurityContextHolder.getContext().setAuthentication(
                new UsernamePasswordAuthenticationToken(userId, null)
        );
    }

    private User buildUser(Long userId) {
        User user = new User();
        user.setId(userId);
        return user;
    }
}
