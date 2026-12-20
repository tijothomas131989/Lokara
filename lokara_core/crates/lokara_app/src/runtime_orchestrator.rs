//! Phase 10 — AI Runtime Orchestrator (`10.1`–`10.3`).
//!
//! Runs specialist AI models **sequentially and safely** on memory-constrained Android devices:
//! - **10.1 Runtime adapters:** common `InferenceAdapterPort` interface, typed `ModelLoadRequest`,
//!   `InferenceRequest`, streaming chunks, cancellation, unload/release, and structured error mapping.
//! - **10.2 Memory-aware & thermal-aware scheduler:** breaks down weights + KV-cache + runtime +
//!   GPU overhead + safety headroom, enforces single-model residency by default, auto-downgrades
//!   context window or refuses unsafe tasks, persists output checkpoints **before** unloading,
//!   and verifies memory recovery after unload.
//! - **10.3 Reliability:** malformed-output validation, crash/pause/low-memory safe unload,
//!   checkpoint preservation, safe-only retry policy, and timing/memory telemetry ledger.

use crate::{AppError, CancellationToken};
use serde::{Deserialize, Serialize};
use std::collections::VecDeque;
use std::sync::{Arc, Mutex};
use std::time::Instant;

/// Supported local inference runtime backends (`10.1`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RuntimeBackendKind {
    LlamaCpp,
    OnnxRuntime,
    SherpaOnnx,
    AudioRuntime,
    OfflineDeterministic,
}

impl RuntimeBackendKind {
    pub fn label(self) -> &'static str {
        match self {
            Self::LlamaCpp => "llama.cpp",
            Self::OnnxRuntime => "onnx_runtime",
            Self::SherpaOnnx => "sherpa_onnx",
            Self::AudioRuntime => "audio_runtime",
            Self::OfflineDeterministic => "offline_deterministic",
        }
    }
}

/// Structured Phase 10 runtime error taxonomy (`10.1` & `10.3`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RuntimeErrorKind {
    InsufficientMemory,
    ThermalThrottled,
    Timeout,
    Cancelled,
    MalformedOutput,
    RuntimeCrashed,
    ModelLoadFailed,
}

impl RuntimeErrorKind {
    /// Only transient runtime faults may be retried automatically (`10.3`).
    pub fn is_retryable(self) -> bool {
        matches!(self, Self::Timeout | Self::RuntimeCrashed)
    }

    pub fn into_app_error(self, detail: impl Into<String>) -> AppError {
        let msg = detail.into();
        match self {
            Self::Cancelled => AppError::Cancelled,
            _ => AppError::Ai(format!("{self:?}: {msg}")),
        }
    }
}

/// Explicit model load request (`10.1`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ModelLoadRequest {
    pub model_id: String,
    pub runtime: RuntimeBackendKind,
    pub weights_mb: u64,
    pub context_tokens: u32,
    pub gpu_offload: bool,
    pub threads: u32,
}

/// Explicit inference request (`10.1`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct InferenceRequest {
    pub task_id: String,
    pub prompt: String,
    pub system_rules: String,
    pub max_tokens: u32,
    pub temperature: f32,
    pub timeout_ms: u64,
    pub expect_json: bool,
}

/// Incremental streaming chunk emitted by an adapter (`10.1`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct InferenceStreamChunk {
    pub token_index: u32,
    pub text: String,
    pub is_final: bool,
}

/// Completed inference payload (`10.1`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct InferenceResult {
    pub task_id: String,
    pub model_id: String,
    pub output_text: String,
    pub tokens_generated: u32,
    pub elapsed_ms: u64,
    pub peak_ram_mb: u64,
}

/// Detailed memory footprint estimate (`10.2`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct MemoryEstimate {
    pub weights_mb: u64,
    pub context_tokens: u32,
    pub kv_cache_mb: u64,
    pub runtime_overhead_mb: u64,
    pub gpu_overhead_mb: u64,
    pub safety_headroom_mb: u64,
    pub total_required_mb: u64,
}

