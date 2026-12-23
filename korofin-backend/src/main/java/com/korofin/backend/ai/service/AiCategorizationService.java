package com.korofin.backend.ai.service;

import com.korofin.backend.ai.dto.CategorizeRequest;
import com.korofin.backend.ai.dto.CategorizeResponse;
import com.korofin.backend.ai.entity.AiUsageEventType;
import com.korofin.backend.expense.entity.Category;
import com.korofin.backend.expense.entity.CategoryType;
import com.korofin.backend.expense.repository.CategoryRepository;
import com.korofin.backend.common.security.SecurityUtils;
import com.korofin.backend.ai.service.provider.AiCallContext;
import com.korofin.backend.ai.service.provider.AiChatOrchestrator;
import com.korofin.backend.ai.service.provider.ChatCompletionResult;
import com.korofin.backend.ai.service.provider.ChatMessage;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.Optional;
import java.util.stream.Collectors;

/**
 * Lógica de negocio de {@code POST /api/ai/categorize}: le pide al proveedor de IA configurado
 * del usuario actual que elija la categoría que mejor corresponde, de la propia lista de
 * categorías del usuario del {@link CategoryType} pedido (ingreso o gasto), para una descripción
 * de texto libre.
 *
 * <p>El prompt restringe al modelo a responder con exactamente un nombre de categoría de la lista
 * provista, o el token literal {@value #NO_MATCH_TOKEN} cuando ninguna corresponde —
 * {@link #matchCategory} parsea esa respuesta de forma defensiva (recortada, sin distinguir
 * mayúsculas/minúsculas, tolerante a puntuación o texto adicional alrededor) ya que una respuesta
 * de texto libre del modelo nunca está garantizada al 100% de cumplir el formato pedido.
 */
@Service
public class AiCategorizationService {

    private static final String NO_MATCH_TOKEN = "NINGUNA";

    private final CategoryRepository categoryRepository;
    private final AiChatOrchestrator aiChatOrchestrator;

    public AiCategorizationService(
            CategoryRepository categoryRepository,
            AiChatOrchestrator aiChatOrchestrator
    ) {
        this.categoryRepository = categoryRepository;
        this.aiChatOrchestrator = aiChatOrchestrator;
    }

    /**
     * @return el id/nombre de la categoría encontrada, o ambos {@code null} cuando el usuario no
     *         tiene categorías del {@link CategorizeRequest#type()} pedido todavía o el asistente
     *         no encontró una coincidencia adecuada — nunca lanza por "sin coincidencia", solo por
     *         fallas de proveedor/configuración (ver {@link AiChatOrchestrator#complete})
     */
    @Transactional
    public CategorizeResponse categorize(CategorizeRequest request) {
        return categorize(SecurityUtils.getCurrentUserId(), request);
    }

    /**
     * Igual que {@link #categorize(CategorizeRequest)} pero para un llamador que ya resolvió
     * {@code userId} por su cuenta.
     */
    public CategorizeResponse categorize(Long userId, CategorizeRequest request) {
        List<Category> categories = categoryRepository.findAllByUser_IdAndTypeOrderByNameAsc(userId, request.type());
        if (categories.isEmpty()) {
            return new CategorizeResponse(null, null);
        }

        List<ChatMessage> messages = List.of(
                ChatMessage.system(buildInstruction(categories, request.type())),
                ChatMessage.user(buildUserPrompt(request))
        );
        ChatCompletionResult result = aiChatOrchestrator.complete(
                messages, new AiCallContext(userId, AiUsageEventType.CATEGORIZE)
        );

        return matchCategory(result.content(), categories)
                .map(category -> new CategorizeResponse(category.getId(), category.getName()))
                .orElseGet(() -> new CategorizeResponse(null, null));
    }

    private static String buildInstruction(List<Category> categories, CategoryType type) {
        String categoryList = categories.stream().map(Category::getName).collect(Collectors.joining(", "));
        String movementNoun = type == CategoryType.INCOME ? "un ingreso" : "un gasto";
        return "Eres un clasificador de movimientos financieros personales. Debes elegir la categoría que mejor "
                + "corresponde a la descripción de " + movementNoun + ", utilizando EXCLUSIVAMENTE una de las "
                + "siguientes categorías: " + categoryList + ". Responde ÚNICAMENTE con el nombre exacto de la "
                + "categoría elegida, sin texto adicional, comillas ni explicación. Si ninguna categoría "
                + "corresponde, responde exactamente \"" + NO_MATCH_TOKEN + "\".";
    }

    private static String buildUserPrompt(CategorizeRequest request) {
        String movementLabel = request.type() == CategoryType.INCOME ? "Descripción del ingreso" : "Descripción del gasto";
        StringBuilder prompt = new StringBuilder(movementLabel).append(": \"").append(request.description()).append('"');
        if (request.amount() != null) {
            prompt.append(". Monto: $").append(request.amount());
        }
        return prompt.toString();
    }

    private static Optional<Category> matchCategory(String rawResponse, List<Category> categories) {
        if (rawResponse == null) {
            return Optional.empty();
        }
        String normalized = stripQuotesAndPunctuation(rawResponse.trim());
        if (normalized.equalsIgnoreCase(NO_MATCH_TOKEN)) {
            return Optional.empty();
        }

        Optional<Category> exactMatch = categories.stream()
                .filter(category -> category.getName().equalsIgnoreCase(normalized))
                .findFirst();
        if (exactMatch.isPresent()) {
            return exactMatch;
        }

        String lowerCaseResponse = rawResponse.toLowerCase(Locale.ROOT);
        return categories.stream()
                .sorted(Comparator.comparingInt((Category category) -> category.getName().length()).reversed())
                .filter(category -> lowerCaseResponse.contains(category.getName().toLowerCase(Locale.ROOT)))
                .findFirst();
    }

    private static String stripQuotesAndPunctuation(String value) {
        return value.replaceAll("^[\"'.\\s]+|[\"'.\\s]+$", "");
    }
}
