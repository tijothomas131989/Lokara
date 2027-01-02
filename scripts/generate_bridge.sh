#!/usr/bin/env bash
# Writes the Dart and Rust glue for engine/bridge/src/api.
# With --check it fails if the saved glue is out of date (used by CI).
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.13.0
if ! flutter_rust_bridge_codegen --version 2>/dev/null | grep -qx "flutter_rust_bridge_codegen $version"; then
    echo "Needs: cargo install flutter_rust_bridge_codegen --version $version --locked" >&2
    exit 1
fi
mkdir -p app/lib/core/engine/generated
flutter_rust_bridge_codegen generate
if [[ "${1:-}" == "--check" ]]; then
    changed="$(git status --porcelain -- app/lib/core/engine/generated engine/bridge/src/frb_generated.rs)"
    if [[ -n "$changed" ]]; then
        echo "The bridge is out of date. Run scripts/generate_bridge.sh and commit:" >&2
        echo "$changed" >&2
        exit 1
    fi
fi
