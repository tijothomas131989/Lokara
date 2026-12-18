//! Phase 3.7 — Safe Execution Model for declarative `WORLD_LOGIC_MASTER.md` rules.
//!
//! Security boundary:
//! - Pure declarative math, comparison, min/max & logical AND AST (`ExprNode`).
//! - NO `unsafe` code, NO shell, NO filesystem, NO network, NO native plugin execution.
//! - Step-bounded, depth-bounded, node-bounded, size-bounded, and timeout-bounded execution.
//! - All 11 allowlisted operations bind exclusively to reviewed Rust functions in this module.

use super::{EvalValue, ExprNode, LogicDomainError};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::time::Instant;
use thiserror::Error;

/// Structured errors returned by the Phase 3.7 safe execution sandbox.
#[derive(Debug, Error, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum SafeExecError {
    #[error("security violation: forbidden token '{token}' detected in rule expression")]
    ForbiddenExecutionToken { token: String },
    #[error("operation '{0}' is not in the reviewed Rust allowlist")]
    DisallowedOperation(String),
    #[error("expression exceeds max length ({len} > {max} bytes)")]
    ExpressionTooLong { len: usize, max: usize },
    #[error("AST depth limit exceeded ({depth} > {max})")]
    DepthLimitExceeded { depth: usize, max: usize },
    #[error("AST node limit exceeded ({nodes} > {max})")]
    NodeLimitExceeded { nodes: usize, max: usize },
    #[error("evaluation step budget exceeded ({steps} > {max})")]
    StepBudgetExceeded { steps: usize, max: usize },
    #[error("variable count exceeded ({count} > {max})")]
    VariableLimitExceeded { count: usize, max: usize },
    #[error("evaluation timeout exceeded ({elapsed_us}us > {max_us}us)")]
    TimeoutExceeded { elapsed_us: u64, max_us: u64 },
    #[error("incompatible unit conversion from '{from}' to '{to}'")]
    IncompatibleUnits { from: String, to: String },
    #[error("type mismatch for '{port}': expected {expected}, got {actual}")]
    TypeMismatch {
        port: String,
        expected: String,
        actual: String,
    },
    #[error("value {value} for '{port}' is outside safe bounds [{min}..{max}]")]
    OutOfBounds {
        port: String,
        value: String,
        min: String,
        max: String,
    },
    #[error("new algorithm request rejected from declarative rule sandbox: {0}")]
    NewAlgorithmRequestRejected(String),
    #[error("invalid expression: {0}")]
    InvalidExpression(String),
}

impl From<LogicDomainError> for SafeExecError {
    fn from(err: LogicDomainError) -> Self {
        match err {
            LogicDomainError::EvaluationLimitExceeded => {
                Self::DepthLimitExceeded { depth: 65, max: 64 }
            }
            LogicDomainError::DisallowedOperation(op) => Self::DisallowedOperation(op),
            other => Self::InvalidExpression(other.to_string()),
        }
    }
}

/// Phase 3.7.5–3.7.6 enforceable evaluation and mobile resource limits.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExecutionLimits {
    pub max_ast_depth: usize,
    pub max_ast_nodes: usize,
    pub max_steps: usize,
    pub max_expr_bytes: usize,
    pub max_vars: usize,
    pub max_duration_us: u64,
}

impl ExecutionLimits {
    pub fn default_mobile() -> Self {
        Self {
            max_ast_depth: 64,
            max_ast_nodes: 256,
            max_steps: 512,
            max_expr_bytes: 512,
            max_vars: 64,
            max_duration_us: 2_000,
        }
    }
}

impl Default for ExecutionLimits {
    fn default() -> Self {
        Self::default_mobile()
    }
}

/// Phase 3.7.3 typed input or output port specification for an allowlisted operation.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TypedPortSpec {
    pub name: String,
    pub value_type: String,
    pub unit: String,
    pub min_value: Option<f64>,
    pub max_value: Option<f64>,
}

/// Phase 3.7.2 & 3.7.8 catalog entry mapping an allowlisted `op_id` to a reviewed Rust function.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AllowlistedOperationSpec {
    pub op_id: String,
    pub rust_binding: String,
    pub category: String,
    pub description: String,
    pub inputs: Vec<TypedPortSpec>,
    pub output: TypedPortSpec,
    pub unit_conversion_note: String,
    pub reviewed_by: String,
    pub is_configuration_only: bool,
}

/// Complete allowlisted execution model contract surfaced to Flutter & diagnostics.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SafeExecutionSpec {
    pub limits: ExecutionLimits,
    pub forbidden_capabilities: Vec<String>,
    pub supported_unit_conversions: Vec<String>,
    pub operations: Vec<AllowlistedOperationSpec>,
}

/// Phase 3.7.9 distinguishes declarative configuration rules from new algorithm requests.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RuleRequestKind {
    ConfigurationRule,
    NewAlgorithmRequest,
}

/// Result of classifying whether a rule belongs in `WORLD_LOGIC_MASTER.md` or Rust engine code.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleRequestClassification {
    pub kind: RuleRequestKind,
    pub is_allowlisted_op: bool,
    pub matched_triggers: Vec<String>,
    pub guidance: String,
}

