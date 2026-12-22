package com.korofin.backend.common.security;

import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;

class InMemoryRateLimiterTest {

    @Test
    void tryConsumeShouldAllowUpToMaxRequestsWithinWindow() {
        InMemoryRateLimiter limiter = new InMemoryRateLimiter(new MutableClock(Instant.parse("2026-07-16T10:00:00Z")));

        Assertions.assertTrue(limiter.tryConsume("key", 3, Duration.ofSeconds(60)));
        Assertions.assertTrue(limiter.tryConsume("key", 3, Duration.ofSeconds(60)));
        Assertions.assertTrue(limiter.tryConsume("key", 3, Duration.ofSeconds(60)));
    }

    @Test
    void tryConsumeShouldBlockOnceMaxRequestsReachedWithinWindow() {
        InMemoryRateLimiter limiter = new InMemoryRateLimiter(new MutableClock(Instant.parse("2026-07-16T10:00:00Z")));

        Assertions.assertTrue(limiter.tryConsume("key", 2, Duration.ofSeconds(60)));
        Assertions.assertTrue(limiter.tryConsume("key", 2, Duration.ofSeconds(60)));
        Assertions.assertFalse(limiter.tryConsume("key", 2, Duration.ofSeconds(60)));
    }

    @Test
    void tryConsumeShouldRecoverOnceWindowExpires() {
        MutableClock clock = new MutableClock(Instant.parse("2026-07-16T10:00:00Z"));
        InMemoryRateLimiter limiter = new InMemoryRateLimiter(clock);

        Assertions.assertTrue(limiter.tryConsume("key", 1, Duration.ofSeconds(60)));
        Assertions.assertFalse(limiter.tryConsume("key", 1, Duration.ofSeconds(60)));

        clock.advance(Duration.ofSeconds(61));

        Assertions.assertTrue(limiter.tryConsume("key", 1, Duration.ofSeconds(60)));
    }

    @Test
    void tryConsumeShouldTrackDifferentKeysIndependently() {
        InMemoryRateLimiter limiter = new InMemoryRateLimiter(new MutableClock(Instant.parse("2026-07-16T10:00:00Z")));

        Assertions.assertTrue(limiter.tryConsume("key-a", 1, Duration.ofSeconds(60)));
        Assertions.assertFalse(limiter.tryConsume("key-a", 1, Duration.ofSeconds(60)));
        Assertions.assertTrue(limiter.tryConsume("key-b", 1, Duration.ofSeconds(60)));
    }

    @Test
    void expiredBucketsArePurgedBySweepEveryNCalls() {
        MutableClock clock = new MutableClock(Instant.parse("2026-07-16T10:00:00Z"));
        InMemoryRateLimiter limiter = new InMemoryRateLimiter(clock, 1000, 5);
        for (int i = 0; i < 4; i++) {
            limiter.tryConsume("old-" + i, 1, Duration.ofSeconds(60));
        }
        Assertions.assertEquals(4, limiter.size());

        clock.advance(Duration.ofSeconds(61));
        limiter.tryConsume("fresh", 1, Duration.ofSeconds(60)); // 5.ª llamada: dispara el barrido

        Assertions.assertEquals(1, limiter.size());
    }

    @Test
    void activeBucketsSurviveTheSweep() {
        MutableClock clock = new MutableClock(Instant.parse("2026-07-16T10:00:00Z"));
        InMemoryRateLimiter limiter = new InMemoryRateLimiter(clock, 1000, 3);
        limiter.tryConsume("a", 1, Duration.ofSeconds(60));
        limiter.tryConsume("b", 1, Duration.ofSeconds(60));
        clock.advance(Duration.ofSeconds(10));
        limiter.tryConsume("c", 1, Duration.ofSeconds(60));

        Assertions.assertEquals(3, limiter.size());
        Assertions.assertFalse(limiter.tryConsume("a", 1, Duration.ofSeconds(60)));
    }

    @Test
    void hardCapPurgesExpiredEntriesFirstAndThenAcceptsNewKeys() {
        MutableClock clock = new MutableClock(Instant.parse("2026-07-16T10:00:00Z"));
        InMemoryRateLimiter limiter = new InMemoryRateLimiter(clock, 3, 1_000_000);
        for (int i = 0; i < 3; i++) {
            limiter.tryConsume("k" + i, 1, Duration.ofSeconds(60));
        }
        clock.advance(Duration.ofSeconds(61));

        Assertions.assertTrue(limiter.tryConsume("new", 1, Duration.ofSeconds(60)));
        Assertions.assertEquals(1, limiter.size());
    }

