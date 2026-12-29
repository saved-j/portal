package resolver

import "sync"

// Read one published value without holding a lock during I/O or callbacks.
// Returned tables and resolvers remain owned by their original generation.
var publication sync.RWMutex

func Publish(update func()) {
	publication.Lock()
	defer publication.Unlock()
	update()
}
func ReadDefaultResolver() Resolver {
	publication.RLock()
	defer publication.RUnlock()
	return DefaultResolver
}
func ReadProxyServerHostResolver() Resolver {
	publication.RLock()
	defer publication.RUnlock()
	return ProxyServerHostResolver
}
func ReadDirectHostResolver() Resolver {
	publication.RLock()
	defer publication.RUnlock()
	return DirectHostResolver
}
func ReadDefaultHosts() Hosts { publication.RLock(); defer publication.RUnlock(); return DefaultHosts }
func ReadDefaultHostMapper() Enhancer {
	publication.RLock()
	defer publication.RUnlock()
	return DefaultHostMapper
}
func ReadDefaultService() Service {
	publication.RLock()
	defer publication.RUnlock()
	return DefaultService
}
func ReadDisableIPv6() bool { publication.RLock(); defer publication.RUnlock(); return DisableIPv6 }
func ReadUseSystemHosts() bool {
	publication.RLock()
	defer publication.RUnlock()
	return UseSystemHosts
}
