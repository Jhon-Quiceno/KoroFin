package com.korofin.backend.common.security;

import jakarta.servlet.FilterChain;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;

/**
 * Test unitario standalone (sin contexto Spring), construyendo el filtro directamente con sus
 * dependencias {@code @Value} primitivas — mismo criterio que FinSmart (ver el Javadoc de
 * {@link RateLimitFilter}). Cubre las cuatro reglas: {@code login}/{@code register} (solo IP) y
 * {@code ai-chat}/{@code receipt-scan} (IP+userId, dominio {@code ai}).
 */
class RateLimitFilterTest {

    private final RateLimitFilter filter = new RateLimitFilter(2, 60, 2, 60, 2, 60, 2, 60, 2, 60, 0, false);

    @Test
    void allowsRequestsUnderTheLoginLimit() throws Exception {
        FilterChain chain = mock(FilterChain.class);

        filter.doFilter(requestTo("/api/users/login"), new MockHttpServletResponse(), chain);
        filter.doFilter(requestTo("/api/users/login"), new MockHttpServletResponse(), chain);

        verify(chain, times(2)).doFilter(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.any());
    }

    @Test
    void blocksLoginRequestsOnceLimitIsExceeded() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        filter.doFilter(requestTo("/api/users/login"), new MockHttpServletResponse(), chain);
        filter.doFilter(requestTo("/api/users/login"), new MockHttpServletResponse(), chain);

        MockHttpServletResponse response = new MockHttpServletResponse();
        filter.doFilter(requestTo("/api/users/login"), response, chain);

