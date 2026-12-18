//! Master World Logic System (`WORLD_LOGIC_MASTER.md`) parser, registry,
//! conflict detector, and safe declarative expression AST.
//!
//! Security boundary: NO arbitrary shell, filesystem, or native code execution.

use serde::{Deserialize, Serialize};
use std::collections::{HashMap, HashSet};
use thiserror::Error;

pub const MASTER_LOGIC_SCHEMA_VERSION: &str = "1.0.0";

#[derive(Debug, Error)]
pub enum LogicDomainError {
    #[error("rule parsing error at line {line}: {message}")]
    ParseError { line: usize, message: String },
    #[error("invalid rule ID '{0}': expected UPPERCASE_PREFIX-NNN (e.g. PHYS-001)")]
    InvalidRuleId(String),
    #[error("unknown rule category '{0}'")]
    UnknownCategory(String),
    #[error("unknown override_policy '{0}'")]
    InvalidOverridePolicy(String),
    #[error("duplicate rule ID: {0}")]
    DuplicateRuleId(String),
    #[error("unknown operation ID (not in allowlist): {0}")]
    DisallowedOperation(String),
    #[error("invalid expression syntax: {0}")]
    InvalidExpression(String),
    #[error("rule evaluation limit exceeded")]
    EvaluationLimitExceeded,
    #[error("missing dependency rule ID: {0}")]
    MissingDependency(String),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RuleType {
    PhysicalTruth,
    SimulationApproximation,
    CreativeOverride,
    EngineConstraint,
}

/// 6-tier scope hierarchy ordered from highest authority (`CorePhysical`) to lowest (`TemporaryPreview`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RuleScope {
    CorePhysical = 0,
    Engine = 1,
    Project = 2,
    Scene = 3,
    Object = 4,
    TemporaryPreview = 5,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ConditionOp {
    Eq,
    Neq,
    Lt,
    Lte,
    Gt,
    Gte,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RuleCondition {
    pub field: String,
    pub op: ConditionOp,
    pub value: serde_json::Value,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RuleOperation {
    pub op_id: String,
    pub expr: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RuleVariableSpec {
    pub name: String,
    pub value_type: String,
    pub unit: String,
    pub default_value: serde_json::Value,
    pub min_value: Option<f64>,
    pub max_value: Option<f64>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RuleTestCase {
    pub name: String,
    pub inputs: HashMap<String, serde_json::Value>,
    pub expected: HashMap<String, serde_json::Value>,
}

pub const RULE_CATEGORY_TAXONOMY: [(&str, &str); 10] = [
    (
        "physics",
        "Gravity, rigid bodies, collision response & kinetic conservation",
    ),
    (
        "terrain",
        "Heightfields, slope thresholds, valley drainage & rock strata",
    ),
    (
        "vegetation",
        "Tree scatter density, slope caps & biome placement bounds",
    ),
    (
        "water",
        "River downhill gradients, waterfalls, lakes & pool buoyancy",
    ),
    (
        "cinematography",
        "Camera clearance, spline speed, focal lengths & framing",
    ),
    (
        "character",
        "Locomotion speed bounds, foot-planting & joint angle caps",
    ),
    (
        "lighting",
        "Sun elevation, golden hour color temperature & shadow contrast",
    ),
    (
        "weather",
        "Valley mist opacity, waterfall spray height & wind sway",
    ),
    (
        "export_print",
        "Manifold watertightness, wall thickness & video frame bounds",
    ),
    (
        "performance",
        "RAM/thermal LOD scaling, draw-call & texture memory budgets",
    ),
];

pub const OVERRIDE_POLICIES: [&str; 4] = [
    "forbid",
    "explicit_approval_only",
    "allow_conditional",
    "allow_within_scope",
];

pub const ALLOWED_FORMULA_UNITS: [&str; 8] =
    ["m", "m/s", "m/s^2", "deg", "mm", "s", "ratio", "bool"];

/// Validates rule IDs against `PREFIX-NNN` (e.g., `PHYS-001`, `LIGHT-001`).
pub fn validate_rule_id(id: &str) -> Result<(), LogicDomainError> {
    let Some((prefix, suffix)) = id.split_once('-') else {
        return Err(LogicDomainError::InvalidRuleId(id.to_string()));
    };
    if !(3..=8).contains(&prefix.len()) || !prefix.bytes().all(|b| b.is_ascii_uppercase()) {
        return Err(LogicDomainError::InvalidRuleId(id.to_string()));
    }
    if !(3..=4).contains(&suffix.len()) || !suffix.bytes().all(|b| b.is_ascii_digit()) {
        return Err(LogicDomainError::InvalidRuleId(id.to_string()));
    }
    Ok(())
}

pub fn is_valid_category(category: &str) -> bool {
    RULE_CATEGORY_TAXONOMY.iter().any(|(c, _)| *c == category)
}

pub fn is_valid_override_policy(policy: &str) -> bool {
    OVERRIDE_POLICIES.contains(&policy)
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SpecEntryDto {
    pub key: String,
    pub label: String,
    pub description: String,
}

/// Machine-readable Phase 3.1 contract for `WORLD_LOGIC_MASTER.md` UI & Agent inspection.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LogicMasterSpec {
    pub schema_version: String,
    pub rule_id_convention: String,
    pub categories: Vec<SpecEntryDto>,
    pub rule_types: Vec<SpecEntryDto>,
    pub scopes: Vec<SpecEntryDto>,
    pub override_policies: Vec<String>,
    pub priority_override_rule: String,
    pub metadata_block_syntax: String,
    pub formula_unit_syntax: String,
    pub allowed_units: Vec<String>,
    pub allowlisted_ops: Vec<String>,
    pub introduction: String,
    pub limitations: Vec<String>,
}

impl LogicMasterSpec {
    pub fn v1() -> Self {
        Self {
            schema_version: MASTER_LOGIC_SCHEMA_VERSION.into(),
            rule_id_convention:
                "UPPERCASE_PREFIX-NNN (3..8 uppercase letters, dash, 3..4 digits, e.g. PHYS-001)"
                    .into(),
            categories: RULE_CATEGORY_TAXONOMY
                .iter()
                .map(|(k, d)| SpecEntryDto {
                    key: (*k).into(),
                    label: (*k).replace('_', " "),
                    description: (*d).into(),
                })
                .collect(),
            rule_types: vec![
                SpecEntryDto {
                    key: "physical_truth".into(),
                    label: "Physical Truth".into(),
                    description: "Real-world physical laws such as gravity and downhill flow."
                        .into(),
                },
                SpecEntryDto {
                    key: "simulation_approximation".into(),
                    label: "Simulation Approximation".into(),
                    description:
                        "Bounded heuristics keeping procedural worlds believable on mobile."
                            .into(),
                },
                SpecEntryDto {
                    key: "creative_override".into(),
                    label: "Creative Override".into(),
                    description: "Artistic or story-specific adjustments within safe scope bounds."
                        .into(),
                },
                SpecEntryDto {
                    key: "engine_constraint".into(),
                    label: "Engine Constraint".into(),
                    description:
                        "Safety invariants protecting viewport rendering, printing & memory."
                            .into(),
                },
            ],
            scopes: vec![
                SpecEntryDto {
                    key: "core_physical".into(),
                    label: "1. core_physical".into(),
                    description: "Highest authority; requires explicit user approval to override."
                        .into(),
                },
                SpecEntryDto {
                    key: "engine".into(),
                    label: "2. engine".into(),
                    description: "Engine invariants & export print/camera clearance gates.".into(),
                },
                SpecEntryDto {
                    key: "project".into(),
                    label: "3. project".into(),
                    description: "Project-wide rules persisting across all scenes.".into(),
                },
                SpecEntryDto {
                    key: "scene".into(),
                    label: "4. scene".into(),
                    description: "Scene-specific conditions and local overrides.".into(),
                },
                SpecEntryDto {
                    key: "object".into(),
                    label: "5. object".into(),
                    description: "Single object transform or material overrides.".into(),
                },
                SpecEntryDto {
                    key: "temporary_preview".into(),
                    label: "6. temporary_preview".into(),
                    description: "Lowest authority; non-persistent live viewport experiment.".into(),
                },
            ],
            override_policies: OVERRIDE_POLICIES.iter().map(|s| (*s).into()).collect(),
            priority_override_rule:
                "Higher scope authority takes precedence. Within equal scope, higher integer priority wins; equal priorities require explicit conflict resolution."
                    .into(),
            metadata_block_syntax:
                "Each rule begins with a level-2 Markdown heading followed by a fenced ```yaml or ```json block specifying id, heading, category, rule_type, scope, priority, override_policy, status, version, author, tags, variables, conditions, operation, dependencies, and tests."
                    .into(),
            formula_unit_syntax:
                "Pure sandboxed expressions supporting +, -, *, /, max(), <=, >=, && over declared SI variables (no loops, I/O, or arbitrary calls)."
                    .into(),
            allowed_units: ALLOWED_FORMULA_UNITS.iter().map(|s| (*s).into()).collect(),
            allowlisted_ops: vec![
                "physics.set_gravity_y",
                "scatter.allow_vegetation",
                "water.validate_downhill",
                "camera.enforce_clearance",
                "camera.fov_bounds",
                "mesh.validate_printable",
                "terrain.clamp_slope",
                "character.ground_snap",
                "lighting.sun_elevation",
                "weather.mist_density",
                "perf.lod_budget",
            ]
            .into_iter()
            .map(Into::into)
            .collect(),
            introduction:
                "WORLD_LOGIC_MASTER.md is LOKARA's single authoritative declarative knowledge file governing how 3D worlds behave physically, visually, and safely on mobile hardware."
                    .into(),
            limitations: vec![
                "Evaluates pure declarative math & comparisons only (depth <= 64); no arbitrary code or network calls."
                    .into(),
                "Cannot execute GPU shaders or real-time fluid CFD; approximations guide procedural Rust generators."
                    .into(),
                "Lower scopes (project/scene/object) cannot silently override CorePhysical or Engine rules."
                    .into(),
            ],
        }
    }
}

/// Phase 3.2 writable active logic copy lifecycle & recovery status.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LogicStorageStatus {
    pub active_copy_exists: bool,
    pub active_file_name: String,
    pub recovery_copy_exists: bool,
    pub recovery_file_name: String,
    pub active_rule_count: usize,
    pub seed_rule_count: usize,
    pub customized_from_seed: bool,
    pub active_sha256: String,
    pub seed_sha256: String,
    pub last_operation: String,
    pub status_summary: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct WorldRule {
    pub id: String,
    pub heading: String,
    pub category: String,
    pub rule_type: RuleType,
    pub scope: RuleScope,
    pub priority: i32,
    pub override_policy: String,
    pub status: String,
    pub version: String,
    #[serde(default = "default_author")]
    pub author: String,
    pub tags: Vec<String>,
    #[serde(default)]
    pub variables: Vec<RuleVariableSpec>,
    pub conditions: Vec<RuleCondition>,
    pub operation: RuleOperation,
    pub dependencies: Vec<String>,
    #[serde(default)]
    pub tests: Vec<RuleTestCase>,
    pub explanation: String,
}

fn default_author() -> String {
    "lokara_core_seed".to_string()
}

/// Allowlisted safe operations that declarative rules may bind to.
pub fn is_allowlisted_op(op_id: &str) -> bool {
    matches!(
        op_id,
        "physics.set_gravity_y"
            | "scatter.allow_vegetation"
            | "water.validate_downhill"
            | "camera.enforce_clearance"
            | "camera.fov_bounds"
            | "mesh.validate_printable"
            | "terrain.clamp_slope"
            | "character.ground_snap"
            | "lighting.sun_elevation"
            | "weather.mist_density"
            | "perf.lod_budget"
    )
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ConflictKind {
    DuplicateId,
    ExactDuplicate,
    ScopeOverrideBlocked,
    ContradictoryOutcome,
    MissingDependency,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleConflict {
    pub kind: ConflictKind,
    pub existing_rule_id: Option<String>,
    pub incoming_rule_id: String,
    pub explanation: String,
    pub suggested_resolutions: Vec<String>,
}

/// In-memory indexed rule registry. Disposable and rebuildable from `WORLD_LOGIC_MASTER.md`.
#[derive(Debug, Default, Clone)]
pub struct RuleRegistry {
    rules: HashMap<String, WorldRule>,
    by_category: HashMap<String, Vec<String>>,
}

impl RuleRegistry {
    pub fn from_rules(rules: Vec<WorldRule>) -> Result<Self, LogicDomainError> {
        let mut reg = Self::default();
        for rule in rules {
            validate_rule_id(&rule.id)?;
            if !is_valid_category(&rule.category) {
                return Err(LogicDomainError::UnknownCategory(rule.category));
            }
            if !is_valid_override_policy(&rule.override_policy) {
                return Err(LogicDomainError::InvalidOverridePolicy(
                    rule.override_policy,
                ));
            }
            if reg.rules.contains_key(&rule.id) {
                return Err(LogicDomainError::DuplicateRuleId(rule.id));
            }
            if !is_allowlisted_op(&rule.operation.op_id) {
                return Err(LogicDomainError::DisallowedOperation(rule.operation.op_id));
            }
            reg.by_category
                .entry(rule.category.clone())
                .or_default()
                .push(rule.id.clone());
            reg.rules.insert(rule.id.clone(), rule);
        }
        // Validate dependencies exist
        for rule in reg.rules.values() {
            for dep in &rule.dependencies {
                if !reg.rules.contains_key(dep) {
                    return Err(LogicDomainError::MissingDependency(dep.clone()));
                }
            }
        }
        Ok(reg)
    }

    pub fn len(&self) -> usize {
        self.rules.len()
    }

    pub fn is_empty(&self) -> bool {
        self.rules.is_empty()
    }

    pub fn get(&self, id: &str) -> Option<&WorldRule> {
        self.rules.get(id)
    }

    pub fn list_by_category(&self, category: &str) -> Vec<&WorldRule> {
        self.by_category
            .get(category)
            .map(|ids| ids.iter().filter_map(|id| self.rules.get(id)).collect())
            .unwrap_or_default()
    }

    pub fn list_all(&self) -> Vec<&WorldRule> {
        let mut all: Vec<&WorldRule> = self.rules.values().collect();
        all.sort_by(|a, b| a.id.cmp(&b.id));
        all
    }

    /// Queries only rules relevant to specific tags or categories for a bounded AI context.
    pub fn query_relevant(&self, categories: &[&str], tags: &[&str]) -> Vec<&WorldRule> {
        let cat_set: HashSet<&str> = categories.iter().copied().collect();
        let tag_set: HashSet<&str> = tags.iter().copied().collect();
        let mut matched: Vec<&WorldRule> = self
            .rules
            .values()
            .filter(|r| {
                cat_set.contains(r.category.as_str())
                    || r.tags.iter().any(|t| tag_set.contains(t.as_str()))
            })
            .collect();
        matched.sort_by(|a, b| a.scope.cmp(&b.scope).then_with(|| a.id.cmp(&b.id)));
        matched
    }

    /// Structured conflict detection for incoming rules (Phase 3.5).
    pub fn detect_conflicts(&self, incoming: &WorldRule) -> Vec<RuleConflict> {
        let mut conflicts = Vec::new();
        let standard_resolutions = vec![
            "keep_existing".to_string(),
            "replace_existing".to_string(),
            "keep_both_with_disjoint_conditions".to_string(),
            "merge_rules".to_string(),
            "cancel".to_string(),
        ];

        if let Some(existing) = self.rules.get(&incoming.id) {
            conflicts.push(RuleConflict {
                kind: ConflictKind::DuplicateId,
                existing_rule_id: Some(existing.id.clone()),
                incoming_rule_id: incoming.id.clone(),
                explanation: format!(
                    "Rule ID '{}' already exists ('{}').",
                    existing.id, existing.heading
                ),
                suggested_resolutions: standard_resolutions.clone(),
            });
        }

        for dep in &incoming.dependencies {
            if !self.rules.contains_key(dep) {
                conflicts.push(RuleConflict {
                    kind: ConflictKind::MissingDependency,
                    existing_rule_id: None,
                    incoming_rule_id: incoming.id.clone(),
                    explanation: format!("Missing required dependency rule '{}'.", dep),
                    suggested_resolutions: vec!["cancel".to_string()],
                });
            }
        }

        for existing in self.rules.values() {
            if existing.id == incoming.id {
                continue;
            }
            if existing.operation == incoming.operation
                && existing.conditions == incoming.conditions
            {
                conflicts.push(RuleConflict {
                    kind: ConflictKind::ExactDuplicate,
                    existing_rule_id: Some(existing.id.clone()),
                    incoming_rule_id: incoming.id.clone(),
                    explanation: format!(
                        "Rule '{}' has identical conditions and operation to '{}'.",
                        incoming.id, existing.id
                    ),
                    suggested_resolutions: standard_resolutions.clone(),
                });
                continue;
            }

            if existing.operation.op_id == incoming.operation.op_id
                && conditions_may_overlap(&existing.conditions, &incoming.conditions)
            {
                if incoming.scope > existing.scope
                    && (existing.scope == RuleScope::CorePhysical
                        || existing.scope == RuleScope::Engine)
                {
                    conflicts.push(RuleConflict {
                        kind: ConflictKind::ScopeOverrideBlocked,
                        existing_rule_id: Some(existing.id.clone()),
                        incoming_rule_id: incoming.id.clone(),
                        explanation: format!(
                            "Lower-scope rule '{}' ({:?}) cannot silently override higher-scope rule '{}' ({:?}) on operation '{}'.",
                            incoming.id, incoming.scope, existing.id, existing.scope, existing.operation.op_id
                        ),
                        suggested_resolutions: standard_resolutions.clone(),
                    });
                } else if existing.operation.expr != incoming.operation.expr {
                    conflicts.push(RuleConflict {
                        kind: ConflictKind::ContradictoryOutcome,
                        existing_rule_id: Some(existing.id.clone()),
                        incoming_rule_id: incoming.id.clone(),
                        explanation: format!(
                            "Rule '{}' contradicts '{}' on shared operation '{}' with overlapping conditions ('{}' vs '{}').",
                            incoming.id, existing.id, existing.operation.op_id, incoming.operation.expr, existing.operation.expr
                        ),
                        suggested_resolutions: standard_resolutions.clone(),
                    });
                }
            }
        }

        conflicts
    }
}

fn conditions_may_overlap(a: &[RuleCondition], b: &[RuleCondition]) -> bool {
    if a.is_empty() || b.is_empty() {
        return true;
    }
    for cond_a in a {
        for cond_b in b {
            if cond_a.field == cond_b.field
                && cond_a.op == ConditionOp::Eq
                && cond_b.op == ConditionOp::Eq
                && cond_a.value != cond_b.value
            {
                return false;
            }
        }
    }
    true
}

/// Safe restricted arithmetic/comparison AST for declarative rule expressions.
#[derive(Debug, Clone, PartialEq)]
pub enum ExprNode {
    Number(f64),
    Bool(bool),
    Var(String),
    Neg(Box<ExprNode>),
    Add(Box<ExprNode>, Box<ExprNode>),
    Sub(Box<ExprNode>, Box<ExprNode>),
    Mul(Box<ExprNode>, Box<ExprNode>),
    Div(Box<ExprNode>, Box<ExprNode>),
    Lte(Box<ExprNode>, Box<ExprNode>),
    Gte(Box<ExprNode>, Box<ExprNode>),
    And(Box<ExprNode>, Box<ExprNode>),
    Max(Box<ExprNode>, Box<ExprNode>),
}

#[derive(Debug, Clone, PartialEq)]
pub enum EvalValue {
    Number(f64),
    Bool(bool),
}

impl ExprNode {
    pub fn evaluate(
        &self,
        vars: &HashMap<String, EvalValue>,
        depth: usize,
    ) -> Result<EvalValue, LogicDomainError> {
        if depth > 64 {
            return Err(LogicDomainError::EvaluationLimitExceeded);
        }
        match self {
            ExprNode::Number(n) => Ok(EvalValue::Number(*n)),
            ExprNode::Bool(b) => Ok(EvalValue::Bool(*b)),
            ExprNode::Var(k) => vars
                .get(k)
                .cloned()
                .ok_or_else(|| LogicDomainError::InvalidExpression(format!("missing var '{k}'"))),
            ExprNode::Neg(inner) => match inner.evaluate(vars, depth + 1)? {
                EvalValue::Number(n) => Ok(EvalValue::Number(-n)),
                _ => Err(LogicDomainError::InvalidExpression(
                    "expected number".into(),
                )),
            },
            ExprNode::Add(l, r) => bin_num(l, r, vars, depth, |a, b| a + b),
            ExprNode::Sub(l, r) => bin_num(l, r, vars, depth, |a, b| a - b),
            ExprNode::Mul(l, r) => bin_num(l, r, vars, depth, |a, b| a * b),
            ExprNode::Div(l, r) => {
                let lv = expect_num(l.evaluate(vars, depth + 1)?)?;
                let rv = expect_num(r.evaluate(vars, depth + 1)?)?;
                if rv.abs() < 1e-12 {
                    return Err(LogicDomainError::InvalidExpression(
                        "division by zero".into(),
                    ));
                }
                Ok(EvalValue::Number(lv / rv))
            }
            ExprNode::Max(l, r) => bin_num(l, r, vars, depth, f64::max),
            ExprNode::Lte(l, r) => {
                let lv = expect_num(l.evaluate(vars, depth + 1)?)?;
                let rv = expect_num(r.evaluate(vars, depth + 1)?)?;
                Ok(EvalValue::Bool(lv <= rv))
            }
            ExprNode::Gte(l, r) => {
                let lv = expect_num(l.evaluate(vars, depth + 1)?)?;
                let rv = expect_num(r.evaluate(vars, depth + 1)?)?;
                Ok(EvalValue::Bool(lv >= rv))
            }
            ExprNode::And(l, r) => {
                let lv = expect_bool(l.evaluate(vars, depth + 1)?)?;
                let rv = expect_bool(r.evaluate(vars, depth + 1)?)?;
                Ok(EvalValue::Bool(lv && rv))
            }
        }
    }
}

fn expect_num(v: EvalValue) -> Result<f64, LogicDomainError> {
    match v {
        EvalValue::Number(n) if n.is_finite() => Ok(n),
        _ => Err(LogicDomainError::InvalidExpression(
            "expected finite number".into(),
        )),
    }
}

fn expect_bool(v: EvalValue) -> Result<bool, LogicDomainError> {
    match v {
        EvalValue::Bool(b) => Ok(b),
        _ => Err(LogicDomainError::InvalidExpression(
            "expected boolean".into(),
        )),
    }
}

fn bin_num(
    l: &ExprNode,
    r: &ExprNode,
    vars: &HashMap<String, EvalValue>,
    depth: usize,
    op: impl FnOnce(f64, f64) -> f64,
) -> Result<EvalValue, LogicDomainError> {
    let lv = expect_num(l.evaluate(vars, depth + 1)?)?;
    let rv = expect_num(r.evaluate(vars, depth + 1)?)?;
    Ok(EvalValue::Number(op(lv, rv)))
}

/// Parses `WORLD_LOGIC_MASTER.md` sections containing `yaml` or `json` rule metadata blocks.
pub fn parse_world_logic_markdown(markdown: &str) -> Result<Vec<WorldRule>, LogicDomainError> {
    let mut rules = Vec::new();
    let lines: Vec<&str> = markdown.lines().collect();
    let mut i = 0;

    while i < lines.len() {
        let trimmed = lines[i].trim();
        if trimmed == "```yaml" || trimmed == "```json" {
            let is_json = trimmed == "```json";
            let start_line = i + 1;
            i += 1;
            let mut block = String::new();
            while i < lines.len() && lines[i].trim() != "```" {
                block.push_str(lines[i]);
                block.push('\n');
                i += 1;
            }
            if i >= lines.len() {
                return Err(LogicDomainError::ParseError {
                    line: start_line,
                    message: "unterminated fenced metadata block".into(),
                });
            }
            // Capture plain-language explanation following the block until next heading
            let mut explanation = String::new();
            let mut j = i + 1;
            while j < lines.len() && !lines[j].trim_start().starts_with("## ") {
                let l = lines[j].trim();
                if l != "---" && !l.is_empty() {
                    if !explanation.is_empty() {
                        explanation.push(' ');
                    }
                    explanation.push_str(l);
                }
                j += 1;
            }

            let rule = if is_json {
                let mut r: WorldRule =
                    serde_json::from_str(&block).map_err(|e| LogicDomainError::ParseError {
                        line: start_line,
                        message: e.to_string(),
                    })?;
                if r.explanation.is_empty() {
                    r.explanation = explanation;
                }
                r
            } else {
                parse_simple_yaml_rule(&block, explanation, start_line)?
            };
            rules.push(rule);
        }
        i += 1;
    }

    Ok(rules)
}

fn parse_simple_yaml_rule(
    yaml: &str,
    explanation: String,
    start_line: usize,
) -> Result<WorldRule, LogicDomainError> {
    let mut id = String::new();
    let mut heading = String::new();
    let mut category = String::new();
    let mut rule_type = RuleType::PhysicalTruth;
    let mut scope = RuleScope::Project;
    let mut priority = 50i32;
    let mut override_policy = "explicit_approval_only".to_string();
    let mut status = "active".to_string();
    let mut version = "1.0.0".to_string();
    let mut author = default_author();
    let mut tags = Vec::new();
    let mut variables: Vec<RuleVariableSpec> = Vec::new();
    let mut op_id = String::new();
    let mut expr = String::new();
    let mut dependencies = Vec::new();
    let mut conditions = Vec::new();
    let mut tests: Vec<RuleTestCase> = Vec::new();

    let mut section = "";
    let mut cond_field = String::new();
    let mut cond_op = ConditionOp::Eq;
    let mut cur_var_name = String::new();
    let mut cur_var_type = "float".to_string();
    let mut cur_var_unit = "m".to_string();
    let mut cur_var_default = serde_json::json!(0.0);
    let mut cur_var_min: Option<f64> = None;
    let mut cur_var_max: Option<f64> = None;
    let mut cur_test_name = String::new();
    let mut cur_test_sub = "";
    let mut cur_test_inputs: HashMap<String, serde_json::Value> = HashMap::new();
    let mut cur_test_expected: HashMap<String, serde_json::Value> = HashMap::new();

    let flush_var = |variables: &mut Vec<RuleVariableSpec>,
                     name: &mut String,
                     vtype: &mut String,
                     unit: &mut String,
                     def: &mut serde_json::Value,
                     min_v: &mut Option<f64>,
                     max_v: &mut Option<f64>| {
        if !name.is_empty() {
            variables.push(RuleVariableSpec {
                name: name.clone(),
                value_type: vtype.clone(),
                unit: unit.clone(),
                default_value: def.clone(),
                min_value: *min_v,
                max_value: *max_v,
            });
            name.clear();
            *vtype = "float".to_string();
            *unit = "m".to_string();
            *def = serde_json::json!(0.0);
            *min_v = None;
            *max_v = None;
        }
    };
    let flush_test = |tests: &mut Vec<RuleTestCase>,
                      name: &mut String,
                      inputs: &mut HashMap<String, serde_json::Value>,
                      expected: &mut HashMap<String, serde_json::Value>| {
        if !name.is_empty() {
            tests.push(RuleTestCase {
                name: name.clone(),
                inputs: std::mem::take(inputs),
                expected: std::mem::take(expected),
            });
            name.clear();
        }
    };

    for (offset, raw) in yaml.lines().enumerate() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let indent = raw.len() - raw.trim_start().len();
        if indent == 0 {
            flush_var(
                &mut variables,
                &mut cur_var_name,
                &mut cur_var_type,
                &mut cur_var_unit,
                &mut cur_var_default,
                &mut cur_var_min,
                &mut cur_var_max,
            );
            flush_test(
                &mut tests,
                &mut cur_test_name,
                &mut cur_test_inputs,
                &mut cur_test_expected,
            );
            section = "";
            cur_test_sub = "";
            if let Some((k, v)) = line.split_once(':') {
                let key = k.trim();
                let val = v.trim().trim_matches('"');
                match key {
                    "id" => id = val.to_string(),
                    "heading" => heading = val.to_string(),
                    "category" => category = val.to_string(),
                    "rule_type" => {
                        rule_type = match val {
                            "physical_truth" => RuleType::PhysicalTruth,
                            "simulation_approximation" => RuleType::SimulationApproximation,
                            "creative_override" => RuleType::CreativeOverride,
                            "engine_constraint" => RuleType::EngineConstraint,
                            other => {
                                return Err(LogicDomainError::ParseError {
                                    line: start_line + offset,
                                    message: format!("unknown rule_type '{other}'"),
                                })
                            }
                        }
                    }
                    "scope" => {
                        scope = match val {
                            "core_physical" => RuleScope::CorePhysical,
                            "engine" => RuleScope::Engine,
                            "project" => RuleScope::Project,
                            "scene" => RuleScope::Scene,
                            "object" => RuleScope::Object,
                            "temporary_preview" => RuleScope::TemporaryPreview,
                            other => {
                                return Err(LogicDomainError::ParseError {
                                    line: start_line + offset,
                                    message: format!("unknown scope '{other}'"),
                                })
                            }
                        }
                    }
                    "priority" => {
                        priority =
                            val.parse::<i32>()
                                .map_err(|_| LogicDomainError::ParseError {
                                    line: start_line + offset,
                                    message: "invalid integer priority".into(),
                                })?;
                    }
                    "override_policy" => override_policy = val.to_string(),
                    "status" => status = val.to_string(),
                    "version" => version = val.to_string(),
                    "author" => author = val.to_string(),
                    "tags" => tags = parse_inline_list(val),
                    "dependencies" => dependencies = parse_inline_list(val),
                    "variables" => section = "variables",
                    "conditions" => section = "conditions",
                    "operation" => section = "operation",
                    "tests" => section = "tests",
                    _ => {}
                }
            }
        } else if section == "variables" {
            if indent <= 2 && line.ends_with(':') {
                flush_var(
                    &mut variables,
                    &mut cur_var_name,
                    &mut cur_var_type,
                    &mut cur_var_unit,
                    &mut cur_var_default,
                    &mut cur_var_min,
                    &mut cur_var_max,
                );
                cur_var_name = line.trim_end_matches(':').trim().to_string();
            } else if let Some((k, v)) = line.split_once(':') {
                let val = v.trim().trim_matches('"');
                match k.trim() {
                    "type" => cur_var_type = val.to_string(),
                    "unit" => cur_var_unit = val.to_string(),
                    "default" => cur_var_default = parse_yaml_scalar(val),
                    "min" => cur_var_min = val.parse::<f64>().ok(),
                    "max" => cur_var_max = val.parse::<f64>().ok(),
                    _ => {}
                }
            }
        } else if section == "operation" {
            if let Some((k, v)) = line.split_once(':') {
                let val = v.trim().trim_matches('"');
                match k.trim() {
                    "op_id" => op_id = val.to_string(),
                    "expr" => expr = val.to_string(),
                    _ => {}
                }
            }
        } else if section == "conditions" {
            let cleaned = line.trim_start_matches("- ").trim();
            if let Some((k, v)) = cleaned.split_once(':') {
                let val = v.trim().trim_matches('"');
                match k.trim() {
                    "field" => cond_field = val.to_string(),
                    "op" => {
                        cond_op = match val {
                            "eq" => ConditionOp::Eq,
                            "neq" => ConditionOp::Neq,
                            "lt" => ConditionOp::Lt,
                            "lte" => ConditionOp::Lte,
                            "gt" => ConditionOp::Gt,
                            "gte" => ConditionOp::Gte,
                            _ => ConditionOp::Eq,
                        }
                    }
                    "value" if !cond_field.is_empty() => {
                        conditions.push(RuleCondition {
                            field: cond_field.clone(),
                            op: cond_op,
                            value: parse_yaml_scalar(val),
                        });
                    }
                    _ => {}
                }
            }
        } else if section == "tests" {
            if line.starts_with("- ") {
                let cleaned = line.trim_start_matches("- ").trim();
                if let Some(("name", v)) = cleaned.split_once(':') {
                    flush_test(
                        &mut tests,
                        &mut cur_test_name,
                        &mut cur_test_inputs,
                        &mut cur_test_expected,
                    );
                    cur_test_name = v.trim().trim_matches('"').to_string();
                    cur_test_sub = "";
                }
            } else if line == "inputs:" {
                cur_test_sub = "inputs";
            } else if line == "expected:" {
                cur_test_sub = "expected";
            } else if let Some((k, v)) = line.split_once(':') {
                let scalar = parse_yaml_scalar(v.trim().trim_matches('"'));
                match cur_test_sub {
                    "inputs" => {
                        cur_test_inputs.insert(k.trim().to_string(), scalar);
                    }
                    "expected" => {
                        cur_test_expected.insert(k.trim().to_string(), scalar);
                    }
                    _ => {}
                }
            }
        }
    }
    flush_var(
        &mut variables,
        &mut cur_var_name,
        &mut cur_var_type,
        &mut cur_var_unit,
        &mut cur_var_default,
        &mut cur_var_min,
        &mut cur_var_max,
    );
    flush_test(
        &mut tests,
        &mut cur_test_name,
        &mut cur_test_inputs,
        &mut cur_test_expected,
    );

    if id.is_empty() || heading.is_empty() || category.is_empty() || op_id.is_empty() {
        return Err(LogicDomainError::ParseError {
            line: start_line,
            message: "missing required rule fields (id, heading, category, or operation.op_id)"
                .into(),
        });
    }

    Ok(WorldRule {
        id,
        heading,
        category,
        rule_type,
        scope,
        priority,
        override_policy,
        status,
        version,
        author,
        tags,
        variables,
        conditions,
        operation: RuleOperation { op_id, expr },
        dependencies,
        tests,
        explanation,
    })
}

fn parse_yaml_scalar(val: &str) -> serde_json::Value {
    if val == "true" {
        serde_json::Value::Bool(true)
    } else if val == "false" {
        serde_json::Value::Bool(false)
    } else if let Ok(n) = val.parse::<f64>() {
        serde_json::json!(n)
    } else {
        serde_json::Value::String(val.to_string())
    }
}

fn parse_inline_list(raw: &str) -> Vec<String> {
    let trimmed = raw.trim().trim_start_matches('[').trim_end_matches(']');
    if trimmed.is_empty() {
        return Vec::new();
    }
    trimmed
        .split(',')
        .map(|s| s.trim().trim_matches('"').to_string())
        .filter(|s| !s.is_empty())
        .collect()
}