    private static final Duration W = Duration.ofSeconds(60);

    private static void consume(InMemoryRateLimiter limiter, String key, String group, int times, int max) {
        for (int i = 0; i < times; i++) {
            limiter.tryConsume(key, group, max, W);
        }
    }

    @Test
    void hardCapSendsExtraKeysToASharedBucketInsteadOfGrowing() {
        InMemoryRateLimiter limiter = new InMemoryRateLimiter(new MutableClock(Instant.parse("2026-07-16T10:00:00Z")), 3, 1_000_000);
        // Claves activas (2 usos): no son candidatas a desalojo.
        for (int i = 0; i < 3; i++) {
            consume(limiter, "k" + i, "login", 2, 2);
        }

        Assertions.assertTrue(limiter.tryConsume("x1", "login", 2, W));
        Assertions.assertTrue(limiter.tryConsume("x2", "login", 2, W));
        Assertions.assertFalse(limiter.tryConsume("x3", "login", 2, W));
        Assertions.assertTrue(limiter.size() <= 4, "solo se admite el balde de desborde extra");
        Assertions.assertFalse(limiter.tryConsume("k0", "login", 2, W));
    }

    @Test
    void lowActivityKeysAreEvictedBeforeSharingTheOverflowBucket() {
        InMemoryRateLimiter limiter = new InMemoryRateLimiter(new MutableClock(Instant.parse("2026-07-16T10:00:00Z")), 5, 1_000_000);
        for (int i = 0; i < 5; i++) {
            consume(limiter, "k" + i, "login", 1, 1); // 1 solo uso: poca actividad
        }

        // Claves nuevas distintas obtienen balde propio (no comparten desborde).
        Assertions.assertTrue(limiter.tryConsume("n1", "login", 1, W));
        Assertions.assertTrue(limiter.tryConsume("n2", "login", 1, W));
        Assertions.assertTrue(limiter.size() <= 5);
    }

    @Test
    void aClientRegisteredBeforeSaturationKeepsItsCounter() {
        InMemoryRateLimiter limiter = new InMemoryRateLimiter(new MutableClock(Instant.parse("2026-07-16T10:00:00Z")), 4, 1_000_000);
        consume(limiter, "vip", "login", 2, 2);
        consume(limiter, "a", "login", 1, 2);
        consume(limiter, "b", "login", 1, 2);
        consume(limiter, "c", "login", 1, 2);

        for (int i = 0; i < 20; i++) {
            limiter.tryConsume("flood-" + i, "login", 2, W);
        }

        Assertions.assertFalse(limiter.tryConsume("vip", "login", 2, W), "el contador previo debe conservarse");
    }

    @Test
    void saturatingLoginKeysDoesNotAffectTheRegisterOverflowBucket() {
        InMemoryRateLimiter limiter = new InMemoryRateLimiter(new MutableClock(Instant.parse("2026-07-16T10:00:00Z")), 3, 1_000_000);
        for (int i = 0; i < 3; i++) {
            consume(limiter, "ip" + i + ":login", "login", 2, 2);
        }
        // Se agota el desborde de login.
        limiter.tryConsume("new1:login", "login", 2, W);
        limiter.tryConsume("new2:login", "login", 2, W);
        Assertions.assertFalse(limiter.tryConsume("new3:login", "login", 2, W));

        // El desborde de register es independiente y está intacto.
        Assertions.assertTrue(limiter.tryConsume("new1:register", "register", 2, W));
        Assertions.assertTrue(limiter.tryConsume("new2:register", "register", 2, W));
        Assertions.assertFalse(limiter.tryConsume("new3:register", "register", 2, W));
    }

    /** {@link Clock} controlable para simular el paso del tiempo sin dormir el test. */
    private static final class MutableClock extends Clock {
        private Instant instant;

        private MutableClock(Instant instant) {
            this.instant = instant;
        }

        void advance(Duration duration) {
            instant = instant.plus(duration);
        }

        @Override
        public ZoneId getZone() {
            return ZoneOffset.UTC;
        }

        @Override
        public Clock withZone(ZoneId zone) {
            return this;
        }

        @Override
        public Instant instant() {
            return instant;
        }
    }
}
