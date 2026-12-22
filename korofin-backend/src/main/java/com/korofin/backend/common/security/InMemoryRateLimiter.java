package com.korofin.backend.common.security;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;

/**
 * Rate limiter simple en memoria, por clave, con ventana fija. Decisión de arquitectura
 * documentada en el plan del backend (sección 6): en memoria, bucket por IP+usuario, no
 * distribuido — un despliegue de una sola instancia no necesita coordinación entre nodos todavía.
 *
 * <p>No es un bean de Spring a propósito: {@link RateLimitFilter} construye su propia instancia
 * directamente para que el constructor del filtro solo dependa de propiedades primitivas
 * {@code @Value}, manteniéndolo trivialmente construible en slices {@code @WebMvcTest} que no
 * configuran un contexto completo.
 *
 * <p>La ventana de cada clave se reinicia perezosamente en la siguiente llamada a
 * {@link #tryConsume} una vez que expiró. Para que el mapa no crezca sin límite (las claves son
 * IPs de cliente), cada {@code sweepEveryCalls} llamadas se barren oportunistamente los baldes
 * vencidos (sin hilos nuevos), y hay un tope duro de {@code maxEntries}. Política al alcanzarlo,
 * en orden: (1) purgar lo vencido; (2) desalojar en lote las claves de poca actividad (ver
 * {@link #evictLowActivity}); (3) solo si sigue lleno, las claves nuevas comparten un balde de
 * desborde <b>por grupo de regla</b> (login, register, resto) en vez de crear entradas. El mapa
 * nunca supera {@code maxEntries + grupos}, salvo una holgura mínima por concurrencia. Se prefiere
 * compartir a rechazar, un grupo saturado no afecta el desborde de otro, y quien ya estaba
 * registrado con actividad conserva su contador.
 */
public class InMemoryRateLimiter {

    static final int DEFAULT_MAX_ENTRIES = 10_000;
    static final int DEFAULT_SWEEP_EVERY_CALLS = 256;
    private static final String OVERFLOW_PREFIX = "\u0000overflow:";

    private final Clock clock;
    private final int maxEntries;
    private final int sweepEveryCalls;
    private final AtomicLong calls = new AtomicLong();
    private final ConcurrentHashMap<String, Bucket> buckets = new ConcurrentHashMap<>();

    public InMemoryRateLimiter() {
        this(Clock.systemUTC());
    }

    /** Constructor visible al paquete, usado por los tests para controlar el tiempo de forma determinista. */
    InMemoryRateLimiter(Clock clock) {
        this(clock, DEFAULT_MAX_ENTRIES, DEFAULT_SWEEP_EVERY_CALLS);
    }

    InMemoryRateLimiter(Clock clock, int maxEntries, int sweepEveryCalls) {
        this.clock = clock;
        this.maxEntries = Math.max(1, maxEntries);
        this.sweepEveryCalls = Math.max(1, sweepEveryCalls);
    }

    /** Cantidad de baldes actualmente guardados (para tests). */
    int size() {
        return buckets.size();
    }

    private void sweepExpired(Instant now) {
        buckets.entrySet().removeIf(entry -> entry.getValue().isExpired(now));
    }

    /**
     * Desaloja en lote (10 % del tope, para amortizar el recorrido) claves de poca actividad (un
     * solo uso en su ventana), nunca las que ya acumulan actividad: un cliente activo conserva su
     * contador y las claves "de un solo golpe" de un barrido de IPs son las primeras en salir.
     */
    private void evictLowActivity() {
        int quota = Math.max(1, maxEntries / 10);
        int removed = 0;
        for (var it = buckets.entrySet().iterator(); it.hasNext() && removed < quota; ) {
            var entry = it.next();
            if (!entry.getKey().startsWith(OVERFLOW_PREFIX) && entry.getValue().count.get() <= 1) {
                it.remove();
                removed++;
            }
        }
    }

    /**
     * @return {@code true} si el request para {@code key} está permitido (y ya quedó contado
     *         contra su ventana), {@code false} si {@code key} ya alcanzó {@code maxRequests}
     *         dentro de la {@code window} actual
     */
    public boolean tryConsume(String key, int maxRequests, Duration window) {
        return tryConsume(key, "default", maxRequests, window);
    }

    /**
     * @param overflowGroup grupo del balde de desborde si el mapa está saturado (uno por tipo de
     *        regla), para que saturar uno no afecte a los demás
     */
    public boolean tryConsume(String key, String overflowGroup, int maxRequests, Duration window) {
        Instant now = clock.instant();
        if (calls.incrementAndGet() % sweepEveryCalls == 0) {
            sweepExpired(now);
        }

        String effectiveKey = key;
        if (!buckets.containsKey(key) && buckets.size() >= maxEntries) {
            sweepExpired(now);
            if (buckets.size() >= maxEntries) {
                evictLowActivity();
            }
            if (buckets.size() >= maxEntries) {
                effectiveKey = OVERFLOW_PREFIX + overflowGroup;
            }
        }
        Bucket bucket = buckets.computeIfAbsent(effectiveKey, k -> new Bucket(now));

        synchronized (bucket) {
            bucket.window = window;
            if (Duration.between(bucket.windowStart, now).compareTo(window) >= 0) {
                bucket.windowStart = now;
                bucket.count.set(0);
            }

            if (bucket.count.get() >= maxRequests) {
                return false;
            }

            bucket.count.incrementAndGet();
            return true;
        }
    }

    private static final class Bucket {
        private volatile Instant windowStart;
        private volatile Duration window = Duration.ZERO;
        private final AtomicInteger count = new AtomicInteger(0);

        private Bucket(Instant windowStart) {
            this.windowStart = windowStart;
        }

        /**
         * Un balde recién creado (ventana aún en 0) no se considera vencido; el barrido solo
         * descarta baldes cuya ventana ya terminó. Un barrido que coincida con un uso concurrente
         * solo puede perder un conteo de una ventana ya vencida, lo cual es inocuo.
         */
        private boolean isExpired(Instant now) {
            return !window.isZero() && Duration.between(windowStart, now).compareTo(window) >= 0;
        }
    }
}
