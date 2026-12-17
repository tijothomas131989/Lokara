# ADR-0004: Local AI Specialist Strategy & Sequential Orchestration

- **Status:** Accepted (Phase 0)
- **Date:** 2026-12-17

## Decision

- **Runtime Abstraction:** Define `ModelRuntimePort` in `lokara_app::ports` with a primary `llama.cpp` / GGUF adapter for small mobile-quantized planner models (Q4_K_M / Q4_0) and optional LiteRT / ONNX Runtime adapters for vision/depth specialists.
- **Sequential Execution:** Only **one** specialist model is resident in memory at a time by default. Before loading, `RuntimeOrchestrator` queries live free memory from `LokaraDiagnosticsAggregator`, estimates `model_weights + kv_cache + gpu_scratch`, validates against safety headroom, runs inference, persists validated JSON output, and immediately unloads and frees native memory.
- **Zero-LLM Baseline:** When no model is downloaded or device memory is constrained, LOKARA's deterministic template/rule-based planner generates valid `ProductionPlan` JSON so the full world creation, editing, and export loop remains 100% functional offline.
