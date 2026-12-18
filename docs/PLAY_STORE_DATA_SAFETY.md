# Google Play Store & Release Readiness Checklist (Phase 20.3)

- **Package ID:** `com.lokara.studio`
- **Target / Min SDK:** `compileSdk 35`, `targetSdk 35`, `minSdk 26`
- **Store Icon Asset:** `lokara_ui/store_assets/play_store_icon_512x512.png` (exact untouched user artwork)
- **Supported Device Profiles:** Android Phones, Tablets, Foldables, and Android TV / Google TV (`LEANBACK_LAUNCHER`, `android.hardware.touchscreen` `required="false"`)

## Data Safety Summary
- **Data Collected Automatically:** None. LOKARA operates offline-first with no analytics SDKs or mandatory user accounts.
- **User Files & References:** Stored strictly locally in app-scoped storage (`Documents/LOKARA/` for explicit exports).
- **Network Usage:** Optional HTTPS downloads in the Model Hub (SHA-256 verified before activation). `usesCleartextTraffic="false"`.
- **Diagnostics Exports:** Sanitized `.txt` reports mask local paths and exclude story prompts, tokens, or PII.
