#!/usr/bin/env bash
# Runs every engine test. Pictures are drawn by a software Vulkan driver
# (lavapipe), so no graphics card is needed.
#   LOKARA_VULKAN_DRIVER  path to lvp_icd.json, if it is not in a usual place
set -euo pipefail
cd "$(dirname "$0")/../engine"
for f in "${LOKARA_VULKAN_DRIVER:-}" /opt/lavapipe/lvp_icd.json \
         /usr/share/vulkan/icd.d/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.x86_64.json; do
    if [[ -n "$f" && -f "$f" ]]; then driver="$f"; break; fi
done
if [[ -z "${driver:-}" ]]; then
    echo "No software Vulkan driver found (apt install mesa-vulkan-drivers)." >&2
    exit 1
fi
export VK_ICD_FILENAMES="$driver"
# Filament's library prints a harmless libunwind line hundreds of times.
cargo test --workspace --locked "$@" 2> >(grep -v '__unw_add_dynamic_fde' >&2)