        assertThat(response.getStatus()).isEqualTo(429);
        assertThat(response.getContentAsString()).contains("\"status\":429");
        verify(chain, times(2)).doFilter(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.any());
    }

    @Test
    void blocksRegisterRequestsOnceLimitIsExceededIndependentlyFromLogin() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        filter.doFilter(requestTo("/api/users/register"), new MockHttpServletResponse(), chain);
        filter.doFilter(requestTo("/api/users/register"), new MockHttpServletResponse(), chain);

        MockHttpServletResponse response = new MockHttpServletResponse();
        filter.doFilter(requestTo("/api/users/register"), response, chain);

        assertThat(response.getStatus()).isEqualTo(429);
    }

    @Test
    void doesNotRateLimitUnrelatedPaths() throws Exception {
        FilterChain chain = mock(FilterChain.class);

        for (int i = 0; i < 5; i++) {
            filter.doFilter(requestTo("/api/users/profile"), new MockHttpServletResponse(), chain);
        }

        verify(chain, times(5)).doFilter(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.any());
    }

    @Test
    void blocksAiChatRequestsOnceLimitIsExceeded() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        try {
            SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(1L, null));

            filter.doFilter(requestTo("/api/ai/chat"), new MockHttpServletResponse(), chain);
            filter.doFilter(requestTo("/api/ai/chat"), new MockHttpServletResponse(), chain);

            MockHttpServletResponse response = new MockHttpServletResponse();
            filter.doFilter(requestTo("/api/ai/chat"), response, chain);

            assertThat(response.getStatus()).isEqualTo(429);
            verify(chain, times(2)).doFilter(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.any());
        } finally {
            SecurityContextHolder.clearContext();
        }
    }

    @Test
    void blocksReceiptScanRequestsOnceLimitIsExceeded() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        try {
            SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(1L, null));

            filter.doFilter(requestTo("/api/receipts/scan"), new MockHttpServletResponse(), chain);
            filter.doFilter(requestTo("/api/receipts/scan"), new MockHttpServletResponse(), chain);

            MockHttpServletResponse response = new MockHttpServletResponse();
            filter.doFilter(requestTo("/api/receipts/scan"), response, chain);

            assertThat(response.getStatus()).isEqualTo(429);
        } finally {
            SecurityContextHolder.clearContext();
        }
    }

    @Test
    void aiChatBucketIsKeyedByUserIdSoTwoUsersBehindTheSameIpDoNotShareIt() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        try {
            SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(1L, null));
            filter.doFilter(requestTo("/api/ai/chat"), new MockHttpServletResponse(), chain);
            filter.doFilter(requestTo("/api/ai/chat"), new MockHttpServletResponse(), chain);

            SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(2L, null));
            MockHttpServletResponse response = new MockHttpServletResponse();
            filter.doFilter(requestTo("/api/ai/chat"), response, chain);

            assertThat(response.getStatus()).isNotEqualTo(429);
            verify(chain, times(3)).doFilter(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.any());
        } finally {
            SecurityContextHolder.clearContext();
        }
    }

    @ParameterizedTest
    @ValueSource(strings = {
            "/api/users/%6Cogin",
            "/api/users/%6cogin",
            "/api/users/login/",
            "/API/USERS/LOGIN",
            "//api/users/login",
            "/api/users/login;jsessionid=x",
            "/api/users/./login"
    })
    void alternateSpellingsOfLoginShareTheLoginBucket(String spelling) throws Exception {
        FilterChain chain = mock(FilterChain.class);
        filter.doFilter(requestTo("/api/users/login"), new MockHttpServletResponse(), chain);
        filter.doFilter(requestTo("/api/users/login"), new MockHttpServletResponse(), chain);

        MockHttpServletResponse response = new MockHttpServletResponse();
        filter.doFilter(requestTo(spelling), response, chain);

        assertThat(response.getStatus()).isEqualTo(429);
    }

    @Test
    void anEncodedSpellingOfRegisterSharesTheRegisterBucket() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        filter.doFilter(requestTo("/api/users/register"), new MockHttpServletResponse(), chain);
        filter.doFilter(requestTo("/api/users/register"), new MockHttpServletResponse(), chain);

        MockHttpServletResponse response = new MockHttpServletResponse();
        filter.doFilter(requestTo("/api/users/%72egister"), response, chain);

        assertThat(response.getStatus()).isEqualTo(429);
    }

    @ParameterizedTest
    @ValueSource(strings = {
            "/api/ai/categorize",
            "/api/ai/insights/generate",
            "/api/statement-imports/preview",
            "/api/client-errors"
    })
    void routesThatSpendTheOperatorsAiKeyOrWriteTheLogAreLimitedPerUser(String path) throws Exception {
        FilterChain chain = mock(FilterChain.class);
        try {
            SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(1L, null));
            filter.doFilter(requestTo(path), new MockHttpServletResponse(), chain);
            filter.doFilter(requestTo(path), new MockHttpServletResponse(), chain);

            MockHttpServletResponse response = new MockHttpServletResponse();
            filter.doFilter(requestTo(path), response, chain);

            assertThat(response.getStatus()).isEqualTo(429);
            verify(chain, times(2)).doFilter(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.any());
        } finally {
            SecurityContextHolder.clearContext();
        }
    }

    @ParameterizedTest
    @CsvSource({
            "190.24.10.7, 190.24.10.x",
            "2800:e2:1c80:9::1, 2800:e2:x",
            "desconocida, x"
    })
    void theLoggedAddressIsNeverComplete(String ip, String expected) {
        assertThat(RateLimitFilter.maskIp(ip)).isEqualTo(expected);
    }

    @Test
    void theAiOperatorBucketIsKeyedByUserIdSoAnotherUserIsNotAffected() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        try {
            SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(1L, null));
            filter.doFilter(requestTo("/api/ai/categorize"), new MockHttpServletResponse(), chain);
            filter.doFilter(requestTo("/api/ai/categorize"), new MockHttpServletResponse(), chain);

            SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(2L, null));
            MockHttpServletResponse response = new MockHttpServletResponse();
            filter.doFilter(requestTo("/api/ai/categorize"), response, chain);

            assertThat(response.getStatus()).isNotEqualTo(429);
        } finally {
            SecurityContextHolder.clearContext();
        }
    }

    @Test
    void categorizeInsightsAndPreviewEachKeepTheirOwnBucket() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        try {
            SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(1L, null));
            filter.doFilter(requestTo("/api/ai/categorize"), new MockHttpServletResponse(), chain);
            filter.doFilter(requestTo("/api/ai/categorize"), new MockHttpServletResponse(), chain);

            MockHttpServletResponse response = new MockHttpServletResponse();
            filter.doFilter(requestTo("/api/ai/insights/generate"), response, chain);

            assertThat(response.getStatus()).isNotEqualTo(429);
        } finally {
            SecurityContextHolder.clearContext();
        }
    }

    @Test
    void readingTheInsightsListIsNotLimited() throws Exception {
        FilterChain chain = mock(FilterChain.class);

        for (int i = 0; i < 5; i++) {
            filter.doFilter(requestTo("/api/ai/insights"), new MockHttpServletResponse(), chain);
        }

        verify(chain, times(5)).doFilter(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.any());
    }

    private final RateLimitFilter proxiedFilter =
            new RateLimitFilter(2, 60, 2, 60, 2, 60, 2, 60, 2, 60, 1, false);

    private MockHttpServletRequest proxiedLogin(String forwardedFor) {
        MockHttpServletRequest request = requestTo("/api/users/login");
        request.setRemoteAddr("10.0.0.1"); // IP del proxy: la misma para todos los clientes
        if (forwardedFor != null) {
            request.addHeader("X-Forwarded-For", forwardedFor);
        }
        return request;
    }

    @Test
    void behindATrustedProxyEachRealClientIpHasItsOwnLoginBucket() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        proxiedFilter.doFilter(proxiedLogin("203.0.113.1"), new MockHttpServletResponse(), chain);
        proxiedFilter.doFilter(proxiedLogin("203.0.113.1"), new MockHttpServletResponse(), chain);

        MockHttpServletResponse abuser = new MockHttpServletResponse();
        proxiedFilter.doFilter(proxiedLogin("203.0.113.1"), abuser, chain);
        MockHttpServletResponse other = new MockHttpServletResponse();
        proxiedFilter.doFilter(proxiedLogin("203.0.113.2"), other, chain);

        assertThat(abuser.getStatus()).isEqualTo(429);
        assertThat(other.getStatus()).isNotEqualTo(429);
    }

    @Test
    void withoutTrustedProxyAllClientsShareTheSocketIpBucket() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        filter.doFilter(proxiedLogin("203.0.113.1"), new MockHttpServletResponse(), chain);
        filter.doFilter(proxiedLogin("203.0.113.1"), new MockHttpServletResponse(), chain);

        MockHttpServletResponse other = new MockHttpServletResponse();
        filter.doFilter(proxiedLogin("203.0.113.2"), other, chain);

        assertThat(other.getStatus()).isEqualTo(429);
    }

    @Test
    void anInjectedXForwardedForCannotEvadeTheLimitByRotatingFakeIps() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        // El proxy añade siempre la IP real (203.0.113.1) al final; el atacante rota el prefijo.
        proxiedFilter.doFilter(proxiedLogin("9.9.9.1, 203.0.113.1"), new MockHttpServletResponse(), chain);
        proxiedFilter.doFilter(proxiedLogin("9.9.9.2, 203.0.113.1"), new MockHttpServletResponse(), chain);

        MockHttpServletResponse response = new MockHttpServletResponse();
        proxiedFilter.doFilter(proxiedLogin("9.9.9.3, 203.0.113.1"), response, chain);

        assertThat(response.getStatus()).isEqualTo(429);
    }

    @Test
    void anInjectedXForwardedForCannotChargeTheLimitToAnotherClient() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        // El atacante finge ser la víctima (203.0.113.9), pero el proxy añade su IP real.
        proxiedFilter.doFilter(proxiedLogin("203.0.113.9, 198.51.100.66"), new MockHttpServletResponse(), chain);
        proxiedFilter.doFilter(proxiedLogin("203.0.113.9, 198.51.100.66"), new MockHttpServletResponse(), chain);
        proxiedFilter.doFilter(proxiedLogin("203.0.113.9, 198.51.100.66"), new MockHttpServletResponse(), chain);

        MockHttpServletResponse victim = new MockHttpServletResponse();
        proxiedFilter.doFilter(proxiedLogin("203.0.113.9"), victim, chain);

        assertThat(victim.getStatus()).isNotEqualTo(429);
    }

    @Test
    void aMalformedForwardedHeaderFallsBackToTheSocketIp() throws Exception {
        FilterChain chain = mock(FilterChain.class);
        proxiedFilter.doFilter(proxiedLogin("basura"), new MockHttpServletResponse(), chain);
        proxiedFilter.doFilter(proxiedLogin("otra-basura"), new MockHttpServletResponse(), chain);

        MockHttpServletResponse response = new MockHttpServletResponse();
        proxiedFilter.doFilter(proxiedLogin(null), response, chain);

        assertThat(response.getStatus()).isEqualTo(429);
    }

    private MockHttpServletRequest requestTo(String path) {
        MockHttpServletRequest request = new MockHttpServletRequest("POST", path);
        request.setRequestURI(path);
        request.setRemoteAddr("127.0.0.1");
        return request;
    }
}
