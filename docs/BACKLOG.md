# Portal backlog

## Current delivery order

1. Finish macOS, HWID and truthful subscription-format indicators (shared UI/identity code on every platform).
2. Build and verify Windows, then Linux from the same fixes.
3. Implement the selectable Beautiful/Honest latency methods below.
4. Only after those releases, revisit cross-core routing and single-format fallback. Do not bundle that architecture into the current client repair.

## Future release: selectable latency measurement

Status: requested; not part of the active desktop repair build.

### User requirements

- Add a measurement-method selector to the menu opened by holding the lightning/Test control.
- Default to the "Beautiful" method: a direct TCP connection to the actual server endpoint.
- Friendly labels: "Честный / красивый". Double-tapping the selector switches to technical labels without changing the selected method.
- Requested technical wording: "TCP / TLS внутри туннеля". Keep the mapping stable: Beautiful = TCP; Honest = tunneled measurement. Do not accidentally reverse the options when relabeling.
- Offer the same selection in simple Xray mode and Portal Network/mihomo mode.
- Apply the method consistently to list tests, individual-row tests, sorting, result history and freshness checks.
- Store measurement results separately by engine, server and method; never display a cached HTTPS result as TCP.
- Persist the setting. Do not change the current build's default until this feature is implemented and tested.

### Current implementation, inspected in source

- Xray: native measurement performs an HTTP HEAD request through the selected outbound, timed until response headers; with an HTTPS test URL this includes tunnel setup and target TLS, not just a TLS handshake. Source: `pipeline/archive/1.03/lib/measure.go:182-225` and desktop `xray measure` integration.
- mihomo: Portal calls `proxy.URLTest(ctx, url, anyDelayTestStatus)` in `core/delay.go:95-110`, not a raw TCP connection.
- The technically accurate name for preserving the current method is "HTTPS through the tunnel"; the shorter requested TLS label needs a tooltip explaining what is timed. A TLS-handshake-only test would be a distinct method, not merely a rename.

### Edge cases to resolve before implementation

- TCP must target the real server address/port, not a local SOCKS listener, fake-IP, or the test website.
- A successful TCP handshake proves endpoint reachability, not working tunnel authentication, TLS, or internet access. Do not use it alone as proof of tunnel health.
- UDP-only transports such as Hysteria2 cannot be declared offline because a TCP probe fails. Show an unsupported-method state or agree on an explicit fallback.
- A balancer/group has no single TCP endpoint. Agree whether to show its selected member or a separate aggregate; do not silently use the first configured node.
- Automatic failover/health checking must not silently switch to TCP merely because the display method changed.

### Acceptance checks

- Both UI modes and all supported platforms expose the same selector and persist the default/choice.
- Double tap changes labels only; option identity and result provenance stay unchanged.
- Controlled endpoint tests distinguish TCP-open / tunnel-broken from working tunneled HTTPS.
- Timeouts, cancellation and method changes cannot leave stale spinners or mix histories.

## Desktop app access control: capability boundary

Investigate and implement running-application selection, not Android installed-package enumeration.
The current upstream FlClashX AccessView delegates to the Android App plugin and returns an empty list on desktop.
INCY documents executable-name/path matching through Xray's `process` routing field and requires TUN; System Proxy/Proxy Only do not apply these rules.
Reference: https://docs.incy.cc/en/app-management/#per-app-on-desktop-windows-macos-linux
Do not present a populated picker as working routing, silently enable TUN, request elevation, or interrupt the M4 Studio connection. Desktop testing belongs on M1 Pro; Motorola and Vivo are authorized for mobile tests.