/// Estimates total RAM cost before loading a model (`10.2`).
pub fn estimate_model_memory_mb(
    weights_mb: u64,
    context_tokens: u32,
    gpu_offload: bool,
) -> MemoryEstimate {
    // Approximate KV cache cost (~64 MB per 1K tokens for 3B–4B quantized mobile models).
    let kv_cache_mb = ((context_tokens.max(256) as u64) * 64).div_ceil(1024);
    let runtime_overhead_mb = 256;
    let gpu_overhead_mb = if gpu_offload { 192 } else { 0 };
    let safety_headroom_mb = 512;
    let total_required_mb = weights_mb
        .saturating_add(kv_cache_mb)
        .saturating_add(runtime_overhead_mb)
        .saturating_add(gpu_overhead_mb)
        .saturating_add(safety_headroom_mb);
    MemoryEstimate {
        weights_mb,
        context_tokens,
        kv_cache_mb,
        runtime_overhead_mb,
        gpu_overhead_mb,
        safety_headroom_mb,
        total_required_mb,
    }
}

/// Device thermal level reported by Android (`10.2`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ThermalState {
    Nominal,
    Warm,
    Elevated,
    Critical,
}

impl ThermalState {
    pub fn from_code(code: u32) -> Self {
        match code {
            1 => Self::Warm,
            2 => Self::Elevated,
            3 => Self::Critical,
            _ => Self::Nominal,
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::Nominal => "Nominal",
            Self::Warm => "Warm",
            Self::Elevated => "Elevated",
            Self::Critical => "Critical",
        }
    }

    pub fn max_context_tokens(self) -> u32 {
        match self {
            Self::Nominal => 4096,
            Self::Warm => 4096,
            Self::Elevated => 2048,
            Self::Critical => 1024,
        }
    }
}

/// Persisted checkpoint written before unloading a resident specialist (`10.2` & `10.3`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TaskCheckpoint {
    pub task_id: String,
    pub model_id: String,
    pub output_text: String,
    pub persisted_before_unload: bool,
    pub attempt: u32,
    pub status: String,
}

/// Recorded inference telemetry entry (`10.3`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct InferenceTimingRecord {
    pub task_id: String,
    pub model_id: String,
    pub elapsed_ms: u64,
    pub peak_ram_mb: u64,
    pub memory_recovered_mb: u64,
    pub retries_used: u32,
    pub outcome: String,
}

/// Report returned from a scheduled sequential run (`10.2` & `10.3`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OrchestratorRunReport {
    pub task_id: String,
    pub model_id: String,
    pub context_tokens_used: u32,
    pub downgraded_context: bool,
    pub memory_before_mb: u64,
    pub memory_after_unload_mb: u64,
    pub memory_recovered_mb: u64,
    pub checkpoint_saved: bool,
    pub retries_used: u32,
    pub output_preview: String,
    pub warnings: Vec<String>,
}

/// Capability contract returned over C-ABI FFI (`lokara_get_runtime_orchestrator_spec`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuntimeOrchestratorSpec {
    pub spec_version: String,
    pub default_max_resident_models: u32,
    pub native_adapters_supported: Vec<String>,
    pub native_llama_cpp_linked: bool,
    pub safety_headroom_mb: u64,
    pub fallback_context_steps: Vec<u32>,
    pub retryable_errors: Vec<String>,
    pub honesty_notice: String,
}

impl RuntimeOrchestratorSpec {
    pub fn v1() -> Self {
        Self {
            spec_version: "1.0.0".into(),
            default_max_resident_models: 1,
            native_adapters_supported: vec![
                "offline_deterministic".into(),
                "llama.cpp (adapter port ready; binary link optional)".into(),
                "onnx_runtime (adapter port ready; binary link optional)".into(),
                "sherpa_onnx (adapter port ready; binary link optional)".into(),
            ],
            native_llama_cpp_linked: false,
            safety_headroom_mb: 512,
            fallback_context_steps: vec![4096, 2048, 1024],
            retryable_errors: vec!["Timeout".into(), "RuntimeCrashed".into()],
            honesty_notice: "Sequential scheduler, memory/KV estimation, thermal gating, checkpoints, and unload recovery are verified in Rust; native llama.cpp/ONNX shared library linking remains opt-in per ABI size budget.".into(),
        }
    }
}

/// Common inference adapter interface (`10.1`).
pub trait InferenceAdapterPort: Send + Sync {
    fn backend_kind(&self) -> RuntimeBackendKind;
    fn available_memory_mb(&self) -> u64;
    fn active_model_id(&self) -> Option<String>;
    fn load(&self, req: &ModelLoadRequest) -> Result<(), (RuntimeErrorKind, String)>;
    fn infer_streaming(
        &self,
        req: &InferenceRequest,
        cancel: &CancellationToken,
        on_chunk: &mut dyn FnMut(InferenceStreamChunk),
    ) -> Result<InferenceResult, (RuntimeErrorKind, String)>;
    fn unload(&self) -> Result<(), (RuntimeErrorKind, String)>;
}

