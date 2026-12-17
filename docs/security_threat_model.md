# LOKARA Security Threat Model (Constitution Part V)

1. **Untrusted Input Boundaries:**
   - AI Director JSON responses -> strict schema + range + semantic anchor validator (`lokara_domain::director_contract`).
   - `WORLD_LOGIC_MASTER.md` edits -> strict Markdown/YAML parser + declarative AST (`ExprNode`) allowlist; zero shell/FS/FFI execution.
   - Imported projects & reference images -> canonical path-traversal checks (reject `..` and symlink escapes), file size/format limits.
   - Downloaded specialist models -> streaming SHA-256 verification + licence/metadata check before registration.
2. **Privacy & Diagnostics Sanitization:**
   - All exported and copied diagnostic `.txt` files pass through `LokaraDiagnosticsSanitizer` stripping API tokens, user PII, story prompt contents, and identifiable file paths.
3. **Android Hardening:**
   - `android:usesCleartextTraffic="false"`, `android:allowBackup="false"` (explicit scoped export/backup controls), non-exported internal components, R8/ProGuard shrinking on release.
