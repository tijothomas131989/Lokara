//! Phase 1.3 Cancellation Token Registry, Progress Event Bridge & Logging Policy.

use lokara_app::CancellationToken;
use lokara_domain::diagnostics_model::sanitize_diagnostic_text;
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, VecDeque};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Mutex;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct BridgeProgressEvent {
    pub task_id: u64,
    pub operation: String,
    pub stage: String,
    pub progress: f32,
    pub message: String,
    pub cancelled: bool,
    pub finished: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct LoggingPolicySnapshot {
    pub build_profile: String,
    pub min_level: String,
    pub pii_scrubbed: bool,
    pub recent_logs: Vec<String>,
}

/// Manages active FFI cancellation handles & progress state snapshots (`1.3.6` & `1.3.7`).
pub struct BridgeTaskRegistry {
    next_id: AtomicU64,
    tasks: Mutex<HashMap<u64, (CancellationToken, BridgeProgressEvent)>>,
}

impl Default for BridgeTaskRegistry {
    fn default() -> Self {
        Self {
            next_id: AtomicU64::new(1),
            tasks: Mutex::new(HashMap::new()),
        }
    }
}

impl BridgeTaskRegistry {
    pub fn begin_task(&self, operation: &str) -> (u64, CancellationToken, BridgeProgressEvent) {
        let id = self.next_id.fetch_add(1, Ordering::SeqCst);
        let token = CancellationToken::default();
        let ev = BridgeProgressEvent {
            task_id: id,
            operation: operation.to_string(),
            stage: "started".into(),
            progress: 0.0,
            message: format!("Started {operation}"),
            cancelled: false,
            finished: false,
        };
        if let Ok(mut guard) = self.tasks.lock() {
            guard.insert(id, (token.clone(), ev.clone()));
            if guard.len() > 64 {
                if let Some(oldest_finished) =
                    guard.iter().find(|(_, (_, e))| e.finished).map(|(k, _)| *k)
                {
                    guard.remove(&oldest_finished);
                }
            }
        }
        (id, token, ev)
    }

    pub fn update_task(&self, task_id: u64, stage: &str, progress: f32, message: &str) {
        if let Ok(mut guard) = self.tasks.lock() {
            if let Some((tok, ev)) = guard.get_mut(&task_id) {
                ev.stage = stage.to_string();
                ev.progress = progress.clamp(0.0, 1.0);
                ev.message = message.to_string();
                ev.cancelled = tok.is_cancelled();
                ev.finished = progress >= 1.0 || ev.cancelled;
            }
        }
    }

    pub fn cancel_task(&self, task_id: u64) -> Option<BridgeProgressEvent> {
        let mut guard = self.tasks.lock().ok()?;
        let (tok, ev) = guard.get_mut(&task_id)?;
        tok.cancel();
        ev.cancelled = true;
        ev.finished = true;
        ev.stage = "cancelled".into();
        ev.message = format!("Cancelled {}", ev.operation);
        Some(ev.clone())
    }

    pub fn poll_task(&self, task_id: u64) -> Option<BridgeProgressEvent> {
        let guard = self.tasks.lock().ok()?;
        guard.get(&task_id).map(|(_, ev)| ev.clone())
    }
}

/// Bounded log buffer enforcing Debug vs Release PII-scrubbed logging (`1.3.9`).
pub struct LogRingBuffer {
    entries: Mutex<VecDeque<String>>,
    max_entries: usize,
}

impl Default for LogRingBuffer {
    fn default() -> Self {
        Self {
            entries: Mutex::new(VecDeque::with_capacity(64)),
            max_entries: 64,
        }
    }
}

impl LogRingBuffer {
    pub fn record(&self, level: &str, tag: &str, message: &str) {
        let is_debug = cfg!(debug_assertions);
        if !is_debug && level == "DEBUG" {
            return;
        }
        let clean_msg = sanitize_diagnostic_text(message);
        let formatted = format!("[{level}] {tag}: {clean_msg}");
        if let Ok(mut guard) = self.entries.lock() {
            if guard.len() >= self.max_entries {
                guard.pop_front();
            }
            guard.push_back(formatted);
        }
    }

    pub fn snapshot(&self) -> LoggingPolicySnapshot {
        let is_debug = cfg!(debug_assertions);
        let recent_logs = self
            .entries
            .lock()
            .map(|g| g.iter().cloned().collect())
            .unwrap_or_default();
        LoggingPolicySnapshot {
            build_profile: if is_debug { "debug" } else { "release" }.into(),
            min_level: if is_debug { "DEBUG" } else { "INFO_SANITIZED" }.into(),
            pii_scrubbed: true,
            recent_logs,
        }
    }
}