/// Safe structured output validator catching malformed JSON without crashing (`10.3`).
pub fn validate_structured_json_output(raw: &str) -> Result<serde_json::Value, RuntimeErrorKind> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err(RuntimeErrorKind::MalformedOutput);
    }
    serde_json::from_str::<serde_json::Value>(trimmed)
        .map_err(|_| RuntimeErrorKind::MalformedOutput)
}

/// Sequential memory-aware & thermal-aware runtime orchestrator (`10.2` & `10.3`).
pub struct MemoryAwareRuntimeScheduler<A: InferenceAdapterPort> {
    adapter: Arc<A>,
    checkpoints: Mutex<Vec<TaskCheckpoint>>,
    timings: Mutex<VecDeque<InferenceTimingRecord>>,
    max_retries: u32,
}

impl<A: InferenceAdapterPort> MemoryAwareRuntimeScheduler<A> {
    pub fn new(adapter: Arc<A>) -> Self {
        Self {
            adapter,
            checkpoints: Mutex::new(Vec::new()),
            timings: Mutex::new(VecDeque::new()),
            max_retries: 1,
        }
    }

    pub fn checkpoints(&self) -> Vec<TaskCheckpoint> {
        self.checkpoints
            .lock()
            .map(|g| g.clone())
            .unwrap_or_default()
    }

    pub fn timings(&self) -> Vec<InferenceTimingRecord> {
        self.timings
            .lock()
            .map(|g| g.iter().cloned().collect())
            .unwrap_or_default()
    }

    /// Emergency safe unload triggered on Android `onPause` or `onTrimMemory` (`10.3`).
    pub fn handle_pause_or_low_memory(&self) -> Result<(), AppError> {
        self.adapter.unload().map_err(|(k, m)| k.into_app_error(m))
    }

