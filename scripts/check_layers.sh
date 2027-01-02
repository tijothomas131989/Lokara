#!/usr/bin/env bash
# The rules of the architecture that a compiler does not check.
set -uo pipefail
cd "$(dirname "$0")/.."
bad=0
forbid() { # what is wrong, pattern, files or folders...
    local what="$1" pattern="$2"; shift 2
    local found
    found="$(grep -rnE --include='*.dart' --include='*.rs' --include='*.toml' "$pattern" "$@" | grep -v '/generated/')"
    if [[ -n "$found" ]]; then echo "NOT ALLOWED: $what"; echo "$found"; bad=1; fi
}
outside_theme() { find app/lib -name '*.dart' -not -path '*/generated/*' -not -path '*/design_system/theme/*'; }

mapfile -t dart < <(outside_theme)
forbid "a colour outside the theme folder" '\bColors?\.[a-z]|\bColor\(|Color\.from' "${dart[@]}"
forbid "a page that knows the engine's generated code" "engine/(generated|rust_engine_client|android_engine_screen)" app/lib/features
forbid "the domain depending on anything but mathematics" '^lokara_|^flutter|^jni|^tokio' engine/domain/Cargo.toml
forbid "the application layer knowing Filament or Flutter" 'filament|flutter' engine/application/Cargo.toml
forbid "the world generators knowing Filament or Flutter" '^lokara_(render|bridge|application)|flutter' engine/world/Cargo.toml
forbid "unsafe code in a safe layer" 'allow\(unsafe_code|unsafe_code *= *"allow"' engine/domain engine/application engine/world
[[ $bad == 0 ]] && echo "Layers are clean."
exit $bad
