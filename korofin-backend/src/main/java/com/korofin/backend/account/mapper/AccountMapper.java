package com.korofin.backend.account.mapper;

import com.korofin.backend.account.dto.AccountRequest;
import com.korofin.backend.account.dto.AccountResponse;
import com.korofin.backend.account.dto.AccountUpdateRequest;
import com.korofin.backend.account.entity.Account;
import org.mapstruct.Mapper;
import org.mapstruct.Mapping;
import org.mapstruct.MappingTarget;

/**
 * Mapper MapStruct entre {@link Account} y sus DTOs.
 *
 * <p>{@code user}, {@code currentBalance} y {@code archived} los asigna {@code AccountService}
 * aparte: el saldo solo cambia por movimientos del libro y el archivado va por un {@code UPDATE}
 * atómico. El tipo no se actualiza nunca.
 */
@Mapper(componentModel = "spring")
public interface AccountMapper {

    @Mapping(target = "id", ignore = true)
    @Mapping(target = "user", ignore = true)
    @Mapping(target = "currentBalance", ignore = true)
    @Mapping(target = "archived", ignore = true)
    @Mapping(target = "createdAt", ignore = true)
    @Mapping(target = "updatedAt", ignore = true)
    Account toEntity(AccountRequest request);

    AccountResponse toResponse(Account account);

    @Mapping(target = "id", ignore = true)
    @Mapping(target = "user", ignore = true)
    @Mapping(target = "type", ignore = true)
    @Mapping(target = "currentBalance", ignore = true)
    @Mapping(target = "archived", ignore = true)
    @Mapping(target = "createdAt", ignore = true)
    @Mapping(target = "updatedAt", ignore = true)
    void updateEntityFromRequest(AccountUpdateRequest request, @MappingTarget Account account);
}