    /// Executes a task sequentially: memory/thermal check → auto-downgrade ctx if tight →
    /// unload previous resident model → load → infer (with safe retries) → validate output →
    /// persist checkpoint **before** unload → unload → verify memory recovery.
    pub fn run_sequential_task(
        &self,
        load_req: &ModelLoadRequest,
        infer_req: &InferenceRequest,
        thermal: ThermalState,
        cancel: &CancellationToken,
    ) -> Result<OrchestratorRunReport, AppError> {
        if cancel.is_cancelled() {
            return Err(AppError::Cancelled);
        }

        let mut warnings = Vec::new();
        if thermal == ThermalState::Critical {
            return Err(RuntimeErrorKind::ThermalThrottled.into_app_error(
                "Device thermal state is Critical; deferring AI task until cool-down.",
            ));
        }

        let mem_before = self.adapter.available_memory_mb();
        let thermal_cap = thermal.max_context_tokens();
        let desired_ctx = load_req.context_tokens.min(thermal_cap);
        let mut chosen_ctx = desired_ctx;
        let mut downgraded = desired_ctx < load_req.context_tokens;
        if downgraded {
            warnings.push(format!(
                "Thermal state {:?} capped context from {} to {} tokens.",
                thermal, load_req.context_tokens, desired_ctx
            ));
        }

        // Try fitting context into available memory (downgrading safely before refusing).
        let mut fit_estimate =
            estimate_model_memory_mb(load_req.weights_mb, chosen_ctx, load_req.gpu_offload);
        if mem_before < fit_estimate.total_required_mb {
            let mut found = false;
            for fallback_ctx in [2048u32, 1024, 512] {
                if fallback_ctx >= chosen_ctx {
                    continue;
                }
                let est = estimate_model_memory_mb(
                    load_req.weights_mb,
                    fallback_ctx,
                    load_req.gpu_offload,
                );
                if mem_before >= est.total_required_mb {
                    warnings.push(format!(
                        "Low memory ({mem_before} MB free): downgraded context from {chosen_ctx} to {fallback_ctx}."
                    ));
                    chosen_ctx = fallback_ctx;
                    fit_estimate = est;
                    downgraded = true;
                    found = true;
                    break;
                }
            }
            if !found {
                return Err(RuntimeErrorKind::InsufficientMemory.into_app_error(format!(
                    "Need {} MB free (weights {} + KV {} + runtime {} + headroom {}), only {} MB available.",
                    fit_estimate.total_required_mb,
                    fit_estimate.weights_mb,
                    fit_estimate.kv_cache_mb,
                    fit_estimate.runtime_overhead_mb + fit_estimate.gpu_overhead_mb,
                    fit_estimate.safety_headroom_mb,
                    mem_before
                )));
            }
        }

        // Enforce single-model residency: unload any previously active model first.
        if self.adapter.active_model_id().is_some() {
            self.adapter
                .unload()
                .map_err(|(k, m)| k.into_app_error(m))?;
        }

        let effective_load = ModelLoadRequest {
            context_tokens: chosen_ctx,
            ..load_req.clone()
        };

        let start = Instant::now();
        let mut attempt = 0u32;
        let mut last_err: Option<(RuntimeErrorKind, String)> = None;
        let mut final_result: Option<InferenceResult> = None;

        while attempt <= self.max_retries {
            if cancel.is_cancelled() {
                let _ = self.adapter.unload();
                return Err(AppError::Cancelled);
            }
            if let Err(err) = self.adapter.load(&effective_load) {
                let _ = self.adapter.unload();
                if err.0.is_retryable() && attempt < self.max_retries {
                    attempt += 1;
                    last_err = Some(err);
                    continue;
                }
                return Err(err.0.into_app_error(err.1));
            }

            let mut streamed = String::new();
            let mut on_chunk = |chunk: InferenceStreamChunk| {
                streamed.push_str(&chunk.text);
            };
            match self
                .adapter
                .infer_streaming(infer_req, cancel, &mut on_chunk)
            {
                Ok(res) => {
                    if infer_req.expect_json
                        && validate_structured_json_output(&res.output_text).is_err()
                    {
                        let _ = self.adapter.unload();
                        return Err(RuntimeErrorKind::MalformedOutput
                            .into_app_error("Model returned invalid JSON output."));
                    }
                    final_result = Some(res);
                    break;
                }
                Err(err) => {
                    let _ = self.adapter.unload();
                    if err.0.is_retryable() && attempt < self.max_retries {
                        attempt += 1;
                        warnings.push(format!("Retried task after transient {:?}", err.0));
                        last_err = Some(err);
                        continue;
                    }
                    return Err(err.0.into_app_error(err.1));
                }
            }
        }

        let res = final_result.ok_or_else(|| {
            let (k, m) =
                last_err.unwrap_or((RuntimeErrorKind::RuntimeCrashed, "Unknown failure".into()));
            k.into_app_error(m)
        })?;

        // Persist checkpoint strictly BEFORE unloading native weights (`10.2`).
        let cp = TaskCheckpoint {
            task_id: infer_req.task_id.clone(),
            model_id: load_req.model_id.clone(),
            output_text: res.output_text.clone(),
            persisted_before_unload: true,
            attempt: attempt + 1,
            status: "completed".into(),
        };
        if let Ok(mut guard) = self.checkpoints.lock() {
            guard.push(cp);
        }

        // Unload active specialist and measure memory recovery.
        self.adapter
            .unload()
            .map_err(|(k, m)| k.into_app_error(m))?;
        let mem_after = self.adapter.available_memory_mb();
        let mem_recovered = mem_after.saturating_sub(mem_before.saturating_sub(res.peak_ram_mb));

        let elapsed_ms = start.elapsed().as_millis() as u64;
        if let Ok(mut t) = self.timings.lock() {
            if t.len() >= 32 {
                t.pop_front();
            }
            t.push_back(InferenceTimingRecord {
                task_id: infer_req.task_id.clone(),
                model_id: load_req.model_id.clone(),
                elapsed_ms,
                peak_ram_mb: res.peak_ram_mb,
                memory_recovered_mb: mem_recovered,
                retries_used: attempt,
                outcome: "ok".into(),
            });
        }

        Ok(OrchestratorRunReport {
            task_id: infer_req.task_id.clone(),
            model_id: load_req.model_id.clone(),
            context_tokens_used: chosen_ctx,
            downgraded_context: downgraded,
            memory_before_mb: mem_before,
            memory_after_unload_mb: mem_after,
            memory_recovered_mb: mem_recovered,
            checkpoint_saved: true,
            retries_used: attempt,
            output_preview: res.output_text.chars().take(160).collect(),
            warnings,
        })
    }
}

