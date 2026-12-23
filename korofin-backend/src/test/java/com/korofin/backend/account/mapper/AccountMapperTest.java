package com.korofin.backend.account.mapper;

import com.korofin.backend.account.dto.AccountRequest;
import com.korofin.backend.account.dto.AccountResponse;
import com.korofin.backend.account.dto.AccountUpdateRequest;
import com.korofin.backend.account.entity.Account;
import com.korofin.backend.account.entity.AccountType;
import org.junit.jupiter.api.Test;
import org.mapstruct.factory.Mappers;

import java.math.BigDecimal;
import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;

class AccountMapperTest {

    private final AccountMapper mapper = Mappers.getMapper(AccountMapper.class);

    @Test
    void toEntityMapsTheDescriptiveFieldsAndNeverTheBalanceNorTheArchivedFlag() {
        Account account = mapper.toEntity(new AccountRequest(
                "Viaje", AccountType.SAVINGS, "Nu", "1234", new BigDecimal("999"),
                new BigDecimal("3000000"), LocalDate.of(2027, 12, 1)));

        assertThat(account.getName()).isEqualTo("Viaje");
        assertThat(account.getType()).isEqualTo(AccountType.SAVINGS);
        assertThat(account.getBank()).isEqualTo("Nu");
        assertThat(account.getLastFour()).isEqualTo("1234");
        assertThat(account.getTargetAmount()).isEqualByComparingTo("3000000");
        assertThat(account.getTargetDate()).isEqualTo(LocalDate.of(2027, 12, 1));
        // initialBalance se registra como movimiento, no se copia al saldo.
        assertThat(account.getCurrentBalance()).isEqualByComparingTo("0");
        assertThat(account.isArchived()).isFalse();
        assertThat(account.getId()).isNull();
        assertThat(account.getUser()).isNull();
    }

    @Test
    void toResponseExposesEveryPublicField() {
        Account account = new Account();
        account.setId(7L);
        account.setName("Banco");
        account.setType(AccountType.BANK);
        account.setBank("Bancolombia");
        account.setLastFour("4321");
        account.setCurrentBalance(new BigDecimal("150.50"));
        account.setArchived(true);

        AccountResponse response = mapper.toResponse(account);

        assertThat(response.id()).isEqualTo(7L);
        assertThat(response.name()).isEqualTo("Banco");
        assertThat(response.type()).isEqualTo(AccountType.BANK);
        assertThat(response.bank()).isEqualTo("Bancolombia");
        assertThat(response.lastFour()).isEqualTo("4321");
        assertThat(response.currentBalance()).isEqualByComparingTo("150.50");
        assertThat(response.archived()).isTrue();
    }

    @Test
    void updateOverwritesDescriptiveFieldsButNeverTypeBalanceNorArchived() {
        Account account = new Account();
        account.setId(7L);
        account.setName("Viejo");
        account.setType(AccountType.SAVINGS);
        account.setCurrentBalance(new BigDecimal("900"));
        account.setArchived(true);
        account.setTargetAmount(new BigDecimal("5000"));

        mapper.updateEntityFromRequest(
                new AccountUpdateRequest("Nuevo", "Nu", "9999", null, null, false), account);

        assertThat(account.getId()).isEqualTo(7L);
        assertThat(account.getName()).isEqualTo("Nuevo");
        assertThat(account.getBank()).isEqualTo("Nu");
        assertThat(account.getLastFour()).isEqualTo("9999");
        // PUT reemplaza: omitir la meta la borra.
        assertThat(account.getTargetAmount()).isNull();
        assertThat(account.getType()).isEqualTo(AccountType.SAVINGS);
        assertThat(account.getCurrentBalance()).isEqualByComparingTo("900");
        assertThat(account.isArchived()).isTrue();
    }
}
