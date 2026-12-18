#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "=== 1. Hardcoded Color Lint ==="
bash "$ROOT_DIR/tools/lint_hardcoded_colors.sh"

echo "=== 2. Rust Workspace Format, Clippy & Tests ==="
cd "$ROOT_DIR/lokara_core"
if cargo fmt --version >/dev/null 2>&1; then
  cargo fmt --all -- --check
fi
cargo test --workspace
cargo clippy --all-targets -- -D warnings

echo "=== 3. Flutter / Dart Static Check ==="
if command -v flutter >/dev/null 2>&1; then
  cd "$ROOT_DIR/lokara_ui"
  dart format --output=none --set-exit-if-changed lib test
  flutter pub get
  flutter analyze
  flutter test
elif command -v dart >/dev/null 2>&1; then
  cd "$ROOT_DIR/lokara_ui"
  echo "Flutter SDK not present on this host; running dart format/syntax check on lib/..."
  dart format --output=none --set-exit-if-changed lib test
else
  echo "Neither flutter nor dart found in PATH."
fi

echo "=== VERIFICATION COMPLETE ==="
