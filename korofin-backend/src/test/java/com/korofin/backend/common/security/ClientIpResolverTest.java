package com.korofin.backend.common.security;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.mock.web.MockHttpServletRequest;

import static org.assertj.core.api.Assertions.assertThat;

class ClientIpResolverTest {

    private static MockHttpServletRequest request(String remoteAddr) {
        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr(remoteAddr);
        return request;
    }

    @Test
    void withoutHeadersUsesRemoteAddr() {
        assertThat(new ClientIpResolver(1, false).resolve(request("10.0.0.9"))).isEqualTo("10.0.0.9");
    }

    @Test
    void zeroHopsIgnoresForwardedHeadersEvenIfPresent() {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("X-Forwarded-For", "203.0.113.7");
        request.addHeader("CF-Connecting-IP", "203.0.113.8");

        assertThat(new ClientIpResolver(0, true).resolve(request)).isEqualTo("10.0.0.9");
    }

    @Test
    void oneTrustedHopTakesTheLastEntryAppendedByTheProxy() {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("X-Forwarded-For", "203.0.113.7");

        assertThat(new ClientIpResolver(1, false).resolve(request)).isEqualTo("203.0.113.7");
    }

    @Test
    void clientInjectedLeadingEntriesAreIgnored() {
        MockHttpServletRequest request = request("10.0.0.9");
        // El cliente envió "1.2.3.4"; el proxy de confianza añadió la IP real al final.
        request.addHeader("X-Forwarded-For", "1.2.3.4, 203.0.113.7");

        assertThat(new ClientIpResolver(1, false).resolve(request)).isEqualTo("203.0.113.7");
    }

    @Test
    void twoTrustedHopsTakeTheSecondFromTheRight() {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("X-Forwarded-For", "1.2.3.4, 203.0.113.7, 198.51.100.2");

        assertThat(new ClientIpResolver(2, false).resolve(request)).isEqualTo("203.0.113.7");
    }

    @Test
    void multipleHeaderLinesAreTreatedAsOneList() {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("X-Forwarded-For", "1.2.3.4");
        request.addHeader("X-Forwarded-For", "203.0.113.7");

        assertThat(new ClientIpResolver(1, false).resolve(request)).isEqualTo("203.0.113.7");
    }

    @Test
    void fewerEntriesThanTrustedHopsFallsBackToRemoteAddr() {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("X-Forwarded-For", "203.0.113.7");

        assertThat(new ClientIpResolver(2, false).resolve(request)).isEqualTo("10.0.0.9");
    }

    @ParameterizedTest
    @ValueSource(strings = {"not-an-ip", "", " ", "1.2.3.4, ", "999.1.1.1", "1.2.3", "<script>", "1.2.3.4:80"})
    void malformedHeaderFallsBackToRemoteAddr(String header) {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("X-Forwarded-For", header);

        assertThat(new ClientIpResolver(1, false).resolve(request)).isEqualTo("10.0.0.9");
    }

    @Test
    void ipv6EntriesAreAccepted() {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("X-Forwarded-For", "2001:db8::1");

        assertThat(new ClientIpResolver(1, false).resolve(request)).isEqualTo("2001:db8:0:0::/64");
    }

    @Test
    void differentSpellingsOfTheSameIpv6ProduceTheSameKey() {
        MockHttpServletRequest compressed = request("10.0.0.9");
        compressed.addHeader("X-Forwarded-For", "::1");
        MockHttpServletRequest expanded = request("10.0.0.9");
        expanded.addHeader("X-Forwarded-For", "0:0:0:0:0:0:0:1");
        MockHttpServletRequest upper = request("10.0.0.9");
        upper.addHeader("X-Forwarded-For", "2001:DB8::A");
        MockHttpServletRequest lower = request("10.0.0.9");
        lower.addHeader("X-Forwarded-For", "2001:db8:0:0:0:0:0:a");

        ClientIpResolver resolver = new ClientIpResolver(1, false);
        assertThat(resolver.resolve(compressed)).isEqualTo(resolver.resolve(expanded));
        assertThat(resolver.resolve(upper)).isEqualTo(resolver.resolve(lower));
    }

    @Test
    void remoteAddrIpv6IsAlsoCanonicalized() {
        ClientIpResolver resolver = new ClientIpResolver(0, false);

        assertThat(resolver.resolve(request("::1"))).isEqualTo(resolver.resolve(request("0:0:0:0:0:0:0:1")));
    }

