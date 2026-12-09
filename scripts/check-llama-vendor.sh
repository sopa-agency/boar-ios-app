#!/usr/bin/env bash
# Checks that the slices of Vendor/llama.xcframework match the pinned build recorded in Vendor/llama.xcframework.FILES.
#
# Why: the framework itself is git-ignored, so after a pin bump an old download stays in place while the versioned
# .TAG/.FILES/.SHA256 already name the new tag. The app still links (old symbols exist), but newer model
# architectures fail to load. fetch-llama.sh and build-llama-xcframework.sh call this before saying "present".
#
# usage: bash scripts/check-llama-vendor.sh <slice>...   (e.g. ios-arm64 macos-arm64_x86_64)
# exit:  0 = every file and symlink FILES lists under those slices matches; 1 = missing or different (first mismatch printed).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FW="$ROOT/Vendor/llama.xcframework"
FILES="$ROOT/Vendor/llama.xcframework.FILES"
[ $# -gt 0 ] || { echo "usage: check-llama-vendor.sh <slice>..." >&2; exit 2; }
[ -f "$FILES" ] || { echo "missing $FILES" >&2; exit 1; }
for slice in "$@"; do
  n=0
  while IFS= read -r line; do
    if [[ "$line" == link\ * ]]; then
      rest="${line#link }"; f="${rest%% -> *}"; target="${rest#* -> }"
      case "$f" in "./$slice/"*) ;; *) continue ;; esac
      [ -L "$FW/$f" ] && [ "$(readlink "$FW/$f")" = "$target" ] || { echo "stale: $f" >&2; exit 1; }
    else
      sum="${line%%  *}"; f="${line#*  }"
      case "$f" in "./$slice/"*) ;; *) continue ;; esac
      [ -f "$FW/$f" ] && [ ! -L "$FW/$f" ] && [ "$(shasum -a 256 "$FW/$f" | cut -d' ' -f1)" = "$sum" ] \
        || { echo "stale: $f" >&2; exit 1; }
    fi
    n=$((n + 1))
  done < "$FILES"
  [ "$n" -gt 0 ] || { echo "no entries for slice $slice in $FILES" >&2; exit 1; }
done
