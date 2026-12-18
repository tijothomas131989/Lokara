# Contributing to LOKARA

1. **Follow Clean Architecture Dependency Rules:**
   - `lokara_domain` must stay pure Rust (`#![forbid(unsafe_code)]`, zero I/O, zero FFI, zero AI runtime).
   - `lokara_app` depends only on `lokara_domain`, `lokara_engine`, and abstract `trait` Ports.
   - `lokara_ui` contains zero business logic and zero hardcoded `Color(0x...)` literals outside `lib/core/design_system/theme/`.
2. **Preserve Universal Center Alignment & Single Page Title Rule:**
   - Keep `LokaraTopBar` as the sole owner of page titles.
   - Use start-alignment only for documented reading/editing exceptions (long-form prompts, Markdown/YAML, diffs, hierarchy trees, timeline tracks, XYZ inspectors).
3. **Never Block Startup:**
   - Never run filesystem scans, model checksums, or full diagnostics inside `main()` or `MainActivity.onCreate()`.
4. **No Arbitrary Code Execution:**
   - Any new world-logic capability must be implemented as an allowlisted Rust operation, never via dynamic execution in Markdown or downloaded files.
