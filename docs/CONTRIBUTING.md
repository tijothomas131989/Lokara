# Contributing & Development Notes (`1.1.2`)

## 1. Clean Architecture Dependency Rules
- `lokara_domain` must stay pure Rust (`#![forbid(unsafe_code)]`, zero filesystem I/O, zero FFI, zero AI runtime).
- `lokara_app` depends only on `lokara_domain`, `lokara_engine`, and abstract `trait` Ports.
- `lokara_bridge` wraps `lokara_app` behind panic-safe C-ABI (`catch_unwind`) and JSON/binary DTOs.
- `lokara_ui` contains zero domain rules and zero hardcoded `Color(0x...)` literals outside `lib/core/design_system/theme/`.

## 2. UI & Lifecycle Constitution
- Keep `LokaraTopBar` as the sole owner of page titles; preserve Center Alignment on headings/metrics/cards (start-align only documented reading/editing blocks).
- Never block `main()` or `MainActivity.onCreate()` with disk scans, model checksums, or full diagnostics.
- Any new world-logic capability must bind to allowlisted Rust operations—never `eval()` or arbitrary scripting from Markdown/models.

## 3. Formatting, Linting & Pre-Push Verification
Before every commit:
```bash
cd lokara_core && cargo fmt --all
cd ../lokara_ui && dart format lib test
cd .. && bash tools/verify_all.sh
```
All CI checks (`rustfmt`, `clippy -D warnings`, `cargo test --workspace`, `flutter analyze`, `flutter test`, `lint_hardcoded_colors.sh`) must pass cleanly.

## 4. Incremental Phase Policy
Follow Master Plan Rule `0.3 #12`: implement and verify backend + native + UI connection one sub-phase at a time before marking a phase `DONE`.
