package evasion

import "net/url"

// This build has no shared relay: it carries no key for one, so Authorize
// offers nothing and callers simply do not use shared endpoints. A profile
// registered at startup (Register) may still provide one; the built-in
// profile does not. ArshiaVPN needs its own relay before this can change;
// upstream's relay credential is deliberately not copied.
func (builtin) Authorize(string, string) url.Values { return nil }

// GuardianAlternateAddress is another TCP address at which Guardian may
// answer when its own address is filtered: Mozilla's Fastly hostname.
// Only the address changes; TLS and HTTP still identify Guardian (see
// guardian/alternate.go). This is a public hostname, not a credential.
func (builtin) GuardianAlternateAddress() string {
	return "mozilla.map.fastly.net:443"
}
