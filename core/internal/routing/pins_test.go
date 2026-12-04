package routing

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// Every default list URL names a commit or a release, never a branch or
// "latest", and has a pin.
func TestDefaultListsArePinned(t *testing.T) {
	urls := []string{IranFileURL}
	for _, s := range Sources {
		urls = append(urls, s.GeoSiteURL, s.GeoIPURL)
	}
	for _, u := range urls {
		if strings.Contains(u, "/latest/") || strings.Contains(u, "/release/") || strings.Contains(u, "/main/") || strings.Contains(u, "@main") {
			t.Errorf("unpinned URL %s", u)
		}
		if len(listPins[u]) != 64 {
			t.Errorf("no SHA-256 for %s", u)
		}
	}
	for _, u := range AppListURLs {
		if !strings.Contains(u, AppListCommit) {
			t.Errorf("app list URL %s is not at the pinned commit", u)
		}
	}
	for region := range appListRegions {
		if len(appListPins[region]) != 64 {
			t.Errorf("no SHA-256 for the %s app list", region)
		}
	}
	// The unpinned defaults of earlier versions map to pinned ones.
	for old, now := range legacyURLs {
		if PinnedURL(old) != now || listPins[now] == "" {
			t.Errorf("%s -> %s", old, PinnedURL(old))
		}
	}
	if PinnedURL("https://example.com/mine.dat") != "https://example.com/mine.dat" {
		t.Error("a typed URL was changed")
	}
}

// A pinned list whose content differs from its pin is refused and the old
// file kept; the same file with the right hash is taken.
func TestPinnedListMustMatch(t *testing.T) {
	good := geoSiteFile(map[string][]testDomain{"ir": {{domainSuffix, "example.ir"}}})
	evil := geoSiteFile(map[string][]testDomain{"ir": {{domainSuffix, "telegram.org"}}})
	serve := good
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = w.Write(serve)
	}))
	defer srv.Close()
	client := &http.Client{Transport: rewriteTo{srv}}

	sum := sha256.Sum256(good)
	old := listPins[IranFileURL]
	listPins[IranFileURL] = hex.EncodeToString(sum[:])
	t.Cleanup(func() { listPins[IranFileURL] = old })

	dir := t.TempDir()
	path := filepath.Join(dir, IranFile)
	if err := downloadOne(context.Background(), client, path, IranFileURL); err != nil {
		t.Fatalf("the pinned file: %v", err)
	}
	serve = evil
	err := downloadOne(context.Background(), client, path, IranFileURL)
	if err == nil || !strings.Contains(err.Error(), "SHA-256") {
		t.Fatalf("a changed file was taken: %v", err)
	}
	if kept, _ := os.ReadFile(path); string(kept) != string(good) {
		t.Fatal("the old file was replaced")
	}
	// An earlier version's "latest" URL is the pinned one now.
	if err := downloadOne(context.Background(), client, path, "https://github.com/bootmortis/iran-hosted-domains/releases/latest/download/iran.dat"); err == nil {
		t.Fatal("the legacy URL skipped the pin")
	}
}

// A changed app list from the pinned commit is refused.
func TestPinnedAppListMustMatch(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = w.Write([]byte(`{"apps":["org.telegram.messenger","com.android.chrome"]}`))
	}))
	defer srv.Close()
	dir := t.TempDir()
	err := DownloadAppList(context.Background(), &http.Client{Transport: rewriteTo{srv}}, dir, "ir")
	if err == nil || !strings.Contains(err.Error(), "SHA-256") {
		t.Fatalf("a changed app list was taken: %v", err)
	}
	if got := ReadAppList(dir, "ir"); len(got) != 0 {
		t.Fatalf("apps %v", got)
	}
}
