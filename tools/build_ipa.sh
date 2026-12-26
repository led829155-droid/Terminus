#!/bin/bash
# Local unsigned IPA build for Terminus / Demo.
# Requires macOS with Xcode 27 (iPhoneOS27.0 SDK).
# Usage: ./tools/build_ipa.sh [Terminus|Demo|all] [Release|Debug]

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

TARGET_SEL="${1:-all}"
CONFIG="${2:-Release}"

SDK_VER="$(xcrun --sdk iphoneos --show-sdk-version)"
echo "iphoneos SDK: $SDK_VER"
case "$SDK_VER" in
  27.*) ;;
  *)
    echo "error: iPhoneOS27.0 SDK required (Terminus pins the iOS 27 ABI); found $SDK_VER" >&2
    echo "       Install Xcode 27 and run: sudo xcode-select -s /Applications/Xcode_27.app" >&2
    exit 1
    ;;
esac

build_one() {
  local project="$1" target="$2" out="build/$2"

  echo "==> $target ($CONFIG)"
  rm -rf "$out"
  mkdir -p "$out"

  xcodebuild \
    -project "$project" \
    -target "$target" \
    -configuration "$CONFIG" \
    -sdk iphoneos \
    ARCHS=arm64e \
    ONLY_ACTIVE_ARCH=NO \
    VALIDATE_PRODUCT=NO \
    IPHONEOS_DEPLOYMENT_TARGET=27.0 \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGN_ENTITLEMENTS="" \
    DEVELOPMENT_TEAM="" \
    PROVISIONING_PROFILE_SPECIFIER="" \
    CONFIGURATION_BUILD_DIR="$out" \
    build

  local app="$out/$target.app"
  [ -d "$app" ] || { echo "error: $app missing" >&2; return 1; }

  mkdir -p dist "pkg/$target/Payload"
  rm -rf "pkg/$target/Payload/$target.app"
  cp -R "$app" "pkg/$target/Payload/"
  rm -rf "pkg/$target/Payload/$target.app/_CodeSignature"
  rm -f  "pkg/$target/Payload/$target.app/embedded.mobileprovision"
  rm -rf "pkg/$target/Payload/$target.app/SC_Info"

  rm -f "dist/$target-unsigned.ipa"
  ( cd "pkg/$target" && zip -qry "$ROOT/dist/$target-unsigned.ipa" Payload )

  echo "==> dist/$target-unsigned.ipa"
  ls -lh "dist/$target-unsigned.ipa"
}

case "$TARGET_SEL" in
  Terminus) build_one Terminus.xcodeproj Terminus ;;
  Demo)     build_one demo/Demo.xcodeproj Demo ;;
  all)
    build_one Terminus.xcodeproj Terminus
    build_one demo/Demo.xcodeproj Demo
    ;;
  *)
    echo "usage: $0 [Terminus|Demo|all] [Release|Debug]" >&2
    exit 2
    ;;
esac

echo "done"
