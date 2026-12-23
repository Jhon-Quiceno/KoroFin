package com.korofin.backend.account.dto;

import java.util.UUID;

/**
 * Resultado de un traspaso: las dos patas del libro, unidas por el mismo {@code transferId}.
 *
 * @param transferId identificador común de las dos patas
 * @param from       asiento {@code TRANSFER_OUT} en la cuenta de origen
 * @param to         asiento {@code TRANSFER_IN} en la cuenta de destino
 */
public record TransferResponse(
        UUID transferId,
        AccountMovementResponse from,
        AccountMovementResponse to
) {
}
