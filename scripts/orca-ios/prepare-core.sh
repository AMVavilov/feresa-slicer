#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# Fetch the exact iOS arm64 and simulator libraries from the upstream main-branch CI.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
revision=19503506f8496ec164b534007d46f7f82207079e
sha=0b75868cb832981a4b4b43a6835ee156666928094ffea4cf571447c012b89002
cache="${FERESA_IOS_CACHE:-$HOME/Library/Caches/FeresaOrca/$revision}"
src="${FERESA_IOS_SOURCE:-$cache/source}"
mkdir -p "$cache"
if [[ ! -d "$src/.git" ]]; then
    git init -q "$src"
    git -C "$src" remote add origin https://github.com/angelo-hub/orcaslicer.git
    git -C "$src" fetch --depth=1 --filter=blob:none origin "$revision"
    git -C "$src" sparse-checkout init --cone
    git -C "$src" sparse-checkout set resources/profiles resources/info src/mobile/core
    git -C "$src" checkout --detach FETCH_HEAD
fi
test "$(git -C "$src" rev-parse HEAD)" = "$revision"
git -C "$src" diff --quiet HEAD -- resources/profiles src/mobile/core
mkdir -p "$root/ios/EngineResources/info"
for info in nozzle_info nozzle_incompatibles filament_info legacy_compatible_printers; do
    git -C "$src" show "HEAD:resources/info/$info.json" > "$root/ios/EngineResources/info/$info.json"
done
profiles="$root/ios/EngineResources/profiles"
mkdir -p "$profiles"
for vendor in OrcaFilamentLibrary Prusa BBL Creality Elegoo Voron Qidi; do
    cp "$src/resources/profiles/$vendor.json" "$profiles/"
    rsync -a --include='*/' --include='*.json' --exclude='*' "$src/resources/profiles/$vendor/" "$profiles/$vendor/"
done
if [[ ! -f "$cache/core.zip" ]]; then
    if [[ -n "${FERESA_IOS_ARCHIVE:-}" ]]; then
        cp "$FERESA_IOS_ARCHIVE" "$cache/core.zip.part"
    else
        gh api repos/angelo-hub/orcaslicer/actions/artifacts/12250513326/zip > "$cache/core.zip.part"
    fi
    echo "$sha  $cache/core.zip.part" | shasum -a256 -c -
    mv "$cache/core.zip.part" "$cache/core.zip"
fi
echo "$sha  $cache/core.zip" | shasum -a256 -c -
framework="$root/ios/Frameworks/OrcaCore.xcframework"
mkdir -p "$framework"
unzip -qo "$cache/core.zip" -d "$framework"
for header in "$framework"/*/Headers/OrcaCore/{OrcaMobile,Session}.hpp; do
    cmp "$header" "$src/src/mobile/core/$(basename "$header")"
done
plutil -lint "$framework/Info.plist"