    @Test
    void ipv4MappedIpv6IsReducedToIpv4() {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("X-Forwarded-For", "::ffff:203.0.113.7");

        assertThat(new ClientIpResolver(1, false).resolve(request)).isEqualTo("203.0.113.7");
    }

    @Test
    void impossibleIpv6LiteralsFallBackToRemoteAddr() {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("X-Forwarded-For", ":::::");

        assertThat(new ClientIpResolver(1, false).resolve(request)).isEqualTo("10.0.0.9");
    }

    @Test
    void manyIpv6AddressesInTheSameSlash64ProduceOneKey() {
        ClientIpResolver resolver = new ClientIpResolver(1, false);
        java.util.Set<String> keys = new java.util.HashSet<>();
        for (int i = 0; i < 10_000; i++) {
            MockHttpServletRequest request = request("10.0.0.9");
            request.addHeader("X-Forwarded-For", "2001:db8:aaaa:bbbb:" + Integer.toHexString(i) + "::" + (i % 7 + 1));
            keys.add(resolver.resolve(request));
        }

        assertThat(keys).containsExactly("2001:db8:aaaa:bbbb::/64");
    }

    @Test
    void differentSlash64PrefixesProduceDifferentKeys() {
        ClientIpResolver resolver = new ClientIpResolver(1, false);
        MockHttpServletRequest a = request("10.0.0.9");
        a.addHeader("X-Forwarded-For", "2001:db8:0:1::5");
        MockHttpServletRequest b = request("10.0.0.9");
        b.addHeader("X-Forwarded-For", "2001:db8:0:2::5");

        assertThat(resolver.resolve(a)).isNotEqualTo(resolver.resolve(b));
    }

    @ParameterizedTest
    @ValueSource(strings = {"1::2::3", ":::", "12345::1", "g::1", "1:2:3:4:5:6:7:8:9", "1:2:3:4:5:6:7::8",
            "1:2:3", ":1:2:3:4:5:6:7", "1::2:", "::1.2.3", "::1.2.3.256", "::ffff:1.2.3.4.5", "1::2%eth0"})
    void invalidIpv6LiteralsFallBackWithoutThrowingOrResolvingNames(String literal) {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("X-Forwarded-For", literal);

        // getByAddress/parseo propio: nunca se invoca resolución por nombre; el fallback es remoteAddr.
        assertThat(new ClientIpResolver(1, false).resolve(request)).isEqualTo("10.0.0.9");
    }

    @Test
    void embeddedIpv4InIpv6IsParsed() {
        MockHttpServletRequest mapped = request("10.0.0.9");
        mapped.addHeader("X-Forwarded-For", "::ffff:1.2.3.4");
        assertThat(new ClientIpResolver(1, false).resolve(mapped)).isEqualTo("1.2.3.4");

        MockHttpServletRequest loopback = request("10.0.0.9");
        loopback.addHeader("X-Forwarded-For", "::1");
        MockHttpServletRequest loopbackExpanded = request("10.0.0.9");
        loopbackExpanded.addHeader("X-Forwarded-For", "0:0:0:0:0:0:0:1");
        ClientIpResolver resolver = new ClientIpResolver(1, false);
        assertThat(resolver.resolve(loopback)).isEqualTo(resolver.resolve(loopbackExpanded))
                .isEqualTo("0:0:0:0::/64");
    }

    @Test
    void cfConnectingIpIsIgnoredUnlessExplicitlyEnabled() {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("CF-Connecting-IP", "203.0.113.8");

        assertThat(new ClientIpResolver(1, false).resolve(request)).isEqualTo("10.0.0.9");
    }

    @Test
    void cfConnectingIpIsUsedWhenEnabled() {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("CF-Connecting-IP", "203.0.113.8");
        request.addHeader("X-Forwarded-For", "1.2.3.4, 203.0.113.7");

        assertThat(new ClientIpResolver(1, true).resolve(request)).isEqualTo("203.0.113.8");
    }

    @Test
    void malformedCfConnectingIpFallsBackToForwardedFor() {
        MockHttpServletRequest request = request("10.0.0.9");
        request.addHeader("CF-Connecting-IP", "garbage");
        request.addHeader("X-Forwarded-For", "203.0.113.7");

        assertThat(new ClientIpResolver(1, true).resolve(request)).isEqualTo("203.0.113.7");
    }
}
