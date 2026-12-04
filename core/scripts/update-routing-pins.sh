#!/usr/bin/env bash
# Prints the newest commits/releases and SHA-256 of the routing lists the core
# pins (internal/routing/pins.go). Review the upstream changes between the
# pinned and the new commit before copying the values into pins.go.
set -euo pipefail
api() { curl -fsSL -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$1"; }
sha() { curl -fsSL "$1" | sha256sum | cut -d' ' -f1; }
apps=$(api arman-org/android-direct-apps/commits/main | python3 -c 'import sys,json;print(json.load(sys.stdin)["sha"])')
choc=$(api Chocolate4U/Iran-v2ray-rules/commits/release | python3 -c 'import sys,json;print(json.load(sys.stdin)["sha"])')
loyal=$(api Loyalsoldier/v2ray-rules-dat/releases/latest | python3 -c 'import sys,json;print(json.load(sys.stdin)["tag_name"])')
iran=$(api bootmortis/iran-hosted-domains/releases/latest | python3 -c 'import sys,json;print(json.load(sys.stdin)["tag_name"])')
echo "AppListCommit   = $apps"
for r in ir ru; do echo "  app list $r    $(sha "https://raw.githubusercontent.com/arman-org/android-direct-apps/$apps/dist/$r.json")"; done
echo "chocolateCommit = $choc"
for f in geosite.dat geoip.dat; do echo "  $f   $(sha "https://raw.githubusercontent.com/Chocolate4U/Iran-v2ray-rules/$choc/$f")"; done
echo "loyalsoldierTag = $loyal"
for f in geosite.dat geoip.dat; do echo "  $f   $(sha "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/download/$loyal/$f")"; done
echo "iranFileTag     = $iran"
echo "  iran.dat      $(sha "https://github.com/bootmortis/iran-hosted-domains/releases/download/$iran/iran.dat")"
