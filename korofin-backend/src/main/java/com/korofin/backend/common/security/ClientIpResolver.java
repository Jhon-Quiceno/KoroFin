package com.korofin.backend.common.security;

import jakarta.servlet.http.HttpServletRequest;

import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Enumeration;
import java.util.List;
import java.util.regex.Pattern;

/**
 * Resuelve la IP del cliente para el rate limiting, de forma resistente a falsificación.
 *
 * <p>Detrás de un proxy, {@code request.getRemoteAddr()} es la IP del proxy: todos los clientes
 * compartirían un mismo contador. Pero {@code X-Forwarded-For} lo puede escribir el propio cliente,
 * así que su <b>primer</b> valor nunca es confiable. Cada proxy de confianza <i>añade al final</i>
 * la IP del socket desde el que le llegó la conexión; por eso, con {@code n} saltos de confianza
 * ({@code trustedProxyHops}), la IP real es la {@code n}-ésima entrada contando desde la
 * <b>derecha</b>: lo que quede a su izquierda lo pudo inyectar el cliente y se ignora.
 *
 * <p>Con {@code trustedProxyHops = 0} (local/tests) las cabeceras se ignoran por completo. Si la
 * cabecera falta, tiene menos entradas que saltos o alguna entrada relevante no es una IP literal,
 * se cae a {@code remoteAddr} (fail-safe: nunca se usa un valor no validado como clave).
 *
 * <p>Esta clase no puede verificar que la conexión realmente venga de un proxy: configurar un
 * número de saltos mayor que 0 solo es seguro si el servicio no es alcanzable directamente desde
 * Internet (solo a través del proxy/túnel); si no, un cliente directo controla toda la cabecera.
 *
 * <p>Comportamiento de las plataformas (documentación pública; <b>supuestos no verificados contra
 * el despliegue real</b>, conviene comprobarlo con un request de prueba):
 * <ul>
 *   <li><b>Render:</b> su balanceador termina TLS y añade al final de {@code X-Forwarded-For} la
 *       IP del cliente que lo contactó, preservando lo que el cliente haya enviado. Se asume 1
 *       salto. Si Render antepusiera su propia capa de CDN, la entrada derecha podría ser una IP
 *       de borde y haría falta 2 saltos para ver al cliente.</li>
 *   <li><b>Cloudflare (incluido Cloudflare Tunnel):</b> añade la IP del cliente al final de
 *       {@code X-Forwarded-For} (1 salto; {@code cloudflared} conecta desde loopback, por lo que
 *       {@code remoteAddr} es 127.0.0.1) y además fija {@code CF-Connecting-IP} sobrescribiendo
 *       cualquier valor del cliente. Esa cabecera solo es confiable si el origen es alcanzable
 *       únicamente vía Cloudflare, por eso requiere activarse explícitamente
 *       ({@code app.rate-limit.trust-cf-connecting-ip}).</li>
 * </ul>
 */
final class ClientIpResolver {

    private static final String FORWARDED_FOR = "X-Forwarded-For";
    private static final String CF_CONNECTING_IP = "CF-Connecting-IP";

    private static final Pattern IPV4 = Pattern.compile(
            "(?:(?:25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)\\.){3}(?:25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)");
    private static final Pattern HEX_GROUP = Pattern.compile("[0-9A-Fa-f]{1,4}");

    private final int trustedProxyHops;
    private final boolean trustCfConnectingIp;

    ClientIpResolver(int trustedProxyHops, boolean trustCfConnectingIp) {
        this.trustedProxyHops = Math.max(0, trustedProxyHops);
        this.trustCfConnectingIp = trustCfConnectingIp;
    }

    String resolve(HttpServletRequest request) {
        String remoteAddr = canonicalOrSelf(request.getRemoteAddr());
        if (trustedProxyHops == 0) {
            return remoteAddr;
        }

        if (trustCfConnectingIp) {
            String cf = request.getHeader(CF_CONNECTING_IP);
            String canonicalCf = cf == null ? null : canonical(cf.trim());
            if (canonicalCf != null) {
                return canonicalCf;
            }
        }

        List<String> entries = forwardedForEntries(request);
        if (entries.size() < trustedProxyHops) {
            return remoteAddr;
        }
        String canonicalCandidate = canonical(entries.get(entries.size() - trustedProxyHops));
        return canonicalCandidate != null ? canonicalCandidate : remoteAddr;
    }

