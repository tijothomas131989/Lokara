# LOKARA Cross-Platform Build & Release Guide

## 1. Prerequisites (Build Host)

- **Rust:** `1.80+` with `cargo` (`rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android`)
- **Flutter:** `3.24+` (matching Dart `>=3.4.0`)
- **Android:** Android SDK Platform 35, Android NDK (for `cargo-ndk` + Google Filament JNI)
- **Apple (iOS / macOS):** Xcode 16+ on macOS
- **Desktop:** Visual Studio C++ Build Tools (Windows) or `clang`/`cmake`/`gtk3` (Linux)

## 2. Verification Commands

Run the unified verification script before every commit or push:

```bash
bash tools/verify_all.sh
```

This checks:
1. Zero hardcoded colors outside `lokara_ui/lib/core/design_system/theme/`.
2. Rust `cargo test --workspace` and `cargo clippy --all-targets -- -D warnings`.
3. Flutter `flutter analyze` and `flutter test` (when Flutter SDK is installed).

## 3. Target-Specific Builds

- **Android Google Play App Bundle (`.aab`):**
  ```bash
  cd lokara_ui
  flutter build appbundle --release
  ```
  Store icon asset: `lokara_ui/store_assets/play_store_icon_512x512.png`
- **Android APK (Phone / Tablet / Foldable / Android TV):**
  ```bash
  flutter build apk --release --split-per-abi
  ```
- **Web (PWA):** `flutter build web --release`
- **Windows / macOS / Linux / iOS:** `flutter build windows|macos|linux|ipa --release`