/// Input payload for executing a rule expression inside the Phase 3.7 safe sandbox.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SafeExecutionRequest {
    pub op_id: String,
    pub expr: String,
    #[serde(default)]
    pub explanation: String,
    #[serde(default)]
    pub inputs: HashMap<String, serde_json::Value>,
    #[serde(default)]
    pub input_units: HashMap<String, String>,
}

/// Output payload returned by `execute_allowlisted_operation`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SafeExecutionResult {
    pub allowed: bool,
    pub op_id: String,
    pub rust_binding: Option<String>,
    pub classification: RuleRequestClassification,
    pub output_value: Option<serde_json::Value>,
    pub output_unit: Option<String>,
    pub output_type: Option<String>,
    pub ast_depth: usize,
    pub ast_nodes: usize,
    pub steps_used: usize,
    pub elapsed_us: u64,
    pub unit_conversions_applied: Vec<String>,
    pub error: Option<String>,
    pub summary: String,
}

const FORBIDDEN_EXECUTION_PATTERNS: [&str; 25] = [
    "std::process",
    "command::new",
    "shell",
    "system(",
    "exec(",
    "eval(",
    "spawn(",
    "std::fs",
    "fs::",
    "file::",
    "open(",
    "read_to_string",
    "write_all",
    "remove_file",
    "unsafe",
    "extern ",
    "dlopen",
    "loadlibrary",
    "syscall",
    "ptr::",
    "transmute",
    "http://",
    "https://",
    "tcpstream",
    "udpsocket",
];

const CODE_SYNTAX_TRIGGERS: [&str; 7] = [
    "for ", "while ", "loop ", "fn ", "def ", "class ", "import ",
];

const ALGORITHM_DOMAIN_TRIGGERS: [&str; 7] = [
    "shader",
    "kernel",
    "raytrace",
    "custom_solver",
    "neural",
    "fluid_cfd",
    "plugin",
];

/// Phase 3.7.7 rejects shell, filesystem, network, and native-code patterns before AST parsing.
pub fn inspect_expression_security(expr: &str) -> Result<(), SafeExecError> {
    if expr.contains(';') || expr.contains('`') || expr.contains('$') {
        let token = if expr.contains(';') {
            ";"
        } else if expr.contains('`') {
            "`"
        } else {
            "$"
        };
        return Err(SafeExecError::ForbiddenExecutionToken {
            token: token.to_string(),
        });
    }
    let lower = expr.to_ascii_lowercase();
    for pattern in FORBIDDEN_EXECUTION_PATTERNS {
        if lower.contains(pattern) {
            return Err(SafeExecError::ForbiddenExecutionToken {
                token: pattern.to_string(),
            });
        }
    }
    Ok(())
}

/// Phase 3.7.9 distinguishes safe configuration rules from new algorithm requests.
pub fn classify_rule_request(
    op_id: &str,
    expr: &str,
    explanation: &str,
) -> RuleRequestClassification {
    let is_allowlisted = lookup_allowlisted_operation(op_id).is_some();
    let expr_lower = expr.to_ascii_lowercase();
    let combined = format!("{expr} {explanation}").to_ascii_lowercase();
    let mut matched = Vec::new();
    for trig in CODE_SYNTAX_TRIGGERS {
        if expr_lower.contains(trig) {
            matched.push(trig.trim().to_string());
        }
    }
    for trig in ALGORITHM_DOMAIN_TRIGGERS {
        if combined.contains(trig) {
            matched.push(trig.trim().to_string());
        }
    }
    if is_allowlisted && matched.is_empty() {
        RuleRequestClassification {
            kind: RuleRequestKind::ConfigurationRule,
            is_allowlisted_op: true,
            matched_triggers: Vec::new(),
            guidance:
                "Safe declarative configuration rule bound to a reviewed Rust implementation."
                    .into(),
        }
    } else {
        let reason = if !is_allowlisted {
            format!("operation '{op_id}' is not in the reviewed allowlist")
        } else {
            format!(
                "detected algorithmic/code trigger(s): {}",
                matched.join(", ")
            )
        };
        RuleRequestClassification {
            kind: RuleRequestKind::NewAlgorithmRequest,
            is_allowlisted_op: is_allowlisted,
            matched_triggers: matched,
            guidance: format!(
                "New algorithm request ({reason}). Implement and review this in Rust engine crates rather than WORLD_LOGIC_MASTER.md."
            ),
        }
    }
}

/// Phase 3.7.4 converts compatible physical units deterministically.
pub fn convert_unit(value: f64, from_unit: &str, to_unit: &str) -> Result<f64, SafeExecError> {
    if !value.is_finite() {
        return Err(SafeExecError::InvalidExpression(
            "non-finite number in unit conversion".into(),
        ));
    }
    if from_unit == to_unit {
        return Ok(value);
    }
    match (from_unit, to_unit) {
        ("mm", "m") => Ok(value / 1000.0),
        ("m", "mm") => Ok(value * 1000.0),
        ("cm", "m") => Ok(value / 100.0),
        ("m", "cm") => Ok(value * 100.0),
        ("deg", "rad") => Ok(value.to_radians()),
        ("rad", "deg") => Ok(value.to_degrees()),
        ("km/h", "m/s") => Ok(value / 3.6),
        ("m/s", "km/h") => Ok(value * 3.6),
        _ => Err(SafeExecError::IncompatibleUnits {
            from: from_unit.to_string(),
            to: to_unit.to_string(),
        }),
    }
}

