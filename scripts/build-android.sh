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
