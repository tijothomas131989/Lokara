//! Phase 3.8 — Rule Scenario Runner, Revision History DTOs & Structural Revision Diffing.
//!
//! Pure domain module (`#![forbid(unsafe_code)]`, zero filesystem/IO):
//! filesystem persistence & SHA-256 verification live in `lokara_adapters::FileLogicRepository`.

use super::safe_exec::{execute_allowlisted_operation, ExecutionLimits, SafeExecutionRequest};
use super::{
    evaluate_rule_validation_and_tests, parse_world_logic_markdown, LogicDomainError, RuleRegistry,
    WorldRule,
};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, HashMap, HashSet};

/// Metadata record for a persisted `WORLD_LOGIC_ACTIVE.md` revision snapshot (Phase 3.8.4).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LogicRevisionEntry {
    pub revision_id: String,
    pub created_at_utc: String,
    pub reason: String,
    pub rule_count: usize,
    pub sha256: String,
    pub byte_size: usize,
}

/// Per-rule structural delta between two revisions (Phase 3.8.5).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleRevisionChange {
    pub rule_id: String,
    /// `"added"`, `"removed"`, or `"modified"`.
    pub change_kind: String,
    pub old_expression: Option<String>,
    pub new_expression: Option<String>,
    pub old_scope: Option<String>,
    pub new_scope: Option<String>,
    pub old_priority: Option<i32>,
    pub new_priority: Option<i32>,
    pub summary: String,
}

/// Complete comparison report between two master Markdown revisions (Phase 3.8.5).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LogicRevisionDiff {
    pub base_revision_id: String,
    pub target_revision_id: String,
    pub base_sha256: String,
    pub target_sha256: String,
    pub base_rule_count: usize,
    pub target_rule_count: usize,
    pub added_count: usize,
    pub removed_count: usize,
    pub modified_count: usize,
    pub changes: Vec<RuleRevisionChange>,
    pub summary: String,
}

/// Export payload for `WORLD_LOGIC_ACTIVE.md` backup/sharing (Phase 3.8.7).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LogicMarkdownExport {
    pub file_name: String,
    pub markdown: String,
    pub sha256: String,
    pub rule_count: usize,
    pub byte_size: usize,
}

/// Recovery report produced when repairing a malformed active Markdown file (Phase 3.8.8).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LogicRecoveryReport {
    pub was_corrupted: bool,
    /// `"healthy"`, `"recovery_bak"`, `"revision_history"`, or `"seed_fallback"`.
    pub recovered_from: String,
    pub quarantined_corrupt_file: Option<String>,
    pub active_rule_count: usize,
    pub active_sha256: String,
    pub summary: String,
}

/// Single test scenario input executed against a rule in the registry (Phase 3.8.2).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RuleScenarioInput {
    pub rule_id: String,
    pub scenario_name: String,
    #[serde(default)]
    pub inputs: HashMap<String, serde_json::Value>,
    #[serde(default)]
    pub input_units: HashMap<String, String>,
    #[serde(default)]
    pub expected_value: Option<serde_json::Value>,
}

/// Individual scenario outcome inside [RuleScenarioSuiteReport].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleScenarioResult {
    pub rule_id: String,
    pub scenario_name: String,
    pub passed: bool,
    pub allowed: bool,
    pub actual_value: Option<String>,
    pub expected_value: Option<String>,
    pub elapsed_us: u64,
    pub message: String,
}

/// Aggregate result returned by the Phase 3.8 scenario runner.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleScenarioSuiteReport {
    pub total_rules: usize,
    pub scenarios_run: usize,
    pub passed_count: usize,
    pub failed_count: usize,
    pub all_passed: bool,
    pub results: Vec<RuleScenarioResult>,
    pub summary: String,
}

fn json_values_equivalent(actual: &serde_json::Value, expected: &serde_json::Value) -> bool {
    match (actual, expected) {
        (serde_json::Value::Bool(a), serde_json::Value::Bool(b)) => a == b,
        (serde_json::Value::Number(a), serde_json::Value::Number(b)) => {
            match (a.as_f64(), b.as_f64()) {
                (Some(x), Some(y)) => (x - y).abs() <= 1e-4,
                _ => false,
            }
        }
        _ => actual == expected,
    }
}