/// Returns the complete catalog of 11 reviewed Rust operation bindings (Phase 3.7.2 & 3.7.8).
pub fn allowlisted_operations() -> Vec<AllowlistedOperationSpec> {
    vec![
        AllowlistedOperationSpec {
            op_id: "physics.set_gravity_y".into(),
            rust_binding: "lokara_domain::logic::safe_exec::exec_set_gravity_y".into(),
            category: "physics".into(),
            description: "Sets world vertical gravitational acceleration along -Y.".into(),
            inputs: vec![TypedPortSpec {
                name: "gravity_y".into(),
                value_type: "float".into(),
                unit: "m/s^2".into(),
                min_value: Some(-25.0),
                max_value: Some(0.0),
            }],
            output: TypedPortSpec {
                name: "gravity_y".into(),
                value_type: "float".into(),
                unit: "m/s^2".into(),
                min_value: Some(-25.0),
                max_value: Some(0.0),
            },
            unit_conversion_note: "Canonical SI m/s^2.".into(),
            reviewed_by: "lokara_core_v1".into(),
            is_configuration_only: true,
        },
        AllowlistedOperationSpec {
            op_id: "scatter.allow_vegetation".into(),
            rust_binding: "lokara_domain::logic::safe_exec::exec_allow_vegetation".into(),
            category: "vegetation".into(),
            description: "Gates vegetation placement against terrain slope.".into(),
            inputs: vec![TypedPortSpec {
                name: "terrain.slope_deg".into(),
                value_type: "float".into(),
                unit: "deg".into(),
                min_value: Some(0.0),
                max_value: Some(90.0),
            }],
            output: TypedPortSpec {
                name: "allow".into(),
                value_type: "bool".into(),
                unit: "bool".into(),
                min_value: None,
                max_value: None,
            },
            unit_conversion_note: "Accepts deg or rad (auto-converted to deg).".into(),
            reviewed_by: "lokara_core_v1".into(),
            is_configuration_only: true,
        },
        AllowlistedOperationSpec {
            op_id: "terrain.clamp_slope".into(),
            rust_binding: "lokara_domain::logic::safe_exec::exec_clamp_slope".into(),
            category: "terrain".into(),
            description: "Clamps ridge slopes to prevent UV stretching.".into(),
            inputs: vec![TypedPortSpec {
                name: "terrain.slope_deg".into(),
                value_type: "float".into(),
                unit: "deg".into(),
                min_value: Some(0.0),
                max_value: Some(90.0),
            }],
            output: TypedPortSpec {
                name: "clamped_slope_deg".into(),
                value_type: "float".into(),
                unit: "deg".into(),
                min_value: Some(0.0),
                max_value: Some(90.0),
            },
            unit_conversion_note: "Accepts deg or rad (auto-converted to deg).".into(),
            reviewed_by: "lokara_core_v1".into(),
            is_configuration_only: true,
        },
        AllowlistedOperationSpec {
            op_id: "water.validate_downhill".into(),
            rust_binding: "lokara_domain::logic::safe_exec::exec_validate_downhill".into(),
            category: "water".into(),
            description: "Checks that river start elevation exceeds end elevation.".into(),
            inputs: vec![
                TypedPortSpec {
                    name: "elevation_start".into(),
                    value_type: "float".into(),
                    unit: "m".into(),
                    min_value: Some(-500.0),
                    max_value: Some(9000.0),
                },
                TypedPortSpec {
                    name: "elevation_end".into(),
                    value_type: "float".into(),
                    unit: "m".into(),
                    min_value: Some(-500.0),
                    max_value: Some(9000.0),
                },
            ],
            output: TypedPortSpec {
                name: "is_downhill".into(),
                value_type: "bool".into(),
                unit: "bool".into(),
                min_value: None,
                max_value: None,
            },
            unit_conversion_note: "Accepts m, cm, or mm (auto-converted to m).".into(),
            reviewed_by: "lokara_core_v1".into(),
            is_configuration_only: true,
        },
        AllowlistedOperationSpec {
            op_id: "camera.enforce_clearance".into(),
            rust_binding: "lokara_domain::logic::safe_exec::exec_enforce_clearance".into(),
            category: "cinematography".into(),
            description: "Ensures camera stays safely above terrain height.".into(),
            inputs: vec![
                TypedPortSpec {
                    name: "camera_y".into(),
                    value_type: "float".into(),
                    unit: "m".into(),
                    min_value: Some(-100.0),
                    max_value: Some(5000.0),
                },
                TypedPortSpec {
                    name: "terrain_y".into(),
                    value_type: "float".into(),
                    unit: "m".into(),
                    min_value: Some(-100.0),
                    max_value: Some(5000.0),
                },
            ],
            output: TypedPortSpec {
                name: "safe_camera_y".into(),
                value_type: "float".into(),
                unit: "m".into(),
                min_value: Some(-100.0),
                max_value: Some(5000.0),
            },
            unit_conversion_note: "Accepts m, cm, or mm (auto-converted to m).".into(),
            reviewed_by: "lokara_core_v1".into(),
            is_configuration_only: true,
        },
        AllowlistedOperationSpec {
            op_id: "camera.fov_bounds".into(),
            rust_binding: "lokara_domain::logic::safe_exec::exec_fov_bounds".into(),
            category: "cinematography".into(),
            description: "Clamps camera vertical FOV to undistorted lens bounds.".into(),
            inputs: vec![TypedPortSpec {
                name: "camera.fov_deg".into(),
                value_type: "float".into(),
                unit: "deg".into(),
                min_value: Some(10.0),
                max_value: Some(120.0),
            }],
            output: TypedPortSpec {
                name: "fov_deg".into(),
                value_type: "float".into(),
                unit: "deg".into(),
                min_value: Some(10.0),
                max_value: Some(120.0),
            },
            unit_conversion_note: "Accepts deg or rad (auto-converted to deg).".into(),
            reviewed_by: "lokara_core_v1".into(),
            is_configuration_only: true,
        },
        AllowlistedOperationSpec {
            op_id: "character.ground_snap".into(),
            rust_binding: "lokara_domain::logic::safe_exec::exec_ground_snap".into(),
            category: "character".into(),
            description: "Caps locomotion speed to reduce foot sliding.".into(),
            inputs: vec![TypedPortSpec {
                name: "character.speed_mps".into(),
                value_type: "float".into(),
                unit: "m/s".into(),
                min_value: Some(0.0),
                max_value: Some(30.0),
            }],
            output: TypedPortSpec {
                name: "speed_mps".into(),
                value_type: "float".into(),
                unit: "m/s".into(),
                min_value: Some(0.0),
                max_value: Some(30.0),
            },
            unit_conversion_note: "Accepts m/s or km/h (auto-converted to m/s).".into(),
            reviewed_by: "lokara_core_v1".into(),
            is_configuration_only: true,
        },
        AllowlistedOperationSpec {
            op_id: "lighting.sun_elevation".into(),
            rust_binding: "lokara_domain::logic::safe_exec::exec_sun_elevation".into(),
            category: "lighting".into(),
            description: "Clamps minimum solar elevation angle for readable relief.".into(),
            inputs: vec![TypedPortSpec {
                name: "sun_elevation_deg".into(),
                value_type: "float".into(),
                unit: "deg".into(),
                min_value: Some(0.0),
                max_value: Some(90.0),
            }],
            output: TypedPortSpec {
                name: "sun_elevation_deg".into(),
                value_type: "float".into(),
                unit: "deg".into(),
                min_value: Some(0.0),
                max_value: Some(90.0),
            },
            unit_conversion_note: "Accepts deg or rad (auto-converted to deg).".into(),
            reviewed_by: "lokara_core_v1".into(),
            is_configuration_only: true,
        },
        AllowlistedOperationSpec {
            op_id: "weather.mist_density".into(),
            rust_binding: "lokara_domain::logic::safe_exec::exec_mist_density".into(),
            category: "weather".into(),
            description: "Clamps valley mist density ratio to keep heroes readable.".into(),
            inputs: vec![TypedPortSpec {
                name: "mist_density".into(),
                value_type: "float".into(),
                unit: "ratio".into(),
                min_value: Some(0.0),
                max_value: Some(1.0),
            }],
            output: TypedPortSpec {
                name: "mist_density".into(),
                value_type: "float".into(),
                unit: "ratio".into(),
                min_value: Some(0.0),
                max_value: Some(1.0),
            },
            unit_conversion_note: "Dimensionless ratio in [0.0..1.0].".into(),
            reviewed_by: "lokara_core_v1".into(),
            is_configuration_only: true,
        },
        AllowlistedOperationSpec {
            op_id: "perf.lod_budget".into(),
            rust_binding: "lokara_domain::logic::safe_exec::exec_lod_budget".into(),
            category: "performance".into(),
            description: "Clamps LOD scale factor under mobile RAM/thermal pressure.".into(),
            inputs: vec![TypedPortSpec {
                name: "lod_scale".into(),
                value_type: "float".into(),
                unit: "ratio".into(),
                min_value: Some(0.1),
                max_value: Some(1.0),
            }],
            output: TypedPortSpec {
                name: "lod_scale".into(),
                value_type: "float".into(),
                unit: "ratio".into(),
                min_value: Some(0.1),
                max_value: Some(1.0),
            },
            unit_conversion_note: "Dimensionless ratio in [0.1..1.0].".into(),
            reviewed_by: "lokara_core_v1".into(),
            is_configuration_only: true,
        },
        AllowlistedOperationSpec {
            op_id: "mesh.validate_printable".into(),
            rust_binding: "lokara_domain::logic::safe_exec::exec_validate_printable".into(),
            category: "export_print".into(),
            description: "Verifies manifold watertightness and minimum wall thickness.".into(),
            inputs: vec![
                TypedPortSpec {
                    name: "is_watertight".into(),
                    value_type: "bool".into(),
                    unit: "bool".into(),
                    min_value: None,
                    max_value: None,
                },
                TypedPortSpec {
                    name: "is_manifold".into(),
                    value_type: "bool".into(),
                    unit: "bool".into(),
                    min_value: None,
                    max_value: None,
                },
                TypedPortSpec {
                    name: "wall_thickness_mm".into(),
                    value_type: "float".into(),
                    unit: "mm".into(),
                    min_value: Some(0.0),
                    max_value: Some(500.0),
                },
            ],
            output: TypedPortSpec {
                name: "printable".into(),
                value_type: "bool".into(),
                unit: "bool".into(),
                min_value: None,
                max_value: None,
            },
            unit_conversion_note: "Accepts mm, cm, or m (auto-converted to mm).".into(),
            reviewed_by: "lokara_core_v1".into(),
            is_configuration_only: true,
        },
    ]
}