    /** Une todas las líneas del header (un proxy puede añadir una línea nueva en vez de coma). */
    private static List<String> forwardedForEntries(HttpServletRequest request) {
        Enumeration<String> headers = request.getHeaders(FORWARDED_FOR);
        List<String> entries = new ArrayList<>();
        if (headers == null) {
            return entries;
        }
        for (String line : Collections.list(headers)) {
            for (String part : line.split(",", -1)) {
                entries.add(part.trim());
            }
        }
        return entries;
    }

    private static String canonicalOrSelf(String value) {
        if (value == null) {
            return null;
        }
        String canonical = canonical(value);
        return canonical != null ? canonical : value;
    }

    /**
     * Devuelve la clave de cliente de una IP literal, o {@code null} si no lo es. IPv4 queda igual;
     * IPv6 se agrupa por prefijo /64 (un bloque /64 completo es un único cliente: un atacante con
     * un /64 dispone de 2^64 direcciones y, por IP completa, agotaría el mapa del rate limiter);
     * una IPv4-mapeada ({@code ::ffff:a.b.c.d}) se reduce a IPv4. El literal se parsea a mano y la
     * dirección se construye con {@link InetAddress#getByAddress(byte[])}, que nunca resuelve
     * nombres (a diferencia de {@code getByName}, que con cadenas raras puede ir al DNS).
     */
    private static String canonical(String value) {
        if (value.isEmpty()) {
            return null;
        }
        if (IPV4.matcher(value).matches()) {
            return value;
        }
        byte[] bytes = parseIpv6(value);
        if (bytes == null) {
            return null;
        }
        try {
            InetAddress address = InetAddress.getByAddress(bytes);
            if (address instanceof Inet4Address) {
                return address.getHostAddress();
            }
        } catch (UnknownHostException ex) {
            return null;
        }
        return String.format("%x:%x:%x:%x::/64",
                ((bytes[0] & 0xff) << 8) | (bytes[1] & 0xff),
                ((bytes[2] & 0xff) << 8) | (bytes[3] & 0xff),
                ((bytes[4] & 0xff) << 8) | (bytes[5] & 0xff),
                ((bytes[6] & 0xff) << 8) | (bytes[7] & 0xff));
    }

    /** Parsea un IPv6 literal (a lo sumo un {@code ::}, ≤ 8 grupos de 1-4 hex, IPv4 final opcional). */
    private static byte[] parseIpv6(String input) {
        String text = input;
        int lastColon = text.lastIndexOf(':');
        if (lastColon < 0) {
            return null;
        }
        if (text.indexOf('.') >= 0) {
            String tail = text.substring(lastColon + 1);
            if (!IPV4.matcher(tail).matches()) {
                return null;
            }
            String[] octets = tail.split("[.]");
            int hi = (Integer.parseInt(octets[0]) << 8) | Integer.parseInt(octets[1]);
            int lo = (Integer.parseInt(octets[2]) << 8) | Integer.parseInt(octets[3]);
            text = text.substring(0, lastColon + 1) + Integer.toHexString(hi) + ":" + Integer.toHexString(lo);
        }

        int gap = text.indexOf("::");
        if (gap != text.lastIndexOf("::")) {
            return null;
        }
        List<String> groups = new ArrayList<>();
        int missing = 0;
        if (gap >= 0) {
            List<String> left = splitGroups(text.substring(0, gap));
            List<String> right = splitGroups(text.substring(gap + 2));
            if (left == null || right == null || left.size() + right.size() > 7) {
                return null;
            }
            groups.addAll(left);
            missing = 8 - left.size() - right.size();
            for (int i = 0; i < missing; i++) {
                groups.add("0");
            }
            groups.addAll(right);
        } else {
            List<String> all = splitGroups(text);
            if (all == null || all.size() != 8) {
                return null;
            }
            groups.addAll(all);
        }

        byte[] bytes = new byte[16];
        for (int i = 0; i < 8; i++) {
            int group = Integer.parseInt(groups.get(i), 16);
            bytes[i * 2] = (byte) (group >> 8);
            bytes[i * 2 + 1] = (byte) group;
        }
        return bytes;
    }

    /** Divide por ':' validando que cada grupo sea 1-4 dígitos hex; vacío => lista vacía. */
    private static List<String> splitGroups(String part) {
        List<String> groups = new ArrayList<>();
        if (part.isEmpty()) {
            return groups;
        }
        for (String group : part.split(":", -1)) {
            if (!HEX_GROUP.matcher(group).matches()) {
                return null;
            }
            groups.add(group);
        }
        return groups;
    }
}
