package com.korofin.backend.common.security;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.time.Duration;
import java.time.Instant;
import java.util.concurrent.atomic.AtomicLong;

/**
 * Rate limiting básico en memoria para los endpoints más expuestos a abuso: login, registro, y
 * las rutas que disparan una llamada a un proveedor de IA pago/con límite propio por request
 * ({@code /api/ai/chat}, {@code /api/receipts/scan}, {@code /api/ai/categorize},
 * {@code /api/ai/insights/generate} y {@code /api/statement-imports/preview}).
 *
 * <p><b>Decisión de orden del filtro:</b> se registra vía
 * {@code addFilterAfter(rateLimitFilter, JwtAuthenticationFilter.class)} en
 * {@link com.korofin.backend.common.config.SecurityConfig} — correr después de
 * {@link JwtAuthenticationFilter} significa que {@link SecurityContextHolder} ya tiene el usuario
 * autenticado (si lo hay) para cuando corre este filtro, así que las rutas de IA pueden usar clave
 * IP+userId en vez de solo IP: dos usuarios autenticados detrás del mismo NAT/oficina no comparten
 * el mismo balde.
 *
 * <p><b>Las dependencias del constructor están limitadas a primitivos inyectados con
 * {@code @Value}</b> (sin bean de {@link InMemoryRateLimiter}): este filtro es un
 * {@code @Component} que implementa {@link jakarta.servlet.Filter}, así que los slices
 * {@code @WebMvcTest} de Spring Boot lo auto-detectan e instancian en cada test de controller del
 * módulo, use o no ese test {@code @Import(SecurityConfig.class)} explícitamente. Depender de
 * cualquier bean adicional gestionado por Spring acá obligaría a todos los {@code @WebMvcTest}
 * existentes a proveer uno.
 */
@Component
public class RateLimitFilter extends OncePerRequestFilter {

    private static final String LOGIN_PATH = "/api/users/login";
    private static final String REGISTER_PATH = "/api/users/register";
    private static final String AI_CHAT_PATH = "/api/ai/chat";
    private static final String RECEIPT_SCAN_PATH = "/api/receipts/scan";
    // Rutas que gastan la llave de IA del operador sin pasar por la cuota mensual del chat. Se
    // limitan por usuario autenticado.
    private static final String AI_CATEGORIZE_PATH = "/api/ai/categorize";
    private static final String AI_INSIGHT_GENERATE_PATH = "/api/ai/insights/generate";
    private static final String STATEMENT_PREVIEW_PATH = "/api/statement-imports/preview";
    // Escribe en el log del servidor: se limita para que una app en bucle no lo inunde.
    private static final String CLIENT_ERRORS_PATH = "/api/client-errors";

    private static final long LIMITED_LOG_INTERVAL_MS = 1_000;

    private static final Logger log = LoggerFactory.getLogger(RateLimitFilter.class);

    private final InMemoryRateLimiter rateLimiter = new InMemoryRateLimiter();
    private final AtomicLong lastLimitedLog = new AtomicLong();

    private final ClientIpResolver clientIpResolver;

    private final int loginMaxRequests;
    private final Duration loginWindow;
    private final int registerMaxRequests;
    private final Duration registerWindow;
    private final int aiChatMaxRequests;
    private final Duration aiChatWindow;
    private final int receiptScanMaxRequests;
    private final Duration receiptScanWindow;
    private final int aiOperatorMaxRequests;
    private final Duration aiOperatorWindow;

    public RateLimitFilter(
            @Value("${app.rate-limit.login.max-requests:5}") int loginMaxRequests,
            @Value("${app.rate-limit.login.window-seconds:60}") long loginWindowSeconds,
            @Value("${app.rate-limit.register.max-requests:3}") int registerMaxRequests,
            @Value("${app.rate-limit.register.window-seconds:300}") long registerWindowSeconds,
            @Value("${app.rate-limit.ai-chat.max-requests:10}") int aiChatMaxRequests,
            @Value("${app.rate-limit.ai-chat.window-seconds:60}") long aiChatWindowSeconds,
            @Value("${app.rate-limit.receipt-scan.max-requests:10}") int receiptScanMaxRequests,
            @Value("${app.rate-limit.receipt-scan.window-seconds:60}") long receiptScanWindowSeconds,
            @Value("${app.rate-limit.ai-operator.max-requests:10}") int aiOperatorMaxRequests,
            @Value("${app.rate-limit.ai-operator.window-seconds:60}") long aiOperatorWindowSeconds,
            @Value("${app.rate-limit.trusted-proxy-hops:0}") int trustedProxyHops,
            @Value("${app.rate-limit.trust-cf-connecting-ip:false}") boolean trustCfConnectingIp
    ) {
        this.clientIpResolver = new ClientIpResolver(trustedProxyHops, trustCfConnectingIp);
        this.loginMaxRequests = loginMaxRequests;
        this.loginWindow = Duration.ofSeconds(loginWindowSeconds);
        this.registerMaxRequests = registerMaxRequests;
        this.registerWindow = Duration.ofSeconds(registerWindowSeconds);
        this.aiChatMaxRequests = aiChatMaxRequests;
        this.aiChatWindow = Duration.ofSeconds(aiChatWindowSeconds);
        this.receiptScanMaxRequests = receiptScanMaxRequests;
        this.receiptScanWindow = Duration.ofSeconds(receiptScanWindowSeconds);
        this.aiOperatorMaxRequests = aiOperatorMaxRequests;
        this.aiOperatorWindow = Duration.ofSeconds(aiOperatorWindowSeconds);
    }

