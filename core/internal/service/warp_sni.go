package service

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"strings"

	"github.com/arshia8058/ArshiaVPN/core/internal/config"
	"github.com/arshia8058/ArshiaVPN/core/internal/egress"
	"github.com/arshia8058/ArshiaVPN/core/internal/update"
)

// maxWarpSNI bounds the server names taken from the manifest.
const maxWarpSNI = 10

// fetchWarpSNI reads the WARP server names from an update manifest
// ("warp": {"sni": [...]}, in the order they are preferred), directly:
// WARP is started where the tunnels do not work yet. A name that is not
// a host name is left out.
//
// ArshiaVPN publishes no such manifest (its updates are signed GitHub
// releases, and the upstream project's manifest is not used), so there
// is no default source: the built-in names (evasion's sniNames) are
// used, after the name that worked on the operator. A local test
// release server (update.ServerEnv) may still serve one.
func fetchWarpSNI(ctx context.Context) ([]string, error) {
	server := strings.TrimRight(os.Getenv(update.ServerEnv), "/")
	if server == "" {
		return nil, nil
	}
	return fetchWarpSNIFrom(ctx, []string{server + "/updates.json"})
}

func fetchWarpSNIFrom(ctx context.Context, sources []string) ([]string, error) {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	type answer struct {
		names []string
		err   error
	}
	answers := make(chan answer, len(sources))
	for _, source := range sources {
		go func() {
			names, err := readWarpSNI(ctx, source)
			answers <- answer{names, err}
		}()
	}
	// A list wins; an empty one only when no source has a list: the
	// mirror's copy can be hours older than GitHub's.
	var errs []error
	empty := false
	for range sources {
		a := <-answers
		switch {
		case a.err != nil:
			errs = append(errs, a.err)
		case len(a.names) > 0:
			return a.names, nil
		default:
			empty = true
		}
	}
	if empty {
		return nil, nil
	}
	return nil, errors.Join(errs...)
}

func readWarpSNI(ctx context.Context, source string) ([]string, error) {
	client := &http.Client{Transport: &http.Transport{
		DialContext: egress.ClientDialer(0).DialContext,
		Proxy:       nil,
	}}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, source, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Accept", "application/json")
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("manifest: %s", resp.Status)
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, maxRelayManifest+1))
	if err != nil {
		return nil, err
	}
	if len(body) > maxRelayManifest {
		return nil, errors.New("manifest: too large")
	}
	return parseWarpSNI(body)
}

// parseWarpSNI reads the manifest's server names. A manifest without them
// is a valid answer: an empty list.
func parseWarpSNI(body []byte) ([]string, error) {
	var root struct {
		Warp struct {
			SNI []string `json:"sni"`
		} `json:"warp"`
	}
	if err := json.Unmarshal(body, &root); err != nil {
		return nil, fmt.Errorf("manifest: %w", err)
	}
	var names []string
	seen := map[string]bool{}
	for _, n := range root.Warp.SNI {
		n = strings.ToLower(strings.TrimSpace(n))
		if !config.HostName(n) || seen[n] {
			continue
		}
		seen[n] = true
		names = append(names, n)
		if len(names) == maxWarpSNI {
			break
		}
	}
	return names, nil
}
