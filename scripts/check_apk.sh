#!/usr/bin/env bash
# Checks a finished APK: no permissions, only the wanted processor types,
# and libraries laid out for phones with 16 KB memory pages.
#   check_apk.sh <apk> <abi>...
set -euo pipefail
apk="$1"; shift
tools="$(ls -d "${ANDROID_HOME:?}"/build-tools/* | sort -V | tail -1)"
fail() { echo "APK CHECK FAILED: $*" >&2; exit 1; }

permissions="$("$tools/aapt2" dump permissions "$apk" | grep -E '^uses-permission' | grep -v 'DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION' || true)"
[[ -z "$permissions" ]] || fail "asks for permissions: $permissions"

wanted="$(printf '%s\n' "$@" | sort)"
found="$(unzip -Z1 "$apk" | grep -E '^lib/' | cut -d/ -f2 | sort -u)"
[[ "$wanted" == "$found" ]] || fail "processor types: $found"
for abi in "$@"; do
    unzip -Z1 "$apk" | grep -qx "lib/$abi/liblokara_bridge.so" || fail "the engine is missing for $abi"
done

"$tools/zipalign" -c -P 16 4 "$apk" || fail "not aligned for 16 KB pages"
dir="$(mktemp -d)"; trap 'rm -rf "$dir"' EXIT
unzip -q "$apk" 'lib/*' -d "$dir"
while read -r lib; do
    while read -r align; do
        (( align >= 16384 )) || fail "$(basename "$lib") is built for 4 KB pages"
    done < <(readelf -lW "$lib" | awk '$1=="LOAD"{print $NF}' | while read -r h; do echo $((h)); done)
done < <(find "$dir" -name '*.so')
"$tools/apksigner" verify "$apk" || fail "signature"
echo "APK is fine: $(du -h "$apk" | cut -f1), ${*}."
