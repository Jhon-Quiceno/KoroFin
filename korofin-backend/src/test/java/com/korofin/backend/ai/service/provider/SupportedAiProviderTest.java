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

    /**
     * El modelo por defecto anterior de NVIDIA ("meta/llama-3.2-11b-vision-instruct") se retiró
     * el 2026-11-05 y devuelve 410 Gone.
     */
    @Test
    void nvidiaShouldDefaultToItsCurrentFreeEndpointModels() {
        Assertions.assertEquals("nvidia/nemotron-3-ultra-550b-a55b", SupportedAiProvider.NVIDIA.defaultModel());
        Assertions.assertEquals("nvidia/nemotron-3.5-super-vl-120b-a12b", SupportedAiProvider.NVIDIA.defaultVisionModel());
    }
}
