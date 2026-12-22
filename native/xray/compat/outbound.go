// Package compat keeps existing Portal subscriptions usable with Xray 26.12.
package compat

import (
	"encoding/json"
	"fmt"
	"strings"
)

// OutboundSettings translates the removed single-server shape and VLESS/VMess
// mux options before Xray builds an outbound. Top-level fields survive unchanged;
// multiple endpoints/accounts are rejected, as they were by the previous core.
func OutboundSettings(protocol string, raw, legacyMux json.RawMessage) ([]byte, error) {
	protocol = strings.ToLower(protocol)
	var key string
	switch protocol {
	case "vless", "vmess":
		key = "vnext"
	case "trojan", "shadowsocks", "http", "socks":
		key = "servers"
	default:
		return raw, nil
	}
	var settings map[string]json.RawMessage
	if err := json.Unmarshal(raw, &settings); err != nil {
		return nil, err
	}
	if settings == nil {
		settings = make(map[string]json.RawMessage)
	}
	if nested, ok := settings[key]; ok {
		// The old core gave a flat address precedence over legacy arrays.
		if address := settings["address"]; len(address) == 0 || string(address) == "null" {
			var servers []map[string]json.RawMessage
			if err := json.Unmarshal(nested, &servers); err != nil || len(servers) != 1 || servers[0] == nil {
				return nil, fmt.Errorf("Portal %s: settings.%s must contain exactly one server", protocol, key)
			}
			server := servers[0]
			if key == "vnext" || protocol == "http" || protocol == "socks" {
				var users []map[string]json.RawMessage
				if usersRaw, ok := server["users"]; ok {
					if err := json.Unmarshal(usersRaw, &users); err != nil {
						return nil, fmt.Errorf("Portal %s: invalid users", protocol)
					}
				}
				if len(users) > 1 || (key == "vnext" && len(users) != 1) || (len(users) == 1 && users[0] == nil) {
					return nil, fmt.Errorf("Portal %s: expected a single outbound account", protocol)
				}
				copyFields(settings, server, "address", "port")
				if len(users) == 1 {
					copyFields(settings, users[0], "level", "email")
					switch protocol {
					case "vless":
						copyFields(settings, users[0], "id", "flow", "encryption", "reverse", "testpre", "testseed", "seed")
					case "vmess":
						copyFields(settings, users[0], "id", "security", "experiments")
					default:
						copyFields(settings, users[0], "user", "pass")
					}
				}
			} else {
				copyFields(settings, server, "address", "port", "level", "email", "password", "method")
			}
		}
		delete(settings, key)
	}
	if key == "vnext" {
		if _, modern := settings["multiplex"]; !modern && len(legacyMux) != 0 {
			var mux struct {
				Enabled         bool   `json:"enabled"`
				Concurrency     int16  `json:"concurrency"`
				XudpConcurrency int16  `json:"xudpConcurrency"`
				XudpProxyUDP443 string `json:"xudpProxyUDP443"`
			}
			if err := json.Unmarshal(legacyMux, &mux); err != nil {
				return nil, fmt.Errorf("Portal %s: invalid mux: %w", protocol, err)
			}
			if mux.Enabled {
				// Zero meant the default TCP pool; negatives disabled a pool.
				if mux.Concurrency == 0 {
					mux.Concurrency = 128
				}
				settings["multiplex"], _ = json.Marshal(map[string]any{
					"maxInnerConns":     max(mux.Concurrency, 0),
					"xudpMaxInnerConns": max(mux.XudpConcurrency, 0),
					"xudpProxyUDP443":   mux.XudpProxyUDP443,
				})
			}
		}
		// Intermediate upstream releases used these names inside multiplex.
		if rawMux := settings["multiplex"]; len(rawMux) != 0 && string(rawMux) != "null" {
			var mux map[string]json.RawMessage
			if err := json.Unmarshal(rawMux, &mux); err != nil {
				return nil, err
			}
			for old, next := range map[string]string{"concurrency": "maxInnerConns", "xudpConcurrency": "xudpMaxInnerConns"} {
				if value, ok := mux[old]; ok {
					if _, exists := mux[next]; !exists {
						mux[next] = value
					}
					delete(mux, old)
				}
			}
			settings["multiplex"], _ = json.Marshal(mux)
		}
	}
	return json.Marshal(settings)
}

func copyFields(dst, src map[string]json.RawMessage, keys ...string) {
	for _, key := range keys {
		if value, ok := src[key]; ok {
			dst[key] = value
		}
	}
}
