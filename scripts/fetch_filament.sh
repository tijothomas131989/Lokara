#!/usr/bin/env bash
# Downloads the pinned Filament release into third_party/ and checks it.
#   scripts/fetch_filament.sh            Linux and Android
#   scripts/fetch_filament.sh linux      Linux only (tests)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=1.82.0
LINUX_SHA=3812b82ed832a151c4011e3d18c5368e1572633a745fee1e06caea3ff08e1230
ANDROID_SHA=21104c2071ac7f1261d247d162ad1f350cb7e298a24c725c0ecbac640093315e

fetch() { # name, file, sha256
  local target="third_party/filament/$1"
  if [ "$(cat "$target/.sha256" 2>/dev/null)" = "$3" ]; then
    echo "Filament $VERSION for $1 is already here."
    return
  fi
  local file
  file=$(mktemp)
  curl -fsSL --retry 4 --retry-all-errors -o "$file" \
    "https://github.com/google/filament/releases/download/v$VERSION/$2"
  echo "$3  $file" | sha256sum --check --quiet
  rm -rf "$target.new"
  mkdir -p "$target.new"
  tar xzf "$file" -C "$target.new" --strip-components=1
  rm -f "$file"
  echo "$3" > "$target.new/.sha256"
  rm -rf "$target"
  mv "$target.new" "$target"
  echo "Filament $VERSION for $1 is ready."
}

fetch linux "filament-v$VERSION-linux.tgz" "$LINUX_SHA"
if [ "${1:-all}" != linux ]; then
  fetch android "filament-v$VERSION-android-native.tgz" "$ANDROID_SHA"
fi
