#!/usr/bin/env bash
# Builds the ArshiaVPN APKs on a Linux/macOS x86_64 machine, as CI does
# (.github/workflows/android.yml).
#
# Needs: Go (version in core/go.mod), Flutter (FLUTTER_VERSION in the
# workflow), JDK 17+, the Android SDK with ANDROID_HOME set, and the NDK
# version named in app/android/app/build.gradle.kts (ndkVersion).
#
# Signing: put app/android/key.properties (storeFile, storePassword,
# keyAlias, keyPassword) next to your keystore to sign with your own key;
# without it the APK is signed with your local debug key.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

: "${ANDROID_HOME:?set ANDROID_HOME to your Android SDK}"
ndk="$(sed -n 's/.*ndkVersion = "\(.*\)".*/\1/p' app/android/app/build.gradle.kts)"
export ANDROID_NDK_HOME="${ANDROID_NDK_HOME:-$ANDROID_HOME/ndk/$ndk}"
[ -d "$ANDROID_NDK_HOME" ] || { echo "NDK $ndk missing: sdkmanager \"ndk;$ndk\""; exit 1; }

gomobile_version="$(sed -n 's/^  GOMOBILE_VERSION: //p' .github/workflows/android.yml)"
command -v gomobile >/dev/null || go install "golang.org/x/mobile/cmd/gomobile@$gomobile_version" "golang.org/x/mobile/cmd/gobind@$gomobile_version"

v="$(sed -n 's/^version:[[:space:]]*\([0-9]*\.[0-9]*\.[0-9]*\).*/\1/p' app/pubspec.yaml)"
module="$(sed -n 's/^module //p' core/go.mod)"
minapi="$(sed -n 's/.*minSdk = \([0-9]*\).*/\1/p' app/android/app/build.gradle.kts)"

mkdir -p app/android/app/libs dist

# The WARP backup's engine (Aether, AGPLv3), pinned by SHA-256 as in CI
# (.github/actions/warp-engine). Without it the APK has no WARP backup.
release=https://github.com/arman-org/Aether/releases/download/arman-v2.4.0-1
for pair in arm64-v8a=abf96a03b09835538d934de05ce3eda42535f2b0a7441b8f99bc0ad7c854d934 \
            armeabi-v7a=6c74401549f53b0772833d55dfd05f8a079ceb72ccf5c951aede10d9ae6bcddc \
            x86_64=b8aa6a0ab206b9f3d6c06a37cd1b7bdf2c1e597e7c30305ec5dcf11dc52fd6b0; do
  abi="${pair%%=*}"; want="${pair#*=}"
  lib="app/android/app/src/main/jniLibs/$abi/libaether.so"
  [ -f "$lib" ] && continue
  tmp="$(mktemp -d)"
  curl -fsSL --retry 3 -o "$tmp/a.tar.gz" "$release/aether-android-$abi.tar.gz"
  got="$( (sha256sum "$tmp/a.tar.gz" 2>/dev/null || shasum -a 256 "$tmp/a.tar.gz") | cut -d' ' -f1)"
  [ "$got" = "$want" ] || { echo "aether-android-$abi: SHA-256 $got, pinned $want"; exit 1; }
  tar -xzf "$tmp/a.tar.gz" -C "$tmp" aether
  mkdir -p "$(dirname "$lib")" && install -m 0755 "$tmp/aether" "$lib"
  rm -rf "$tmp"
done
(cd core && gomobile bind -target=android -androidapi "${minapi:-26}" -javapkg=com.arshia.vpn.core -trimpath \
  -ldflags "-s -w -X $module/internal/version.Current=$v" \
  -o ../app/android/app/libs/core.aar ./mobile)

cd app
flutter pub get
flutter build apk --release --split-per-abi --dart-define=APP_VERSION="$v"
for abi in arm64-v8a armeabi-v7a x86_64; do
  cp "build/app/outputs/flutter-apk/app-$abi-release.apk" "../dist/ArshiaVPN-$v-$abi.apk"
done
flutter build apk --release --dart-define=APP_VERSION="$v"
cp build/app/outputs/flutter-apk/app-release.apk "../dist/ArshiaVPN-$v-universal.apk"
echo "APKs in $root/dist"
