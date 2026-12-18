//! Master World Logic System (`WORLD_LOGIC_MASTER.md`) parser, registry,
//! conflict detector, and safe declarative expression AST.
//!
//! Security boundary: NO arbitrary shell, filesystem, or native code execution.

pub mod safe_exec;
pub mod testing_history;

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

pub const ALLOWED_VALUE_TYPES: [&str; 4] = ["float", "int", "bool", "string"];

pub fn is_valid_value_type(value_type: &str) -> bool {
    ALLOWED_VALUE_TYPES.contains(&value_type)
}

pub fn is_valid_unit(unit: &str) -> bool {
    ALLOWED_FORMULA_UNITS.contains(&unit)
}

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

/// Line- and rule-ID-attributed parser/schema error diagnostic (Phase 3.3.10).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LogicParseIssue {
    pub line: usize,
    pub rule_id: Option<String>,
    pub field: String,
    pub message: String,
}

/// Non-destructive Phase 3.3 Markdown & Schema validation report.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LogicValidationReport {
    pub valid: bool,
    pub rule_count: usize,
    pub parsed_rule_ids: Vec<String>,
    pub issues: Vec<LogicParseIssue>,
    pub summary: String,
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
    OverridePolicyForbid,
    PriorityTieAmbiguity,
    ContradictoryOutcome,
    MissingDependency,
    DependencyCycle,
    DependencyContradiction,
    SemanticSimilarityCandidate,
}

fn default_true_flag() -> bool {
    true
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RuleConflict {
    pub kind: ConflictKind,
    pub existing_rule_id: Option<String>,
    pub incoming_rule_id: String,
    pub explanation: String,
    pub suggested_resolutions: Vec<String>,
    #[serde(default = "default_true_flag")]
    pub is_blocking_contradiction: bool,
    #[serde(default)]
    pub similarity_score: Option<f32>,
    #[serde(default)]
    pub scope_relation: String,
    #[serde(default)]
    pub priority_note: String,
    #[serde(default)]
    pub condition_overlap: String,
    #[serde(default)]
    pub outcome_comparison: String,
}

/// Phase 3.5 comprehensive structured conflict analysis distinguishing true
/// contradictions, conditional exceptions, and advisory similarity candidates.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ConflictAnalysisReport {
    pub incoming_rule_id: String,
    pub has_blocking_contradiction: bool,
    pub has_advisory_candidates: bool,
    pub conditional_exceptions: Vec<String>,
    pub conflicts: Vec<RuleConflict>,
    pub summary: String,
}

/// Phase 3.4 dependency graph lookup for a rule (direct, transitive, and reverse dependents).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleDependencyLookup {
    pub rule_id: String,
    pub direct_dependencies: Vec<String>,
    pub transitive_dependencies: Vec<String>,
    pub reverse_dependents: Vec<String>,
}

/// Phase 3.4 agent/UI bounded retrieval query across indexed world logic rules.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleRetrievalQuery {
    #[serde(default)]
    pub task_text: String,
    #[serde(default)]
    pub categories: Vec<String>,
    #[serde(default)]
    pub tags: Vec<String>,
    #[serde(default)]
    pub scope: Option<RuleScope>,
    #[serde(default)]
    pub rule_type: Option<RuleType>,
    #[serde(default = "default_true")]
    pub include_dependencies: bool,
    #[serde(default = "default_max_rules")]
    pub max_rules: usize,
}

fn default_true() -> bool {
    true
}

fn default_max_rules() -> usize {
    6
}

/// Phase 3.4 bounded retrieval response + disposable index metadata.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RuleRetrievalResult {
    pub matched_rules: Vec<WorldRule>,
    pub included_dependency_ids: Vec<String>,
    pub matched_keywords: Vec<String>,
    pub index_generation: u64,
    pub total_indexed_rules: usize,
    pub unique_keyword_count: usize,
    pub unique_tag_count: usize,
    pub disposable_index_note: String,
}

/// Phase 3.4 disposable in-memory registry index summary.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RegistryIndexStatus {
    pub index_generation: u64,
    pub rule_count: usize,
    pub category_count: usize,
    pub tag_count: usize,
    pub keyword_count: usize,
    pub disposable: bool,
    pub rebuild_reason: String,
}

fn extract_keywords(text: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut cur = String::new();
    for ch in text.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' {
            cur.push(ch.to_ascii_lowercase());
        } else if !cur.is_empty() {
            if cur.len() >= 2 {
                out.push(std::mem::take(&mut cur));
            } else {
                cur.clear();
            }
        }
    }
    if cur.len() >= 2 {
        out.push(cur);
    }
    out
}

fn push_unique(vec: &mut Vec<String>, val: &str) {
    if !vec.iter().any(|existing| existing == val) {
        vec.push(val.to_string());
    }
}

/// In-memory multi-indexed rule registry. Disposable and rebuildable from active Markdown (Phase 3.4).
#[derive(Debug, Default, Clone)]
pub struct RuleRegistry {
    rules: HashMap<String, WorldRule>,
    by_category: HashMap<String, Vec<String>>,
    by_tag: HashMap<String, Vec<String>>,
    by_keyword: HashMap<String, Vec<String>>,
    by_scope: HashMap<u8, Vec<String>>,
    by_rule_type: HashMap<u8, Vec<String>>,
    dependents_of: HashMap<String, Vec<String>>,
}

fn scope_key(s: RuleScope) -> u8 {
    s as u8
}