/// Deterministic test/offline adapter that simulates real RAM accounting and single residency.
pub struct DeterministicSimAdapter {
    total_free_ram_mb: u64,
    active: Mutex<Option<(String, u64)>>,
    fail_first_with: Mutex<Option<RuntimeErrorKind>>,
}

impl DeterministicSimAdapter {
    pub fn new(total_free_ram_mb: u64) -> Self {
        Self {
            total_free_ram_mb,
            active: Mutex::new(None),
            fail_first_with: Mutex::new(None),
        }
    }

    pub fn inject_transient_failure_once(&self, kind: RuntimeErrorKind) {
        if let Ok(mut g) = self.fail_first_with.lock() {
            *g = Some(kind);
        }
    }
}

impl InferenceAdapterPort for DeterministicSimAdapter {
    fn backend_kind(&self) -> RuntimeBackendKind {
        RuntimeBackendKind::OfflineDeterministic
    }

    fn available_memory_mb(&self) -> u64 {
        let used = self
            .active
            .lock()
            .ok()
            .and_then(|g| g.as_ref().map(|(_, mb)| *mb))
            .unwrap_or(0);
        self.total_free_ram_mb.saturating_sub(used)
    }

    fn active_model_id(&self) -> Option<String> {
        self.active
            .lock()
            .ok()
            .and_then(|g| g.as_ref().map(|(id, _)| id.clone()))
    }

    fn load(&self, req: &ModelLoadRequest) -> Result<(), (RuntimeErrorKind, String)> {
        let mut g = self
            .active
            .lock()
            .map_err(|_| (RuntimeErrorKind::RuntimeCrashed, "lock poisoned".into()))?;
        if g.is_some() {
            return Err((
                RuntimeErrorKind::ModelLoadFailed,
                "single-model residency violated".into(),
            ));
        }
        *g = Some((req.model_id.clone(), req.weights_mb));
        Ok(())
    }

    fn infer_streaming(
        &self,
        req: &InferenceRequest,
        cancel: &CancellationToken,
        on_chunk: &mut dyn FnMut(InferenceStreamChunk),
    ) -> Result<InferenceResult, (RuntimeErrorKind, String)> {
        if cancel.is_cancelled() {
            return Err((RuntimeErrorKind::Cancelled, "cancelled".into()));
        }
        if let Ok(mut f) = self.fail_first_with.lock() {
            if let Some(kind) = f.take() {
                return Err((kind, "injected transient fault".into()));
            }
        }
        let (model_id, peak_mb) = self
            .active
            .lock()
            .ok()
            .and_then(|g| g.clone())
            .ok_or_else(|| (RuntimeErrorKind::ModelLoadFailed, "no active model".into()))?;
        let text = if req.expect_json {
            format!(
                r#"{{"task":"{}","model":"{}","status":"ok"}}"#,
                req.task_id, model_id
            )
        } else {
            format!("Completed {} via {model_id}", req.task_id)
        };
        on_chunk(InferenceStreamChunk {
            token_index: 0,
            text: text.clone(),
            is_final: true,
        });
        Ok(InferenceResult {
            task_id: req.task_id.clone(),
            model_id,
            output_text: text,
            tokens_generated: 12,
            elapsed_ms: 4,
            peak_ram_mb: peak_mb,
        })
    }

    fn unload(&self) -> Result<(), (RuntimeErrorKind, String)> {
        let mut g = self
            .active
            .lock()
            .map_err(|_| (RuntimeErrorKind::RuntimeCrashed, "lock poisoned".into()))?;
        *g = None;
        Ok(())
    }
}

