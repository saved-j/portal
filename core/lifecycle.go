package core

import (
	"errors"
	"runtime"
	"runtime/debug"
	"sync"
	"sync/atomic"
	"time"

	"github.com/metacubex/mihomo/adapter/inbound"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub/executor"
	"github.com/metacubex/mihomo/listener"
	LC "github.com/metacubex/mihomo/listener/config"
	"github.com/metacubex/mihomo/listener/tproxy"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

const isAndroid = runtime.GOOS == "android"

var (
	isInit     atomic.Bool
	isRunning  atomic.Bool
	sdkVersion atomic.Int32
)

func handleInitClash(params *InitParams) bool {
	configMu.Lock()
	defer configMu.Unlock()
	if err := initializeForwarding(); err != nil {
		logError("recover forwarding routes: %v", err)
		return false
	}
	sdkVersion.Store(int32(params.Version))
	constant.SetHomeDir(params.HomeDir)
	installPendingGeoFiles()
	initOwnership(params.HomeDir)
	clearSpilledResponses()
	isInit.Store(true)
	return true
}

func handleGetIsInit() bool {
	return isInit.Load()
}

// The mihomo release this core was linked with, set by the build's ldflags.
func handleGetCoreVersion() string {
	return constant.Version
}

func handleStartListener() bool {
	configMu.Lock()
	defer configMu.Unlock()
	isRunning.Store(true)
	// A portal that was stopped paused its providers' automatic checks; the
	// same providers are reused here, so the schedule resumes with the tunnel.
	setHealthChecksPaused(false)
	touchAllProviders()
	updateListeners(currentConfig)
	resolver.ResetConnection()
	// A probe already out left before the TUN routes and over the DNS
	// connections just dropped, so its answer must not stand for this route.
	bumpRouteEpoch()
	// The stop that ended the previous run ended the delay watch with the
	// checks; the checks just resumed, and the watch must resume with them,
	// or every fresh native history record the resumed checks produce stays
	// in the core and the rows on screen freeze. A headless start (a tile
	// with no Flutter listener) still starts no watcher: startDelayWatch
	// returns early when the host wants no events, so the background energy
	// contract is unchanged.
	startDelayWatch()
	return true
}

func handleStopListener() bool {
	configMu.Lock()
	defer configMu.Unlock()
	isRunning.Store(false)
	stopListeners()
	// A closed listener only turns new connections away; those it already
	// accepted would keep going through the proxy.
	handleCloseConnections()
	closeOpenInbound()
	resolver.ResetConnection()
	// A stopped portal has nothing new to read: the watcher would tick for a
	// core that is not carrying traffic. The same goes for the automatic node
	// checks: mihomo keeps a provider's HealthCheck goroutine alive for as long
	// as the applied config holds the providers, so a Stop would otherwise keep
	// every node probed on the configured interval.
	stopDelayWatch()
	setHealthChecksPaused(true)
	return true
}

func updateListeners(cfg *config.Config) {
	if cfg == nil || !isRunning.Load() {
		return
	}
	general := cfg.General
	patchNamedListeners(cfg.Listeners)

	listener.SetAllowLan(general.AllowLan)
	inbound.SetSkipAuthPrefixes(general.SkipAuthPrefixes)
	inbound.SetAllowedIPs(general.LanAllowedIPs)
	inbound.SetDisAllowedIPs(general.LanDisAllowedIPs)

	listener.SetBindAddress(general.BindAddress)
	listener.ReCreateHTTP(general.Port, trafficTunnel)
	listener.ReCreateSocks(general.SocksPort, trafficTunnel)
	listener.ReCreateRedir(general.RedirPort, trafficTunnel)
	listener.ReCreateTProxy(general.TProxyPort, trafficTunnel)
	listener.ReCreateMixed(general.MixedPort, trafficTunnel)
	listener.ReCreateShadowSocks(general.ShadowSocksConfig, trafficTunnel)
	listener.ReCreateVmess(general.VmessConfig, trafficTunnel)
	listener.ReCreateTuic(general.TuicServer, trafficTunnel)
	patchForwardTunnels(cfg.Tunnels)
	if !isAndroid {
		if err := openProtectedTun(cfg); err != nil {
			logError("TUN forwarding setup: %v", err)
			sendMessage(TunFailedMessage, nil)
		} else if general.Tun.Enable && !tunListening() {
			sendMessage(TunFailedMessage, nil)
		}
	}
	openedShadowSocks, openedVmess = general.ShadowSocksConfig, general.VmessConfig
	updateIPTables(cfg)
}

func openProtectedTun(cfg *config.Config) (err error) {
	conf := cfg.General.Tun
	if requirePreparedTun && (!conf.Enable || !conf.AutoRoute) {
		openTun(LC.Tun{}, trafficTunnel)
		return errors.Join(errors.New("Windows requires an auto-route TUN"), releaseForwarding())
	}
	if !conf.Enable {
		openTun(conf, trafficTunnel)
		return releaseForwarding()
	}
	// Always tear down the capturing routes before taking out the bypasses.
	complete := false
	defer func() {
		if !complete {
			openTun(LC.Tun{}, trafficTunnel)
			err = errors.Join(err, releaseForwarding())
		}
	}()
	if err = beforeTun(cfg); err != nil {
		return err
	}
	openTun(conf, trafficTunnel)
	if err = afterTun(); err != nil {
		return err
	}
	complete = true
	return nil
}

// mihomo only logs a TUN it could not open, and goes on without one.
var (
	openTun      = listener.ReCreateTun
	tunListening = func() bool { return listener.GetTunConf().Enable }
)

// A tunFailed event may describe a config a later push replaced, so the host
// confirms it once its own pushes have landed.
func handleGetTunFailed() bool {
	configMu.Lock()
	defer configMu.Unlock()
	if requirePreparedTun {
		return !isRunning.Load() || currentConfig == nil || !currentConfig.General.Tun.Enable || !tunListening()
	}
	return !isAndroid && isRunning.Load() && currentConfig != nil &&
		currentConfig.General.Tun.Enable && !tunListening()
}

// mihomo closes a listener re-created with nothing to listen on.
func stopListeners() {
	tproxy.CleanupTProxyIPTables()
	openedShadowSocks, openedVmess = "", ""
	patchNamedListeners(nil)
	patchForwardTunnels(nil)
	listener.PatchInboundListeners(nil, trafficTunnel, true)
	closeMihomoTunnels()
	listener.ReCreateHTTP(0, trafficTunnel)
	listener.ReCreateSocks(0, trafficTunnel)
	listener.ReCreateRedir(0, trafficTunnel)
	listener.ReCreateTProxy(0, trafficTunnel)
	listener.ReCreateMixed(0, trafficTunnel)
	listener.ReCreateShadowSocks("", trafficTunnel)
	listener.ReCreateVmess("", trafficTunnel)
	listener.ReCreateTuic(LC.TuicServer{}, trafficTunnel)
	if !isAndroid {
		listener.ReCreateTun(LC.Tun{}, trafficTunnel)
		if err := releaseForwarding(); err != nil {
			logError("restore forwarding routes: %v", err)
		}
		requirePreparedTun = false
		approvedForwarding = forwardingLink{}
		pendingForwarding = forwardingGate{}
	}
}

func handleShutdown() bool {
	handleStopLog()
	stopRouteWatch()

	configMu.Lock()
	isRunning.Store(false)
	stopListeners()
	stopGeoUpdater()
	stopDelayWatch()
	executor.Shutdown()
	currentConfig = nil
	isInit.Store(false)
	configMu.Unlock()

	handleForceGC()
	return true
}

func handleForceGC() {
	invalidateAllProxies()
	debug.FreeOSMemory()
}

// mihomo loads providers without waiting for them, so its own GC misses their decode buffers.
var (
	loadReleaseDelay  = 2 * time.Second
	releaseLoadMemory = debug.FreeOSMemory

	loadReleaseMu    sync.Mutex
	loadReleaseTimer *time.Timer
)

func scheduleLoadMemoryRelease() {
	loadReleaseMu.Lock()
	defer loadReleaseMu.Unlock()
	if loadReleaseTimer == nil {
		loadReleaseTimer = time.AfterFunc(loadReleaseDelay, func() { releaseLoadMemory() })
		return
	}
	loadReleaseTimer.Reset(loadReleaseDelay)
}

// HeapIdle still counts spans the runtime has already handed back to the OS,
// so the retained-but-unused figure subtracts HeapReleased.
func handleGetMemoryStats() MemoryStats {
	var stats runtime.MemStats
	runtime.ReadMemStats(&stats)
	return MemoryStats{
		Rss:          statistic.DefaultManager.Memory(),
		HeapInuse:    stats.HeapInuse,
		HeapIdle:     stats.HeapIdle - stats.HeapReleased,
		StackInuse:   stats.StackInuse,
		RuntimeOther: stats.MSpanInuse + stats.MCacheInuse + stats.BuckHashSys + stats.GCSys + stats.OtherSys,
	}
}
