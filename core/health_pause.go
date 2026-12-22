package core

import "github.com/metacubex/mihomo/tunnel"

// setHealthChecksPaused pauses or resumes the automatic health-check cycle of
// every provider the applied config holds. A stopped portal keeps its providers
// and their histories (the next Start reuses them), but nothing is probed on an
// interval while the tunnel is down. Re-applies a fresh config each Start.
func setHealthChecksPaused(paused bool) {
	for _, provider := range tunnel.Providers() {
		provider.SetHealthChecksPaused(paused)
	}
}

// touchAllProviders lets the first lazy check run: on Start the providers are
// reused from the previous apply, and a lazy scheduler needs the touch.
func touchAllProviders() {
	for _, provider := range tunnel.Providers() {
		provider.Touch()
	}
}
