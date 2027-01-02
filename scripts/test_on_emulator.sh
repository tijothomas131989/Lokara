#!/usr/bin/env bash
# Starts an Android 14 emulator and runs app/integration_test on it.
# Writes the log and screenshots to out/emulator. Needs /dev/kvm.
set -euo pipefail
cd "$(dirname "$0")/.."
sdk="${ANDROID_HOME:?}"
export LOKARA_ABIS=x86_64
export PATH="$sdk/platform-tools:$sdk/emulator:$sdk/cmdline-tools/latest/bin:$PATH"
out="$PWD/out/emulator"; mkdir -p "$out"

echo no | avdmanager create avd --force --name lokara --device pixel_6 \
    --package "system-images;android-34;google_apis;x86_64" > /dev/null
emulator -avd lokara -no-window -no-audio -no-boot-anim -no-snapshot \
    -memory 4096 -cores 4 -gpu swiftshader_indirect > "$out/emulator.txt" 2>&1 &
emulator_pid=$!
finish() {
    adb logcat -d > "$out/logcat.txt" 2>/dev/null || true
    adb emu kill > /dev/null 2>&1 || true
    wait "$emulator_pid" 2>/dev/null || true
}
trap finish EXIT
timeout 300 adb wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 1; done'
adb shell settings put global window_animation_scale 0
adb logcat -c || true

# A picture of the screen every few seconds, to see what the test saw.
( i=0; while sleep 5; do i=$((i + 1)); adb exec-out screencap -p > "$out/$(printf %03d $i).png" 2>/dev/null || exit 0; done ) &
pictures=$!
status=0
(cd app && timeout 1200 flutter test integration_test/engine_test.dart -d emulator-5554) 2>&1 | tee "$out/test.txt" || status=$?
kill "$pictures" 2>/dev/null || true
exit "$status"
