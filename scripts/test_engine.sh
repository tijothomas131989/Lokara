#!/usr/bin/env bash
# Runs every engine test. Pictures are drawn by software drivers, so no graphics
# card is needed: first with Vulkan, then with OpenGL, which phones use.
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

# Filament asks for OpenGL 4.6 first; Mesa's software driver calls itself 4.5
# and X treats the question as fatal. Nothing of 4.6 is used.
echo "Pictures again, with OpenGL"
LIBGL_ALWAYS_SOFTWARE=1 MESA_GL_VERSION_OVERRIDE=4.6 LOKARA_TEST_GRAPHICS=opengl \
    xvfb-run -a -s "-screen 0 1280x800x24" \
    cargo test --locked -p lokara_render_filament --test pictures 2> >(grep -v '__unw_add_dynamic_fde' >&2)
