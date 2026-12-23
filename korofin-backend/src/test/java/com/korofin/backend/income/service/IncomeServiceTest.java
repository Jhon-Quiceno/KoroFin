package com.korofin.backend.income.service;

import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.account.exception.AccountNotFoundException;
import com.korofin.backend.account.service.AccountMovementService;
import com.korofin.backend.income.dto.IncomeRequest;
import com.korofin.backend.income.dto.IncomeResponse;
import com.korofin.backend.expense.entity.Category;
import com.korofin.backend.income.entity.Income;
import com.korofin.backend.income.exception.LinkedIncomeModificationException;
import com.korofin.backend.user.entity.User;
import com.korofin.backend.common.exception.ResourceNotFoundException;
import com.korofin.backend.income.mapper.IncomeMapper;
import com.korofin.backend.expense.repository.CategoryRepository;
import com.korofin.backend.income.repository.IncomeRepository;
import com.korofin.backend.user.repository.UserRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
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

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class IncomeServiceTest {

    @Mock
    private IncomeRepository incomeRepository;

    @Mock
    private CategoryRepository categoryRepository;

    @Mock
    private UserRepository userRepository;

    @Mock
    private IncomeMapper incomeMapper;

    @Mock
    private AccountMovementService accountMovementService;

    @InjectMocks
    private IncomeService incomeService;

    @AfterEach
    void clearContext() {
        SecurityContextHolder.clearContext();
    }

    @Test
    void createIncomeShouldSaveIncomeForCurrentUserWithoutCategory() {
        setAuthenticatedUser(1L);
        IncomeRequest request = new IncomeRequest(BigDecimal.valueOf(500), "Bono", LocalDate.now(), null);
        Income mappedIncome = new Income();
        Income savedIncome = new Income();
        savedIncome.setId(10L);
        IncomeResponse response = new IncomeResponse(10L, BigDecimal.valueOf(500), "Bono", LocalDate.now(), null, null);

        when(incomeMapper.toEntity(request)).thenReturn(mappedIncome);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(incomeRepository.save(mappedIncome)).thenReturn(savedIncome);
        when(incomeMapper.toResponse(savedIncome)).thenReturn(response);

        IncomeResponse createdIncome = incomeService.createIncome(request);

        Assertions.assertEquals(10L, createdIncome.id());
        Assertions.assertNull(mappedIncome.getCategory());
        Assertions.assertEquals(1L, mappedIncome.getUser().getId());
    }

    @Test
    void createIncomeShouldResolveOwnedCategoryWhenCategoryIdProvided() {
        setAuthenticatedUser(1L);
        IncomeRequest request = new IncomeRequest(BigDecimal.valueOf(500), "Bono", LocalDate.now(), 4L);
        Income mappedIncome = new Income();
        Category category = new Category();
        category.setId(4L);
        category.setName("Salario");

        when(incomeMapper.toEntity(request)).thenReturn(mappedIncome);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(categoryRepository.findByIdAndUser_Id(4L, 1L)).thenReturn(Optional.of(category));
        when(incomeRepository.save(mappedIncome)).thenReturn(mappedIncome);
        when(incomeMapper.toResponse(mappedIncome)).thenReturn(
                new IncomeResponse(1L, BigDecimal.valueOf(500), "Bono", LocalDate.now(), 4L, "Salario")
        );

        IncomeResponse createdIncome = incomeService.createIncome(request);

        Assertions.assertEquals(4L, createdIncome.categoryId());
        Assertions.assertEquals(category, mappedIncome.getCategory());
    }

    @Test
    void createIncomeShouldThrowNotFoundWhenCategoryBelongsToAnotherUser() {
        setAuthenticatedUser(1L);
        IncomeRequest request = new IncomeRequest(BigDecimal.valueOf(500), "Bono", LocalDate.now(), 99L);
        Income mappedIncome = new Income();

        when(incomeMapper.toEntity(request)).thenReturn(mappedIncome);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(categoryRepository.findByIdAndUser_Id(99L, 1L)).thenReturn(Optional.empty());

        Assertions.assertThrows(ResourceNotFoundException.class, () -> incomeService.createIncome(request));
    }

    @Test
    void updateIncomeShouldThrowNotFoundWhenIncomeBelongsToAnotherUser() {
        setAuthenticatedUser(1L);
        IncomeRequest request = new IncomeRequest(BigDecimal.valueOf(100), null, LocalDate.now(), null);
        when(incomeRepository.findByIdAndUser_Id(20L, 1L)).thenReturn(Optional.empty());

        Assertions.assertThrows(ResourceNotFoundException.class, () -> incomeService.updateIncome(20L, request));
    }

    @Test
    void deleteIncomeShouldDeleteWhenOwnedByCurrentUser() {
        setAuthenticatedUser(3L);
        Income income = new Income();
        income.setId(55L);
        income.setUser(buildUser(3L));
        when(incomeRepository.findByIdAndUser_Id(55L, 3L)).thenReturn(Optional.of(income));

        incomeService.deleteIncome(55L);

        verify(incomeRepository).delete(income);
    }

    @Test
    void deleteIncomeShouldThrowNotFoundWhenOwnedByAnotherUser() {
        setAuthenticatedUser(3L);
        when(incomeRepository.findByIdAndUser_Id(55L, 3L)).thenReturn(Optional.empty());

        Assertions.assertThrows(ResourceNotFoundException.class, () -> incomeService.deleteIncome(55L));
    }

    @Test
    void getIncomesShouldApplyMonthYearFilters() {
        setAuthenticatedUser(1L);
        Pageable pageable = PageRequest.of(0, 20);
        Income income = new Income();
        Page<Income> page = new PageImpl<>(List.of(income), pageable, 1);
        IncomeResponse response = new IncomeResponse(1L, BigDecimal.TEN, null, LocalDate.now(), null, null);

        when(incomeRepository.findAll(any(Specification.class), any(Pageable.class)))
                .thenReturn(page);
        when(incomeMapper.toResponse(income)).thenReturn(response);

        Page<IncomeResponse> result = incomeService.getIncomes(6, 2026, pageable);

        Assertions.assertEquals(1, result.getTotalElements());
    }

    @Test
    void getIncomesShouldAllowNullFilters() {
        setAuthenticatedUser(1L);
        Pageable pageable = PageRequest.of(0, 20);
        Page<Income> page = new PageImpl<>(List.of(), pageable, 0);

        when(incomeRepository.findAll(any(Specification.class), any(Pageable.class)))
                .thenReturn(page);

        Page<IncomeResponse> result = incomeService.getIncomes(null, null, pageable);

        Assertions.assertTrue(result.isEmpty());
    }

    @Test
    void createIncomeWithExplicitUserIdDoesNotReadSecurityContext() {
        IncomeRequest request = new IncomeRequest(BigDecimal.valueOf(500000), "Freelance", LocalDate.now(), null);
        Income mappedIncome = new Income();
        Income savedIncome = new Income();
        savedIncome.setId(88L);

        when(incomeMapper.toEntity(request)).thenReturn(mappedIncome);
        when(userRepository.getReferenceById(9L)).thenReturn(buildUser(9L));
        when(incomeRepository.save(mappedIncome)).thenReturn(savedIncome);
        when(incomeMapper.toResponse(savedIncome)).thenReturn(
                new IncomeResponse(88L, BigDecimal.valueOf(500000), "Freelance", LocalDate.now(), null, null)
        );

        IncomeResponse response = incomeService.createIncome(9L, request);

        Assertions.assertEquals(88L, response.id());
        Assertions.assertEquals(9L, mappedIncome.getUser().getId());
    }

    // --- Fase 2: vinculo ingreso <-> cuenta ------------------------------------------------

    @Test
    void createIncomeWithAccountIdLinksTheDepositToTheSameIncome() {
        IncomeRequest request = new IncomeRequest(
                BigDecimal.valueOf(2500000), "Salario", LocalDate.of(2026, 6, 5), null, 12L);
        Income mapped = new Income();
        Income saved = new Income();
        saved.setId(30L);
        saved.setAmount(BigDecimal.valueOf(2500000));
        saved.setDate(LocalDate.of(2026, 6, 5));
        saved.setDescription("Salario");
        AccountMovement deposit = new AccountMovement();
        deposit.setId(88L);

        when(incomeMapper.toEntity(request)).thenReturn(mapped);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(incomeRepository.save(any(Income.class))).thenReturn(saved);
        when(accountMovementService.registerDeposit(
                1L, 12L, BigDecimal.valueOf(2500000), LocalDate.of(2026, 6, 5), "Salario")).thenReturn(deposit);
        when(incomeMapper.toResponse(saved)).thenReturn(new IncomeResponse(
                30L, BigDecimal.valueOf(2500000), "Salario", LocalDate.of(2026, 6, 5), null, null, 88L));

        IncomeResponse response = incomeService.createIncome(1L, request);

        // El deposito se enlaza al MISMO ingreso; el ingreso se guarda de nuevo con el vinculo.
        Assertions.assertSame(deposit, saved.getAccountMovement());
        verify(incomeRepository, times(2)).save(any(Income.class));
        Assertions.assertEquals(88L, response.accountMovementId());
    }

    @Test
    void createIncomeRejectedByTheAccountServiceKeepsTheExceptionAndSavesNoLink() {
        IncomeRequest request = new IncomeRequest(
                BigDecimal.valueOf(100), "x", LocalDate.of(2026, 6, 5), null, 99L);
        Income mapped = new Income();
        Income saved = new Income();
        saved.setId(31L);

        when(incomeMapper.toEntity(request)).thenReturn(mapped);
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(incomeRepository.save(mapped)).thenReturn(saved);
        when(accountMovementService.registerDeposit(eq(1L), eq(99L), any(), any(), any()))
                .thenThrow(new AccountNotFoundException());

        Assertions.assertThrows(AccountNotFoundException.class, () -> incomeService.createIncome(1L, request));

        verify(incomeRepository, times(1)).save(any(Income.class));
    }

    @Test
    void createIncomeWithoutAccountIdNeverTouchesTheAccountService() {
        IncomeRequest request = new IncomeRequest(BigDecimal.valueOf(500), "Bono", LocalDate.now(), null);
        Income saved = new Income();
        saved.setId(32L);
        when(incomeMapper.toEntity(request)).thenReturn(new Income());
        when(userRepository.getReferenceById(1L)).thenReturn(buildUser(1L));
        when(incomeRepository.save(any(Income.class))).thenReturn(saved);
        when(incomeMapper.toResponse(saved)).thenReturn(
                new IncomeResponse(32L, BigDecimal.valueOf(500), "Bono", LocalDate.now(), null, null));

        incomeService.createIncome(1L, request);

        verifyNoInteractions(accountMovementService);
        verify(incomeRepository, times(1)).save(any(Income.class));
    }

    @Test
    void updateAccountLinkedIncomeRejectsAmountChange() {
        setAuthenticatedUser(1L);
        Income linked = linkedIncome();
        when(incomeRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));

        Assertions.assertThrows(LinkedIncomeModificationException.class, () -> incomeService.updateIncome(
                5L, new IncomeRequest(new BigDecimal("999"), "x", linked.getDate(), null)));

        verify(incomeMapper, never()).updateEntityFromRequest(any(), any());
        verify(incomeRepository, never()).save(any());
    }

    @Test
    void updateAccountLinkedIncomeRejectsDateChange() {
        setAuthenticatedUser(1L);
        Income linked = linkedIncome();
        when(incomeRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));

        Assertions.assertThrows(LinkedIncomeModificationException.class, () -> incomeService.updateIncome(
                5L, new IncomeRequest(new BigDecimal("1000"), "x", linked.getDate().plusDays(1), null)));

        verify(incomeRepository, never()).save(any());
    }

    /** Descripcion y categoria siguen editables; 1000.00 y 1000 son el mismo monto; accountId del PUT se ignora. */
    @Test
    void updateAccountLinkedIncomeAllowsDescriptionAndCategoryAndIgnoresAccountId() {
        setAuthenticatedUser(1L);
        Income linked = linkedIncome();
        Category category = new Category();
        category.setId(4L);
        IncomeRequest request = new IncomeRequest(
                new BigDecimal("1000.00"), "Nueva", linked.getDate(), 4L, 99L);
        when(incomeRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));
        when(categoryRepository.findByIdAndUser_Id(4L, 1L)).thenReturn(Optional.of(category));
        when(incomeRepository.save(linked)).thenReturn(linked);
        when(incomeMapper.toResponse(linked)).thenReturn(new IncomeResponse(
                5L, new BigDecimal("1000"), "Nueva", linked.getDate(), 4L, null, 70L));

        IncomeResponse response = incomeService.updateIncome(5L, request);

        verify(incomeMapper).updateEntityFromRequest(request, linked);
        Assertions.assertSame(category, linked.getCategory());
        Assertions.assertEquals(70L, response.accountMovementId());
        verifyNoInteractions(accountMovementService);
    }

    @Test
    void deleteAccountLinkedIncomeIsRejected() {
        setAuthenticatedUser(1L);
        Income linked = linkedIncome();
        when(incomeRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(linked));

        Assertions.assertThrows(LinkedIncomeModificationException.class, () -> incomeService.deleteIncome(5L));

        verify(incomeRepository, never()).delete(any(Income.class));
    }

    @Test
    void deleteUnlinkedIncomeStillWorks() {
        setAuthenticatedUser(1L);
        Income manual = new Income();
        manual.setId(5L);
        when(incomeRepository.findByIdAndUser_Id(5L, 1L)).thenReturn(Optional.of(manual));

        incomeService.deleteIncome(5L);

        verify(incomeRepository).delete(manual);
    }

    private Income linkedIncome() {
        Income income = new Income();
        income.setId(5L);
        income.setAmount(new BigDecimal("1000"));
        income.setDate(LocalDate.of(2026, 6, 1));
        AccountMovement movement = new AccountMovement();
        movement.setId(70L);
        income.setAccountMovement(movement);
        return income;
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