pub fn lookup_allowlisted_operation(op_id: &str) -> Option<AllowlistedOperationSpec> {
    allowlisted_operations()
        .into_iter()
        .find(|spec| spec.op_id == op_id)
}

pub fn safe_execution_spec() -> SafeExecutionSpec {
    SafeExecutionSpec {
        limits: ExecutionLimits::default_mobile(),
        forbidden_capabilities: vec![
            "shell / subprocess execution".into(),
            "arbitrary filesystem read/write".into(),
            "network / HTTP / socket calls".into(),
            "dynamic native code / dlopen / FFI plugins".into(),
            "unsafe memory pointers & transmutes".into(),
        ],
        supported_unit_conversions: vec![
            "mm <-> cm <-> m".into(),
            "deg <-> rad".into(),
            "m/s <-> km/h".into(),
        ],
        operations: allowlisted_operations(),
    }
}

/// Computes `(node_count, max_depth)` for any declarative `ExprNode` AST.
pub fn measure_ast(node: &ExprNode) -> (usize, usize) {
    match node {
        ExprNode::Number(_) | ExprNode::Bool(_) | ExprNode::Var(_) => (1, 1),
        ExprNode::Neg(inner) => {
            let (n, d) = measure_ast(inner);
            (n + 1, d + 1)
        }
        ExprNode::Add(l, r)
        | ExprNode::Sub(l, r)
        | ExprNode::Mul(l, r)
        | ExprNode::Div(l, r)
        | ExprNode::Lt(l, r)
        | ExprNode::Lte(l, r)
        | ExprNode::Gt(l, r)
        | ExprNode::Gte(l, r)
        | ExprNode::Eq(l, r)
        | ExprNode::Neq(l, r)
        | ExprNode::And(l, r)
        | ExprNode::Max(l, r)
        | ExprNode::Min(l, r) => {
            let (ln, ld) = measure_ast(l);
            let (rn, rd) = measure_ast(r);
            (1 + ln + rn, 1 + ld.max(rd))
        }
    }
}

