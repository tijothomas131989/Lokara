# LOKARA Risk Register & Decision Log

| ID | Risk | Severity | Mitigation |
| :--- | :--- | :--- | :--- |
| R-01 | Mobile RAM exhaustion when loading local AI + 3D renderer simultaneously | Critical | Sequential specialist loading; release model & KV cache before heavy world generation; enforce `ModelMemoryBudget` via live telemetry |
| R-02 | GPU driver quirks across Adreno/Mali/PowerVR with Google Filament | High | Abstract `RendererPort`; provide `Simplified`/`Balanced`/`Advanced` quality tiers; test early on physical devices |
| R-03 | Project file corruption on process kill during save | Critical | Atomic write (`temp -> fsync -> validate -> snapshot old -> rename`); SHA-256 verification; recovery snapshot rollback |
| R-04 | Arbitrary code execution via `WORLD_LOGIC_MASTER.md` or AI output | Critical | Restricted declarative AST sandbox + allowlisted Rust op registry; strict JSON schema validation |
| R-05 | Main-thread startup freeze / Android ANR | Critical | Frame-1 immediate render; async post-frame dispatch for recovery, diagnostics, and indexing |
| R-06 | Non-watertight meshes exported to 3D printers | High | Separate STL/3MF validation pipeline blocking non-manifold or open-boundary exports with repair diagnostics |