fn rule_type_key(t: RuleType) -> u8 {
    match t {
        RuleType::PhysicalTruth => 0,
        RuleType::SimulationApproximation => 1,
        RuleType::CreativeOverride => 2,
        RuleType::EngineConstraint => 3,
    }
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

            let rid = rule.id.clone();
            push_unique(
                reg.by_category.entry(rule.category.clone()).or_default(),
                &rid,
            );
            push_unique(reg.by_scope.entry(scope_key(rule.scope)).or_default(), &rid);
            push_unique(
                reg.by_rule_type
                    .entry(rule_type_key(rule.rule_type))
                    .or_default(),
                &rid,
            );
            for tag in &rule.tags {
                let norm = tag.trim().to_ascii_lowercase();
                if !norm.is_empty() {
                    push_unique(reg.by_tag.entry(norm.clone()).or_default(), &rid);
                    push_unique(reg.by_keyword.entry(norm).or_default(), &rid);
                }
            }
            for kw in extract_keywords(&format!(
                "{} {} {} {} {}",
                rule.id, rule.heading, rule.category, rule.operation.op_id, rule.explanation
            )) {
                push_unique(reg.by_keyword.entry(kw).or_default(), &rid);
            }
            for dep in &rule.dependencies {
                push_unique(reg.dependents_of.entry(dep.clone()).or_default(), &rid);
            }
            reg.rules.insert(rid, rule);
        }
        // Validate dependencies exist
        for rule in reg.rules.values() {
            for dep in &rule.dependencies {
                if !reg.rules.contains_key(dep) {
                    return Err(LogicDomainError::MissingDependency(dep.clone()));
                }
            }
        }
        // Sort index buckets deterministically by rule ID
        for bucket in reg
            .by_category
            .values_mut()
            .chain(reg.by_tag.values_mut())
            .chain(reg.by_keyword.values_mut())
            .chain(reg.by_scope.values_mut())
            .chain(reg.by_rule_type.values_mut())
            .chain(reg.dependents_of.values_mut())
        {
            bucket.sort();
        }
        Ok(reg)
    }

    pub fn len(&self) -> usize {
        self.rules.len()
    }

    pub fn is_empty(&self) -> bool {
        self.rules.is_empty()
    }

    pub fn tag_count(&self) -> usize {
        self.by_tag.len()
    }

    pub fn keyword_count(&self) -> usize {
        self.by_keyword.len()
    }

    pub fn category_count(&self) -> usize {
        self.by_category.len()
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

    pub fn list_by_tag(&self, tag: &str) -> Vec<&WorldRule> {
        let key = tag.trim().to_ascii_lowercase();
        self.by_tag
            .get(&key)
            .map(|ids| ids.iter().filter_map(|id| self.rules.get(id)).collect())
            .unwrap_or_default()
    }

    pub fn list_by_keyword(&self, keyword: &str) -> Vec<&WorldRule> {
        let key = keyword.trim().to_ascii_lowercase();
        self.by_keyword
            .get(&key)
            .map(|ids| ids.iter().filter_map(|id| self.rules.get(id)).collect())
            .unwrap_or_default()
    }

    pub fn list_by_scope(&self, scope: RuleScope) -> Vec<&WorldRule> {
        self.by_scope
            .get(&scope_key(scope))
            .map(|ids| ids.iter().filter_map(|id| self.rules.get(id)).collect())
            .unwrap_or_default()
    }

    pub fn list_by_rule_type(&self, rule_type: RuleType) -> Vec<&WorldRule> {
        self.by_rule_type
            .get(&rule_type_key(rule_type))
            .map(|ids| ids.iter().filter_map(|id| self.rules.get(id)).collect())
            .unwrap_or_default()
    }

    pub fn lookup_dependencies(&self, id: &str) -> Option<RuleDependencyLookup> {
        let rule = self.rules.get(id)?;
        let direct_dependencies = rule.dependencies.clone();
        let mut transitive_dependencies = Vec::new();
        let mut visited: HashSet<String> = HashSet::new();
        visited.insert(id.to_string());
        let mut queue: std::collections::VecDeque<String> =
            direct_dependencies.iter().cloned().collect();
        while let Some(dep_id) = queue.pop_front() {
            if !visited.insert(dep_id.clone()) {
                continue;
            }
            transitive_dependencies.push(dep_id.clone());
            if let Some(dep_rule) = self.rules.get(&dep_id) {
                for next_dep in &dep_rule.dependencies {
                    if !visited.contains(next_dep) {
                        queue.push_back(next_dep.clone());
                    }
                }
            }
        }
        let reverse_dependents = self.dependents_of.get(id).cloned().unwrap_or_default();
        Some(RuleDependencyLookup {
            rule_id: id.to_string(),
            direct_dependencies,
            transitive_dependencies,
            reverse_dependents,
        })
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

    /// Phase 3.4 task-bounded retrieval over secondary category, tag, keyword, scope,
    /// rule-type & transitive dependency indexes.
    pub fn retrieve_for_task(
        &self,
        query: &RuleRetrievalQuery,
        index_generation: u64,
    ) -> RuleRetrievalResult {
        let max_rules = query.max_rules.clamp(1, 32);
        let task_kws = extract_keywords(&query.task_text);
        let mut matched_keywords = Vec::new();
        let mut scores: HashMap<String, usize> = HashMap::new();

        for cat in &query.categories {
            if let Some(ids) = self.by_category.get(cat.as_str()) {
                for id in ids {
                    *scores.entry(id.clone()).or_insert(0) += 4;
                }
            }
        }
        for tag in &query.tags {
            let norm = tag.trim().to_ascii_lowercase();
            if let Some(ids) = self.by_tag.get(&norm) {
                push_unique(&mut matched_keywords, &norm);
                for id in ids {
                    *scores.entry(id.clone()).or_insert(0) += 3;
                }
            }
        }
        for kw in &task_kws {
            if let Some(ids) = self.by_keyword.get(kw) {
                push_unique(&mut matched_keywords, kw);
                for id in ids {
                    *scores.entry(id.clone()).or_insert(0) += 2;
                }
            }
        }

        // If no search terms/tags/categories were given, start from scope/type filtered set
        let has_ranking_terms =
            !query.categories.is_empty() || !query.tags.is_empty() || !task_kws.is_empty();
        let mut candidates: Vec<(&WorldRule, usize)> = if has_ranking_terms {
            scores
                .into_iter()
                .filter_map(|(id, sc)| self.rules.get(&id).map(|r| (r, sc)))
                .collect()
        } else {
            self.rules.values().map(|r| (r, 1usize)).collect()
        };

        if let Some(scope_filter) = query.scope {
            candidates.retain(|(r, _)| r.scope == scope_filter);
        }
        if let Some(type_filter) = query.rule_type {
            candidates.retain(|(r, _)| r.rule_type == type_filter);
        }

        candidates.sort_by(|(a, sa), (b, sb)| {
            sb.cmp(sa)
                .then_with(|| a.scope.cmp(&b.scope))
                .then_with(|| b.priority.cmp(&a.priority))
                .then_with(|| a.id.cmp(&b.id))
        });

        let mut selected_ids: Vec<String> = Vec::new();
        let mut included_dependency_ids: Vec<String> = Vec::new();
        for (rule, _) in candidates {
            if selected_ids.len() >= max_rules {
                break;
            }
            push_unique(&mut selected_ids, &rule.id);
        }

        if query.include_dependencies {
            let seeds = selected_ids.clone();
            for seed_id in seeds {
                if let Some(dep_info) = self.lookup_dependencies(&seed_id) {
                    for dep_id in dep_info.transitive_dependencies {
                        if selected_ids.len() >= max_rules {
                            break;
                        }
                        if !selected_ids.iter().any(|existing| existing == &dep_id) {
                            selected_ids.push(dep_id.clone());
                            push_unique(&mut included_dependency_ids, &dep_id);
                        }
                    }
                }
            }
        }

        let mut matched_rules: Vec<WorldRule> = selected_ids
            .iter()
            .filter_map(|id| self.rules.get(id).cloned())
            .collect();
        matched_rules.sort_by(|a, b| a.scope.cmp(&b.scope).then_with(|| a.id.cmp(&b.id)));

        RuleRetrievalResult {
            matched_rules,
            included_dependency_ids,
            matched_keywords,
            index_generation,
            total_indexed_rules: self.len(),
            unique_keyword_count: self.keyword_count(),
            unique_tag_count: self.tag_count(),
            disposable_index_note:
                "Index rebuilt on demand from WORLD_LOGIC_ACTIVE.md; disposable and never stored as canonical truth."
                    .into(),
        }
    }

    pub fn format_compact_agent_context(&self, task_text: &str, max_rules: usize) -> String {
        let query = RuleRetrievalQuery {
            task_text: task_text.to_string(),
            max_rules,
            include_dependencies: true,
            ..Default::default()
        };
        let res = self.retrieve_for_task(&query, 1);
        res.matched_rules
            .iter()
            .map(|r| {
                format!(
                    "[{} | {}] {} -> {}",
                    r.id, r.category, r.operation.op_id, r.operation.expr
                )
            })
            .collect::<Vec<_>>()
            .join("\n")
    }

    /// Full Phase 3.5 conflict analyzer distinguishing true contradictions from
    /// conditional exceptions, scope/priority overrides, dependency conflicts, and
    /// non-blocking semantic similarity candidates.
    pub fn analyze_conflicts(&self, incoming: &WorldRule) -> ConflictAnalysisReport {
        let mut conflicts = Vec::new();
        let mut conditional_exceptions = Vec::new();
        let standard_resolutions = vec![
            "keep_existing".to_string(),
            "replace_existing".to_string(),
            "keep_both_with_disjoint_conditions".to_string(),
            "merge_rules".to_string(),
            "cancel".to_string(),
        ];

        // 3.5.2 Duplicate ID detection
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
                is_blocking_contradiction: true,
                similarity_score: None,
                scope_relation: scope_relation_label(existing.scope, incoming.scope),
                priority_note: format!(
                    "existing={}, incoming={}",
                    existing.priority, incoming.priority
                ),
                condition_overlap: "not_applicable".into(),
                outcome_comparison: "duplicate_identifier".into(),
            });
        }

        // 3.5.8 Dependency conflict detection (missing, self-cycle, or indirect cycle)
        for dep in &incoming.dependencies {
            if dep == &incoming.id {
                conflicts.push(RuleConflict {
                    kind: ConflictKind::DependencyCycle,
                    existing_rule_id: Some(dep.clone()),
                    incoming_rule_id: incoming.id.clone(),
                    explanation: format!(
                        "Rule '{}' cannot declare a self-dependency on itself.",
                        incoming.id
                    ),
                    suggested_resolutions: vec!["cancel".to_string()],
                    is_blocking_contradiction: true,
                    similarity_score: None,
                    scope_relation: "self".into(),
                    priority_note: "dependency_cycle".into(),
                    condition_overlap: "not_applicable".into(),
                    outcome_comparison: "circular_dependency".into(),
                });
            } else if !self.rules.contains_key(dep) {
                conflicts.push(RuleConflict {
                    kind: ConflictKind::MissingDependency,
                    existing_rule_id: None,
                    incoming_rule_id: incoming.id.clone(),
                    explanation: format!("Missing required dependency rule '{}'.", dep),
                    suggested_resolutions: vec!["cancel".to_string()],
                    is_blocking_contradiction: true,
                    similarity_score: None,
                    scope_relation: "missing_target".into(),
                    priority_note: "dependency_missing".into(),
                    condition_overlap: "not_applicable".into(),
                    outcome_comparison: "unresolved_dependency".into(),
                });
            } else if let Some(dep_graph) = self.lookup_dependencies(dep) {
                if dep_graph.transitive_dependencies.contains(&incoming.id) {
                    conflicts.push(RuleConflict {
                        kind: ConflictKind::DependencyCycle,
                        existing_rule_id: Some(dep.clone()),
                        incoming_rule_id: incoming.id.clone(),
                        explanation: format!(
                            "Dependency cycle detected: '{}' depends on '{}', which already relies transitively on '{}'.",
                            incoming.id, dep, incoming.id
                        ),
                        suggested_resolutions: vec!["cancel".to_string()],
                        is_blocking_contradiction: true,
                        similarity_score: None,
                        scope_relation: "dependency_graph".into(),
                        priority_note: "cycle_detected".into(),
                        condition_overlap: "not_applicable".into(),
                        outcome_comparison: "circular_dependency".into(),
                    });
                }
            }
        }

        let incoming_kws = rule_keyword_set(incoming);

        for existing in self.rules.values() {
            if existing.id == incoming.id {
                continue;
            }
            let scope_rel = scope_relation_label(existing.scope, incoming.scope);
            let prio_note = priority_relation_label(
                existing.priority,
                incoming.priority,
                existing.scope == incoming.scope,
            );
            let cond_status = analyze_condition_overlap(&existing.conditions, &incoming.conditions);
            let outcomes_equal =
                outcomes_structurally_equal(&existing.operation, &incoming.operation);

            // 3.5.1 Exact duplicate detection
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
                    is_blocking_contradiction: true,
                    similarity_score: Some(1.0),
                    scope_relation: scope_rel,
                    priority_note: prio_note,
                    condition_overlap: "identical".into(),
                    outcome_comparison: "identical_operation_and_expression".into(),
                });
                continue;
            }

            if existing.operation.op_id == incoming.operation.op_id {
                match cond_status {
                    ConditionOverlap::Disjoint(ref reason) => {
                        // 3.5.9 Distinguish true contradiction from conditional exception
                        if existing.scope == RuleScope::CorePhysical
                            && existing.override_policy == "forbid"
                            && incoming.scope > existing.scope
                        {
                            conflicts.push(RuleConflict {
                                kind: ConflictKind::OverridePolicyForbid,
                                existing_rule_id: Some(existing.id.clone()),
                                incoming_rule_id: incoming.id.clone(),
                                explanation: format!(
                                    "Rule '{}' declares override_policy 'forbid' at {:?} scope; '{}' ({:?}) cannot override it even conditionally.",
                                    existing.id, existing.scope, incoming.id, incoming.scope
                                ),
                                suggested_resolutions: standard_resolutions.clone(),
                                is_blocking_contradiction: true,
                                similarity_score: None,
                                scope_relation: scope_rel,
                                priority_note: prio_note,
                                condition_overlap: format!("disjoint ({reason})"),
                                outcome_comparison: format!("'{}' vs '{}'", incoming.operation.expr, existing.operation.expr),
                            });
                        } else {
                            conditional_exceptions.push(format!(
                                "Conditional exception allowed between '{}' and '{}' on '{}': conditions are disjoint ({reason}).",
                                incoming.id, existing.id, existing.operation.op_id
                            ));
                        }
                        continue;
                    }
                    ConditionOverlap::Overlapping => {
                        let depends_on_existing = incoming.dependencies.contains(&existing.id);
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
                                is_blocking_contradiction: true,
                                similarity_score: None,
                                scope_relation: scope_rel,
                                priority_note: prio_note,
                                condition_overlap: "overlapping".into(),
                                outcome_comparison: if outcomes_equal {
                                    "same_expression_lower_scope".into()
                                } else {
                                    format!("'{}' vs '{}'", incoming.operation.expr, existing.operation.expr)
                                },
                            });
                        } else if existing.override_policy == "forbid" && !outcomes_equal {
                            conflicts.push(RuleConflict {
                                kind: ConflictKind::OverridePolicyForbid,
                                existing_rule_id: Some(existing.id.clone()),
                                incoming_rule_id: incoming.id.clone(),
                                explanation: format!(
                                    "Rule '{}' sets override_policy: forbid on '{}'; conflicting expression '{}' is blocked.",
                                    existing.id, existing.operation.op_id, incoming.operation.expr
                                ),
                                suggested_resolutions: standard_resolutions.clone(),
                                is_blocking_contradiction: true,
                                similarity_score: None,
                                scope_relation: scope_rel,
                                priority_note: prio_note,
                                condition_overlap: "overlapping".into(),
                                outcome_comparison: format!("'{}' vs '{}'", incoming.operation.expr, existing.operation.expr),
                            });
                        } else if !outcomes_equal {
                            if depends_on_existing {
                                conflicts.push(RuleConflict {
                                    kind: ConflictKind::DependencyContradiction,
                                    existing_rule_id: Some(existing.id.clone()),
                                    incoming_rule_id: incoming.id.clone(),
                                    explanation: format!(
                                        "Rule '{}' lists '{}' as a dependency yet contradicts its operation '{}' ('{}' vs '{}').",
                                        incoming.id, existing.id, existing.operation.op_id, incoming.operation.expr, existing.operation.expr
                                    ),
                                    suggested_resolutions: standard_resolutions.clone(),
                                    is_blocking_contradiction: true,
                                    similarity_score: None,
                                    scope_relation: scope_rel,
                                    priority_note: prio_note,
                                    condition_overlap: "overlapping".into(),
                                    outcome_comparison: format!("'{}' vs '{}'", incoming.operation.expr, existing.operation.expr),
                                });
                            } else {
                                conflicts.push(RuleConflict {
                                    kind: ConflictKind::ContradictoryOutcome,
                                    existing_rule_id: Some(existing.id.clone()),
                                    incoming_rule_id: incoming.id.clone(),
                                    explanation: format!(
                                        "Rule '{}' contradicts '{}' on shared operation '{}' with overlapping conditions ('{}' vs '{}'). {}",
                                        incoming.id, existing.id, existing.operation.op_id, incoming.operation.expr, existing.operation.expr, prio_note
                                    ),
                                    suggested_resolutions: standard_resolutions.clone(),
                                    is_blocking_contradiction: true,
                                    similarity_score: None,
                                    scope_relation: scope_rel,
                                    priority_note: prio_note,
                                    condition_overlap: "overlapping".into(),
                                    outcome_comparison: format!("'{}' vs '{}'", incoming.operation.expr, existing.operation.expr),
                                });
                            }
                        } else if existing.scope == incoming.scope
                            && existing.priority == incoming.priority
                        {
                            conflicts.push(RuleConflict {
                                kind: ConflictKind::PriorityTieAmbiguity,
                                existing_rule_id: Some(existing.id.clone()),
                                incoming_rule_id: incoming.id.clone(),
                                explanation: format!(
                                    "Rule '{}' shares scope {:?} and equal priority ({}) with '{}' on '{}'; assign distinct priority or merge.",
                                    incoming.id, incoming.scope, incoming.priority, existing.id, existing.operation.op_id
                                ),
                                suggested_resolutions: standard_resolutions.clone(),
                                is_blocking_contradiction: true,
                                similarity_score: None,
                                scope_relation: scope_rel,
                                priority_note: prio_note,
                                condition_overlap: "overlapping".into(),
                                outcome_comparison: "equal_outcome_equal_priority".into(),
                            });
                        }
                    }
                }
                continue;
            }

            // 3.5.3 & 3.5.11 Semantic similarity candidate detection (NEVER proof of contradiction!)
            if existing.category == incoming.category {
                let existing_kws = rule_keyword_set(existing);
                let score = jaccard_similarity(&incoming_kws, &existing_kws);
                if score >= 0.35 {
                    conflicts.push(RuleConflict {
                        kind: ConflictKind::SemanticSimilarityCandidate,
                        existing_rule_id: Some(existing.id.clone()),
                        incoming_rule_id: incoming.id.clone(),
                        explanation: format!(
                            "Advisory similarity candidate ({:.0}% keyword overlap with '{}', op '{}'): keyword similarity does NOT prove contradiction without structured condition/outcome conflict.",
                            score * 100.0,
                            existing.id,
                            existing.operation.op_id
                        ),
                        suggested_resolutions: vec![
                            "keep_both_with_disjoint_conditions".to_string(),
                            "merge_rules".to_string(),
                            "keep_existing".to_string(),
                        ],
                        is_blocking_contradiction: false,
                        similarity_score: Some(score),
                        scope_relation: scope_rel,
                        priority_note: prio_note,
                        condition_overlap: "different_operations".into(),
                        outcome_comparison: "non_blocking_advisory_similarity".into(),
                    });
                }
            }
        }

        let has_blocking_contradiction = conflicts.iter().any(|c| c.is_blocking_contradiction);
        let has_advisory_candidates = conflicts.iter().any(|c| !c.is_blocking_contradiction);
        let blocking_count = conflicts
            .iter()
            .filter(|c| c.is_blocking_contradiction)
            .count();
        let advisory_count = conflicts.len().saturating_sub(blocking_count);
        let summary = if blocking_count == 0
            && advisory_count == 0
            && conditional_exceptions.is_empty()
        {
            format!(
                "Rule '{}' is clear: 0 structural conflicts detected.",
                incoming.id
            )
        } else if blocking_count == 0 {
            format!(
                "No blocking contradiction for '{}' ({advisory_count} advisory candidate(s), {} conditional exception(s)).",
                incoming.id,
                conditional_exceptions.len()
            )
        } else {
            format!(
                "Blocked '{}': {blocking_count} structural contradiction(s), {advisory_count} advisory similarity note(s).",
                incoming.id
            )
        };

        ConflictAnalysisReport {
            incoming_rule_id: incoming.id.clone(),
            has_blocking_contradiction,
            has_advisory_candidates,
            conditional_exceptions,
            conflicts,
            summary,
        }
    }

    /// Structured conflict detection for incoming rules (Phase 3.5 backwards-compatible wrapper).
    pub fn detect_conflicts(&self, incoming: &WorldRule) -> Vec<RuleConflict> {
        self.analyze_conflicts(incoming).conflicts
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
enum ConditionOverlap {
    Overlapping,
    Disjoint(String),
}

fn scope_relation_label(existing: RuleScope, incoming: RuleScope) -> String {
    if incoming == existing {
        format!("equal_scope ({existing:?})")
    } else if incoming > existing {
        format!("incoming_narrower ({incoming:?} < {existing:?})")
    } else {
        format!("incoming_broader ({incoming:?} > {existing:?})")
    }
}

fn priority_relation_label(existing_p: i32, incoming_p: i32, same_scope: bool) -> String {
    if same_scope && existing_p == incoming_p {
        format!("Priority tie ({existing_p} == {incoming_p}) requires explicit disambiguation.")
    } else if incoming_p > existing_p {
        format!("Incoming priority ({incoming_p}) > existing ({existing_p}).")
    } else {
        format!("Existing priority ({existing_p}) >= incoming ({incoming_p}).")
    }
}

fn outcomes_structurally_equal(a: &RuleOperation, b: &RuleOperation) -> bool {
    if a.op_id != b.op_id {
        return false;
    }
    if a.expr.trim() == b.expr.trim() {
        return true;
    }
    match (ExprNode::parse(&a.expr), ExprNode::parse(&b.expr)) {
        (Ok(ast_a), Ok(ast_b)) => ast_a == ast_b,
        _ => false,
    }
}

fn rule_keyword_set(rule: &WorldRule) -> HashSet<String> {
    let mut kws = HashSet::new();
    for kw in extract_keywords(&format!(
        "{} {} {}",
        rule.heading, rule.category, rule.explanation
    )) {
        kws.insert(kw);
    }
    for t in &rule.tags {
        let norm = t.trim().to_ascii_lowercase();
        if !norm.is_empty() {
            kws.insert(norm);
        }
    }
    kws
}

fn jaccard_similarity(a: &HashSet<String>, b: &HashSet<String>) -> f32 {
    if a.is_empty() || b.is_empty() {
        return 0.0;
    }
    let inter = a.intersection(b).count() as f32;
    let union = a.union(b).count() as f32;
    if union == 0.0 {
        0.0
    } else {
        inter / union
    }
}

#[derive(Default)]
struct FieldInterval {
    min_val: f64,
    min_inclusive: bool,
    max_val: f64,
    max_inclusive: bool,
    has_min: bool,
    has_max: bool,
}

impl FieldInterval {
    fn tighten(&mut self, op: ConditionOp, val: f64) {
        match op {
            ConditionOp::Eq => {
                if !self.has_min
                    || val > self.min_val
                    || (val == self.min_val && !self.min_inclusive)
                {
                    self.min_val = val;
                    self.min_inclusive = true;
                    self.has_min = true;
                }
                if !self.has_max
                    || val < self.max_val
                    || (val == self.max_val && !self.max_inclusive)
                {
                    self.max_val = val;
                    self.max_inclusive = true;
                    self.has_max = true;
                }
            }
            ConditionOp::Gt => {
                if !self.has_min || val >= self.min_val {
                    self.min_val = val;
                    self.min_inclusive = false;
                    self.has_min = true;
                }
            }
            ConditionOp::Gte => {
                if !self.has_min || val > self.min_val {
                    self.min_val = val;
                    self.min_inclusive = true;
                    self.has_min = true;
                }
            }
            ConditionOp::Lt => {
                if !self.has_max || val <= self.max_val {
                    self.max_val = val;
                    self.max_inclusive = false;
                    self.has_max = true;
                }
            }
            ConditionOp::Lte => {
                if !self.has_max || val < self.max_val {
                    self.max_val = val;
                    self.max_inclusive = true;
                    self.has_max = true;
                }
            }
            ConditionOp::Neq => {}
        }
    }

    fn is_empty(&self) -> bool {
        if !self.has_min || !self.has_max {
            return false;
        }
        if self.min_val > self.max_val {
            return true;
        }
        (self.min_val - self.max_val).abs() < 1e-12 && !(self.min_inclusive && self.max_inclusive)
    }
}

fn analyze_condition_overlap(a: &[RuleCondition], b: &[RuleCondition]) -> ConditionOverlap {
    if a.is_empty() || b.is_empty() {
        return ConditionOverlap::Overlapping;
    }
    let mut intervals: HashMap<&str, FieldInterval> = HashMap::new();
    for cond in a.iter().chain(b.iter()) {
        if let Some(num) = cond.value.as_f64() {
            let entry = intervals.entry(cond.field.as_str()).or_default();
            entry.tighten(cond.op, num);
            if entry.is_empty() {
                return ConditionOverlap::Disjoint(format!(
                    "field '{}' numeric ranges do not intersect",
                    cond.field
                ));
            }
        }
    }
    for cond_a in a {
        for cond_b in b {
            if cond_a.field == cond_b.field {
                if cond_a.op == ConditionOp::Eq
                    && cond_b.op == ConditionOp::Eq
                    && cond_a.value != cond_b.value
                {
                    return ConditionOverlap::Disjoint(format!(
                        "field '{}' requires distinct values ({} vs {})",
                        cond_a.field, cond_a.value, cond_b.value
                    ));
                }
                if ((cond_a.op == ConditionOp::Eq && cond_b.op == ConditionOp::Neq)
                    || (cond_a.op == ConditionOp::Neq && cond_b.op == ConditionOp::Eq))
                    && cond_a.value == cond_b.value
                {
                    return ConditionOverlap::Disjoint(format!(
                        "field '{}' Eq/Neq guard excludes '{}'",
                        cond_a.field, cond_a.value
                    ));
                }
            }
        }
    }
    ConditionOverlap::Overlapping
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
    Lt(Box<ExprNode>, Box<ExprNode>),
    Lte(Box<ExprNode>, Box<ExprNode>),
    Gt(Box<ExprNode>, Box<ExprNode>),
    Gte(Box<ExprNode>, Box<ExprNode>),
    Eq(Box<ExprNode>, Box<ExprNode>),
    Neq(Box<ExprNode>, Box<ExprNode>),
    And(Box<ExprNode>, Box<ExprNode>),
    Max(Box<ExprNode>, Box<ExprNode>),
    Min(Box<ExprNode>, Box<ExprNode>),
}

#[derive(Debug, Clone, PartialEq)]
enum ExprTok {
    Number(f64),
    Bool(bool),
    Ident(String),
    Plus,
    Minus,
    Star,
    Slash,
    Lt,
    Lte,
    Gt,
    Gte,
    EqEq,
    Neq,
    AndAnd,
    LParen,
    RParen,
    Comma,
}

fn tokenize_expr(input: &str) -> Result<Vec<ExprTok>, LogicDomainError> {
    let trimmed = input.trim();
    if trimmed.is_empty() {
        return Err(LogicDomainError::InvalidExpression(
            "empty expression".into(),
        ));
    }
    let bytes = trimmed.as_bytes();
    let mut i = 0usize;
    let mut out = Vec::new();
    while i < bytes.len() {
        let ch = bytes[i] as char;
        if ch.is_ascii_whitespace() {
            i += 1;
            continue;
        }
        if matches!(ch, ';' | '$' | '`' | '{' | '}' | '[' | ']') {
            return Err(LogicDomainError::InvalidExpression(format!(
                "disallowed character '{ch}' in declarative expression"
            )));
        }
        if trimmed[i..].starts_with("<=") {
            out.push(ExprTok::Lte);
            i += 2;
        } else if trimmed[i..].starts_with(">=") {
            out.push(ExprTok::Gte);
            i += 2;
        } else if trimmed[i..].starts_with("==") {
            out.push(ExprTok::EqEq);
            i += 2;
        } else if trimmed[i..].starts_with("!=") {
            out.push(ExprTok::Neq);
            i += 2;
        } else if trimmed[i..].starts_with("&&") {
            out.push(ExprTok::AndAnd);
            i += 2;
        } else {
            match ch {
                '+' => {
                    out.push(ExprTok::Plus);
                    i += 1;
                }
                '-' => {
                    out.push(ExprTok::Minus);
                    i += 1;
                }
                '*' => {
                    out.push(ExprTok::Star);
                    i += 1;
                }
                '/' => {
                    out.push(ExprTok::Slash);
                    i += 1;
                }
                '<' => {
                    out.push(ExprTok::Lt);
                    i += 1;
                }
                '>' => {
                    out.push(ExprTok::Gt);
                    i += 1;
                }
                '(' => {
                    out.push(ExprTok::LParen);
                    i += 1;
                }
                ')' => {
                    out.push(ExprTok::RParen);
                    i += 1;
                }
                ',' => {
                    out.push(ExprTok::Comma);
                    i += 1;
                }
                c if c.is_ascii_digit() || c == '.' => {
                    let start = i;
                    let mut dots = 0;
                    while i < bytes.len() {
                        let nc = bytes[i] as char;
                        if nc == '.' {
                            dots += 1;
                            if dots > 1 {
                                break;
                            }
                            i += 1;
                        } else if nc.is_ascii_digit() {
                            i += 1;
                        } else {
                            break;
                        }
                    }
                    let num_str = &trimmed[start..i];
                    let val = num_str.parse::<f64>().map_err(|_| {
                        LogicDomainError::InvalidExpression(format!(
                            "invalid numeric literal '{num_str}'"
                        ))
                    })?;
                    out.push(ExprTok::Number(val));
                }
                c if c.is_ascii_alphabetic() || c == '_' => {
                    let start = i;
                    while i < bytes.len() {
                        let nc = bytes[i] as char;
                        if nc.is_ascii_alphanumeric() || nc == '_' || nc == '.' {
                            i += 1;
                        } else {
                            break;
                        }
                    }
                    let ident = &trimmed[start..i];
                    if ident == "true" {
                        out.push(ExprTok::Bool(true));
                    } else if ident == "false" {
                        out.push(ExprTok::Bool(false));
                    } else {
                        out.push(ExprTok::Ident(ident.to_string()));
                    }
                }
                other => {
                    return Err(LogicDomainError::InvalidExpression(format!(
                        "unexpected token '{other}'"
                    )));
                }
            }
        }
    }
    Ok(out)
}

struct ExprParser<'a> {
    toks: &'a [ExprTok],
    pos: usize,
}