/// Step-bounded and timeout-bounded AST evaluation (Phase 3.7.5–3.7.6).
pub fn evaluate_ast_budgeted(
    node: &ExprNode,
    vars: &HashMap<String, EvalValue>,
    limits: &ExecutionLimits,
) -> Result<(EvalValue, usize, u64), SafeExecError> {
    let start = Instant::now();
    let mut steps = 0usize;
    let val = eval_step(node, vars, limits, 1, &mut steps, &start)?;
    let elapsed_us = start.elapsed().as_micros() as u64;
    Ok((val, steps, elapsed_us))
}

fn eval_step(
    node: &ExprNode,
    vars: &HashMap<String, EvalValue>,
    limits: &ExecutionLimits,
    depth: usize,
    steps: &mut usize,
    start: &Instant,
) -> Result<EvalValue, SafeExecError> {
    if depth > limits.max_ast_depth {
        return Err(SafeExecError::DepthLimitExceeded {
            depth,
            max: limits.max_ast_depth,
        });
    }
    *steps += 1;
    if *steps > limits.max_steps {
        return Err(SafeExecError::StepBudgetExceeded {
            steps: *steps,
            max: limits.max_steps,
        });
    }
    let elapsed_us = start.elapsed().as_micros() as u64;
    if elapsed_us > limits.max_duration_us {
        return Err(SafeExecError::TimeoutExceeded {
            elapsed_us,
            max_us: limits.max_duration_us,
        });
    }

    match node {
        ExprNode::Number(n) => Ok(EvalValue::Number(*n)),
        ExprNode::Bool(b) => Ok(EvalValue::Bool(*b)),
        ExprNode::Var(k) => vars
            .get(k)
            .cloned()
            .ok_or_else(|| SafeExecError::InvalidExpression(format!("missing var '{k}'"))),
        ExprNode::Neg(inner) => match eval_step(inner, vars, limits, depth + 1, steps, start)? {
            EvalValue::Number(n) => Ok(EvalValue::Number(-n)),
            _ => Err(SafeExecError::InvalidExpression("expected number".into())),
        },
        ExprNode::Add(l, r) => {
            bin_num_budgeted(l, r, vars, limits, depth, steps, start, |a, b| a + b)
        }
        ExprNode::Sub(l, r) => {
            bin_num_budgeted(l, r, vars, limits, depth, steps, start, |a, b| a - b)
        }
        ExprNode::Mul(l, r) => {
            bin_num_budgeted(l, r, vars, limits, depth, steps, start, |a, b| a * b)
        }
        ExprNode::Div(l, r) => {
            let lv = expect_finite_num(eval_step(l, vars, limits, depth + 1, steps, start)?)?;
            let rv = expect_finite_num(eval_step(r, vars, limits, depth + 1, steps, start)?)?;
            if rv.abs() < 1e-12 {
                return Err(SafeExecError::InvalidExpression("division by zero".into()));
            }
            Ok(EvalValue::Number(lv / rv))
        }
        ExprNode::Max(l, r) => bin_num_budgeted(l, r, vars, limits, depth, steps, start, f64::max),
        ExprNode::Min(l, r) => bin_num_budgeted(l, r, vars, limits, depth, steps, start, f64::min),
        ExprNode::Lt(l, r) => {
            cmp_num_budgeted(l, r, vars, limits, depth, steps, start, |a, b| a < b)
        }
        ExprNode::Lte(l, r) => {
            cmp_num_budgeted(l, r, vars, limits, depth, steps, start, |a, b| a <= b)
        }
        ExprNode::Gt(l, r) => {
            cmp_num_budgeted(l, r, vars, limits, depth, steps, start, |a, b| a > b)
        }
        ExprNode::Gte(l, r) => {
            cmp_num_budgeted(l, r, vars, limits, depth, steps, start, |a, b| a >= b)
        }
        ExprNode::Eq(l, r) => {
            let lv = eval_step(l, vars, limits, depth + 1, steps, start)?;
            let rv = eval_step(r, vars, limits, depth + 1, steps, start)?;
            Ok(EvalValue::Bool(lv == rv))
        }
        ExprNode::Neq(l, r) => {
            let lv = eval_step(l, vars, limits, depth + 1, steps, start)?;
            let rv = eval_step(r, vars, limits, depth + 1, steps, start)?;
            Ok(EvalValue::Bool(lv != rv))
        }
        ExprNode::And(l, r) => {
            let lv = expect_bool_val(eval_step(l, vars, limits, depth + 1, steps, start)?)?;
            let rv = expect_bool_val(eval_step(r, vars, limits, depth + 1, steps, start)?)?;
            Ok(EvalValue::Bool(lv && rv))
        }
    }
}

