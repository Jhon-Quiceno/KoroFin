package com.korofin.backend.account.mapper;

import com.korofin.backend.account.dto.AccountMovementResponse;
import com.korofin.backend.account.entity.Account;
import com.korofin.backend.account.entity.AccountMovement;
import com.korofin.backend.account.entity.AccountMovementType;
import org.junit.jupiter.api.Test;
import org.mapstruct.factory.Mappers;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

class AccountMovementMapperTest {

    private final AccountMovementMapper mapper = Mappers.getMapper(AccountMovementMapper.class);

    @Test
    void toResponseMapsTheAccountIdAndTheTransferIdAndLeavesTheBalanceAfterNull() {
        Account account = new Account();
        account.setId(10L);
        UUID transferId = UUID.randomUUID();
        AccountMovement movement = new AccountMovement();
        movement.setId(5L);
        movement.setAccount(account);
        movement.setType(AccountMovementType.TRANSFER_OUT);
        movement.setAmount(new BigDecimal("400"));
        movement.setDate(LocalDate.of(2026, 6, 2));
        movement.setDescription("Ahorro");
        movement.setTransferId(transferId);

        AccountMovementResponse response = mapper.toResponse(movement);

        assertThat(response.id()).isEqualTo(5L);
        assertThat(response.accountId()).isEqualTo(10L);
        assertThat(response.type()).isEqualTo(AccountMovementType.TRANSFER_OUT);
        assertThat(response.amount()).isEqualByComparingTo("400");
        assertThat(response.date()).isEqualTo(LocalDate.of(2026, 6, 2));
        assertThat(response.description()).isEqualTo("Ahorro");
        assertThat(response.transferId()).isEqualTo(transferId);
        assertThat(response.accountBalanceAfter()).isNull();
    }

    @Test
    void withAccountBalanceAfterKeepsEveryOtherField() {
        AccountMovementResponse base = new AccountMovementResponse(
                5L, 10L, AccountMovementType.DEPOSIT, new BigDecimal("1"), LocalDate.of(2026, 6, 2),
                "x", null, null, null);

        AccountMovementResponse withBalance = base.withAccountBalanceAfter(new BigDecimal("99"));

        assertThat(withBalance.accountBalanceAfter()).isEqualByComparingTo("99");
        assertThat(withBalance.withAccountBalanceAfter(null)).isEqualTo(base);
    }
}