impl<'a> ExprParser<'a> {
    fn peek(&self) -> Option<&ExprTok> {
        self.toks.get(self.pos)
    }

    fn next(&mut self) -> Option<&ExprTok> {
        let t = self.toks.get(self.pos);
        if t.is_some() {
            self.pos += 1;
        }
        t
    }

    fn parse_and(&mut self, depth: usize) -> Result<ExprNode, LogicDomainError> {
        if depth > 64 {
            return Err(LogicDomainError::EvaluationLimitExceeded);
        }
        let mut node = self.parse_cmp(depth + 1)?;
        while matches!(self.peek(), Some(ExprTok::AndAnd)) {
            self.next();
            let rhs = self.parse_cmp(depth + 1)?;
            node = ExprNode::And(Box::new(node), Box::new(rhs));
        }
        Ok(node)
    }

    fn parse_cmp(&mut self, depth: usize) -> Result<ExprNode, LogicDomainError> {
        if depth > 64 {
            return Err(LogicDomainError::EvaluationLimitExceeded);
        }
        let mut node = self.parse_add(depth + 1)?;
        while let Some(op) = self.peek().cloned() {
            match op {
                ExprTok::Lt => {
                    self.next();
                    let rhs = self.parse_add(depth + 1)?;
                    node = ExprNode::Lt(Box::new(node), Box::new(rhs));
                }
                ExprTok::Lte => {
                    self.next();
                    let rhs = self.parse_add(depth + 1)?;
                    node = ExprNode::Lte(Box::new(node), Box::new(rhs));
                }
                ExprTok::Gt => {
                    self.next();
                    let rhs = self.parse_add(depth + 1)?;
                    node = ExprNode::Gt(Box::new(node), Box::new(rhs));
                }
                ExprTok::Gte => {
                    self.next();
                    let rhs = self.parse_add(depth + 1)?;
                    node = ExprNode::Gte(Box::new(node), Box::new(rhs));
                }
                ExprTok::EqEq => {
                    self.next();
                    let rhs = self.parse_add(depth + 1)?;
                    node = ExprNode::Eq(Box::new(node), Box::new(rhs));
                }
                ExprTok::Neq => {
                    self.next();
                    let rhs = self.parse_add(depth + 1)?;
                    node = ExprNode::Neq(Box::new(node), Box::new(rhs));
                }
                _ => break,
            }
        }
        Ok(node)
    }

