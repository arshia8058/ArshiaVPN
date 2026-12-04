package proxy

import (
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	xproxy "golang.org/x/net/proxy"
)

// AuthFunc's login comes and goes while the server runs: SOCKS5 and HTTP
// clients need it only while it is set.
func TestAuthFuncLoginComesAndGoes(t *testing.T) {
	site := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = io.WriteString(w, "ok")
	}))
	defer site.Close()
	var locked atomic.Bool
	server := &SOCKSServer{
		upstream: backendOpener(site.Listener.Addr().String()),
		AuthFunc: func() *socksCredentials {
			if !locked.Load() {
				return nil
			}
			return SOCKSCredentials("s-1", "pw")
		},
	}
	proxyAddr := startMixedProxy(t, server)

	httpGet := func(user *url.Userinfo) int {
		client := &http.Client{Timeout: 5 * time.Second, Transport: &http.Transport{
			Proxy: http.ProxyURL(&url.URL{Scheme: "http", User: user, Host: proxyAddr}),
		}}
		resp, err := client.Get("http://site.example/")
		if err != nil {
			t.Fatal(err)
		}
		resp.Body.Close()
		return resp.StatusCode
	}
	socksDial := func(auth *xproxy.Auth) error {
		dialer, err := xproxy.SOCKS5("tcp", proxyAddr, auth, &net.Dialer{Timeout: 5 * time.Second})
		if err != nil {
			return err
		}
		conn, err := dialer.Dial("tcp", "site.example:80")
		if err == nil {
			conn.Close()
		}
		return err
	}

	if code := httpGet(nil); code != http.StatusOK {
		t.Fatalf("unlocked HTTP: %d", code)
	}
	if err := socksDial(nil); err != nil {
		t.Fatalf("unlocked SOCKS5: %v", err)
	}

	locked.Store(true)
	if code := httpGet(nil); code != http.StatusProxyAuthRequired {
		t.Fatalf("locked HTTP without a login: %d", code)
	}
	if code := httpGet(url.UserPassword("s-1", "wrong")); code != http.StatusProxyAuthRequired {
		t.Fatalf("locked HTTP with a wrong login: %d", code)
	}
	if code := httpGet(url.UserPassword("s-1", "pw")); code != http.StatusOK {
		t.Fatalf("locked HTTP with the login: %d", code)
	}
	if err := socksDial(nil); err == nil || !strings.Contains(err.Error(), "authentication") && !strings.Contains(err.Error(), "no acceptable") {
		t.Fatalf("locked SOCKS5 without a login: %v", err)
	}
	if err := socksDial(&xproxy.Auth{User: "s-1", Password: "pw"}); err != nil {
		t.Fatalf("locked SOCKS5 with the login: %v", err)
	}

	// The user's own login wins over AuthFunc.
	proxyAddr = startMixedProxy(t, &SOCKSServer{
		upstream: server.upstream,
		Auth:     SOCKSCredentials("me", "mine"),
		AuthFunc: server.AuthFunc,
	})
	if code := httpGet(url.UserPassword("s-1", "pw")); code != http.StatusProxyAuthRequired {
		t.Fatalf("the session login passed over the user's: %d", code)
	}
	if code := httpGet(url.UserPassword("me", "mine")); code != http.StatusOK {
		t.Fatalf("the user's login: %d", code)
	}
}
