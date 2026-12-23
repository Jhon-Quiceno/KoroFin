package com.korofin.backend.account.mapper;

import com.korofin.backend.account.dto.AccountMovementResponse;
import com.korofin.backend.account.entity.AccountMovement;
import org.mapstruct.Mapper;
import org.mapstruct.Mapping;

/**
 * Mapper MapStruct de {@link AccountMovement} a su respuesta. No hay mapeo inverso: los asientos
 * los construye {@code AccountMovementService} (el tipo y el monto los decide el servidor, nunca un
 * DTO). {@code accountBalanceAfter} lo completa el servicio aparte cuando corresponde.
 */
@Mapper(componentModel = "spring")
public interface AccountMovementMapper {

    @Mapping(target = "accountId", source = "account.id")
    @Mapping(target = "accountBalanceAfter", ignore = true)
    AccountMovementResponse toResponse(AccountMovement movement);
}
