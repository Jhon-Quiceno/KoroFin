package com.korofin.backend.debt.service;

import com.korofin.backend.debt.dto.DebtPaymentRequest;
import com.korofin.backend.debt.dto.DebtPaymentResponse;
import com.korofin.backend.debt.entity.Debt;
import com.korofin.backend.debt.entity.DebtCharge;
import com.korofin.backend.debt.entity.DebtPayment;
import com.korofin.backend.expense.entity.Expense;
import com.korofin.backend.expense.entity.PaymentMethodType;
import com.korofin.backend.debt.exception.DebtNotFoundException;
import com.korofin.backend.debt.exception.DebtPaymentExceedsBalanceException;
import com.korofin.backend.debt.mapper.DebtPaymentMapper;
import com.korofin.backend.debt.repository.DebtChargeRepository;
import com.korofin.backend.debt.repository.DebtPaymentRepository;
import com.korofin.backend.debt.repository.DebtRepository;
import com.korofin.backend.expense.repository.ExpenseRepository;
import com.korofin.backend.user.repository.UserRepository;
import com.korofin.backend.common.security.SecurityUtils;
import com.korofin.backend.common.util.LedgerReversal;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.LocalDate;

/**
 * Lógica de negocio para registrar y listar abonos ({@link DebtPayment}) contra una {@link Debt}
 * del usuario actual.
 *
 * <p>{@link #createPayment} es el único lugar donde {@link Debt#getRemainingAmount()} se
 * decrementa: valida que la deuda sea del usuario actual y después reduce el saldo vía
 * {@link DebtRepository#decrementRemainingAmount} (un {@code UPDATE} atómico condicional, no
 * lectura-y-luego-escritura) antes de persistir el {@link DebtPayment}, de modo que dos abonos
 * concurrentes contra la misma deuda no puedan ambos validar contra el mismo saldo obsoleto y
 * producir un "lost update".
 *
 * <p>{@link #createPayment} además crea un {@link Expense} vinculado al abono (ver
 * {@link Expense#getDebtPayment()}): pagar una deuda sí es una salida de dinero del usuario y
 * debe aparecer en su historial de gastos. Es la diferencia con {@code DebtChargeService}, que no
 * crea ningún gasto porque un cargo solo aumenta lo adeudado.
 */
@Service
public class DebtPaymentService {

    private final DebtPaymentRepository debtPaymentRepository;
    private final DebtChargeRepository debtChargeRepository;
    private final DebtRepository debtRepository;
    private final ExpenseRepository expenseRepository;
    private final UserRepository userRepository;
    private final DebtPaymentMapper debtPaymentMapper;
    private final Clock clock;

