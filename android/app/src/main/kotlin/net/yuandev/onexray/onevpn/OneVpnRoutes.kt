package net.yuandev.onexray.onevpn

import android.net.VpnService

/**
 * The routes the tunnel claims.
 *
 * [IPV4] covers every IPv4 address except the three private ranges of
 * RFC 1918 and multicast (224.0.0.0/4).
 * Traffic to those four ranges stays on the underlying network. Every other
 * IPv4 address, link-local and the shared address space included, enters
 * the tunnel. The prefixes never overlap.
 *
 * The tunnel's interface subnet, 198.18.0.0/15, must stay inside the list.
 * It holds the tunnel's DNS server. Without a route to that server, Android
 * sends every app's lookups to the underlying network's resolver.
 *
 * [IPV6] covers every IPv6 address except unique-local (fc00::/7),
 * link-local (fe80::/10) and multicast (ff00::/8). Traffic to those three
 * ranges stays on the underlying network. One unique-local prefix,
 * fc00::/31, is routed back in. It holds the tunnel's IPv6 interface
 * subnet, the IPv6 DNS server inside it and the app's FakeDNS IPv6 pool.
 * The prefixes never overlap.
 */
object OneVpnRoutes {
    /** The routed IPv4 prefixes, as `address/length`. */
    val IPV4: List<String> = listOf(
        "0.0.0.0/5",
        "8.0.0.0/7",
        "11.0.0.0/8",
        "12.0.0.0/6",
        "16.0.0.0/4",
        "32.0.0.0/3",
        "64.0.0.0/2",
        "128.0.0.0/3",
        "160.0.0.0/5",
        "168.0.0.0/6",
        "172.0.0.0/12",
        "172.32.0.0/11",
        "172.64.0.0/10",
        "172.128.0.0/9",
        "173.0.0.0/8",
        "174.0.0.0/7",
        "176.0.0.0/4",
        "192.0.0.0/9",
        "192.128.0.0/11",
        "192.160.0.0/13",
        "192.169.0.0/16",
        "192.170.0.0/15",
        "192.172.0.0/14",
        "192.176.0.0/12",
        "192.192.0.0/10",
        "193.0.0.0/8",
        "194.0.0.0/7",
        "196.0.0.0/6",
        "200.0.0.0/5",
        "208.0.0.0/4",
        "240.0.0.0/4",
    )

    /** Adds every prefix in [IPV4] to [builder] as a route. */
    fun addIpv4Routes(builder: VpnService.Builder) {
        for (route in IPV4) {
            val (address, length) = route.split('/')
            builder.addRoute(address, length.toInt())
        }
    }

    /** The routed IPv6 prefixes, as `address/length`. */
    val IPV6: List<String> = listOf(
        "::/1",
        "8000::/2",
        "c000::/3",
        "e000::/4",
        "f000::/5",
        "f800::/6",
        "fe00::/9",
        "fec0::/10",
        "fc00::/31",
    )

    /**
     * Adds every prefix in [IPV6] to [builder] as a route. Call it only for
     * a tunnel with an IPv6 address. Any IPv6 route lets IPv6 into the
     * tunnel.
     */
    fun addIpv6Routes(builder: VpnService.Builder) {
        for (route in IPV6) {
            val (address, length) = route.split('/')
            builder.addRoute(address, length.toInt())
        }
    }
}
