package com.korofin.backend.common.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import java.time.Clock;

/**
 * Provee el {@link Clock} inyectado en toda lógica de negocio sensible a la fecha/hora, para que
 * los tests puedan sustituir un reloj fijo en vez de depender de {@code Instant.now()}/
 * {@code LocalDate.now()} directo.
 *
 * <p>Usa la zona del servidor ({@code TZ}, America/Bogota en los despliegues) y no UTC: las fechas de
 * los movimientos son días locales del usuario, y {@code @PastOrPresent} y los {@code @Scheduled} ya
 * se evalúan en esa misma zona. Los instantes ({@code clock.instant()}) no cambian con la zona.
 */
@Configuration
public class ClockConfig {

    @Bean
    public Clock clock() {
        return Clock.systemDefaultZone();
    }
}