    public DebtPaymentService(
            DebtPaymentRepository debtPaymentRepository,
            DebtChargeRepository debtChargeRepository,
            DebtRepository debtRepository,
            ExpenseRepository expenseRepository,
            UserRepository userRepository,
            DebtPaymentMapper debtPaymentMapper,
            Clock clock
    ) {
        this.debtPaymentRepository = debtPaymentRepository;
        this.debtChargeRepository = debtChargeRepository;
        this.debtRepository = debtRepository;
        this.expenseRepository = expenseRepository;
        this.userRepository = userRepository;
        this.debtPaymentMapper = debtPaymentMapper;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public Page<DebtPaymentResponse> getPayments(Long debtId, Pageable pageable) {
        Long userId = SecurityUtils.getCurrentUserId();
        findOwnedDebt(debtId, userId);

        return debtPaymentRepository.findAllByDebt_IdOrderByPaymentDateDescIdDesc(debtId, pageable)
                .map(debtPaymentMapper::toResponse);
    }

    @Transactional
    public DebtPaymentResponse createPayment(Long debtId, DebtPaymentRequest request) {
        return createPayment(SecurityUtils.getCurrentUserId(), debtId, request, null);
    }

    /**
     * Registra el abono de un gasto que YA existe (creado por {@code POST /api/expenses} con
     * {@code debtId}): enlaza el abono a ese mismo gasto en vez de crear uno derivado, de modo que
     * el dinero se contabilice una sola vez. Reutiliza todo el cuerpo de
     * {@link #createPayment(Long, DebtPaymentRequest)} (saldo atómico, propiedad por usuario).
     *
     * <p>El abono toma monto y fecha del gasto y su descripción como nota. Debe invocarse dentro de
     * la misma transacción que guardó el gasto, para que un rechazo (saldo excedido) revierta
     * también el gasto.
     */
    @Transactional
    public DebtPaymentResponse createPaymentForExpense(Long userId, Long debtId, Expense expense) {
        DebtPaymentRequest request = new DebtPaymentRequest(
                expense.getAmount(), expense.getDate(), expense.getDescription());
        return createPayment(userId, debtId, request, expense);
    }

    /**
     * Cuerpo compartido. Con {@code existingExpense == null} crea el gasto derivado
     * ("Abono a deuda: ..."); con uno dado, lo enlaza al abono y no crea ninguno.
     */
    private DebtPaymentResponse createPayment(
            Long userId, Long debtId, DebtPaymentRequest request, Expense existingExpense) {
        Debt debt = findOwnedDebt(debtId, userId);

        // Verificación rápida para dar un error claro en el caso común. NO es la validación real:
        // el remainingAmount leído acá puede quedar obsoleto ante abonos concurrentes, que es
        // exactamente la carrera que cierra el UPDATE atómico de abajo.
        if (request.amount().compareTo(debt.getRemainingAmount()) > 0) {
            throw new DebtPaymentExceedsBalanceException();
        }

        int updatedRows = debtRepository.decrementRemainingAmount(debtId, request.amount());
        if (updatedRows == 0) {
            // Otro abono concurrente consumió el saldo entre la lectura de arriba y este UPDATE
            // atómico; se rechaza sin persistir el DebtPayment.
            throw new DebtPaymentExceedsBalanceException();
        }

        // Relectura después del UPDATE masivo (que limpió el contexto de persistencia): la
        // instancia "debt" de arriba quedó desvinculada y con el saldo viejo, así que se vuelve a
        // cargar una instancia administrada para asociarla al abono.
        Debt updatedDebt = debtRepository.findById(debtId)
                .orElseThrow(DebtNotFoundException::new);

        DebtPayment payment = debtPaymentMapper.toEntity(request);
        payment.setDebt(updatedDebt);
        LocalDate paymentDate = request.paymentDate() != null ? request.paymentDate() : LocalDate.now(clock);
        payment.setPaymentDate(paymentDate);

        DebtPayment savedPayment = debtPaymentRepository.save(payment);

        Expense expense;
        if (existingExpense != null) {
            expense = existingExpense;
        } else {
            expense = new Expense();
            expense.setUser(userRepository.getReferenceById(userId));
            expense.setDescription("Abono a deuda: " + updatedDebt.getName());
            expense.setAmount(request.amount());
            expense.setDate(paymentDate);
            expense.setPaymentMethod(PaymentMethodType.OTHER);
            expense.setCategory(null);
        }
        expense.setDebtPayment(savedPayment);
        Expense savedExpense = expenseRepository.save(expense);

        DebtPaymentResponse mappedResponse = debtPaymentMapper.toResponse(savedPayment);
        return new DebtPaymentResponse(
                mappedResponse.id(),
                mappedResponse.debtId(),
                mappedResponse.amount(),
                mappedResponse.paymentDate(),
                mappedResponse.note(),
                mappedResponse.createdAt(),
                savedExpense.getId()
        );
    }

    /**
     * Revierte el abono {@code paymentId} porque su gasto se anuló: devuelve el monto a la deuda y
     * deja un cargo compensatorio con la fecha del abono. El abono original no se toca.
     *
     * <p>No valida propiedad: {@code ExpenseService#voidExpense} ya resolvió el gasto por usuario en
     * esta misma transacción.
     */
    @Transactional
    public void reversePayment(Long paymentId) {
        DebtPayment original = debtPaymentRepository.findById(paymentId)
                .orElseThrow(DebtNotFoundException::new);
        Debt debt = original.getDebt();
        if (debtRepository.incrementRemainingAmount(debt.getId(), original.getAmount()) == 0) {
            throw new DebtNotFoundException();
        }
        DebtCharge charge = new DebtCharge();
        charge.setDebt(debt);
        charge.setAmount(original.getAmount());
        charge.setChargeDate(original.getPaymentDate());
        charge.setDescription(LedgerReversal.describe(original.getNote()));
        debtChargeRepository.save(charge);
    }

    private Debt findOwnedDebt(Long debtId, Long userId) {
        return debtRepository.findByIdAndUser_Id(debtId, userId)
                .orElseThrow(DebtNotFoundException::new);
    }
}