fn expect_finite_num(v: EvalValue) -> Result<f64, SafeExecError> {
    match v {
        EvalValue::Number(n) if n.is_finite() => Ok(n),
        _ => Err(SafeExecError::InvalidExpression(
            "expected finite number".into(),
        )),
    }
}

fn expect_bool_val(v: EvalValue) -> Result<bool, SafeExecError> {
    match v {
        EvalValue::Bool(b) => Ok(b),
        _ => Err(SafeExecError::InvalidExpression("expected boolean".into())),
    }
}

#[allow(clippy::too_many_arguments)]
fn bin_num_budgeted(
    l: &ExprNode,
    r: &ExprNode,
    vars: &HashMap<String, EvalValue>,
    limits: &ExecutionLimits,
    depth: usize,
    steps: &mut usize,
    start: &Instant,
    op: impl FnOnce(f64, f64) -> f64,
) -> Result<EvalValue, SafeExecError> {
    let lv = expect_finite_num(eval_step(l, vars, limits, depth + 1, steps, start)?)?;
    let rv = expect_finite_num(eval_step(r, vars, limits, depth + 1, steps, start)?)?;
    Ok(EvalValue::Number(op(lv, rv)))
}

#[allow(clippy::too_many_arguments)]
fn cmp_num_budgeted(
    l: &ExprNode,
    r: &ExprNode,
    vars: &HashMap<String, EvalValue>,
    limits: &ExecutionLimits,
    depth: usize,
    steps: &mut usize,
    start: &Instant,
    op: impl FnOnce(f64, f64) -> bool,
) -> Result<EvalValue, SafeExecError> {
    let lv = expect_finite_num(eval_step(l, vars, limits, depth + 1, steps, start)?)?;
    let rv = expect_finite_num(eval_step(r, vars, limits, depth + 1, steps, start)?)?;
    Ok(EvalValue::Bool(op(lv, rv)))
}

// --- Reviewed Rust bindings (Phase 3.7.8) ---

fn exec_set_gravity_y(val: EvalValue) -> Result<EvalValue, SafeExecError> {
    let n = expect_finite_num(val)?;
    if !(-25.0..=0.0).contains(&n) {
        return Err(SafeExecError::OutOfBounds {
            port: "gravity_y".into(),
            value: n.to_string(),
            min: "-25.0".into(),
            max: "0.0".into(),
        });
    }
    Ok(EvalValue::Number(n))
}

fn exec_allow_vegetation(val: EvalValue) -> Result<EvalValue, SafeExecError> {
    Ok(EvalValue::Bool(expect_bool_val(val)?))
}

fn exec_clamp_slope(val: EvalValue) -> Result<EvalValue, SafeExecError> {
    match val {
        EvalValue::Bool(b) => Ok(EvalValue::Bool(b)),
        other => Ok(EvalValue::Number(
            expect_finite_num(other)?.clamp(0.0, 90.0),
        )),
    }
}