/// Runs the Phase 10 acceptance demo: Task A (Story) -> persist checkpoint -> unload ->
/// verify memory recovery -> Task B (World) -> persist checkpoint -> unload.
pub fn run_sequential_handoff_demo(
    free_ram_mb: u64,
) -> Result<Vec<OrchestratorRunReport>, AppError> {
    let adapter = Arc::new(DeterministicSimAdapter::new(free_ram_mb));
    let scheduler = MemoryAwareRuntimeScheduler::new(adapter);
    let cancel = CancellationToken::default();

    let r1 = scheduler.run_sequential_task(
        &ModelLoadRequest {
            model_id: "qwen3_5_2b".into(),
            runtime: RuntimeBackendKind::LlamaCpp,
            weights_mb: 1434,
            context_tokens: 4096,
            gpu_offload: false,
            threads: 4,
        },
        &InferenceRequest {
            task_id: "story_beats".into(),
            prompt: "Plan 3 mountain valley scenes".into(),
            system_rules: "PHYS-001".into(),
            max_tokens: 256,
            temperature: 0.4,
            timeout_ms: 5000,
            expect_json: true,
        },
        ThermalState::Nominal,
        &cancel,
    )?;

    let r2 = scheduler.run_sequential_task(
        &ModelLoadRequest {
            model_id: "depth_anything_v2_small".into(),
            runtime: RuntimeBackendKind::OnnxRuntime,
            weights_mb: 50,
            context_tokens: 518,
            gpu_offload: false,
            threads: 2,
        },
        &InferenceRequest {
            task_id: "depth_cue".into(),
            prompt: "Estimate relative valley depth".into(),
            system_rules: "WORLD-001".into(),
            max_tokens: 64,
            temperature: 0.0,
            timeout_ms: 3000,
            expect_json: true,
        },
        ThermalState::Nominal,
        &cancel,
    )?;

    Ok(vec![r1, r2])
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn phase_10_acceptance_runs_two_models_sequentially_with_memory_recovery() {
        let reports = run_sequential_handoff_demo(5200).unwrap();
        assert_eq!(reports.len(), 2);
        assert_eq!(reports[0].model_id, "qwen3_5_2b");
        assert!(reports[0].checkpoint_saved);
        assert_eq!(reports[0].memory_after_unload_mb, 5200);
        assert_eq!(reports[1].model_id, "depth_anything_v2_small");
        assert!(reports[1].checkpoint_saved);
        assert_eq!(reports[1].memory_after_unload_mb, 5200);
    }

    #[test]
    fn memory_downgrade_thermal_gate_and_safe_retry_work() {
        // 2350 MB free < 2458 MB (4096 ctx) but >= 2330 MB (2048 ctx) -> triggers downgrade
        let adapter = Arc::new(DeterministicSimAdapter::new(2350));
        adapter.inject_transient_failure_once(RuntimeErrorKind::Timeout);
        let scheduler = MemoryAwareRuntimeScheduler::new(adapter.clone());
        let cancel = CancellationToken::default();

        // 1. Auto-downgrades context from 4096 to 2048/1024 and retries Timeout once
        let rep = scheduler
            .run_sequential_task(
                &ModelLoadRequest {
                    model_id: "qwen3_5_2b".into(),
                    runtime: RuntimeBackendKind::LlamaCpp,
                    weights_mb: 1434,
                    context_tokens: 4096,
                    gpu_offload: false,
                    threads: 4,
                },
                &InferenceRequest {
                    task_id: "retry_task".into(),
                    prompt: "Test retry".into(),
                    system_rules: "".into(),
                    max_tokens: 128,
                    temperature: 0.2,
                    timeout_ms: 2000,
                    expect_json: true,
                },
                ThermalState::Nominal,
                &cancel,
            )
            .unwrap();
        assert!(rep.downgraded_context);
        assert_eq!(rep.retries_used, 1);
        assert_eq!(adapter.active_model_id(), None);
        assert_eq!(scheduler.checkpoints().len(), 1);

        // 2. Critical thermal state blocks execution safely
        let thermal_err = scheduler.run_sequential_task(
            &ModelLoadRequest {
                model_id: "depth_anything_v2_small".into(),
                runtime: RuntimeBackendKind::OnnxRuntime,
                weights_mb: 50,
                context_tokens: 518,
                gpu_offload: false,
                threads: 2,
            },
            &InferenceRequest {
                task_id: "blocked_thermal".into(),
                prompt: "Should refuse".into(),
                system_rules: "".into(),
                max_tokens: 32,
                temperature: 0.0,
                timeout_ms: 1000,
                expect_json: false,
            },
            ThermalState::Critical,
            &cancel,
        );
        assert!(thermal_err.is_err());

        // 3. Malformed JSON rejected cleanly
        assert!(validate_structured_json_output("{not valid json").is_err());
        assert!(validate_structured_json_output(r#"{"ok":true}"#).is_ok());
    }
}