/// Phase 3.8.2 runs built-in schema + declared unit-test + sandbox scenarios for every active rule.
pub fn run_default_scenario_suite(registry: &RuleRegistry) -> RuleScenarioSuiteReport {
    let mut rules: Vec<&WorldRule> = registry.list_all();
    rules.sort_by(|a, b| a.id.cmp(&b.id));
    let existing_ids: HashSet<String> = rules.iter().map(|r| r.id.clone()).collect();
    let limits = ExecutionLimits::default_mobile();
    let mut results = Vec::new();

    for rule in &rules {
        let eval_report = evaluate_rule_validation_and_tests(rule, &existing_ids);
        let schema_ok = eval_report.valid_schema
            && eval_report.expression_parsed
            && eval_report.tests_failed == 0;
        results.push(RuleScenarioResult {
            rule_id: rule.id.clone(),
            scenario_name: "schema_and_declared_tests".into(),
            passed: schema_ok,
            allowed: eval_report.expression_parsed,
            actual_value: Some(format!(
                "{}/{} passed",
                eval_report.tests_passed,
                eval_report.test_results.len()
            )),
            expected_value: Some("all schema & tests passing".into()),
            elapsed_us: 0,
            message: eval_report.summary,
        });

        // Also execute a sandboxed safety check when a test case supplies concrete inputs
        if let Some(tc) = rule.tests.first() {
            let mut merged_inputs: HashMap<String, serde_json::Value> = HashMap::new();
            for v in &rule.variables {
                if v.default_value.is_number() || v.default_value.is_boolean() {
                    merged_inputs.insert(v.name.clone(), v.default_value.clone());
                }
            }
            for (k, v) in &tc.inputs {
                // Skip string condition-guard fields (e.g. export.target="print_3d") from numeric/bool AST eval
                if v.is_number() || v.is_boolean() {
                    merged_inputs.insert(k.clone(), v.clone());
                }
            }
            if !merged_inputs.is_empty() {
                let req = SafeExecutionRequest {
                    op_id: rule.operation.op_id.clone(),
                    expr: rule.operation.expr.clone(),
                    explanation: rule.explanation.clone(),
                    inputs: merged_inputs,
                    input_units: HashMap::new(),
                };
                let exec = execute_allowlisted_operation(&req, &limits);
                let passed = exec.allowed;
                results.push(RuleScenarioResult {
                    rule_id: rule.id.clone(),
                    scenario_name: format!("sandbox_{}", tc.name),
                    passed,
                    allowed: exec.allowed,
                    actual_value: exec.output_value.map(|v| v.to_string()),
                    expected_value: Some("allowed sandbox evaluation".into()),
                    elapsed_us: exec.elapsed_us,
                    message: exec.summary,
                });
            }
        }
    }

    let scenarios_run = results.len();
    let passed_count = results.iter().filter(|r| r.passed).count();
    let failed_count = scenarios_run - passed_count;
    let all_passed = failed_count == 0;
    let summary = format!(
        "Scenario suite complete: {passed_count}/{scenarios_run} passed across {} rule(s).",
        rules.len()
    );

    RuleScenarioSuiteReport {
        total_rules: rules.len(),
        scenarios_run,
        passed_count,
        failed_count,
        all_passed,
        results,
        summary,
    }
}

/// Phase 3.8.2 executes custom user-provided test scenarios via the Phase 3.7 safe sandbox.
pub fn run_custom_scenario_suite(
    registry: &RuleRegistry,
    scenarios: &[RuleScenarioInput],
) -> RuleScenarioSuiteReport {
    let limits = ExecutionLimits::default_mobile();
    let mut results = Vec::new();
    for sc in scenarios {
        let Some(rule) = registry.get(&sc.rule_id) else {
            results.push(RuleScenarioResult {
                rule_id: sc.rule_id.clone(),
                scenario_name: sc.scenario_name.clone(),
                passed: false,
                allowed: false,
                actual_value: None,
                expected_value: sc.expected_value.as_ref().map(|v| v.to_string()),
                elapsed_us: 0,
                message: format!("Rule '{}' not found in active registry.", sc.rule_id),
            });
            continue;
        };
        let req = SafeExecutionRequest {
            op_id: rule.operation.op_id.clone(),
            expr: rule.operation.expr.clone(),
            explanation: rule.explanation.clone(),
            inputs: sc.inputs.clone(),
            input_units: sc.input_units.clone(),
        };
        let exec = execute_allowlisted_operation(&req, &limits);
        let passed = match (&exec.output_value, &sc.expected_value) {
            (Some(actual), Some(expected)) => {
                exec.allowed && json_values_equivalent(actual, expected)
            }
            (Some(_), None) => exec.allowed,
            (None, _) => false,
        };
        results.push(RuleScenarioResult {
            rule_id: rule.id.clone(),
            scenario_name: sc.scenario_name.clone(),
            passed,
            allowed: exec.allowed,
            actual_value: exec.output_value.as_ref().map(|v| v.to_string()),
            expected_value: sc.expected_value.as_ref().map(|v| v.to_string()),
            elapsed_us: exec.elapsed_us,
            message: if passed {
                exec.summary
            } else if let Some(err) = exec.error {
                format!("FAIL: {err}")
            } else {
                format!(
                    "FAIL: expected {:?}, got {:?}.",
                    sc.expected_value, exec.output_value
                )
            },
        });
    }

    let scenarios_run = results.len();
    let passed_count = results.iter().filter(|r| r.passed).count();
    let failed_count = scenarios_run - passed_count;
    let all_passed = failed_count == 0;
    let summary =
        format!("Custom scenarios: {passed_count}/{scenarios_run} passed ({failed_count} failed).");

    RuleScenarioSuiteReport {
        total_rules: registry.len(),
        scenarios_run,
        passed_count,
        failed_count,
        all_passed,
        results,
        summary,
    }
}

