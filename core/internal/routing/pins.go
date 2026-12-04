package routing

import (
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"strings"
)

// The lists the program downloads by default come from third-party GitHub
// repositories. They decide which apps and sites skip the VPN, so a change
// pushed there (or a hostile mirror) must not reach users unseen (security
// audit M3). Each default is therefore pinned: its URL names one commit or
// release, never a branch or "latest", and the file must have the SHA-256
// below. A download that does not match is refused and the old file kept.
//
// To take newer lists, run core/scripts/update-routing-pins.sh, check the
// changes (git diff of the upstream repositories between the old and the new
// commit), and update the commits, tags, and hashes here in one commit.
//
// A list URL the user typed in Settings is the user's choice and is not
// pinned.
//
// Pinned on 2026-12-04.
const (
	// AppListCommit is arman-org/android-direct-apps' main at the pin.
	AppListCommit = "de0cd60a37bc57c70e3d719709dcf42751ddfb82"
	// chocolateCommit is Chocolate4U/Iran-v2ray-rules' release branch.
	chocolateCommit = "64907c692f2471b2f17df1d8a3b747d3d1b661fc"
	// loyalsoldierTag is Loyalsoldier/v2ray-rules-dat's release.
	loyalsoldierTag = "202612032204"
	// iranFileTag is bootmortis/iran-hosted-domains' release.
	iranFileTag = "202610230802"
)

// listPins are the SHA-256 (hex) of each pinned URL's file.
var listPins = map[string]string{
	DefaultGeoSiteURL:                "10fcc12c5e06d1207e8844aedbab99226d74ebeaa7eaf599336afab1f038e3f3",
	DefaultGeoIPURL:                  "c8a53ac252ef03cfeb87cbf2fd8bca90a7c5ad55cdb30818cbd15c0bcfd3fc51",
	loyalsoldierBase + "geosite.dat": "588e797a3ea26dabfe6f3795a06c53568746297a89528534b53214f7b89bfece",
	loyalsoldierBase + "geoip.dat":   "00e3003d790c8e28cc5a177d296226dc0f630c296382abd00e6222064ecdc5a0",
	IranFileURL:                      "bfc270531c9a7ab159fbe4536c23fbeb073454b2cba9c687b34bd81f646e98d4",
}

// appListPins are the SHA-256 of each region's app list at AppListCommit,
// whichever mirror it comes from.
var appListPins = map[string]string{
	RegionIran:   "49dcc6de66de3b70a694a6ee6e11f9e7d67ba9da7a7f692ceaeb6f72b838c892",
	RegionRussia: "018294de8d20c3ce4f54345ceb89e3087ce9643220d1b0b8e21864701fd53572",
}

const (
	chocolateBase    = "https://raw.githubusercontent.com/Chocolate4U/Iran-v2ray-rules/" + chocolateCommit + "/"
	loyalsoldierBase = "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/download/" + loyalsoldierTag + "/"
)

// legacyURLs are the unpinned defaults of earlier versions, which a saved
// config may still hold: they mean the pinned list now (PinnedURL).
var legacyURLs = map[string]string{
	"https://raw.githubusercontent.com/Chocolate4U/Iran-v2ray-rules/release/geosite.dat":   DefaultGeoSiteURL,
	"https://raw.githubusercontent.com/Chocolate4U/Iran-v2ray-rules/release/geoip.dat":     DefaultGeoIPURL,
	"https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat": loyalsoldierBase + "geosite.dat",
	"https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat":   loyalsoldierBase + "geoip.dat",
	"https://github.com/bootmortis/iran-hosted-domains/releases/latest/download/iran.dat":  IranFileURL,
}

// PinnedURL is url, or the pinned URL an earlier version's unpinned
// default stands for.
func PinnedURL(url string) string {
	if pinned, ok := legacyURLs[strings.TrimSpace(url)]; ok {
		return pinned
	}
	return url
}

// verifyPin checks data against the SHA-256 pinned for url, if any; a URL
// with no pin (one the user typed) passes.
func verifyPin(url string, data []byte) error {
	want, ok := listPins[url]
	if !ok {
		return nil
	}
	return checkSHA256(url, want, data)
}

// verifyAppListPin checks an app list of region downloaded from a default
// mirror (AppListURLs at AppListCommit).
func verifyAppListPin(region, url string, data []byte) error {
	if !strings.Contains(url, AppListCommit) {
		return nil // a mirror set by hand
	}
	want, ok := appListPins[region]
	if !ok {
		return fmt.Errorf("no pinned hash for the %s app list", region)
	}
	return checkSHA256(url, want, data)
}

func checkSHA256(url, want string, data []byte) error {
	sum := sha256.Sum256(data)
	if got := hex.EncodeToString(sum[:]); got != want {
		return fmt.Errorf("%s: SHA-256 %s, pinned %s; the list was not taken", url, got, want)
	}
	return nil
}