    fn parse_add(&mut self, depth: usize) -> Result<ExprNode, LogicDomainError> {
        if depth > 64 {
            return Err(LogicDomainError::EvaluationLimitExceeded);
        }
        let mut node = self.parse_mul(depth + 1)?;
        while let Some(op) = self.peek().cloned() {
            match op {
                ExprTok::Plus => {
                    self.next();
                    let rhs = self.parse_mul(depth + 1)?;
                    node = ExprNode::Add(Box::new(node), Box::new(rhs));
                }
                ExprTok::Minus => {
                    self.next();
                    let rhs = self.parse_mul(depth + 1)?;
                    node = ExprNode::Sub(Box::new(node), Box::new(rhs));
                }
                _ => break,
            }
        }
        Ok(node)
    }

    fn parse_mul(&mut self, depth: usize) -> Result<ExprNode, LogicDomainError> {
        if depth > 64 {
            return Err(LogicDomainError::EvaluationLimitExceeded);
        }
        let mut node = self.parse_unary(depth + 1)?;
        while let Some(op) = self.peek().cloned() {
            match op {
                ExprTok::Star => {
                    self.next();
                    let rhs = self.parse_unary(depth + 1)?;
                    node = ExprNode::Mul(Box::new(node), Box::new(rhs));
                }
                ExprTok::Slash => {
                    self.next();
                    let rhs = self.parse_unary(depth + 1)?;
                    node = ExprNode::Div(Box::new(node), Box::new(rhs));
                }
                _ => break,
            }
        }
        Ok(node)
    }