    @Override
    protected void doFilterInternal(
            HttpServletRequest request,
            HttpServletResponse response,
            FilterChain filterChain
    ) throws ServletException, IOException {
        // La regla se elige con la ruta canónica (decodificada, sin ";x", sin barra final, en
        // minúsculas), no con la cruda: ver RequestPaths. El mensaje 429 sí devuelve la ruta tal
        // como llegó.
        RateLimitRule rule = resolveRule(RequestPaths.canonical(request), request);

        if (rule == null || rateLimiter.tryConsume(rule.key(), rule.group(), rule.maxRequests(), rule.window())) {
            filterChain.doFilter(request, response);
            return;
        }

        logLimited(request, rule.group());
        writeTooManyRequests(response, request.getRequestURI());
    }

    private RateLimitRule resolveRule(String path, HttpServletRequest request) {
        if (LOGIN_PATH.equals(path)) {
            return new RateLimitRule(clientIp(request) + ":login", "login", loginMaxRequests, loginWindow);
        }
        if (REGISTER_PATH.equals(path)) {
            return new RateLimitRule(clientIp(request) + ":register", "register", registerMaxRequests, registerWindow);
        }
        if (AI_CHAT_PATH.equals(path)) {
            return new RateLimitRule(authenticatedKey(request, "ai-chat"), "other", aiChatMaxRequests, aiChatWindow);
        }
        if (RECEIPT_SCAN_PATH.equals(path)) {
            return new RateLimitRule(authenticatedKey(request, "receipt-scan"), "other", receiptScanMaxRequests, receiptScanWindow);
        }
        if (AI_CATEGORIZE_PATH.equals(path)) {
            return new RateLimitRule(authenticatedKey(request, "ai-categorize"), "other", aiOperatorMaxRequests, aiOperatorWindow);
        }
        if (AI_INSIGHT_GENERATE_PATH.equals(path)) {
            return new RateLimitRule(authenticatedKey(request, "ai-insight-generate"), "other", aiOperatorMaxRequests, aiOperatorWindow);
        }
        if (STATEMENT_PREVIEW_PATH.equals(path)) {
            return new RateLimitRule(authenticatedKey(request, "statement-preview"), "other", aiOperatorMaxRequests, aiOperatorWindow);
        }
        if (CLIENT_ERRORS_PATH.equals(path)) {
            return new RateLimitRule(authenticatedKey(request, "client-errors"), "other", aiOperatorMaxRequests, aiOperatorWindow);
        }
        return null;
    }

    /**
     * Deja rastro de quién quedó limitado, con la IP recortada, como máximo una vez por segundo para
     * que un ataque no llene el log. Sirve para confirmar que la IP resuelta es la del cliente y no la
     * del proxy (ver {@code app.rate-limit.trusted-proxy-hops}).
     */
    private void logLimited(HttpServletRequest request, String group) {
        long now = System.currentTimeMillis();
        long last = lastLimitedLog.get();
        if (now - last >= LIMITED_LOG_INTERVAL_MS && lastLimitedLog.compareAndSet(last, now)) {
            log.warn("rate_limited group={} client={}", group, maskIp(clientIp(request)));
        }
    }

    /** "190.24.10.7" -> "190.24.10.x"; en IPv6 solo se conservan los dos primeros grupos. */
    static String maskIp(String ip) {
        int lastDot = ip.lastIndexOf('.');
        if (lastDot > 0) {
            return ip.substring(0, lastDot) + ".x";
        }
        String[] groups = ip.split(":", 3);
        return groups.length < 3 ? "x" : groups[0] + ":" + groups[1] + ":x";
    }

    /**
     * Clave IP+userId (en vez de solo IP) para las dos rutas que disparan una llamada de IA por
     * request ({@code /api/ai/chat} y {@code /api/receipts/scan}), para que dos usuarios
     * autenticados detrás del mismo NAT/oficina no compartan un mismo balde.
     */
    private String authenticatedKey(HttpServletRequest request, String bucket) {
        String ip = clientIp(request);
        Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
        if (authentication != null && authentication.getPrincipal() != null) {
            return ip + ":" + bucket + ":" + authentication.getPrincipal();
        }
        return ip + ":" + bucket;
    }

    /**
     * Por defecto (0 saltos de proxy de confianza) usa la IP del socket. Detrás de un proxy
     * configurado con {@code app.rate-limit.trusted-proxy-hops}, toma la IP que añadió ese proxy en
     * {@code X-Forwarded-For} y nunca el primer valor (que controla el cliente). Ver
     * {@link ClientIpResolver}.
     */
    private String clientIp(HttpServletRequest request) {
        return clientIpResolver.resolve(request);
    }

    private static void writeTooManyRequests(HttpServletResponse response, String path) throws IOException {
        response.setStatus(429);
        response.setContentType("application/json;charset=UTF-8");
        String body = """
                {"timestamp":"%s","status":429,"error":"Too Many Requests","message":"Demasiadas solicitudes, intentá de nuevo en un momento.","path":"%s"}"""
                .formatted(Instant.now(), escapeJson(path));
        response.getWriter().write(body);
    }

    private static String escapeJson(String value) {
        return value == null ? "" : value.replace("\\", "\\\\").replace("\"", "\\\"");
    }

    private record RateLimitRule(String key, String group, int maxRequests, Duration window) {
    }
}
