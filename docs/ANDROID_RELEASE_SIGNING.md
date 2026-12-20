# Permanent Android Release Signing (In-Place APK Updates)

Previously, CI built release APKs with AGP's default `debug` keystore, which is regenerated randomly on every ephemeral `ubuntu-latest` runner. Because Android refuses to update an installed APK signed by a different certificate (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`), every build required uninstalling the old app first — wiping app-private data and downloaded AI models.

`lokara_ui/android/app/build.gradle.kts` and `.github/workflows/lokara-ci.yml` now support **permanent release signing** plus a **monotonically increasing `versionCode` (`100 + github.run_number`)**.

## One-Time Setup (5 Minutes)

1. Generate your permanent keystore **once** (back it up safely offline!):
   ```bash
   keytool -genkeypair -v \
     -keystore lokara-release.jks \
     -keyalg RSA -keysize 2048 -validity 10000 \
     -alias lokara_release
   ```
2. Add these 4 GitHub Repository Secrets (**Settings → Secrets and variables → Actions**):
   - `LOKARA_KEYSTORE_BASE64`: output of `base64 -w0 lokara-release.jks`
   - `LOKARA_KEYSTORE_PASSWORD`: keystore store password
   - `LOKARA_KEY_ALIAS`: `lokara_release`
   - `LOKARA_KEY_PASSWORD`: key password
3. Trigger a CI build (push or **Actions → LOKARA CI & Android APK → Run workflow**).

## Upgrading From an Old Debug-Signed Build
- First, export your downloaded AI models to phone memory from **AI Model Hub → Export** (saves to `Download/LOKARA/Models/<category>/`).
- Install the **first** permanently signed APK once (replacing the old ephemeral-key install).
- Every future CI APK update installs cleanly **on top** of the previous version without uninstalling or losing projects/models.