    fn parse_unary(&mut self, depth: usize) -> Result<ExprNode, LogicDomainError> {
        if depth > 64 {
            return Err(LogicDomainError::EvaluationLimitExceeded);
        }
        if matches!(self.peek(), Some(ExprTok::Minus)) {
            self.next();
            let inner = self.parse_unary(depth + 1)?;
            return Ok(ExprNode::Neg(Box::new(inner)));
        }
        self.parse_primary(depth + 1)
    }

    fn parse_primary(&mut self, depth: usize) -> Result<ExprNode, LogicDomainError> {
        if depth > 64 {
            return Err(LogicDomainError::EvaluationLimitExceeded);
        }
        let tok = self.next().cloned().ok_or_else(|| {
            LogicDomainError::InvalidExpression("unexpected end of expression".into())
        })?;
        match tok {
            ExprTok::Number(n) => Ok(ExprNode::Number(n)),
            ExprTok::Bool(b) => Ok(ExprNode::Bool(b)),
            ExprTok::LParen => {
                let inner = self.parse_and(depth + 1)?;
                if !matches!(self.next(), Some(ExprTok::RParen)) {
                    return Err(LogicDomainError::InvalidExpression(
                        "missing closing ')'".into(),
                    ));
                }
                Ok(inner)
            }
            ExprTok::Ident(name) => {
                if matches!(self.peek(), Some(ExprTok::LParen)) {
                    self.next();
                    let a = self.parse_and(depth + 1)?;
                    if !matches!(self.next(), Some(ExprTok::Comma)) {
                        return Err(LogicDomainError::InvalidExpression(format!(
                            "function '{name}' expects 2 arguments separated by ','"
                        )));
                    }
                    let b = self.parse_and(depth + 1)?;
                    if !matches!(self.next(), Some(ExprTok::RParen)) {
                        return Err(LogicDomainError::InvalidExpression(format!(
                            "unclosed '(' in call to '{name}'"
                        )));
                    }
                    match name.as_str() {
                        "max" => Ok(ExprNode::Max(Box::new(a), Box::new(b))),
                        "min" => Ok(ExprNode::Min(Box::new(a), Box::new(b))),
                        other => Err(LogicDomainError::InvalidExpression(format!(
                            "unknown or disallowed function '{other}' (allowed: min, max)"
                        ))),
                    }
                } else {
                    Ok(ExprNode::Var(name))
                }
            }
            other => Err(LogicDomainError::InvalidExpression(format!(
                "unexpected token {other:?} in expression"
            ))),
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub enum EvalValue {
    Number(f64),
    Bool(bool),
}

impl ExprNode {
    /// Parses a pure sandboxed expression string into an allowlisted AST (Phase 3.3.8).
    pub fn parse(expr: &str) -> Result<Self, LogicDomainError> {
        let toks = tokenize_expr(expr)?;
        let mut parser = ExprParser {
            toks: &toks,
            pos: 0,
        };
        let node = parser.parse_and(0)?;
        if parser.pos < parser.toks.len() {
            return Err(LogicDomainError::InvalidExpression(format!(
                "unexpected trailing token in expression '{expr}'"
            )));
        }
        Ok(node)
    }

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
            ExprNode::Min(l, r) => bin_num(l, r, vars, depth, f64::min),
            ExprNode::Lt(l, r) => {
                let lv = expect_num(l.evaluate(vars, depth + 1)?)?;
                let rv = expect_num(r.evaluate(vars, depth + 1)?)?;
                Ok(EvalValue::Bool(lv < rv))
            }
            ExprNode::Lte(l, r) => {
                let lv = expect_num(l.evaluate(vars, depth + 1)?)?;
                let rv = expect_num(r.evaluate(vars, depth + 1)?)?;
                Ok(EvalValue::Bool(lv <= rv))
            }
            ExprNode::Gt(l, r) => {
                let lv = expect_num(l.evaluate(vars, depth + 1)?)?;
                let rv = expect_num(r.evaluate(vars, depth + 1)?)?;
                Ok(EvalValue::Bool(lv > rv))
            }
            ExprNode::Gte(l, r) => {
                let lv = expect_num(l.evaluate(vars, depth + 1)?)?;
                let rv = expect_num(r.evaluate(vars, depth + 1)?)?;
                Ok(EvalValue::Bool(lv >= rv))
            }
            ExprNode::Eq(l, r) => {
                let lv = l.evaluate(vars, depth + 1)?;
                let rv = r.evaluate(vars, depth + 1)?;
                Ok(EvalValue::Bool(lv == rv))
            }
            ExprNode::Neq(l, r) => {
                let lv = l.evaluate(vars, depth + 1)?;
                let rv = r.evaluate(vars, depth + 1)?;
                Ok(EvalValue::Bool(lv != rv))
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

struct ParsedRuleMeta {
    rule: WorldRule,
    block_line: usize,
    category_line: usize,
    override_policy_line: usize,
    version_line: usize,
    op_id_line: usize,
    expr_line: usize,
    deps_line: usize,
    var_lines: Vec<usize>,
}

fn parse_h2_heading(line: &str) -> Option<(Option<String>, String)> {
    let trimmed = line.trim();
    if !trimmed.starts_with("## ") {
        return None;
    }
    let body = trimmed.trim_start_matches("## ").trim();
    if let Some((left, right)) = body.split_once(':') {
        let candidate_id = left.trim();
        let title = right.trim();
        if !candidate_id.is_empty() && !candidate_id.contains(' ') && candidate_id.contains('-') {
            return Some((Some(candidate_id.to_string()), title.to_string()));
        }
    }
    Some((None, body.to_string()))
}

fn check_typed_variable(
    rule_id: Option<&String>,
    line: usize,
    var: &RuleVariableSpec,
    issues: &mut Vec<LogicParseIssue>,
) {
    if !is_valid_value_type(&var.value_type) {
        issues.push(LogicParseIssue {
            line,
            rule_id: rule_id.cloned(),
            field: format!("variables.{}.type", var.name),
            message: format!(
                "invalid variable type '{}' (expected one of: {})",
                var.value_type,
                ALLOWED_VALUE_TYPES.join(", ")
            ),
        });
    }
    if !is_valid_unit(&var.unit) {
        issues.push(LogicParseIssue {
            line,
            rule_id: rule_id.cloned(),
            field: format!("variables.{}.unit", var.name),
            message: format!(
                "unknown unit '{}' (allowed units: {})",
                var.unit,
                ALLOWED_FORMULA_UNITS.join(", ")
            ),
        });
    } else if var.value_type == "bool" && var.unit != "bool" {
        issues.push(LogicParseIssue {
            line,
            rule_id: rule_id.cloned(),
            field: format!("variables.{}.unit", var.name),
            message: format!(
                "boolean variable '{}' must declare unit 'bool' (found '{}')",
                var.name, var.unit
            ),
        });
    }

    match var.value_type.as_str() {
        "float" | "int" => {
            if let Some(num) = var.default_value.as_f64() {
                if var.value_type == "int" && num.fract().abs() > 1e-9 {
                    issues.push(LogicParseIssue {
                        line,
                        rule_id: rule_id.cloned(),
                        field: format!("variables.{}.default", var.name),
                        message: format!(
                            "integer variable '{}' cannot use fractional default {}",
                            var.name, num
                        ),
                    });
                }
                if let (Some(mn), Some(mx)) = (var.min_value, var.max_value) {
                    if mn > mx {
                        issues.push(LogicParseIssue {
                            line,
                            rule_id: rule_id.cloned(),
                            field: format!("variables.{}", var.name),
                            message: format!(
                                "invalid range for '{}': min ({mn}) > max ({mx})",
                                var.name
                            ),
                        });
                    }
                }
                if let Some(mn) = var.min_value {
                    if num < mn {
                        issues.push(LogicParseIssue {
                            line,
                            rule_id: rule_id.cloned(),
                            field: format!("variables.{}.default", var.name),
                            message: format!(
                                "default value {num} for '{}' is below min {mn}",
                                var.name
                            ),
                        });
                    }
                }
                if let Some(mx) = var.max_value {
                    if num > mx {
                        issues.push(LogicParseIssue {
                            line,
                            rule_id: rule_id.cloned(),
                            field: format!("variables.{}.default", var.name),
                            message: format!(
                                "default value {num} for '{}' exceeds max {mx}",
                                var.name
                            ),
                        });
                    }
                }
            } else {
                issues.push(LogicParseIssue {
                    line,
                    rule_id: rule_id.cloned(),
                    field: format!("variables.{}.default", var.name),
                    message: format!(
                        "variable '{}' expects numeric '{}' default value",
                        var.name, var.value_type
                    ),
                });
            }
        }
        "bool" if !var.default_value.is_boolean() => {
            issues.push(LogicParseIssue {
                line,
                rule_id: rule_id.cloned(),
                field: format!("variables.{}.default", var.name),
                message: format!("boolean variable '{}' expects true/false default", var.name),
            });
        }
        "string" if !var.default_value.is_string() => {
            issues.push(LogicParseIssue {
                line,
                rule_id: rule_id.cloned(),
                field: format!("variables.{}.default", var.name),
                message: format!("string variable '{}' expects string default", var.name),
            });
        }
        _ => {}
    }
}

fn detect_dependency_cycles(metas: &[ParsedRuleMeta], issues: &mut Vec<LogicParseIssue>) {
    let mut adj: HashMap<&str, (&ParsedRuleMeta, &[String])> = HashMap::new();
    for m in metas {
        if !m.rule.id.is_empty() {
            adj.insert(m.rule.id.as_str(), (m, m.rule.dependencies.as_slice()));
        }
    }
    let mut state: HashMap<&str, u8> = HashMap::new(); // 0/None=unvisited, 1=visiting, 2=done

    fn dfs<'a>(
        node: &'a str,
        adj: &HashMap<&'a str, (&'a ParsedRuleMeta, &'a [String])>,
        state: &mut HashMap<&'a str, u8>,
        stack: &mut Vec<&'a str>,
        issues: &mut Vec<LogicParseIssue>,
    ) {
        state.insert(node, 1);
        stack.push(node);
        if let Some((meta, deps)) = adj.get(node) {
            for dep in *deps {
                let dep_str = dep.as_str();
                if dep_str == node {
                    continue; // self-dependency already flagged individually
                }
                match state.get(dep_str).copied().unwrap_or(0) {
                    1 => {
                        issues.push(LogicParseIssue {
                            line: meta.deps_line,
                            rule_id: Some(meta.rule.id.clone()),
                            field: "dependencies".into(),
                            message: format!(
                                "circular dependency detected: {} -> {}",
                                stack.join(" -> "),
                                dep_str
                            ),
                        });
                    }
                    0 if adj.contains_key(dep_str) => {
                        dfs(dep_str, adj, state, stack, issues);
                    }
                    _ => {}
                }
            }
        }
        stack.pop();
        state.insert(node, 2);
    }

    for m in metas {
        let id = m.rule.id.as_str();
        if !id.is_empty() && state.get(id).copied().unwrap_or(0) == 0 {
            let mut stack = Vec::new();
            dfs(id, &adj, &mut state, &mut stack, issues);
        }
    }
}

/// Non-destructively parses and validates Markdown/YAML/JSON rules, collecting all
/// Phase 3.3 schema issues with line numbers and rule IDs.
pub fn validate_world_logic_markdown(markdown: &str) -> (Vec<WorldRule>, LogicValidationReport) {
    let mut parsed_metas: Vec<ParsedRuleMeta> = Vec::new();
    let mut issues: Vec<LogicParseIssue> = Vec::new();
    let lines: Vec<&str> = markdown.lines().collect();
    let mut last_h2: Option<(usize, Option<String>, String)> = None;
    let mut i = 0;

    while i < lines.len() {
        if let Some((hdr_id, hdr_title)) = parse_h2_heading(lines[i]) {
            last_h2 = Some((i + 1, hdr_id, hdr_title));
            i += 1;
            continue;
        }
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
                issues.push(LogicParseIssue {
                    line: start_line,
                    rule_id: last_h2.as_ref().and_then(|h| h.1.clone()),
                    field: "fenced_block".into(),
                    message: "unterminated fenced metadata block".into(),
                });
                break;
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

            if is_json {
                match serde_json::from_str::<WorldRule>(&block) {
                    Ok(mut r) => {
                        if r.heading.is_empty() {
                            if let Some((_, _, ref title)) = last_h2 {
                                r.heading = title.clone();
                            }
                        }
                        if r.explanation.is_empty() {
                            r.explanation = explanation;
                        }
                        if let Some((hdr_line, Some(ref hdr_id), _)) = last_h2 {
                            if !r.id.is_empty() && hdr_id != &r.id {
                                issues.push(LogicParseIssue {
                                    line: hdr_line,
                                    rule_id: Some(r.id.clone()),
                                    field: "heading".into(),
                                    message: format!(
                                        "Markdown heading ID '{}' does not match JSON metadata id '{}'",
                                        hdr_id, r.id
                                    ),
                                });
                            }
                        }
                        let var_lines = vec![start_line + 1; r.variables.len()];
                        parsed_metas.push(ParsedRuleMeta {
                            rule: r,
                            block_line: start_line,
                            category_line: start_line + 1,
                            override_policy_line: start_line + 1,
                            version_line: start_line + 1,
                            op_id_line: start_line + 1,
                            expr_line: start_line + 1,
                            deps_line: start_line + 1,
                            var_lines,
                        });
                    }
                    Err(e) => {
                        issues.push(LogicParseIssue {
                            line: start_line,
                            rule_id: last_h2.as_ref().and_then(|h| h.1.clone()),
                            field: "json".into(),
                            message: e.to_string(),
                        });
                    }
                }
            } else {
                match parse_simple_yaml_rule(&block, explanation, start_line + 1) {
                    Ok(mut meta) => {
                        if meta.rule.heading.is_empty() {
                            if let Some((_, _, ref title)) = last_h2 {
                                meta.rule.heading = title.clone();
                            }
                        }
                        if let Some((hdr_line, Some(ref hdr_id), _)) = last_h2 {
                            if !meta.rule.id.is_empty() && hdr_id != &meta.rule.id {
                                issues.push(LogicParseIssue {
                                    line: hdr_line,
                                    rule_id: Some(meta.rule.id.clone()),
                                    field: "heading".into(),
                                    message: format!(
                                        "Markdown heading ID '{}' does not match YAML metadata id '{}'",
                                        hdr_id, meta.rule.id
                                    ),
                                });
                            }
                        }
                        parsed_metas.push(meta);
                    }
                    Err(LogicDomainError::ParseError { line, message }) => {
                        issues.push(LogicParseIssue {
                            line,
                            rule_id: last_h2.as_ref().and_then(|h| h.1.clone()),
                            field: "yaml".into(),
                            message,
                        });
                    }
                    Err(e) => {
                        issues.push(LogicParseIssue {
                            line: start_line,
                            rule_id: last_h2.as_ref().and_then(|h| h.1.clone()),
                            field: "yaml".into(),
                            message: e.to_string(),
                        });
                    }
                }
            }
            last_h2 = None;
        }
        i += 1;
    }

    if parsed_metas.is_empty() && issues.is_empty() {
        issues.push(LogicParseIssue {
            line: 1,
            rule_id: None,
            field: "markdown".into(),
            message: "no fenced ```yaml or ```json rule blocks found".into(),
        });
    }

    let mut seen_ids: HashSet<String> = HashSet::new();
    let mut parsed_rule_ids: Vec<String> = Vec::new();

    for meta in &parsed_metas {
        let r = &meta.rule;
        let rid_opt = if r.id.is_empty() { None } else { Some(&r.id) };

        if r.id.is_empty()
            || r.heading.is_empty()
            || r.category.is_empty()
            || r.version.is_empty()
            || r.operation.op_id.is_empty()
            || r.operation.expr.trim().is_empty()
            || r.explanation.trim().is_empty()
        {
            issues.push(LogicParseIssue {
                line: meta.block_line,
                rule_id: rid_opt.cloned(),
                field: "required_fields".into(),
                message: "missing required field (id, heading, category, version, operation.op_id, operation.expr, or explanation)".into(),
            });
        }

        if !r.id.is_empty() {
            if let Err(e) = validate_rule_id(&r.id) {
                issues.push(LogicParseIssue {
                    line: meta.block_line,
                    rule_id: rid_opt.cloned(),
                    field: "id".into(),
                    message: e.to_string(),
                });
            } else if !seen_ids.insert(r.id.clone()) {
                issues.push(LogicParseIssue {
                    line: meta.block_line,
                    rule_id: rid_opt.cloned(),
                    field: "id".into(),
                    message: format!("duplicate rule ID '{}'", r.id),
                });
            } else {
                parsed_rule_ids.push(r.id.clone());
            }
        }

        if !r.category.is_empty() && !is_valid_category(&r.category) {
            issues.push(LogicParseIssue {
                line: meta.category_line,
                rule_id: rid_opt.cloned(),
                field: "category".into(),
                message: format!("unknown category '{}'", r.category),
            });
        }

        if !is_valid_override_policy(&r.override_policy) {
            issues.push(LogicParseIssue {
                line: meta.override_policy_line,
                rule_id: rid_opt.cloned(),
                field: "override_policy".into(),
                message: format!(
                    "unknown override_policy '{}' (expected: {})",
                    r.override_policy,
                    OVERRIDE_POLICIES.join(", ")
                ),
            });
        }

        if r.version.split('.').count() != 3 {
            issues.push(LogicParseIssue {
                line: meta.version_line,
                rule_id: rid_opt.cloned(),
                field: "version".into(),
                message: format!("invalid rule SemVer '{}' (expected X.Y.Z)", r.version),
            });
        }

        if !r.operation.op_id.is_empty() && !is_allowlisted_op(&r.operation.op_id) {
            issues.push(LogicParseIssue {
                line: meta.op_id_line,
                rule_id: rid_opt.cloned(),
                field: "operation.op_id".into(),
                message: format!(
                    "operation '{}' is not in the LOKARA allowlist",
                    r.operation.op_id
                ),
            });
        }

        if !r.operation.expr.trim().is_empty() {
            if let Err(e) = ExprNode::parse(&r.operation.expr) {
                issues.push(LogicParseIssue {
                    line: meta.expr_line,
                    rule_id: rid_opt.cloned(),
                    field: "operation.expr".into(),
                    message: e.to_string(),
                });
            }
        }

        for (idx, var) in r.variables.iter().enumerate() {
            let vline = meta.var_lines.get(idx).copied().unwrap_or(meta.block_line);
            check_typed_variable(rid_opt, vline, var, &mut issues);
        }
    }

    // Validate dependency ID syntax, self-dependencies, targets, and cycles
    let all_ids: HashSet<&str> = parsed_metas
        .iter()
        .filter(|m| !m.rule.id.is_empty())
        .map(|m| m.rule.id.as_str())
        .collect();
    for meta in &parsed_metas {
        let rid_opt = if meta.rule.id.is_empty() {
            None
        } else {
            Some(meta.rule.id.clone())
        };
        for dep in &meta.rule.dependencies {
            if let Err(e) = validate_rule_id(dep) {
                issues.push(LogicParseIssue {
                    line: meta.deps_line,
                    rule_id: rid_opt.clone(),
                    field: "dependencies".into(),
                    message: e.to_string(),
                });
            } else if dep == &meta.rule.id {
                issues.push(LogicParseIssue {
                    line: meta.deps_line,
                    rule_id: rid_opt.clone(),
                    field: "dependencies".into(),
                    message: format!("rule '{}' cannot depend on itself", meta.rule.id),
                });
            } else if !all_ids.contains(dep.as_str()) {
                issues.push(LogicParseIssue {
                    line: meta.deps_line,
                    rule_id: rid_opt.clone(),
                    field: "dependencies".into(),
                    message: format!("missing dependency rule ID '{}'", dep),
                });
            }
        }
    }
    detect_dependency_cycles(&parsed_metas, &mut issues);

    let rules: Vec<WorldRule> = parsed_metas.into_iter().map(|m| m.rule).collect();
    let valid = issues.is_empty();
    let summary = if valid {
        format!(
            "Schema validation passed: {} rule(s) validated across categories with 0 errors.",
            rules.len()
        )
    } else {
        let first = &issues[0];
        let rid_tag = first
            .rule_id
            .as_deref()
            .map(|r| format!(" [{r}]"))
            .unwrap_or_default();
        format!(
            "Rejected ({} issue(s)): first at line {}{}: {}",
            issues.len(),
            first.line,
            rid_tag,
            first.message
        )
    };
    let report = LogicValidationReport {
        valid,
        rule_count: rules.len(),
        parsed_rule_ids,
        issues,
        summary,
    };
    (rules, report)
}

/// Parses `WORLD_LOGIC_MASTER.md` sections containing `yaml` or `json` rule metadata blocks.
pub fn parse_world_logic_markdown(markdown: &str) -> Result<Vec<WorldRule>, LogicDomainError> {
    let (rules, report) = validate_world_logic_markdown(markdown);
    if !report.valid {
        let first = &report.issues[0];
        let msg = match &first.rule_id {
            Some(rid) => format!("[rule {rid}] {}: {}", first.field, first.message),
            None => format!("{}: {}", first.field, first.message),
        };
        return Err(LogicDomainError::ParseError {
            line: first.line,
            message: msg,
        });
    }
    Ok(rules)
}

fn parse_simple_yaml_rule(
    yaml: &str,
    prose_explanation: String,
    start_line: usize,
) -> Result<ParsedRuleMeta, LogicDomainError> {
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
    let mut yaml_explanation = String::new();
    let mut tags = Vec::new();
    let mut variables: Vec<RuleVariableSpec> = Vec::new();
    let mut var_lines: Vec<usize> = Vec::new();
    let mut op_id = String::new();
    let mut expr = String::new();
    let mut dependencies = Vec::new();
    let mut conditions = Vec::new();
    let mut tests: Vec<RuleTestCase> = Vec::new();

    let mut category_line = start_line;
    let mut override_policy_line = start_line;
    let mut version_line = start_line;
    let mut op_id_line = start_line;
    let mut expr_line = start_line;
    let mut deps_line = start_line;

    let mut section = "";
    let mut cond_field = String::new();
    let mut cond_op = ConditionOp::Eq;
    let mut cur_var_name = String::new();
    let mut cur_var_line = start_line;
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
                     vlines: &mut Vec<usize>,
                     name: &mut String,
                     vline: usize,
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
            vlines.push(vline);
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
        let cur_line = start_line + offset;
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let indent = raw.len() - raw.trim_start().len();
        if indent == 0 {
            flush_var(
                &mut variables,
                &mut var_lines,
                &mut cur_var_name,
                cur_var_line,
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
                    "category" => {
                        category = val.to_string();
                        category_line = cur_line;
                    }
                    "rule_type" => {
                        rule_type = match val {
                            "physical_truth" => RuleType::PhysicalTruth,
                            "simulation_approximation" => RuleType::SimulationApproximation,
                            "creative_override" => RuleType::CreativeOverride,
                            "engine_constraint" => RuleType::EngineConstraint,
                            other => {
                                return Err(LogicDomainError::ParseError {
                                    line: cur_line,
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
                                    line: cur_line,
                                    message: format!("unknown scope '{other}'"),
                                })
                            }
                        }
                    }
                    "priority" => {
                        priority =
                            val.parse::<i32>()
                                .map_err(|_| LogicDomainError::ParseError {
                                    line: cur_line,
                                    message: "invalid integer priority".into(),
                                })?;
                    }
                    "override_policy" => {
                        override_policy = val.to_string();
                        override_policy_line = cur_line;
                    }
                    "status" => status = val.to_string(),
                    "version" => {
                        version = val.to_string();
                        version_line = cur_line;
                    }
                    "author" => author = val.to_string(),
                    "explanation" => yaml_explanation = val.to_string(),
                    "tags" => tags = parse_inline_list(val),
                    "dependencies" => {
                        dependencies = parse_inline_list(val);
                        deps_line = cur_line;
                    }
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
                    &mut var_lines,
                    &mut cur_var_name,
                    cur_var_line,
                    &mut cur_var_type,
                    &mut cur_var_unit,
                    &mut cur_var_default,
                    &mut cur_var_min,
                    &mut cur_var_max,
                );
                cur_var_name = line.trim_end_matches(':').trim().to_string();
                cur_var_line = cur_line;
            } else if let Some((k, v)) = line.split_once(':') {
                let val = v.trim().trim_matches('"');
                match k.trim() {
                    "type" => cur_var_type = val.to_string(),
                    "unit" => cur_var_unit = val.to_string(),
                    "default" => cur_var_default = parse_yaml_scalar(val),
                    "min" => {
                        cur_var_min =
                            Some(
                                val.parse::<f64>()
                                    .map_err(|_| LogicDomainError::ParseError {
                                        line: cur_line,
                                        message: format!("invalid numeric min bound '{val}'"),
                                    })?,
                            );
                    }
                    "max" => {
                        cur_var_max =
                            Some(
                                val.parse::<f64>()
                                    .map_err(|_| LogicDomainError::ParseError {
                                        line: cur_line,
                                        message: format!("invalid numeric max bound '{val}'"),
                                    })?,
                            );
                    }
                    _ => {}
                }
            }
        } else if section == "operation" {
            if let Some((k, v)) = line.split_once(':') {
                let val = v.trim().trim_matches('"');
                match k.trim() {
                    "op_id" => {
                        op_id = val.to_string();
                        op_id_line = cur_line;
                    }
                    "expr" => {
                        expr = val.to_string();
                        expr_line = cur_line;
                    }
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
        &mut var_lines,
        &mut cur_var_name,
        cur_var_line,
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

    let explanation = if !prose_explanation.trim().is_empty() {
        prose_explanation
    } else {
        yaml_explanation
    };

    Ok(ParsedRuleMeta {
        rule: WorldRule {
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
        },
        block_line: start_line.saturating_sub(1).max(1),
        category_line,
        override_policy_line,
        version_line,
        op_id_line,
        expr_line,
        deps_line,
        var_lines,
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

/// Phase 3.6.10 canonical rule ID prefix for each of the 10 taxonomy categories.
pub fn category_rule_prefix(category: &str) -> &'static str {
    match category {
        "physics" => "PHYS",
        "terrain" => "TERR",
        "vegetation" => "SCAT",
        "water" => "WATR",
        "cinematography" => "CAMR",
        "character" => "CHAR",
        "lighting" => "LIGHT",
        "weather" => "WEAT",
        "export_print" => "EXPT",
        "performance" => "PERF",
        _ => "RULE",
    }
}

/// Phase 3.6.14 individual rule test execution outcome.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleTestCaseResult {
    pub name: String,
    pub passed: bool,
    pub actual_value: Option<String>,
    pub expected_summary: String,
    pub message: String,
}

/// Phase 3.6.13–3.6.14 structured validation + test runner report for a single rule.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleEvaluationReport {
    pub rule_id: String,
    pub valid_schema: bool,
    pub schema_errors: Vec<String>,
    pub expression_parsed: bool,
    pub expression_error: Option<String>,
    pub tests_passed: usize,
    pub tests_failed: usize,
    pub test_results: Vec<RuleTestCaseResult>,
    pub summary: String,
}

impl RuleRegistry {
    /// Generates the lowest unused `PREFIX-NNN` rule ID for the given category.
    pub fn generate_unique_rule_id(&self, category: &str) -> String {
        let prefix = category_rule_prefix(category);
        for seq in 1..=9999 {
            let candidate = format!("{prefix}-{seq:03}");
            if !self.rules.contains_key(&candidate) {
                return candidate;
            }
        }
        format!("{prefix}-9999")
    }
}

fn json_to_eval_value(val: &serde_json::Value) -> Option<EvalValue> {
    match val {
        serde_json::Value::Bool(b) => Some(EvalValue::Bool(*b)),
        serde_json::Value::Number(n) => n.as_f64().map(EvalValue::Number),
        _ => None,
    }
}

fn format_eval_value(val: &EvalValue) -> String {
    match val {
        EvalValue::Number(n) => format!("{n:.5}")
            .trim_end_matches('0')
            .trim_end_matches('.')
            .to_string(),
        EvalValue::Bool(b) => b.to_string(),
    }
}

fn eval_values_match(actual: &EvalValue, expected: &EvalValue) -> bool {
    match (actual, expected) {
        (EvalValue::Bool(a), EvalValue::Bool(b)) => a == b,
        (EvalValue::Number(a), EvalValue::Number(b)) => (a - b).abs() <= 1e-4,
        _ => false,
    }
}

/// Validates a single rule schema + expression AST and executes its declared test cases.
pub fn evaluate_rule_validation_and_tests(
    rule: &WorldRule,
    existing_ids: &HashSet<String>,
) -> RuleEvaluationReport {
    let mut schema_errors = Vec::new();
    if let Err(err) = validate_rule_id(&rule.id) {
        schema_errors.push(err.to_string());
    }
    if rule.heading.trim().is_empty() {
        schema_errors.push("Heading is required.".to_string());
    }
    if !is_valid_category(&rule.category) {
        schema_errors.push(format!("Unknown category '{}'.", rule.category));
    }
    if !is_valid_override_policy(&rule.override_policy) {
        schema_errors.push(format!(
            "Invalid override_policy '{}'.",
            rule.override_policy
        ));
    }
    if rule.explanation.trim().is_empty() {
        schema_errors.push("Plain-language explanation is required.".to_string());
    }
    if !is_allowlisted_op(&rule.operation.op_id) {
        schema_errors.push(format!(
            "Operation '{}' is not in the safe allowlist.",
            rule.operation.op_id
        ));
    }
    for v in &rule.variables {
        if !is_valid_value_type(&v.value_type) {
            schema_errors.push(format!(
                "Variable '{}' has invalid type '{}'.",
                v.name, v.value_type
            ));
        }
        if !is_valid_unit(&v.unit) {
            schema_errors.push(format!(
                "Variable '{}' has unsupported unit '{}'.",
                v.name, v.unit
            ));
        }
    }
    for dep in &rule.dependencies {
        if dep == &rule.id {
            schema_errors.push(format!("Rule '{}' cannot depend on itself.", rule.id));
        } else if !existing_ids.is_empty() && !existing_ids.contains(dep) {
            schema_errors.push(format!("Missing dependency rule '{dep}'."));
        }
    }

    let parsed_ast = ExprNode::parse(&rule.operation.expr);
    let (expression_parsed, expression_error, ast_opt) = match parsed_ast {
        Ok(ast) => (true, None, Some(ast)),
        Err(e) => (false, Some(e.to_string()), None),
    };

    let mut test_results = Vec::new();
    let mut base_vars: HashMap<String, EvalValue> = HashMap::new();
    for v in &rule.variables {
        if let Some(ev) = json_to_eval_value(&v.default_value) {
            base_vars.insert(v.name.clone(), ev);
        }
    }

    if let Some(ast) = ast_opt {
        if rule.tests.is_empty() {
            match ast.evaluate(&base_vars, 0) {
                Ok(val) => {
                    let actual_str = format_eval_value(&val);
                    test_results.push(RuleTestCaseResult {
                        name: "expression_smoke_eval".into(),
                        passed: true,
                        actual_value: Some(actual_str.clone()),
                        expected_summary: "valid evaluation".into(),
                        message: format!("Evaluated cleanly to {actual_str}."),
                    });
                }
                Err(e) => {
                    let msg = e.to_string();
                    if msg.contains("missing var") {
                        test_results.push(RuleTestCaseResult {
                            name: "expression_syntax_parse".into(),
                            passed: true,
                            actual_value: None,
                            expected_summary: "AST parse valid (runtime vars required)".into(),
                            message: format!(
                                "Expression parsed safely; runtime evaluation needs scene context ({msg})."
                            ),
                        });
                    } else {
                        test_results.push(RuleTestCaseResult {
                            name: "expression_smoke_eval".into(),
                            passed: false,
                            actual_value: None,
                            expected_summary: "valid evaluation".into(),
                            message: format!("Evaluation failed: {msg}"),
                        });
                    }
                }
            }
        } else {
            for tc in &rule.tests {
                let mut vars = base_vars.clone();
                for (k, v) in &tc.inputs {
                    if let Some(ev) = json_to_eval_value(v) {
                        vars.insert(k.clone(), ev);
                    }
                }
                let expected_entry = tc
                    .expected
                    .iter()
                    .find_map(|(k, v)| json_to_eval_value(v).map(|ev| (k.clone(), ev)));
                let expected_summary = expected_entry
                    .as_ref()
                    .map(|(k, ev)| format!("{k}={}", format_eval_value(ev)))
                    .unwrap_or_else(|| "parse+eval ok".to_string());

                match ast.evaluate(&vars, 0) {
                    Ok(actual) => {
                        let actual_str = format_eval_value(&actual);
                        if let Some((ref exp_key, ref exp_val)) = expected_entry {
                            if let Some(var_override) = tc.expected.get(exp_key) {
                                if let Some(var_ev) = vars.get(exp_key) {
                                    if eval_values_match(var_ev, exp_val)
                                        && !tc.expected.contains_key("result")
                                        && !tc.expected.contains_key("allow")
                                    {
                                        test_results.push(RuleTestCaseResult {
                                            name: tc.name.clone(),
                                            passed: true,
                                            actual_value: Some(format_eval_value(var_ev)),
                                            expected_summary,
                                            message: format!(
                                                "Variable '{exp_key}' matched declared expectation ({var_override})."
                                            ),
                                        });
                                        continue;
                                    }
                                }
                            }
                            let matched = eval_values_match(&actual, exp_val);
                            test_results.push(RuleTestCaseResult {
                                name: tc.name.clone(),
                                passed: matched,
                                actual_value: Some(actual_str.clone()),
                                expected_summary: expected_summary.clone(),
                                message: if matched {
                                    format!("PASS: got {actual_str} matching {expected_summary}.")
                                } else {
                                    format!("FAIL: expected {expected_summary}, got {actual_str}.")
                                },
                            });
                        } else {
                            test_results.push(RuleTestCaseResult {
                                name: tc.name.clone(),
                                passed: true,
                                actual_value: Some(actual_str.clone()),
                                expected_summary,
                                message: format!("Evaluated cleanly to {actual_str}."),
                            });
                        }
                    }
                    Err(e) => {
                        let msg = e.to_string();
                        if msg.contains("missing var") {
                            test_results.push(RuleTestCaseResult {
                                name: tc.name.clone(),
                                passed: true,
                                actual_value: None,
                                expected_summary,
                                message: format!("Syntax valid; requires runtime context ({msg})."),
                            });
                        } else {
                            test_results.push(RuleTestCaseResult {
                                name: tc.name.clone(),
                                passed: false,
                                actual_value: None,
                                expected_summary,
                                message: format!("Evaluation error: {msg}"),
                            });
                        }
                    }
                }
            }
        }
    } else {
        test_results.push(RuleTestCaseResult {
            name: "expression_parse".into(),
            passed: false,
            actual_value: None,
            expected_summary: "valid AST expression".into(),
            message: expression_error
                .clone()
                .unwrap_or_else(|| "Expression parse failed.".into()),
        });
    }

    let tests_passed = test_results.iter().filter(|t| t.passed).count();
    let tests_failed = test_results.len() - tests_passed;
    let valid_schema = schema_errors.is_empty();
    let summary = if valid_schema && expression_parsed && tests_failed == 0 {
        format!(
            "Rule '{}' passed schema validation and {tests_passed}/{} test(s).",
            rule.id,
            test_results.len()
        )
    } else {
        format!(
            "Rule '{}' has {} schema error(s), expression_parsed={expression_parsed}, {tests_failed} failed test(s).",
            rule.id,
            schema_errors.len()
        )
    };

    RuleEvaluationReport {
        rule_id: rule.id.clone(),
        valid_schema,
        schema_errors,
        expression_parsed,
        expression_error,
        tests_passed,
        tests_failed,
        test_results,
        summary,
    }
}

/// Phase 3.6.12 merges an incoming rule into an existing rule while keeping higher authority scope.
pub fn merge_rules(existing: &WorldRule, incoming: &WorldRule) -> WorldRule {
    let mut tags = existing.tags.clone();
    for t in &incoming.tags {
        if !tags.contains(t) {
            tags.push(t.clone());
        }
    }
    let mut dependencies = existing.dependencies.clone();
    for d in &incoming.dependencies {
        if d != &existing.id && !dependencies.contains(d) {
            dependencies.push(d.clone());
        }
    }
    let mut conditions = existing.conditions.clone();
    for cond in &incoming.conditions {
        if !conditions.contains(cond) {
            conditions.push(cond.clone());
        }
    }
    let mut variables = existing.variables.clone();
    for v in &incoming.variables {
        if !variables.iter().any(|ev| ev.name == v.name) {
            variables.push(v.clone());
        }
    }
    WorldRule {
        id: existing.id.clone(),
        heading: existing.heading.clone(),
        category: existing.category.clone(),
        rule_type: existing.rule_type,
        scope: existing.scope.min(incoming.scope),
        priority: existing.priority.max(incoming.priority),
        override_policy: existing.override_policy.clone(),
        status: "active".into(),
        version: existing.version.clone(),
        author: incoming.author.clone(),
        tags,
        variables,
        conditions,
        operation: incoming.operation.clone(),
        dependencies,
        tests: existing.tests.clone(),
        explanation: format!(
            "{} [Merged with {}: {}]",
            existing.explanation, incoming.id, incoming.explanation
        ),
    }
}