fn exec_validate_downhill(val: EvalValue) -> Result<EvalValue, SafeExecError> {
    Ok(EvalValue::Bool(expect_bool_val(val)?))
}

fn exec_enforce_clearance(val: EvalValue) -> Result<EvalValue, SafeExecError> {
    Ok(EvalValue::Number(
        expect_finite_num(val)?.clamp(-100.0, 5000.0),
    ))
}

fn exec_fov_bounds(val: EvalValue) -> Result<EvalValue, SafeExecError> {
    match val {
        EvalValue::Bool(b) => Ok(EvalValue::Bool(b)),
        other => Ok(EvalValue::Number(
            expect_finite_num(other)?.clamp(10.0, 120.0),
        )),
    }
}

fn exec_ground_snap(val: EvalValue) -> Result<EvalValue, SafeExecError> {
    match val {
        EvalValue::Bool(b) => Ok(EvalValue::Bool(b)),
        other => Ok(EvalValue::Number(
            expect_finite_num(other)?.clamp(0.0, 30.0),
        )),
    }
}

fn exec_sun_elevation(val: EvalValue) -> Result<EvalValue, SafeExecError> {
    match val {
        EvalValue::Bool(b) => Ok(EvalValue::Bool(b)),
        other => Ok(EvalValue::Number(
            expect_finite_num(other)?.clamp(0.0, 90.0),
        )),
    }
}

fn exec_mist_density(val: EvalValue) -> Result<EvalValue, SafeExecError> {
    match val {
        EvalValue::Bool(b) => Ok(EvalValue::Bool(b)),
        other => Ok(EvalValue::Number(expect_finite_num(other)?.clamp(0.0, 1.0))),
    }
}

fn exec_lod_budget(val: EvalValue) -> Result<EvalValue, SafeExecError> {
    match val {
        EvalValue::Bool(b) => Ok(EvalValue::Bool(b)),
        other => Ok(EvalValue::Number(expect_finite_num(other)?.clamp(0.1, 1.0))),
    }
}

fn exec_validate_printable(val: EvalValue) -> Result<EvalValue, SafeExecError> {
    Ok(EvalValue::Bool(expect_bool_val(val)?))
}

fn dispatch_reviewed_binding(op_id: &str, raw: EvalValue) -> Result<EvalValue, SafeExecError> {
    match op_id {
        "physics.set_gravity_y" => exec_set_gravity_y(raw),
        "scatter.allow_vegetation" => exec_allow_vegetation(raw),
        "terrain.clamp_slope" => exec_clamp_slope(raw),
        "water.validate_downhill" => exec_validate_downhill(raw),
        "camera.enforce_clearance" => exec_enforce_clearance(raw),
        "camera.fov_bounds" => exec_fov_bounds(raw),
        "character.ground_snap" => exec_ground_snap(raw),
        "lighting.sun_elevation" => exec_sun_elevation(raw),
        "weather.mist_density" => exec_mist_density(raw),
        "perf.lod_budget" => exec_lod_budget(raw),
        "mesh.validate_printable" => exec_validate_printable(raw),
        other => Err(SafeExecError::DisallowedOperation(other.to_string())),
    }
}

fn blocked_result(
    op_id: &str,
    classification: RuleRequestClassification,
    err: SafeExecError,
) -> SafeExecutionResult {
    let msg = err.to_string();
    SafeExecutionResult {
        allowed: false,
        op_id: op_id.to_string(),
        rust_binding: None,
        classification,
        output_value: None,
        output_unit: None,
        output_type: None,
        ast_depth: 0,
        ast_nodes: 0,
        steps_used: 0,
        elapsed_us: 0,
        unit_conversions_applied: Vec::new(),
        error: Some(msg.clone()),
        summary: format!("Blocked '{op_id}': {msg}"),
    }
}

