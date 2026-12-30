package core

import (
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"runtime"
	"strings"
	"time"

	"github.com/metacubex/mihomo/component/dialer"
)

// fetchSubscriptionParams is one request on behalf of the app.
type fetchSubscriptionParams struct {
	URL       string            `json:"url"`
	UserAgent string            `json:"userAgent"`
	Headers   map[string]string `json:"headers"`
}

// fetchSubscriptionReply is the whole answer: the body and the headers it came with.
//
// The headers are not decoration: the panel puts the plan's title, its traffic counters and
// the update interval there, and the app shows all three.
type fetchSubscriptionReply struct {
	Status  int                 `json:"status"`
	Headers map[string][]string `json:"headers"`
	Body    string              `json:"body"`
}

// handleFetchSubscription fetches a subscription body with the core's own HTTP client.
//
// A panel may answer the same client name differently depending on who is asking: the
// engine's client is the one it was written for, and another TLS stack can be served a
// generic Clash fallback instead of the document with the panel's own notes. Doing the fetch
// here means the app parses the body the engine would have received.
func handleFetchSubscription(params fetchSubscriptionParams) (fetchSubscriptionReply, error) {
	request, err := http.NewRequest(http.MethodGet, params.URL, nil)
	if err != nil {
		return fetchSubscriptionReply{}, errors.New("invalid subscription request")
	}
	if params.UserAgent != "" {
		request.Header.Set("User-Agent", params.UserAgent)
	}
	for _, key := range []string{"x-hwid", "x-device-os", "x-ver-os", "x-device-model"} {
		if value := params.Headers[key]; value != "" {
			request.Header.Set(key, value)
		}
	}
	client := &http.Client{Timeout: 45 * time.Second}
	// An ordinary net/http socket would enter our own Windows TUN. Use
	// the engine's existing rule-aware download path without changing TLS
	// verification or retaining connections across a tunnel restart.
	engineDial := runtime.GOOS == "windows" && dialer.DefaultInterfaceFinder.Load() != nil
	if engineDial {
		transport := http.DefaultTransport.(*http.Transport).Clone()
		transport.DialContext = dialDownload
		client.Transport = transport
		defer transport.CloseIdleConnections()
	}
	response, err := client.Do(request)
	if err != nil {
		// A url.Error includes the credential-bearing path. No final HTTP
		// response is available, so describe the original request only.
		reason := providerRequestFailureReason(err)
		if reason == "" {
			reason = "unknown"
			// net/http strips the status code from a failed proxy CONNECT.
			// Preserve just this known phrase, never arbitrary proxy text.
			if cause := errors.Unwrap(err); cause != nil && cause.Error() == http.StatusText(http.StatusBadGateway) {
				reason = http.StatusText(http.StatusBadGateway)
			}
		}
		return fetchSubscriptionReply{}, &MethodError{
			Code:    "core_error",
			Message: "subscription transport: " + reason,
			Details: subscriptionRequestDetails(request, engineDial),
		}
	}
	defer response.Body.Close()
	// An incomplete gateway error page must not mask its status as EOF
	// or a timeout. The app also needs the exact 429 to suppress retries.
	if response.StatusCode == http.StatusBadGateway {
		details := subscriptionRequestDetails(response.Request, engineDial)
		details["statusCode"] = response.StatusCode
		details["redirected"] = response.Request.Response != nil
		details["via"] = response.Header.Get("Via") != ""
		return fetchSubscriptionReply{}, &MethodError{Code: "core_error", Message: "http 502", Details: details}
	}
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		return fetchSubscriptionReply{}, fmt.Errorf("http %d", response.StatusCode)
	}
	body, err := io.ReadAll(io.LimitReader(response.Body, 32<<20))
	if err != nil {
		return fetchSubscriptionReply{}, err
	}
	return fetchSubscriptionReply{
		Status:  response.StatusCode,
		Headers: response.Header,
		Body:    base64.StdEncoding.EncodeToString(body),
	}, nil
}

// The app logs MethodError details verbatim. Use only fixed categories and
// flags, never credentials, raw headers, proxy addresses or error pages.
func subscriptionRequestDetails(req *http.Request, engineDial bool) map[string]any {
	// Both the default transport and the Windows clone use this proxy policy.
	envProxy := "none"
	if proxy, _ := http.ProxyFromEnvironment(req); proxy != nil {
		envProxy = "other"
		host := proxy.Hostname()
		if strings.EqualFold(host, "localhost") || net.ParseIP(host).IsLoopback() {
			envProxy = "loopback"
		}
	}
	family, _, _ := strings.Cut(req.UserAgent(), "/")
	switch family {
	case "mihomo", "Happ", "Incy", "Karing", "v2rayTun", "v2rayNG", "v2rayN", "Streisand", "sing-box":
	default:
		family = "other"
	}
	return map[string]any{
		"agentFamily": family,
		"hasHwid":     req.Header.Get("X-Hwid") != "",
		"engineDial":  engineDial,
		"envProxy":    envProxy,
		"https":       req.URL.Scheme == "https",
	}
}
