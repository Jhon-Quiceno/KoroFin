package com.korofin.backend.ai.service.provider;

import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;

/**
 * Fija los valores del catálogo que dependen de la documentación actual de cada proveedor.
 */
class SupportedAiProviderTest {

    /**
     * La consola de OpenCode entrega claves {@code oc_sk_...} que solo valen en
     * {@code /inference/openai/v1}; el {@code /zen/v1} anterior responde 401 "Invalid credential".
     */
    @Test
    void opencodeShouldUseTheInferenceEndpointAndAFreeDefaultModel() {
        Assertions.assertEquals("https://opencode.ai/inference/openai/v1", SupportedAiProvider.OPENCODE.baseUrl());
        Assertions.assertEquals("deepseek-v4.1-flash-free", SupportedAiProvider.OPENCODE.defaultModel());
    }
}