/// Full Phase 3.7 safe execution pipeline:
/// security scan -> config vs algorithm classification -> allowlist lookup ->
/// length/AST/node/depth checks -> unit conversion & typed I/O validation ->
/// budgeted evaluation -> reviewed Rust binding dispatch.
pub fn execute_allowlisted_operation(
    req: &SafeExecutionRequest,
    limits: &ExecutionLimits,
) -> SafeExecutionResult {
    let classification = classify_rule_request(&req.op_id, &req.expr, &req.explanation);
    if let Err(err) = inspect_expression_security(&req.expr) {
        return blocked_result(&req.op_id, classification, err);
    }
    if classification.kind == RuleRequestKind::NewAlgorithmRequest {
        return blocked_result(
            &req.op_id,
            classification.clone(),
            SafeExecError::NewAlgorithmRequestRejected(classification.guidance),
        );
    }
    let Some(spec) = lookup_allowlisted_operation(&req.op_id) else {
        return blocked_result(
            &req.op_id,
            classification,
            SafeExecError::DisallowedOperation(req.op_id.clone()),
        );
    };
    if req.expr.len() > limits.max_expr_bytes {
        return blocked_result(
            &req.op_id,
            classification,
            SafeExecError::ExpressionTooLong {
                len: req.expr.len(),
                max: limits.max_expr_bytes,
            },
        );
    }
    if req.inputs.len() > limits.max_vars {
        return blocked_result(
            &req.op_id,
            classification,
            SafeExecError::VariableLimitExceeded {
                count: req.inputs.len(),
                max: limits.max_vars,
            },
        );
    }

    let ast = match ExprNode::parse(&req.expr) {
        Ok(a) => a,
        Err(e) => return blocked_result(&req.op_id, classification, e.into()),
    };
    let (ast_nodes, ast_depth) = measure_ast(&ast);
    if ast_depth > limits.max_ast_depth {
        return blocked_result(
            &req.op_id,
            classification,
            SafeExecError::DepthLimitExceeded {
                depth: ast_depth,
                max: limits.max_ast_depth,
            },
        );
    }
    if ast_nodes > limits.max_ast_nodes {
        return blocked_result(
            &req.op_id,
            classification,
            SafeExecError::NodeLimitExceeded {
                nodes: ast_nodes,
                max: limits.max_ast_nodes,
            },
        );
    }

    // Typed input validation & dimensional unit conversion (Phase 3.7.3–3.7.4)
    let mut vars: HashMap<String, EvalValue> = HashMap::new();
    let mut conversions = Vec::new();
    for (k, raw_val) in &req.inputs {
        let port_spec = spec.inputs.iter().find(|p| p.name == *k);
        match raw_val {
            serde_json::Value::Bool(b) => {
                if let Some(ps) = port_spec {
                    if ps.value_type != "bool" {
                        return blocked_result(
                            &req.op_id,
                            classification,
                            SafeExecError::TypeMismatch {
                                port: k.clone(),
                                expected: ps.value_type.clone(),
                                actual: "bool".into(),
                            },
                        );
                    }
                }
                vars.insert(k.clone(), EvalValue::Bool(*b));
            }
            serde_json::Value::Number(num) => {
                let Some(mut f) = num.as_f64() else {
                    return blocked_result(
                        &req.op_id,
                        classification,
                        SafeExecError::InvalidExpression(format!("invalid number for '{k}'")),
                    );
                };
                if let Some(ps) = port_spec {
                    if ps.value_type == "bool" {
                        return blocked_result(
                            &req.op_id,
                            classification,
                            SafeExecError::TypeMismatch {
                                port: k.clone(),
                                expected: "bool".into(),
                                actual: "float".into(),
                            },
                        );
                    }
                    if let Some(src_unit) = req.input_units.get(k) {
                        if src_unit != &ps.unit {
                            match convert_unit(f, src_unit, &ps.unit) {
                                Ok(converted) => {
                                    conversions.push(format!(
                                        "{k}: {f} {src_unit} -> {converted:.4} {}",
                                        ps.unit
                                    ));
                                    f = converted;
                                }
                                Err(err) => {
                                    return blocked_result(&req.op_id, classification, err);
                                }
                            }
                        }
                    }
                }
                vars.insert(k.clone(), EvalValue::Number(f));
            }
            _ => {
                return blocked_result(
                    &req.op_id,
                    classification,
                    SafeExecError::TypeMismatch {
                        port: k.clone(),
                        expected: port_spec
                            .map(|p| p.value_type.clone())
                            .unwrap_or_else(|| "float|bool".into()),
                        actual: "unsupported".into(),
                    },
                );
            }
        }
    }

    let (raw_out, steps_used, elapsed_us) = match evaluate_ast_budgeted(&ast, &vars, limits) {
        Ok(tuple) => tuple,
        Err(err) => return blocked_result(&req.op_id, classification, err),
    };

    let bound_out = match dispatch_reviewed_binding(&spec.op_id, raw_out) {
        Ok(val) => val,
        Err(err) => return blocked_result(&req.op_id, classification, err),
    };

    let out_json = match bound_out {
        EvalValue::Number(n) => serde_json::json!(n),
        EvalValue::Bool(b) => serde_json::json!(b),
    };

    let out_type_actual = if out_json.is_boolean() {
        "bool"
    } else {
        "float"
    };
    let bool_gate_allowed = out_type_actual == "bool"
        && matches!(
            spec.op_id.as_str(),
            "terrain.clamp_slope"
                | "camera.fov_bounds"
                | "character.ground_snap"
                | "lighting.sun_elevation"
                | "weather.mist_density"
                | "perf.lod_budget"
        );
    if out_type_actual != spec.output.value_type && !bool_gate_allowed {
        return blocked_result(
            &req.op_id,
            classification,
            SafeExecError::TypeMismatch {
                port: spec.output.name.clone(),
                expected: spec.output.value_type.clone(),
                actual: out_type_actual.into(),
            },
        );
    }

    SafeExecutionResult {
        allowed: true,
        op_id: spec.op_id.clone(),
        rust_binding: Some(spec.rust_binding.clone()),
        classification,
        output_value: Some(out_json.clone()),
        output_unit: Some(spec.output.unit.clone()),
        output_type: Some(spec.output.value_type.clone()),
        ast_depth,
        ast_nodes,
        steps_used,
        elapsed_us,
        unit_conversions_applied: conversions,
        error: None,
        summary: format!(
            "Executed '{}' via {} -> {} {} ({steps_used} steps, {elapsed_us}us).",
            spec.op_id, spec.rust_binding, out_json, spec.output.unit
        ),
    }
}