/// Phase 3.8.5 structurally compares two validated `WORLD_LOGIC_*.md` revisions.
pub fn compare_logic_revisions(
    base_revision_id: &str,
    base_markdown: &str,
    base_sha256: &str,
    target_revision_id: &str,
    target_markdown: &str,
    target_sha256: &str,
) -> Result<LogicRevisionDiff, LogicDomainError> {
    let base_rules = parse_world_logic_markdown(base_markdown)?;
    let target_rules = parse_world_logic_markdown(target_markdown)?;
    let base_map: BTreeMap<String, &WorldRule> =
        base_rules.iter().map(|r| (r.id.clone(), r)).collect();
    let target_map: BTreeMap<String, &WorldRule> =
        target_rules.iter().map(|r| (r.id.clone(), r)).collect();

    let mut all_ids: Vec<String> = base_map
        .keys()
        .chain(target_map.keys())
        .cloned()
        .collect::<HashSet<_>>()
        .into_iter()
        .collect();
    all_ids.sort();

    let mut changes = Vec::new();
    let mut added_count = 0usize;
    let mut removed_count = 0usize;
    let mut modified_count = 0usize;

    for id in all_ids {
        match (base_map.get(&id), target_map.get(&id)) {
            (None, Some(new_r)) => {
                added_count += 1;
                changes.push(RuleRevisionChange {
                    rule_id: id.clone(),
                    change_kind: "added".into(),
                    old_expression: None,
                    new_expression: Some(new_r.operation.expr.clone()),
                    old_scope: None,
                    new_scope: Some(format!("{:?}", new_r.scope)),
                    old_priority: None,
                    new_priority: Some(new_r.priority),
                    summary: format!("Added rule '{id}' ({})", new_r.heading),
                });
            }
            (Some(old_r), None) => {
                removed_count += 1;
                changes.push(RuleRevisionChange {
                    rule_id: id.clone(),
                    change_kind: "removed".into(),
                    old_expression: Some(old_r.operation.expr.clone()),
                    new_expression: None,
                    old_scope: Some(format!("{:?}", old_r.scope)),
                    new_scope: None,
                    old_priority: Some(old_r.priority),
                    new_priority: None,
                    summary: format!("Removed rule '{id}' ({})", old_r.heading),
                });
            }
            (Some(old_r), Some(new_r)) if old_r != new_r => {
                modified_count += 1;
                changes.push(RuleRevisionChange {
                    rule_id: id.clone(),
                    change_kind: "modified".into(),
                    old_expression: Some(old_r.operation.expr.clone()),
                    new_expression: Some(new_r.operation.expr.clone()),
                    old_scope: Some(format!("{:?}", old_r.scope)),
                    new_scope: Some(format!("{:?}", new_r.scope)),
                    old_priority: Some(old_r.priority),
                    new_priority: Some(new_r.priority),
                    summary: format!(
                        "Modified '{id}': '{}' -> '{}'",
                        old_r.operation.expr, new_r.operation.expr
                    ),
                });
            }
            _ => {}
        }
    }

    let summary = if changes.is_empty() {
        format!("No rule differences between '{base_revision_id}' and '{target_revision_id}'.")
    } else {
        format!(
            "Diff '{base_revision_id}' -> '{target_revision_id}': +{added_count} added, -{removed_count} removed, ~{modified_count} modified."
        )
    };

    Ok(LogicRevisionDiff {
        base_revision_id: base_revision_id.to_string(),
        target_revision_id: target_revision_id.to_string(),
        base_sha256: base_sha256.to_string(),
        target_sha256: target_sha256.to_string(),
        base_rule_count: base_rules.len(),
        target_rule_count: target_rules.len(),
        added_count,
        removed_count,
        modified_count,
        changes,
        summary,
    })
}
