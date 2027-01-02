#!/usr/bin/env bash
# Starts an Android emulator and runs app/integration_test on it.
#   test_on_emulator.sh [Android API level]
# Writes the log and screenshots to out/emulator. Needs /dev/kvm.
set -euo pipefail
cd "$(dirname "$0")/.."
# On the Android 14 image the system restarts the app's screen soon after the
# first boot, and the test tool then loses its connection.
api="${1:-35}"
sdk="${ANDROID_HOME:?}"
export LOKARA_ABIS=x86_64
export PATH="$sdk/platform-tools:$sdk/emulator:$sdk/cmdline-tools/latest/bin:$PATH"
out="$PWD/out/emulator"; mkdir -p "$out"

ls -l /dev/kvm
# Said outright, because the two tools below may assume different folders.
export ANDROID_AVD_HOME="$HOME/.android/avd"; mkdir -p "$ANDROID_AVD_HOME"
# The emulator's own software drawing crashes or hangs on the 3D view. With a
# virtual screen it uses the computer's OpenGL, which is Mesa's software driver.
export DISPLAY=:97 LIBGL_ALWAYS_SOFTWARE=1
Xvfb "$DISPLAY" -screen 0 1280x800x24 > /dev/null 2>&1 &
screen_pid=$!

echo no | avdmanager create avd --force --name lokara --device pixel_6 \
    --package "system-images;android-$api;google_apis;x86_64" > /dev/null
emulator -avd lokara -no-window -no-audio -no-boot-anim -no-snapshot \
    -memory 4096 -cores 4 -gpu host > "$out/emulator.txt" 2>&1 &
emulator_pid=$!
finish() {
    # adb waits for ever when there is no device.
    timeout 10 adb emu kill > /dev/null 2>&1 || true
    kill "$emulator_pid" "$screen_pid" 2>/dev/null || true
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
# Written down as it happens, so that it survives a crash of the emulator.
adb logcat -v time > "$out/logcat.txt" 2>&1 &
logcat=$!
# A picture of the screen every few seconds while LOKARA is in front.
(
    i=0
    while sleep 3; do
        timeout 10 adb shell dumpsys window 2>/dev/null | grep mCurrentFocus | grep -q app.lokara.studio || continue
        i=$((i + 1))
        timeout 10 adb exec-out screencap -p > "$out/$(printf %03d "$i").png" 2>/dev/null || true
    done
) > /dev/null 2>&1 &
pictures=$!

# Into a file, not a pipe: Gradle's helper would keep a pipe open for ever.
status=0
(cd app && timeout -k 10 480 flutter test integration_test/engine_test.dart \
    -d emulator-5554 --reporter expanded) > "$out/test.txt" 2>&1 || status=$?
kill "$pictures" "$logcat" 2>/dev/null || true
tail -60 "$out/test.txt"
echo "Test ended after ${SECONDS}s with status $status."
if ! kill -0 "$emulator_pid" 2>/dev/null; then
    echo "--- THE EMULATOR CRASHED"
fi
echo "--- The emulator said"
grep -iE "gpu|vulkan|angle|render|error|fatal|graphics" "$out/emulator.txt" | tail -25 || true

echo "--- What the engine and Android said"
grep -E "Filament|Lokara|lokara-|flutter |p\.lokara\.studio|FATAL|F/DEBUG|AndroidRuntime|F/libc" "$out/logcat.txt" \
    | grep -vE "hidden (method|field)|ActivityTaskManager|WindowManager" | tail -120 || true
# The fullest picture is the 3D view. Printed as text, because the log can be
# read in places where the stored files cannot.
best="$(find "$out" -name '*.png' -size +1k -printf '%s %p\n' | sort -rn | head -1 | cut -d' ' -f2-)"
if [[ -n "$best" ]]; then
    echo "--- SCREENSHOT $(basename "$best")"
    base64 -w 2000 "$best"
    echo "--- END SCREENSHOT"
fi
exit "$status"
