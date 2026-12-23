package com.korofin.backend.ai.service.provider;

import java.util.Locale;
import java.util.Optional;

/**
 * Catálogo fijo de proveedores de IA que este proyecto sabe llamar a través del contrato
 * OpenAI-compatible {@code /chat/completions} de {@link AiChatClient}.
 *
 * <p>Cada entrada fija un {@code baseUrl} y un {@code defaultModel} razonable, para que el
 * operador de la app solo necesite configurar una API key (y, opcionalmente, un modelo distinto)
 * en el entorno para activar un proveedor — ver {@code docs/backend-plan.md} sección 4.
 */
public enum SupportedAiProvider {

    // Ambos son "Free Endpoint" de NVIDIA: "nvidia/nemotron-3-ultra-550b-a55b" para texto y
    // "nvidia/nemotron-3.5-super-vl-120b-a12b" (multimodal) para imagen. Reemplazan a
    // "meta/llama-3.2-11b-vision-instruct", que NVIDIA dio de baja el 2026-11-05: pedirlo hoy
    // devuelve HTTP 410 Gone.
    NVIDIA("https://integrate.api.nvidia.com/v1", "nvidia/nemotron-3-ultra-550b-a55b", "nvidia/nemotron-3.5-super-vl-120b-a12b"),
    // Endpoint OpenAI-compatible oficial de Gemini (no la API nativa de Google). "gemini-3.5-flash"
    // es multimodal: el mismo modelo sirve para texto y para imagen, por eso el 3er argumento
    // repite el 2do.
    GEMINI("https://generativelanguage.googleapis.com/v1beta/openai", "gemini-3.5-flash", "gemini-3.5-flash"),
    // Las claves de la consola de OpenCode ("oc_sk_...") valen en /inference/openai/v1, el endpoint
    // OpenAI-compatible que documentan hoy; el /zen/v1 anterior responde 401 "Invalid credential".
    // El default es uno de sus modelos gratuitos vigentes ("deepseek-v4-flash-free", el anterior, ya
    // no figura en su catálogo). Sin modelo de visión configurado en las propiedades, no se usa para
    // imágenes.
    OPENCODE("https://opencode.ai/inference/openai/v1", "deepseek-v4.1-flash-free", null),
    // El sufijo ":free" dejó de existir en OpenRouter y devuelve 404; el mismo slug sin sufijo sí
    // responde. El de visión se cambia porque el nemotron-nano-12b-v2-vl que usaba antes fue dado
    // de baja junto con la variante de NVIDIA.
    OPENROUTER("https://openrouter.ai/api/v1", "nvidia/nemotron-3-nano-30b-a3b", "inclusionai/ling-3.0-flash-vl"),
    // Visión con "qwen/qwen3.8-27b": leyó bien comercio y total de un recibo de prueba en 0,6 s
    // (tool/ai/check_providers.py, 2026-12-23). Es el respaldo de Gemini al escanear recibos.
    // "llama-3.3-70b-versatile" ya no está disponible (404).
    GROQ("https://api.groq.com/openai/v1", "openai/gpt-oss-120b", "qwen/qwen3.8-27b");

    private final String baseUrl;
    private final String defaultModel;
    private final String defaultVisionModel;

    SupportedAiProvider(String baseUrl, String defaultModel, String defaultVisionModel) {
        this.baseUrl = baseUrl;
        this.defaultModel = defaultModel;
        this.defaultVisionModel = defaultVisionModel;
    }

    /**
     * @return la URL base fija de la API OpenAI-compatible de este proveedor
     */
    public String baseUrl() {
        return baseUrl;
    }

    /**
     * @return el modelo usado cuando el operador fija la API key de este proveedor pero no un
     *         modelo explícito
     */
    public String defaultModel() {
        return defaultModel;
    }

    /**
     * @return el modelo usado para llamadas con imagen (ver
     *         {@code AiChatOrchestrator#completeVision}) cuando el operador no fija un
     *         {@code vision-model} explícito, o {@code null} si este proveedor no tiene un modelo
     *         de visión conocido en el catálogo. Solo OPENCODE no tiene
     *         ninguno hoy; {@code completeVision} recorre cada proveedor habilitado en orden de
     *         prioridad y salta cualquiera cuyo valor acá sea {@code null}/vacío.
     */
    public String defaultVisionModel() {
        return defaultVisionModel;
    }

    /**
     * @return la clave en minúscula que identifica a este proveedor en
     *         {@code application.properties} (p. ej. {@code "nvidia"}), coincidiendo con las
     *         claves del mapa de proveedores de {@link AiProviderProperties}
     */
    public String key() {
        return name().toLowerCase(Locale.ROOT);
    }

    /**
     * Busca un proveedor por su {@link #key()}, sin distinguir mayúsculas/minúsculas.
     *
     * @param key la clave candidata (p. ej. {@code "Nvidia"}, {@code "NVIDIA"}, {@code "nvidia"})
     * @return el proveedor que coincide, o {@link Optional#empty()} si {@code key} es
     *         {@code null}, vacía, o no coincide con ningún proveedor conocido
     */
    public static Optional<SupportedAiProvider> fromKey(String key) {
        if (key == null || key.isBlank()) {
            return Optional.empty();
        }
        String normalized = key.trim().toLowerCase(Locale.ROOT);
        for (SupportedAiProvider provider : values()) {
            if (provider.key().equals(normalized)) {
                return Optional.of(provider);
            }
        }
        return Optional.empty();
    }
}
