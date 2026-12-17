#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SEARCH_DIR="$ROOT_DIR/lokara_ui/lib"

echo "Checking for forbidden hardcoded Color(...) or Colors.white/black outside core/design_system/theme/..."

HITS=$(grep -rnE "Color\(0x|Colors\.white|Colors\.black" "$SEARCH_DIR" \
  | grep -v "core/design_system/theme/" || true)

if [[ -n "$HITS" ]]; then
  echo "FAILED: Hardcoded colors found outside core/design_system/theme/:"
  echo "$HITS"
  exit 1
fi

echo "PASSED: Zero legacy hardcoded colors found outside theme engine."
