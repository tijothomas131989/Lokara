#!/usr/bin/env bash
# Starts an Android 14 emulator and runs app/integration_test on it.
# Writes the log and screenshots to out/emulator. Needs /dev/kvm.
set -euo pipefail
cd "$(dirname "$0")/.."
sdk="${ANDROID_HOME:?}"
export LOKARA_ABIS=x86_64
export PATH="$sdk/platform-tools:$sdk/emulator:$sdk/cmdline-tools/latest/bin:$PATH"
out="$PWD/out/emulator"; mkdir -p "$out"

ls -l /dev/kvm
# Said outright, because the two tools below may assume different folders.
export ANDROID_AVD_HOME="$HOME/.android/avd"; mkdir -p "$ANDROID_AVD_HOME"
echo no | avdmanager create avd --force --name lokara --device pixel_6 \
    --package "system-images;android-34;google_apis;x86_64" > /dev/null
emulator -avd lokara -no-window -no-audio -no-boot-anim -no-snapshot \
    -memory 4096 -cores 4 -gpu swiftshader_indirect > "$out/emulator.txt" 2>&1 &
emulator_pid=$!
finish() {
    # Every adb call waits for ever when there is no device.
    timeout 20 adb logcat -d > "$out/logcat.txt" 2>/dev/null || true
    timeout 10 adb emu kill > /dev/null 2>&1 || true
    kill "$emulator_pid" 2>/dev/null || true
}
trap finish EXIT
until [[ "$(timeout 5 adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]]; do
    if ! kill -0 "$emulator_pid" 2>/dev/null || (( SECONDS > 240 )); then
        echo "The emulator did not start (${SECONDS}s). It said:" >&2
        tail -60 "$out/emulator.txt" >&2
        exit 1
    fi
    sleep 2
done
adb shell settings put global window_animation_scale 0
# A small screen: here the processor draws every pixel. Speed is not tested.
adb shell wm size 480x800
adb shell wm density 200
echo "Emulator is ready after ${SECONDS}s."
adb logcat -c || true

# A picture of the screen every few seconds, to see what the test saw.
( i=0; while sleep 5; do i=$((i + 1)); adb exec-out screencap -p > "$out/$(printf %03d $i).png" 2>/dev/null || exit 0; done ) &
pictures=$!
status=0
(cd app && timeout 600 flutter test integration_test/engine_test.dart -d emulator-5554) 2>&1 | tee "$out/test.txt" || status=$?
kill "$pictures" 2>/dev/null || true
echo "Test ended after ${SECONDS}s with status $status."

echo "--- What the engine and Android said"
adb logcat -d | grep -iE "filament|lokara|FATAL|DEBUG  |AndroidRuntime|EGL_|glGetError" | grep -v "ActivityManager" | tail -120 || true
# The fullest picture is the 3D view. Printed as text, because the log can be
# read in places where the stored files cannot.
best="$(ls -S "$out"/*.png 2>/dev/null | head -1 || true)"
if [[ -n "$best" ]]; then
    echo "--- SCREENSHOT $(basename "$best")"
    base64 -w 2000 "$best"
    echo "--- END SCREENSHOT"
fi
exit "$status"
