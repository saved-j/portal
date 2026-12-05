# Canonical project description

This is the English reference for Portal Duo's public description, approved from
the owner's 4PDA topic text. README, repository About, translated descriptions
and platform listings must preserve this meaning. Formatting and length may vary;
features, mode names and limitations must not silently change between platforms.

Source: [Portal Duo on 4PDA](https://4pda.to/forum/index.php?showtopic=1130403).
The reference text was supplied directly by the owner. Release numbers, download
sizes and platform availability belong in separately maintained release sections,
not in the permanent product description.

## Short description

Portal Duo is an open-source, cross-platform VPN client based on FlClashX, powered by Prizrak (Mihomo) and Xray. It combines rule-based routing for individual services with a connection through one selected server.

## Main description

Portal Duo combines two operating modes in one application: rule-based routing for individual services and a connection through one selected server. Each mode has its own settings, server lists and latency measurements. You can switch between modes without restarting the application.

### Portal Network — Prizrak (Mihomo)

Traffic follows the rules in your subscription: different websites and services can use different servers or a direct connection. You can change routes without restarting the application.

### Simple Portal — Xray

A conventional connection through a selected server. The routing settings in the configuration determine which traffic bypasses the tunnel.

Both modes share the same subscription list. Portal Duo supports Clash/Mihomo YAML configurations, server-link lists, including Base64-encoded lists, and Xray JSON. The available modes depend on the format and contents of the configuration: if a subscription is compatible with only one core, the other mode is unavailable for it. The project's own subscription is designed for both modes.

Portal Duo is based on FlClashX, with an interface written in Flutter. Its source code is available under the GPL-3.0 license.

## Features

- Switch modes and servers without restarting the application.
- Rule-based routing and split tunneling.
- Latency measurements performed by the core used for the selected mode.
- Measure an individual server with a long press; Android retains the three most recent results.
- Android application allowlists and blocklists.
- Background subscription updates and use of a previously downloaded configuration when its source is unavailable.
- Android Quick Settings tile control and a notification showing traffic, connection time and server information.
- Dark theme, multilingual interface and a first-launch tutorial.

## Configuration formats

- Clash/Mihomo YAML.
- Server-link lists, including Base64-encoded lists.
- Xray JSON, including formats used by Happ, Incy and v2rayN.

Compatibility depends on the actual configuration, not just its filename or the application that exported it. A subscription does not automatically provide both modes. You need a compatible subscription or configuration to connect.

## Privacy statement

The project maintainer states that the client has no advertising, registration or telemetry. This statement is not an independent security audit or a guarantee of anonymity.

## Naming and visual identity

- Product name: **Portal Duo**.
- Russian mode names: **«Сеть порталов»** and **«Простой портал»**.
- English mode names: **Portal Network** and **Simple Portal**.
- Engines: **Prizrak (Mihomo)** and **Xray**; technical documentation may use
  **Prizrak-Core** and **Xray-core** when referring to the upstream projects.
- The approved logo is [portal-logo.png](assets/portal-logo.png), copied without
  alteration from the owner's `@LOGO2.png`. The local `@LOGO Main.png` is identical.

## Maintenance rule

Update this reference first when the owner approves a change to the project's
positioning or capability claims. Keep the README's shared sections in sync.
Translations should retain the same scope and qualifications. Announcements,
release notes and archived builds are not alternate project descriptions.
