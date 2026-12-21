package outboundgroup

import "sync"

// URLTestSelectionObserver sees a URLTest group's selected leaf only after its
// cache lookup has finished. It runs on the calling goroutine and must only
// enqueue or coalesce; resolving groups again here would re-enter their locks.
type URLTestSelectionObserver func(group, leaf string)

var (
	urlTestSelectionObserverMu sync.RWMutex
	urlTestSelectionObserver   URLTestSelectionObserver
)

func SetURLTestSelectionObserver(observer URLTestSelectionObserver) {
	urlTestSelectionObserverMu.Lock()
	urlTestSelectionObserver = observer
	urlTestSelectionObserverMu.Unlock()
}

func notifyURLTestSelection(group, leaf string) {
	urlTestSelectionObserverMu.RLock()
	observer := urlTestSelectionObserver
	urlTestSelectionObserverMu.RUnlock()
	if observer != nil {
		observer(group, leaf)
	}
}
