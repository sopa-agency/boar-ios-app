#!/usr/bin/env bash
# Fetch the official llama.cpp XCFramework pinned to the same commit as android-native (b13085 = aa16847d7).
set -euo pipefail
TAG=b13085
SHA256=765fa7b92284f450240f096da43a6b8a29b05099f5f6d315b261f8e2648e618b
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/Vendor"
if [ -d "$DEST/llama.xcframework" ]; then
  # The framework is git-ignored: an older download survives a pin bump, so compare it with the versioned FILES list.
  if bash "$ROOT/scripts/check-llama-vendor.sh" ios-arm64 macos-arm64_x86_64; then
    echo "llama.xcframework $TAG present"; exit 0
  fi
  echo "llama.xcframework is not $TAG: replacing it (then rerun scripts/build-llama-xcframework.sh for the simulator slice)"
  rm -rf "$DEST/llama.xcframework"
fi
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
curl -fsSL -o "$TMP/llama.zip" "https://github.com/ggml-org/llama.cpp/releases/download/$TAG/llama-$TAG-xcframework.zip"
echo "$SHA256  $TMP/llama.zip" | shasum -a 256 -c -
mkdir -p "$DEST"; unzip -q "$TMP/llama.zip" -d "$TMP/x"
mv "$(find "$TMP/x" -maxdepth 3 -name 'llama.xcframework' -type d | head -1)" "$DEST/"
echo "$TAG" > "$DEST/llama.xcframework.TAG"
echo "llama.xcframework $TAG installed"
