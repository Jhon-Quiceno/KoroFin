package com.korofin.backend.common.config;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.util.TimeZone;

import static org.assertj.core.api.Assertions.assertThat;

class ClockConfigTest {

    private final TimeZone original = TimeZone.getDefault();

    @AfterEach
    void restoreTimeZone() {
        TimeZone.setDefault(original);
    }

    @Test
    void theClockUsesTheServerZoneSoTodayMatchesTheUsersDay() {
        // El despliegue fija TZ=America/Bogota. Con un reloj en UTC, "hoy" pasaba a ser mañana desde
        // las 19:00 y el último día del mes ya contaba como el mes siguiente.
        TimeZone.setDefault(TimeZone.getTimeZone("America/Bogota"));

        assertThat(new ClockConfig().clock().getZone()).isEqualTo(ZoneId.of("America/Bogota"));
    }

    @Test
    void theClockIsCloseToNow() {
        Clock clock = new ClockConfig().clock();

        assertThat(Duration.between(clock.instant(), Instant.now()).abs()).isLessThan(Duration.ofSeconds(5));
    }
}
