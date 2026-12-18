# LOKARA Cross-Platform Debug & Release Build Guide (`1.1.6`)

## 1. Prerequisites
- **Rust:** `1.80+` with `rustfmt`, `clippy`, and `cargo-ndk` (`rustup target add aarch64-linux-android x86_64-linux-android`)
- **Flutter:** `3.24+` (Dart `>=3.4.0`, Android SDK Platform `35`, NDK `27+`, JDK `21`)
- **Apple / Desktop:** Xcode `16+` (iOS/macOS), Visual Studio C++ Build Tools (Windows), `clang`/`cmake`/`gtk3` (Linux)

---

## 2. Pre-Build Quality Verification
```bash
bash tools/verify_all.sh
```
Checks: `lint_hardcoded_colors.sh`, `cargo fmt --all -- --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test --workspace`, and `flutter analyze` / `flutter test` (or `dart format` check when Flutter SDK is absent).

---

## 3. Debug Builds (Fast Iteration & Physical Device Profiling)

1. **Build Rust Native FFI (`Debug`, `arm64-v8a`):**
   ```bash
   cd lokara_core
   cargo ndk -t arm64-v8a -o ../lokara_ui/android/app/src/main/jniLibs build -p lokara_bridge
   ```
2. **Run Flutter Debug APK on Connected Phone / Emulator:**
   ```bash
   cd ../lokara_ui
   flutter pub get
   flutter build apk --debug --target-platform android-arm64
   # Or run directly on attached device:
   flutter run --debug
   ```
3. **Desktop Debug Test (Linux/macOS/Windows):**
   ```bash
   cd lokara_core && cargo build -p lokara_bridge
   cd ../lokara_ui && flutter run -d linux   # or macos / windows / chrome
   ```

---

## 4. Release Builds (Testing & Store Distribution)

1. **Build Rust Native FFI (`--release`, `arm64-v8a` + `x86_64`):**
   ```bash
   cd lokara_core
   cargo ndk -t arm64-v8a -t x86_64 -o ../lokara_ui/android/app/src/main/jniLibs build --release -p lokara_bridge
   ```
2. **Build Split & Combined Android Release APKs:**
   ```bash
   cd ../lokara_ui
   flutter pub get
   flutter build apk --release --split-per-abi --target-platform android-arm64,android-x64
   flutter build apk --release --target-platform android-arm64,android-x64
   ```
3. **Build Google Play App Bundle (`.aab`):**
   *(Requires release upload keystore configured in `lokara_ui/android/key.properties` before Play upload.)*
   ```bash
   cd lokara_ui
   flutter build appbundle --release --target-platform android-arm64,android-x64
   ```
   Play Store 512×512 icon: `lokara_ui/store_assets/play_store_icon_512x512.png`.
4. **Other Cross-Platform Release Targets:**
   ```bash
   flutter build web --release
   flutter build windows --release
   flutter build macos --release
   flutter build linux --release
   flutter build ipa --release
   ```
