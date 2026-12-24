import 'package:flutter/foundation.dart';

enum LokaraQualityTier {
  simplified('Simplified', 'Fast preview, minimal RAM', 'simplified'),
  balanced('Balanced', 'Default for modern mobile devices', 'balanced'),
  advanced('Advanced', 'High detail when hardware budget allows', 'advanced');

  const LokaraQualityTier(this.label, this.description, this.wireName);
  final String label;
  final String description;
  final String wireName;

  static LokaraQualityTier fromWireName(String? raw) {
    return LokaraQualityTier.values.firstWhere(
      (t) => t.wireName == raw,
      orElse: () => LokaraQualityTier.balanced,
    );
  }
}

enum LokaraProjectHealthStatus {
  ok('OK'),
  needsRecovery('NEEDS RECOVERY'),
  unsupportedVersion('UNSUPPORTED VERSION');

  const LokaraProjectHealthStatus(this.label);
  final String label;

  static LokaraProjectHealthStatus fromWireName(String? raw) {
    return switch (raw) {
      'needs_recovery' => LokaraProjectHealthStatus.needsRecovery,
      'unsupported_version' => LokaraProjectHealthStatus.unsupportedVersion,
      _ => LokaraProjectHealthStatus.ok,
    };
  }
}

enum LokaraSubsystemStatus {
  healthy('HEALTHY'),
  warning('WARNING'),
  actionRequired('ACTION REQUIRED'),
  critical('CRITICAL'),
  checking('CHECKING'),
  unavailable('UNAVAILABLE');

  const LokaraSubsystemStatus(this.label);
  final String label;
}

enum LokaraSeverity {
  info('INFO'),
  low('LOW'),
  medium('MEDIUM'),
  high('HIGH'),
  critical('CRITICAL');

  const LokaraSeverity(this.label);
  final String label;
}

@immutable
class LokaraProjectSummary {
  const LokaraProjectSummary({
    required this.projectId,
    required this.title,
    required this.description,
    required this.seed,
    required this.revision,
    required this.qualityTier,
    required this.lastOpenedUtc,
    required this.nodeCount,
    this.archived = false,
    this.storageBytes = 0,
    this.healthStatus = LokaraProjectHealthStatus.ok,
    this.detectedSchemaVersion = 1,
    this.hasBackupSnapshot = false,
    this.diagnosticMessage,
  });

  final String projectId;
  final String title;
  final String description;
  final int seed;
  final int revision;
  final LokaraQualityTier qualityTier;
  final String lastOpenedUtc;
  final int nodeCount;
  final bool archived;
  final int storageBytes;
  final LokaraProjectHealthStatus healthStatus;
  final int detectedSchemaVersion;
  final bool hasBackupSnapshot;
  final String? diagnosticMessage;

  String get formattedStorageSize {
    if (storageBytes < 1024) return '$storageBytes B';
    if (storageBytes < 1024 * 1024) {
      return '${(storageBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(storageBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get formattedLastOpened {
    if (lastOpenedUtc.length >= 16) {
      return '${lastOpenedUtc.substring(0, 10)} ${lastOpenedUtc.substring(11, 16)} UTC';
    }
    return lastOpenedUtc;
  }

  LokaraProjectSummary copyWith({
    String? title,
    String? description,
    int? revision,
    LokaraQualityTier? qualityTier,
    String? lastOpenedUtc,
    int? nodeCount,
    bool? archived,
    int? storageBytes,
    LokaraProjectHealthStatus? healthStatus,
    int? detectedSchemaVersion,
    bool? hasBackupSnapshot,
    String? diagnosticMessage,
  }) {
    return LokaraProjectSummary(
      projectId: projectId,
      title: title ?? this.title,
      description: description ?? this.description,
      seed: seed,
      revision: revision ?? this.revision,
      qualityTier: qualityTier ?? this.qualityTier,
      lastOpenedUtc: lastOpenedUtc ?? this.lastOpenedUtc,
      nodeCount: nodeCount ?? this.nodeCount,
      archived: archived ?? this.archived,
      storageBytes: storageBytes ?? this.storageBytes,
      healthStatus: healthStatus ?? this.healthStatus,
      detectedSchemaVersion:
          detectedSchemaVersion ?? this.detectedSchemaVersion,
      hasBackupSnapshot: hasBackupSnapshot ?? this.hasBackupSnapshot,
      diagnosticMessage: diagnosticMessage ?? this.diagnosticMessage,
    );
  }

  factory LokaraProjectSummary.fromInventoryJson(Map<String, dynamic> json) {
    final pid = (json['project_id'] as String?) ?? 'unknown';
    final status = LokaraProjectHealthStatus.fromWireName(
      json['status'] as String?,
    );
    final m = json['manifest'] as Map<String, dynamic>?;
    return LokaraProjectSummary(
      projectId: pid,
      title: (m?['title'] as String?) ?? pid,
      description:
          (m?['description'] as String?) ??
          (json['diagnostic_message'] as String?) ??
          'Requires attention',
      seed: (m?['deterministic_seed'] as num?)?.toInt() ?? 98765,
      revision: (m?['revision'] as num?)?.toInt() ?? 1,
      qualityTier: LokaraQualityTier.fromWireName(
        m?['quality_tier'] as String?,
      ),
      lastOpenedUtc: (m?['last_opened_utc'] as String?) ?? 'Unknown',
      nodeCount: (json['node_count'] as num?)?.toInt() ?? 0,
      archived: (m?['archived'] as bool?) ?? false,
      storageBytes: (json['storage_bytes'] as num?)?.toInt() ?? 0,
      healthStatus: status,
      detectedSchemaVersion:
          (json['detected_schema_version'] as num?)?.toInt() ?? 1,
      hasBackupSnapshot: (json['has_backup_snapshot'] as bool?) ?? false,
      diagnosticMessage: json['diagnostic_message'] as String?,
    );
  }
}

@immutable
class LokaraRuleVariableSpec {
  const LokaraRuleVariableSpec({
    required this.name,
    required this.valueType,
    required this.unit,
    required this.defaultValue,
    this.minValue,
    this.maxValue,
  });

  final String name;
  final String valueType;
  final String unit;
  final Object? defaultValue;
  final double? minValue;
  final double? maxValue;

  factory LokaraRuleVariableSpec.fromRustJson(Map<String, dynamic> json) {
    return LokaraRuleVariableSpec(
      name: (json['name'] as String?) ?? 'var',
      valueType: (json['value_type'] as String?) ?? 'float',
      unit: (json['unit'] as String?) ?? 'ratio',
      defaultValue: json['default_value'],
      minValue: (json['min_value'] as num?)?.toDouble(),
      maxValue: (json['max_value'] as num?)?.toDouble(),
    );
  }
}

@immutable
class LokaraRuleTestCase {
  const LokaraRuleTestCase({
    required this.name,
    this.inputs = const {},
    this.expected = const {},
  });

  final String name;
  final Map<String, Object?> inputs;
  final Map<String, Object?> expected;

  factory LokaraRuleTestCase.fromRustJson(Map<String, dynamic> json) {
    final rawInputs = json['inputs'];
    final rawExpected = json['expected'];
    return LokaraRuleTestCase(
      name: (json['name'] as String?) ?? 'test_case',
      inputs: rawInputs is Map<String, dynamic>
          ? Map<String, Object?>.from(rawInputs)
          : const {},
      expected: rawExpected is Map<String, dynamic>
          ? Map<String, Object?>.from(rawExpected)
          : const {},
    );
  }
}

@immutable
class LokaraRuleCondition {
  const LokaraRuleCondition({
    required this.field,
    required this.op,
    required this.value,
  });

  final String field;
  final String op;
  final Object? value;

  String get displayLabel => '$field $op $value';

  factory LokaraRuleCondition.fromRustJson(Map<String, dynamic> json) {
    return LokaraRuleCondition(
      field: (json['field'] as String?) ?? '',
      op: (json['op'] as String?) ?? 'eq',
      value: json['value'],
    );
  }

  Map<String, dynamic> toRustJson() => {
    'field': field,
    'op': op,
    'value': value,
  };
}

@immutable
class LokaraWorldRuleItem {
  const LokaraWorldRuleItem({
    required this.id,
    required this.heading,
    required this.category,
    required this.ruleType,
    required this.scope,
    required this.opId,
    required this.expression,
    required this.explanation,
    this.priority = 50,
    this.overridePolicy = 'explicit_approval_only',
    this.status = 'active',
    this.version = '1.0.0',
    this.author = 'lokara_core_seed',
    this.tags = const [],
    this.dependencies = const [],
    this.conditions = const [],
    this.variables = const [],
    this.tests = const [],
  });

  final String id;
  final String heading;
  final String category;
  final String ruleType;
  final String scope;
  final String opId;
  final String expression;
  final String explanation;
  final int priority;
  final String overridePolicy;
  final String status;
  final String version;
  final String author;
  final List<String> tags;
  final List<String> dependencies;
  final List<LokaraRuleCondition> conditions;
  final List<LokaraRuleVariableSpec> variables;
  final List<LokaraRuleTestCase> tests;

  LokaraWorldRuleItem copyWith({
    String? id,
    String? heading,
    String? category,
    String? ruleType,
    String? scope,
    String? opId,
    String? expression,
    String? explanation,
    int? priority,
    String? overridePolicy,
    String? status,
    String? version,
    String? author,
    List<String>? tags,
    List<String>? dependencies,
    List<LokaraRuleCondition>? conditions,
    List<LokaraRuleVariableSpec>? variables,
    List<LokaraRuleTestCase>? tests,
  }) {
    return LokaraWorldRuleItem(
      id: id ?? this.id,
      heading: heading ?? this.heading,
      category: category ?? this.category,
      ruleType: ruleType ?? this.ruleType,
      scope: scope ?? this.scope,
      opId: opId ?? this.opId,
      expression: expression ?? this.expression,
      explanation: explanation ?? this.explanation,
      priority: priority ?? this.priority,
      overridePolicy: overridePolicy ?? this.overridePolicy,
      status: status ?? this.status,
      version: version ?? this.version,
      author: author ?? this.author,
      tags: tags ?? this.tags,
      dependencies: dependencies ?? this.dependencies,
      conditions: conditions ?? this.conditions,
      variables: variables ?? this.variables,
      tests: tests ?? this.tests,
    );
  }

  factory LokaraWorldRuleItem.fromRustJson(Map<String, dynamic> json) {
    final op = (json['operation'] as Map<String, dynamic>?) ?? const {};
    final rawVars = (json['variables'] as List<dynamic>?) ?? const [];
    final rawConds = (json['conditions'] as List<dynamic>?) ?? const [];
    final rawTests = (json['tests'] as List<dynamic>?) ?? const [];
    return LokaraWorldRuleItem(
      id: (json['id'] as String?) ?? 'RULE',
      heading: (json['heading'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'physics',
      ruleType: (json['rule_type'] as String?) ?? 'physical_truth',
      scope: (json['scope'] as String?) ?? 'project',
      opId: (op['op_id'] as String?) ?? '',
      expression: (op['expr'] as String?) ?? '',
      explanation: (json['explanation'] as String?) ?? '',
      priority: (json['priority'] as num?)?.toInt() ?? 50,
      overridePolicy:
          (json['override_policy'] as String?) ?? 'explicit_approval_only',
      status: (json['status'] as String?) ?? 'active',
      version: (json['version'] as String?) ?? '1.0.0',
      author: (json['author'] as String?) ?? 'lokara_core_seed',
      tags: ((json['tags'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      dependencies: ((json['dependencies'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      conditions: rawConds
          .whereType<Map<String, dynamic>>()
          .map(LokaraRuleCondition.fromRustJson)
          .toList(),
      variables: rawVars
          .whereType<Map<String, dynamic>>()
          .map(LokaraRuleVariableSpec.fromRustJson)
          .toList(),
      tests: rawTests
          .whereType<Map<String, dynamic>>()
          .map(LokaraRuleTestCase.fromRustJson)
          .toList(),
    );
  }

  Map<String, dynamic> toRustJson() {
    return {
      'id': id,
      'heading': heading,
      'category': category,
      'rule_type': ruleType,
      'scope': scope,
      'priority': priority,
      'override_policy': overridePolicy,
      'status': status,
      'version': version,
      'author': author,
      'tags': tags,
      'variables': variables
          .map(
            (v) => {
              'name': v.name,
              'value_type': v.valueType,
              'unit': v.unit,
              'default_value': v.defaultValue,
              'min_value': v.minValue,
              'max_value': v.maxValue,
            },
          )
          .toList(),
      'conditions': conditions.map((c) => c.toRustJson()).toList(),
      'operation': {'op_id': opId, 'expr': expression},
      'dependencies': dependencies,
      'tests': tests
          .map(
            (t) => {'name': t.name, 'inputs': t.inputs, 'expected': t.expected},
          )
          .toList(),
      'explanation': explanation,
    };
  }
}

@immutable
class LokaraLogicSpecEntry {
  const LokaraLogicSpecEntry({
    required this.key,
    required this.label,
    required this.description,
  });

  final String key;
  final String label;
  final String description;

  factory LokaraLogicSpecEntry.fromRustJson(Map<String, dynamic> json) {
    return LokaraLogicSpecEntry(
      key: (json['key'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraLogicMasterSpec {
  const LokaraLogicMasterSpec({
    required this.schemaVersion,
    required this.ruleIdConvention,
    required this.categories,
    required this.ruleTypes,
    required this.scopes,
    required this.overridePolicies,
    required this.priorityOverrideRule,
    required this.metadataBlockSyntax,
    required this.formulaUnitSyntax,
    required this.allowedUnits,
    required this.allowlistedOps,
    required this.introduction,
    required this.limitations,
    required this.loadedFromRustFfi,
  });

  final String schemaVersion;
  final String ruleIdConvention;
  final List<LokaraLogicSpecEntry> categories;
  final List<LokaraLogicSpecEntry> ruleTypes;
  final List<LokaraLogicSpecEntry> scopes;
  final List<String> overridePolicies;
  final String priorityOverrideRule;
  final String metadataBlockSyntax;
  final String formulaUnitSyntax;
  final List<String> allowedUnits;
  final List<String> allowlistedOps;
  final String introduction;
  final List<String> limitations;
  final bool loadedFromRustFfi;

  factory LokaraLogicMasterSpec.fromRustJson(Map<String, dynamic> json) {
    List<LokaraLogicSpecEntry> parseEntries(String key) {
      return ((json[key] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraLogicSpecEntry.fromRustJson)
          .toList();
    }

    List<String> parseStrings(String key) {
      return ((json[key] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList();
    }

    return LokaraLogicMasterSpec(
      schemaVersion: (json['schema_version'] as String?) ?? '1.0.0',
      ruleIdConvention: (json['rule_id_convention'] as String?) ?? '',
      categories: parseEntries('categories'),
      ruleTypes: parseEntries('rule_types'),
      scopes: parseEntries('scopes'),
      overridePolicies: parseStrings('override_policies'),
      priorityOverrideRule: (json['priority_override_rule'] as String?) ?? '',
      metadataBlockSyntax: (json['metadata_block_syntax'] as String?) ?? '',
      formulaUnitSyntax: (json['formula_unit_syntax'] as String?) ?? '',
      allowedUnits: parseStrings('allowed_units'),
      allowlistedOps: parseStrings('allowlisted_ops'),
      introduction: (json['introduction'] as String?) ?? '',
      limitations: parseStrings('limitations'),
      loadedFromRustFfi: true,
    );
  }

  factory LokaraLogicMasterSpec.fallbackV1() {
    return const LokaraLogicMasterSpec(
      schemaVersion: '1.0.0',
      ruleIdConvention: 'UPPERCASE_PREFIX-NNN (3..8 uppercase letters, dash, 3..4 digits, e.g. PHYS-001)',
      categories: [
        LokaraLogicSpecEntry(
          key: 'physics',
          label: 'physics',
          description: 'Gravity, rigid bodies, collision response & kinetic conservation',
        ),
        LokaraLogicSpecEntry(
          key: 'terrain',
          label: 'terrain',
          description:
              'Heightfields, slope thresholds, valley drainage & rock strata',
        ),
        LokaraLogicSpecEntry(
          key: 'vegetation',
          label: 'vegetation',
          description:
              'Tree scatter density, slope caps & biome placement bounds',
        ),
        LokaraLogicSpecEntry(
          key: 'water',
          label: 'water',
          description:
              'River downhill gradients, waterfalls, lakes & pool buoyancy',
        ),
        LokaraLogicSpecEntry(
          key: 'cinematography',
          label: 'cinematography',
          description:
              'Camera clearance, spline speed, focal lengths & framing',
        ),
        LokaraLogicSpecEntry(
          key: 'character',
          label: 'character',
          description:
              'Locomotion speed bounds, foot-planting & joint angle caps',
        ),
        LokaraLogicSpecEntry(
          key: 'lighting',
          label: 'lighting',
          description:
              'Sun elevation, golden hour color temperature & shadow contrast',
        ),
        LokaraLogicSpecEntry(
          key: 'weather',
          label: 'weather',
          description:
              'Valley mist opacity, waterfall spray height & wind sway',
        ),
        LokaraLogicSpecEntry(
          key: 'export_print',
          label: 'export print',
          description:
              'Manifold watertightness, wall thickness & video frame bounds',
        ),
        LokaraLogicSpecEntry(
          key: 'performance',
          label: 'performance',
          description:
              'RAM/thermal LOD scaling, draw-call & texture memory budgets',
        ),
      ],
      ruleTypes: [
        LokaraLogicSpecEntry(
          key: 'physical_truth',
          label: 'Physical Truth',
          description:
              'Real-world physical laws such as gravity and downhill flow.',
        ),
        LokaraLogicSpecEntry(
          key: 'simulation_approximation',
          label: 'Simulation Approximation',
          description: 'Bounded heuristics keeping procedural worlds believable on mobile.',
        ),
        LokaraLogicSpecEntry(
          key: 'creative_override',
          label: 'Creative Override',
          description: 'Artistic or story-specific adjustments within safe scope bounds.',
        ),
        LokaraLogicSpecEntry(
          key: 'engine_constraint',
          label: 'Engine Constraint',
          description: 'Safety invariants protecting viewport rendering, printing & memory.',
        ),
      ],
      scopes: [
        LokaraLogicSpecEntry(
          key: 'core_physical',
          label: '1. Core Physical',
          description: 'Fundamental physical truths',
        ),
        LokaraLogicSpecEntry(
          key: 'engine',
          label: '2. Engine Safety',
          description: 'Viewport & print safety constraints',
        ),
        LokaraLogicSpecEntry(
          key: 'project',
          label: '3. Project',
          description: 'World-level baseline rules',
        ),
        LokaraLogicSpecEntry(
          key: 'territory',
          label: '4. Territory',
          description: 'Biome or territory overrides',
        ),
        LokaraLogicSpecEntry(
          key: 'scene',
          label: '5. Scene',
          description: 'Specific shot/scene rules',
        ),
        LokaraLogicSpecEntry(
          key: 'sequence',
          label: '6. Sequence',
          description: 'Frame/timeline local rules',
        ),
      ],
      overridePolicies: [
        'forbid',
        'explicit_approval_only',
        'allow_conditional',
        'allow_within_scope',
      ],
      priorityOverrideRule: 'Lower scope never overrides core_physical or engine when override_policy == forbid; higher priority wins only inside explicitly permitted scopes.',
      metadataBlockSyntax: 'Each rule requires a ```yaml fenced block with id, category, rule_type, scope, priority, override_policy, status, version, author, conditions, operation, variables, tests, dependencies, and explanation.',
      formulaUnitSyntax: 'Expressions use pure allowlisted safe AST arithmetic/boolean operators with explicit units (e.g. m, m/s, m/s^2, deg, mm, s, ratio, bool).',
      allowedUnits: ['m', 'm/s', 'm/s^2', 'deg', 'mm', 's', 'ratio', 'bool'],
      allowlistedOps: [
        'physics.set_gravity_y',
        'terrain.clamp_slope',
        'scatter.allow_vegetation',
        'water.validate_downhill',
        'camera.enforce_clearance',
        'camera.fov_bounds',
        'character.ground_snap',
        'lighting.sun_elevation',
        'weather.mist_density',
        'mesh.validate_printable',
        'perf.lod_budget',
      ],
      introduction: 'WORLD_LOGIC_MASTER.md is the curated, read-only constitutional seed shipped inside LOKARA. Every project copies it on creation into a writable active copy.',
      limitations: [
        'Bounded rule count on mobile to guarantee sub-millisecond evaluation.',
        'Does not run arbitrary scripts or unverified user code inside rules.',
        'Simulation approximations favor frame pacing stability over CFD/FEM fidelity.',
      ],
      loadedFromRustFfi: false,
    );
  }
}

@immutable
class LokaraRootCause {
  const LokaraRootCause({
    required this.whatHappened,
    required this.whyItHappened,
    required this.whatWasAffected,
    required this.whatWasDone,
    required this.currentStatus,
    required this.howToVerify,
  });

  final String whatHappened;
  final String whyItHappened;
  final String whatWasAffected;
  final String whatWasDone;
  final String currentStatus;
  final String howToVerify;
}

@immutable
class LokaraSubsystemHealth {
  const LokaraSubsystemHealth({
    required this.id,
    required this.name,
    required this.status,
    required this.severity,
    required this.summary,
    required this.latencyMs,
    this.rootCause,
  });

  final String id;
  final String name;
  final LokaraSubsystemStatus status;
  final LokaraSeverity severity;
  final String summary;
  final int latencyMs;
  final LokaraRootCause? rootCause;
}

@immutable
class LokaraIncidentHistoryItem {
  const LokaraIncidentHistoryItem({
    required this.incidentId,
    required this.subsystemName,
    required this.timestampUtc,
    required this.rootCause,
  });

  final String incidentId;
  final String subsystemName;
  final String timestampUtc;
  final LokaraRootCause rootCause;

  String get status {
    final raw = rootCause.currentStatus.trim();
    return raw.isEmpty ? 'RECORDED' : raw.toUpperCase();
  }
}

@immutable
class LokaraDiagnosticsReport {
  const LokaraDiagnosticsReport({
    required this.auditedAtUtc,
    required this.healthScore,
    required this.checksPassed,
    required this.warningsCount,
    required this.activeIssuesCount,
    required this.resolvedIncidentsCount,
    required this.subsystems,
    required this.incidentHistory,
  });

  final String auditedAtUtc;
  final int healthScore;
  final int checksPassed;
  final int warningsCount;
  final int activeIssuesCount;
  final int resolvedIncidentsCount;
  final List<LokaraSubsystemHealth> subsystems;
  final List<LokaraIncidentHistoryItem> incidentHistory;
}

@immutable
class LokaraWorkflowStep {
  const LokaraWorkflowStep({
    required this.step,
    required this.title,
    required this.summary,
  });

  final int step;
  final String title;
  final String summary;

  factory LokaraWorkflowStep.fromJson(Map<String, dynamic> json) {
    return LokaraWorkflowStep(
      step: (json['step'] as num?)?.toInt() ?? 0,
      title: (json['title'] as String?) ?? '',
      summary: (json['summary'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraRamTierSpec {
  const LokaraRamTierSpec({
    required this.tierId,
    required this.label,
    required this.minRamMb,
    required this.recommendedQuality,
    required this.aiGuidance,
  });

  final String tierId;
  final String label;
  final int minRamMb;
  final String recommendedQuality;
  final String aiGuidance;

  factory LokaraRamTierSpec.fromJson(Map<String, dynamic> json) {
    return LokaraRamTierSpec(
      tierId: (json['tier_id'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      minRamMb: (json['min_ram_mb'] as num?)?.toInt() ?? 4096,
      recommendedQuality:
          (json['recommended_quality'] as String?) ?? 'Balanced',
      aiGuidance: (json['ai_guidance'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraExportLimitSpec {
  const LokaraExportLimitSpec({
    required this.formatId,
    required this.extension,
    required this.maxResolution,
    required this.hardGateRule,
    this.maxDurationSeconds,
  });

  final String formatId;
  final String extension;
  final String maxResolution;
  final int? maxDurationSeconds;
  final String hardGateRule;

  factory LokaraExportLimitSpec.fromJson(Map<String, dynamic> json) {
    return LokaraExportLimitSpec(
      formatId: (json['format_id'] as String?) ?? '',
      extension: (json['extension'] as String?) ?? '',
      maxResolution: (json['max_resolution'] as String?) ?? '',
      maxDurationSeconds: (json['max_duration_seconds'] as num?)?.toInt(),
      hardGateRule: (json['hard_gate_rule'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraFeatureRegisterItem {
  const LokaraFeatureRegisterItem({
    required this.id,
    required this.phase,
    required this.priority,
    required this.title,
    required this.status,
  });

  final String id;
  final String phase;
  final String priority;
  final String title;
  final String status;

  factory LokaraFeatureRegisterItem.fromJson(Map<String, dynamic> json) {
    return LokaraFeatureRegisterItem(
      id: (json['id'] as String?) ?? '',
      phase: (json['phase'] as String?) ?? '',
      priority: (json['priority'] as String?) ?? 'P0',
      title: (json['title'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'UNKNOWN',
    );
  }
}

@immutable
class LokaraProductScopeSpec {
  const LokaraProductScopeSpec({
    required this.specVersion,
    required this.productStatement,
    required this.engineeringRule,
    required this.minSdk,
    required this.targetSdk,
    required this.offlineCoreGuaranteed,
    required this.maxConcurrentResidentLlms,
    required this.workflowSteps,
    required this.nonGoals,
    required this.ramTiers,
    required this.exportLimits,
    required this.featureRegister,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final String productStatement;
  final String engineeringRule;
  final int minSdk;
  final int targetSdk;
  final bool offlineCoreGuaranteed;
  final int maxConcurrentResidentLlms;
  final List<LokaraWorkflowStep> workflowSteps;
  final List<String> nonGoals;
  final List<LokaraRamTierSpec> ramTiers;
  final List<LokaraExportLimitSpec> exportLimits;
  final List<LokaraFeatureRegisterItem> featureRegister;
  final bool loadedFromRustFfi;

  factory LokaraProductScopeSpec.fromRustJson(Map<String, dynamic> json) {
    final api =
        (json['android_api_policy'] as Map<String, dynamic>?) ?? const {};
    final net = (json['network_boundary'] as Map<String, dynamic>?) ?? const {};

    return LokaraProductScopeSpec(
      specVersion: (json['spec_version'] as String?) ?? '0.1.0',
      productStatement: (json['product_statement'] as String?) ?? '',
      engineeringRule: (json['engineering_rule'] as String?) ?? '',
      minSdk: (api['min_sdk'] as num?)?.toInt() ?? 26,
      targetSdk: (api['target_sdk'] as num?)?.toInt() ?? 35,
      offlineCoreGuaranteed: (net['offline_core_guaranteed'] as bool?) ?? true,
      maxConcurrentResidentLlms:
          (net['max_concurrent_resident_llms'] as num?)?.toInt() ?? 1,
      workflowSteps: ((json['workflow_steps'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraWorkflowStep.fromJson)
          .toList(),
      nonGoals: ((json['non_goals'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      ramTiers: ((json['ram_tiers'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraRamTierSpec.fromJson)
          .toList(),
      exportLimits: ((json['export_limits'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraExportLimitSpec.fromJson)
          .toList(),
      featureRegister:
          ((json['feature_register'] as List<dynamic>?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(LokaraFeatureRegisterItem.fromJson)
              .toList(),
      loadedFromRustFfi: true,
    );
  }

  factory LokaraProductScopeSpec.fallbackV1() {
    return const LokaraProductScopeSpec(
      specVersion: '0.1.0',
      productStatement: 'Make sophisticated 3D world creation and cinematic production accessible on ordinary mobile devices, including devices with limited memory, without requiring a permanent internet connection, a desktop workstation, or a large preinstalled asset library.',
      engineeringRule: 'Build the deterministic world engine first, then connect specialist local AI models to it.',
      minSdk: 26,
      targetSdk: 35,
      offlineCoreGuaranteed: true,
      maxConcurrentResidentLlms: 1,
      workflowSteps: [
        LokaraWorkflowStep(
          step: 1,
          title: 'Create Project',
          summary: 'Create a persistent versioned project with seed and quality budget.',
        ),
        LokaraWorkflowStep(
          step: 2,
          title: 'Enter Story Brief',
          summary: 'Author a short scene story such as the mountain valley waterfall expedition.',
        ),
        LokaraWorkflowStep(
          step: 3,
          title: 'Plan Production',
          summary: 'Build a validated ProductionPlan JSON via offline templates or optional local LLM.',
        ),
        LokaraWorkflowStep(
          step: 4,
          title: 'Generate 3D World',
          summary: 'Synthesize terrain chunks, river, waterfall, pine forest, rocks, and characters.',
        ),
        LokaraWorkflowStep(
          step: 5,
          title: 'Inspect & Edit',
          summary: 'Orbit/free-fly in Google Filament viewport and edit object transforms safely.',
        ),
        LokaraWorkflowStep(
          step: 6,
          title: 'Validate World Logic',
          summary: 'Review or add declarative WORLD_LOGIC_MASTER.md rules with conflict checking.',
        ),
        LokaraWorkflowStep(
          step: 7,
          title: 'Direct 3-Shot Timeline',
          summary: 'Preview establishing, tracking, and reveal shots along camera splines.',
        ),
        LokaraWorkflowStep(
          step: 8,
          title: 'Export Validated Media',
          summary: 'Export MP4 video, still image with sidecar, glTF 2.0, or watertight STL/3MF.',
        ),
      ],
      nonGoals: [
        'No mandatory cloud account, login, or server-side 3D rendering.',
        'No photorealistic digital humans, cloth, or volumetric fluid sims in v1.',
        'No simultaneous multi-LLM residency on mobile RAM.',
        'No arbitrary script execution or eval() in user rules or model packages.',
      ],
      ramTiers: [
        LokaraRamTierSpec(
          tierId: 'min_4gb',
          label: 'Minimum Entry (4 GB)',
          minRamMb: 4096,
          recommendedQuality: 'Simplified',
          aiGuidance: 'Offline templates default; optional <=1.5B Q4 unloaded before world gen.',
        ),
        LokaraRamTierSpec(
          tierId: 'rec_6_8gb',
          label: 'Recommended Mainstream (6-8 GB)',
          minRamMb: 6144,
          recommendedQuality: 'Balanced',
          aiGuidance: 'Sequential 1.5B-3B Q4_K_M specialists with KV-cache budget check.',
        ),
        LokaraRamTierSpec(
          tierId: 'pro_12gb',
          label: 'High-Memory Pro (12 GB+)',
          minRamMb: 12288,
          recommendedQuality: 'Advanced',
          aiGuidance: 'Higher context window and extended terrain chunk cache.',
        ),
      ],
      exportLimits: [
        LokaraExportLimitSpec(
          formatId: 'mp4_h264',
          extension: 'mp4',
          maxResolution: '1920x1080 (720p default)',
          maxDurationSeconds: 120,
          hardGateRule: 'MediaCodec surface encoding with checkpoint recovery',
        ),
        LokaraExportLimitSpec(
          formatId: 'still_image',
          extension: 'png / ppm + json',
          maxResolution: '3840x2160 (4K)',
          hardGateRule: 'Deterministic seed & camera pose sidecar required',
        ),
        LokaraExportLimitSpec(
          formatId: 'print_solid',
          extension: 'stl / 3mf',
          maxResolution: '>= 1.2 mm wall',
          hardGateRule: 'EXPT-001: 0 open edges, manifold, non-zero volume',
        ),
      ],
      featureRegister: [
        LokaraFeatureRegisterItem(
          id: 'F-01',
          phase: '0.1',
          priority: 'P0',
          title: 'Product Statement, Scope Matrix & Spec FFI',
          status: 'UI_FALLBACK',
        ),
      ],
      loadedFromRustFfi: false,
    );
  }
}

@immutable
class LokaraTechComparisonEntry {
  const LokaraTechComparisonEntry({
    required this.area,
    required this.selectedOption,
    required this.alternativeEvaluated,
    required this.decisionRationale,
  });

  final String area;
  final String selectedOption;
  final String alternativeEvaluated;
  final String decisionRationale;

  factory LokaraTechComparisonEntry.fromJson(Map<String, dynamic> json) {
    return LokaraTechComparisonEntry(
      area: (json['area'] as String?) ?? '',
      selectedOption: (json['selected_option'] as String?) ?? '',
      alternativeEvaluated: (json['alternative_evaluated'] as String?) ?? '',
      decisionRationale: (json['decision_rationale'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraLlmQuantProfile {
  const LokaraLlmQuantProfile({
    required this.quantId,
    required this.bitsPerWeight,
    required this.ramFloorMb,
    required this.targetRamTier,
    required this.tradeOff,
  });

  final String quantId;
  final String bitsPerWeight;
  final int ramFloorMb;
  final String targetRamTier;
  final String tradeOff;

  factory LokaraLlmQuantProfile.fromJson(Map<String, dynamic> json) {
    return LokaraLlmQuantProfile(
      quantId: (json['quant_id'] as String?) ?? '',
      bitsPerWeight: (json['bits_per_weight'] as String?) ?? '',
      ramFloorMb: (json['ram_floor_mb'] as num?)?.toInt() ?? 1100,
      targetRamTier: (json['target_ram_tier'] as String?) ?? '',
      tradeOff: (json['trade_off'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraDependencyLicenceEntry {
  const LokaraDependencyLicenceEntry({
    required this.name,
    required this.version,
    required this.spdxLicence,
    required this.layer,
    required this.copyleftFree,
  });

  final String name;
  final String version;
  final String spdxLicence;
  final String layer;
  final bool copyleftFree;

  factory LokaraDependencyLicenceEntry.fromJson(Map<String, dynamic> json) {
    return LokaraDependencyLicenceEntry(
      name: (json['name'] as String?) ?? '',
      version: (json['version'] as String?) ?? '',
      spdxLicence: (json['spdx_licence'] as String?) ?? '',
      layer: (json['layer'] as String?) ?? '',
      copyleftFree: (json['copyleft_free'] as bool?) ?? true,
    );
  }
}

@immutable
class LokaraTechInvestigationSpec {
  const LokaraTechInvestigationSpec({
    required this.specVersion,
    required this.comparisons,
    required this.llmQuantProfiles,
    required this.dependencyLicences,
    required this.gpuVendorsTargeted,
    required this.hardwareVideoCodec,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final List<LokaraTechComparisonEntry> comparisons;
  final List<LokaraLlmQuantProfile> llmQuantProfiles;
  final List<LokaraDependencyLicenceEntry> dependencyLicences;
  final List<String> gpuVendorsTargeted;
  final String hardwareVideoCodec;
  final bool loadedFromRustFfi;

  factory LokaraTechInvestigationSpec.fromRustJson(Map<String, dynamic> json) {
    return LokaraTechInvestigationSpec(
      specVersion: (json['spec_version'] as String?) ?? '0.2.0',
      comparisons: ((json['comparisons'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraTechComparisonEntry.fromJson)
          .toList(),
      llmQuantProfiles:
          ((json['llm_quant_profiles'] as List<dynamic>?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(LokaraLlmQuantProfile.fromJson)
              .toList(),
      dependencyLicences:
          ((json['dependency_licences'] as List<dynamic>?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(LokaraDependencyLicenceEntry.fromJson)
              .toList(),
      gpuVendorsTargeted:
          ((json['gpu_vendors_targeted'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
      hardwareVideoCodec: (json['hardware_video_codec'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  factory LokaraTechInvestigationSpec.fallbackV1() {
    return const LokaraTechInvestigationSpec(
      specVersion: '0.2.0',
      comparisons: [
        LokaraTechComparisonEntry(
          area: '0.2.2 Flutter-Rust Bridge',
          selectedOption:
              'Audited C-ABI dart:ffi + serde_json & binary buffers',
          alternativeEvaluated: 'flutter_rust_bridge v2.x codegen',
          decisionRationale:
              'Zero codegen overhead with clean facade boundary.',
        ),
        LokaraTechComparisonEntry(
          area: '0.2.3–0.2.4 Native 3D Surface & Renderer',
          selectedOption: 'SurfaceTexture + EGL14/GLES3 prototype -> Google Filament (ADR-0002)',
          alternativeEvaluated: 'Rust wgpu custom PBR stack',
          decisionRationale: 'GLES3 SurfaceTexture proves live GPU rendering immediately on API 26+.',
        ),
      ],
      llmQuantProfiles: [
        LokaraLlmQuantProfile(
          quantId: 'GGUF Q4_K_M',
          bitsPerWeight: '~4.8 bpw',
          ramFloorMb: 1650,
          targetRamTier: '6-8 GB Recommended (1.5B-3B params)',
          tradeOff: 'Best accuracy vs mobile RAM balance.',
        ),
      ],
      dependencyLicences: [
        LokaraDependencyLicenceEntry(
          name: 'glam / serde / sha2 / thiserror',
          version: 'workspace',
          spdxLicence: 'MIT OR Apache-2.0',
          layer: 'lokara_core',
          copyleftFree: true,
        ),
      ],
      gpuVendorsTargeted: [
        'Qualcomm Adreno',
        'ARM Mali / Immortalis',
        'Samsung Xclipse',
        'Imagination PowerVR',
      ],
      hardwareVideoCodec:
          'video/avc (H.264) + COLOR_FormatSurface -> MediaMuxer',
      loadedFromRustFfi: false,
    );
  }
}

@immutable
class LokaraFfiBenchmarkResult {
  const LokaraFfiBenchmarkResult({
    required this.iterations,
    required this.elapsedUs,
    required this.verticesGenerated,
    required this.trianglesGenerated,
  });

  final int iterations;
  final int elapsedUs;
  final int verticesGenerated;
  final int trianglesGenerated;

  factory LokaraFfiBenchmarkResult.fromJson(Map<String, dynamic> json) {
    return LokaraFfiBenchmarkResult(
      iterations: (json['iterations'] as num?)?.toInt() ?? 0,
      elapsedUs: (json['elapsed_us'] as num?)?.toInt() ?? 0,
      verticesGenerated: (json['vertices_generated'] as num?)?.toInt() ?? 0,
      trianglesGenerated: (json['triangles_generated'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class LokaraProbeMeshData {
  const LokaraProbeMeshData({
    required this.seed,
    required this.vertexCount,
    required this.triangleCount,
    required this.positions,
    required this.colors,
    required this.indices,
  });

  final int seed;
  final int vertexCount;
  final int triangleCount;
  final List<double> positions;
  final List<double> colors;
  final List<int> indices;

  factory LokaraProbeMeshData.fromJson(Map<String, dynamic> json) {
    return LokaraProbeMeshData(
      seed: (json['seed'] as num?)?.toInt() ?? 0,
      vertexCount: (json['vertex_count'] as num?)?.toInt() ?? 0,
      triangleCount: (json['triangle_count'] as num?)?.toInt() ?? 0,
      positions: ((json['positions'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      colors: ((json['colors'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      indices: ((json['indices'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
    );
  }
}

@immutable
class LokaraGeneratorDescriptor {
  const LokaraGeneratorDescriptor({
    required this.generatorId,
    required this.category,
    required this.version,
    required this.deterministic,
    required this.printableCapable,
    required this.description,
  });

  final String generatorId;
  final String category;
  final String version;
  final bool deterministic;
  final bool printableCapable;
  final String description;

  factory LokaraGeneratorDescriptor.fromJson(Map<String, dynamic> json) {
    return LokaraGeneratorDescriptor(
      generatorId: (json['generator_id'] as String?) ?? '',
      category: (json['category'] as String?) ?? '',
      version: (json['version'] as String?) ?? '1.0.0',
      deterministic: (json['deterministic'] as bool?) ?? true,
      printableCapable: (json['printable_capable'] as bool?) ?? false,
      description: (json['description'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraResourceBudgetTier {
  const LokaraResourceBudgetTier({
    required this.tier,
    required this.maxCachedChunks,
    required this.maxSceneTriangles,
    required this.maxLlmMemoryMb,
    required this.maxVideoHeightPx,
  });

  final String tier;
  final int maxCachedChunks;
  final int maxSceneTriangles;
  final int maxLlmMemoryMb;
  final int maxVideoHeightPx;

  factory LokaraResourceBudgetTier.fromJson(Map<String, dynamic> json) {
    return LokaraResourceBudgetTier(
      tier: (json['tier'] as String?) ?? 'Balanced',
      maxCachedChunks: (json['max_cached_chunks'] as num?)?.toInt() ?? 32,
      maxSceneTriangles:
          (json['max_scene_triangles'] as num?)?.toInt() ?? 350000,
      maxLlmMemoryMb: (json['max_llm_memory_mb'] as num?)?.toInt() ?? 2200,
      maxVideoHeightPx: (json['max_video_height_px'] as num?)?.toInt() ?? 1080,
    );
  }
}

@immutable
class LokaraArchitectureSpec {
  const LokaraArchitectureSpec({
    required this.specVersion,
    required this.distanceUnit,
    required this.handedness,
    required this.upAxis,
    required this.forwardAxis,
    required this.projectSchemaVersion,
    required this.logicSchemaVersion,
    required this.seedPolicy,
    required this.agentProtocolVersion,
    required this.generators,
    required this.resourceBudgets,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final String distanceUnit;
  final String handedness;
  final String upAxis;
  final String forwardAxis;
  final int projectSchemaVersion;
  final int logicSchemaVersion;
  final String seedPolicy;
  final String agentProtocolVersion;
  final List<LokaraGeneratorDescriptor> generators;
  final List<LokaraResourceBudgetTier> resourceBudgets;
  final bool loadedFromRustFfi;

  factory LokaraArchitectureSpec.fromRustJson(Map<String, dynamic> json) {
    final coords = (json['coordinates'] as Map<String, dynamic>?) ?? const {};
    final agent = (json['agent_protocol'] as Map<String, dynamic>?) ?? const {};
    return LokaraArchitectureSpec(
      specVersion: (json['spec_version'] as String?) ?? '0.3.0',
      distanceUnit: (coords['distance_unit'] as String?) ?? 'metres',
      handedness: (coords['handedness'] as String?) ?? 'right_handed',
      upAxis: (coords['up_axis'] as String?) ?? '+Y',
      forwardAxis: (coords['forward_axis'] as String?) ?? '-Z',
      projectSchemaVersion:
          (json['project_schema_version'] as num?)?.toInt() ?? 1,
      logicSchemaVersion: (json['logic_schema_version'] as num?)?.toInt() ?? 1,
      seedPolicy: (json['seed_policy'] as String?) ?? '',
      agentProtocolVersion:
          (agent['protocol_version'] as String?) ?? 'agent_protocol_v1',
      generators: ((json['generators'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraGeneratorDescriptor.fromJson)
          .toList(),
      resourceBudgets:
          ((json['resource_budgets'] as List<dynamic>?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(LokaraResourceBudgetTier.fromJson)
              .toList(),
      loadedFromRustFfi: true,
    );
  }

  factory LokaraArchitectureSpec.fallbackV1() {
    return const LokaraArchitectureSpec(
      specVersion: '0.3.0',
      distanceUnit: 'metres',
      handedness: 'right_handed',
      upAxis: '+Y',
      forwardAxis: '-Z',
      projectSchemaVersion: 1,
      logicSchemaVersion: 1,
      seedPolicy:
          'SplitMix64 master seed + FNV-1a derived per-node child seeds',
      agentProtocolVersion: 'agent_protocol_v1',
      generators: [
        LokaraGeneratorDescriptor(
          generatorId: 'terrain.mountain_valley.v1',
          category: 'terrain',
          version: '1.0.0',
          deterministic: true,
          printableCapable: false,
          description: 'Deterministic heightfield valley and cliffs.',
        ),
        LokaraGeneratorDescriptor(
          generatorId: 'water.waterfall.v1',
          category: 'water',
          version: '1.0.0',
          deterministic: true,
          printableCapable: false,
          description: 'Waterfall cascade ribbon and plunge pool.',
        ),
      ],
      resourceBudgets: [
        LokaraResourceBudgetTier(
          tier: 'Simplified',
          maxCachedChunks: 16,
          maxSceneTriangles: 120000,
          maxLlmMemoryMb: 1024,
          maxVideoHeightPx: 720,
        ),
        LokaraResourceBudgetTier(
          tier: 'Balanced',
          maxCachedChunks: 32,
          maxSceneTriangles: 350000,
          maxLlmMemoryMb: 2200,
          maxVideoHeightPx: 1080,
        ),
      ],
      loadedFromRustFfi: false,
    );
  }
}

@immutable
class LokaraBuildInfo {
  const LokaraBuildInfo({
    required this.appVersion,
    required this.androidVersionCode,
    required this.coreCrateVersion,
    required this.versioningScheme,
    required this.licenceSpdx,
    required this.targetArch,
    required this.targetOs,
    required this.buildProfile,
    required this.loadedFromRustFfi,
  });

  final String appVersion;
  final int androidVersionCode;
  final String coreCrateVersion;
  final String versioningScheme;
  final String licenceSpdx;
  final String targetArch;
  final String targetOs;
  final String buildProfile;
  final bool loadedFromRustFfi;

  factory LokaraBuildInfo.fromRustJson(Map<String, dynamic> json) {
    return LokaraBuildInfo(
      appVersion: (json['app_version'] as String?) ?? '0.1.0',
      androidVersionCode: (json['android_version_code'] as num?)?.toInt() ?? 1,
      coreCrateVersion: (json['core_crate_version'] as String?) ?? '0.1.0',
      versioningScheme:
          (json['versioning_scheme'] as String?) ??
          'SemVer MAJOR.MINOR.PATCH+BUILD_NUMBER',
      licenceSpdx: (json['licence_spdx'] as String?) ?? 'Apache-2.0',
      targetArch: (json['target_arch'] as String?) ?? 'host',
      targetOs: (json['target_os'] as String?) ?? 'flutter',
      buildProfile: (json['build_profile'] as String?) ?? 'ui-only',
      loadedFromRustFfi: true,
    );
  }

  factory LokaraBuildInfo.fallbackV1() {
    return const LokaraBuildInfo(
      appVersion: '0.1.0',
      androidVersionCode: 1,
      coreCrateVersion: '0.1.0',
      versioningScheme: 'SemVer MAJOR.MINOR.PATCH+BUILD_NUMBER',
      licenceSpdx: 'Apache-2.0',
      targetArch: 'host',
      targetOs: 'flutter',
      buildProfile: 'ui-host',
      loadedFromRustFfi: false,
    );
  }
}

@immutable
class LokaraBridgeError {
  const LokaraBridgeError({
    required this.code,
    required this.message,
    required this.recoverable,
  });

  final String code;
  final String message;
  final bool recoverable;

  factory LokaraBridgeError.fromBridgeResponse(Map<String, dynamic> resp) {
    return LokaraBridgeError(
      code: (resp['error_code'] as String?) ?? 'ERR_BRIDGE',
      message: (resp['error'] as String?) ?? 'Unknown Rust bridge failure',
      recoverable: (resp['recoverable'] as bool?) ?? false,
    );
  }
}

@immutable
class LokaraProgressEvent {
  const LokaraProgressEvent({
    required this.taskId,
    required this.operation,
    required this.stage,
    required this.progress,
    required this.message,
    required this.cancelled,
    required this.finished,
  });

  final int taskId;
  final String operation;
  final String stage;
  final double progress;
  final String message;
  final bool cancelled;
  final bool finished;

  factory LokaraProgressEvent.fromJson(Map<String, dynamic> json) {
    return LokaraProgressEvent(
      taskId: (json['task_id'] as num?)?.toInt() ?? 0,
      operation: (json['operation'] as String?) ?? '',
      stage: (json['stage'] as String?) ?? 'started',
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      message: (json['message'] as String?) ?? '',
      cancelled: (json['cancelled'] as bool?) ?? false,
      finished: (json['finished'] as bool?) ?? false,
    );
  }
}

@immutable
class LokaraLoggingPolicy {
  const LokaraLoggingPolicy({
    required this.buildProfile,
    required this.minLevel,
    required this.piiScrubbed,
    required this.recentLogs,
  });

  final String buildProfile;
  final String minLevel;
  final bool piiScrubbed;
  final List<String> recentLogs;

  factory LokaraLoggingPolicy.fromJson(Map<String, dynamic> json) {
    return LokaraLoggingPolicy(
      buildProfile: (json['build_profile'] as String?) ?? 'release',
      minLevel: (json['min_level'] as String?) ?? 'INFO_SANITIZED',
      piiScrubbed: (json['pii_scrubbed'] as bool?) ?? true,
      recentLogs: ((json['recent_logs'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

/// Safe serializable UI session state (Phase 1.4 App Lifecycle).
@immutable
class LokaraUiSessionState {
  const LokaraUiSessionState({
    required this.schemaVersion,
    required this.activeProjectId,
    required this.selectedTabIndex,
    required this.themeFamily,
    required this.themeDarkMode,
    required this.localeCode,
    required this.updatedUtc,
    required this.cleanShutdown,
  });

  final int schemaVersion;
  final String activeProjectId;
  final int selectedTabIndex;
  final String themeFamily;
  final bool themeDarkMode;
  final String localeCode;
  final String updatedUtc;
  final bool cleanShutdown;

  factory LokaraUiSessionState.fromJson(Map<String, dynamic> json) {
    final tabRaw = (json['selected_tab_index'] as num?)?.toInt() ?? 0;
    final safeTab = tabRaw.clamp(0, 5);
    final projRaw = (json['active_project_id'] as String?) ?? '';
    final safeProj = projRaw.trim().isEmpty
        ? 'mountain_valley_01'
        : projRaw.trim();
    return LokaraUiSessionState(
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      activeProjectId: safeProj,
      selectedTabIndex: safeTab,
      themeFamily: (json['theme_family'] as String?) ?? 'royalSapphire',
      themeDarkMode: (json['theme_dark_mode'] as bool?) ?? true,
      localeCode: (json['locale_code'] as String?) ?? 'en',
      updatedUtc:
          (json['updated_utc'] as String?) ??
          DateTime.now().toUtc().toIso8601String(),
      cleanShutdown: (json['clean_shutdown'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'schema_version': schemaVersion,
    'active_project_id': activeProjectId,
    'selected_tab_index': selectedTabIndex,
    'theme_family': themeFamily,
    'theme_dark_mode': themeDarkMode,
    'locale_code': localeCode,
    'updated_utc': updatedUtc,
    'clean_shutdown': cleanShutdown,
  };
}

enum LokaraDataClassification {
  sourceData('SOURCE DATA'),
  regenerableCache('CACHE'),
  userExport('EXPORT'),
  recoverySnapshot('SNAPSHOT');

  const LokaraDataClassification(this.label);
  final String label;

  static LokaraDataClassification fromWireName(String? raw) {
    return switch (raw) {
      'regenerable_cache' => LokaraDataClassification.regenerableCache,
      'user_export' => LokaraDataClassification.userExport,
      'recovery_snapshot' => LokaraDataClassification.recoverySnapshot,
      _ => LokaraDataClassification.sourceData,
    };
  }
}

String formatBytesReadable(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

@immutable
class LokaraProjectStorageBreakdown {
  const LokaraProjectStorageBreakdown({
    required this.sourceBytes,
    required this.cacheBytes,
    required this.exportsBytes,
    required this.historyBytes,
    required this.totalBytes,
  });

  final int sourceBytes;
  final int cacheBytes;
  final int exportsBytes;
  final int historyBytes;
  final int totalBytes;

  factory LokaraProjectStorageBreakdown.fromJson(Map<String, dynamic> json) {
    return LokaraProjectStorageBreakdown(
      sourceBytes: (json['source_bytes'] as num?)?.toInt() ?? 0,
      cacheBytes: (json['cache_bytes'] as num?)?.toInt() ?? 0,
      exportsBytes: (json['exports_bytes'] as num?)?.toInt() ?? 0,
      historyBytes: (json['history_bytes'] as num?)?.toInt() ?? 0,
      totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class LokaraProjectPathEntry {
  const LokaraProjectPathEntry({
    required this.relativePath,
    required this.isDir,
    required this.classification,
    required this.exists,
    required this.sizeBytes,
  });

  final String relativePath;
  final bool isDir;
  final LokaraDataClassification classification;
  final bool exists;
  final int sizeBytes;

  factory LokaraProjectPathEntry.fromJson(Map<String, dynamic> json) {
    return LokaraProjectPathEntry(
      relativePath: (json['relative_path'] as String?) ?? '',
      isDir: (json['is_dir'] as bool?) ?? false,
      classification: LokaraDataClassification.fromWireName(
        json['classification'] as String?,
      ),
      exists: (json['exists'] as bool?) ?? false,
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class LokaraProjectMigrationPolicy {
  const LokaraProjectMigrationPolicy({
    required this.minSupportedSchema,
    required this.maxSupportedSchema,
    required this.forwardIncompatibleAction,
    required this.additiveRepairRule,
    required this.snapshotBeforeMigration,
  });

  final int minSupportedSchema;
  final int maxSupportedSchema;
  final String forwardIncompatibleAction;
  final String additiveRepairRule;
  final bool snapshotBeforeMigration;

  factory LokaraProjectMigrationPolicy.fromJson(Map<String, dynamic> json) {
    return LokaraProjectMigrationPolicy(
      minSupportedSchema: (json['min_supported_schema'] as num?)?.toInt() ?? 1,
      maxSupportedSchema: (json['max_supported_schema'] as num?)?.toInt() ?? 1,
      forwardIncompatibleAction:
          (json['forward_incompatible_action'] as String?) ??
          'Refuse opening newer schemas silently.',
      additiveRepairRule:
          (json['additive_repair_rule'] as String?) ??
          'Auto-create missing Phase 2.2 folders non-destructively.',
      snapshotBeforeMigration:
          (json['snapshot_before_migration'] as bool?) ?? true,
    );
  }
}

@immutable
class LokaraProjectStructureSnapshot {
  const LokaraProjectStructureSnapshot({
    required this.projectId,
    required this.schemaVersion,
    required this.revision,
    required this.deterministicSeed,
    required this.generatorVersion,
    required this.engineVersion,
    required this.stableObjectIdCount,
    required this.uniqueObjectIdsVerified,
    required this.storage,
    required this.migrationPolicy,
    required this.entries,
    required this.loadedFromRustFfi,
  });

  final String projectId;
  final int schemaVersion;
  final int revision;
  final int deterministicSeed;
  final String generatorVersion;
  final String engineVersion;
  final int stableObjectIdCount;
  final bool uniqueObjectIdsVerified;
  final LokaraProjectStorageBreakdown storage;
  final LokaraProjectMigrationPolicy migrationPolicy;
  final List<LokaraProjectPathEntry> entries;
  final bool loadedFromRustFfi;

  factory LokaraProjectStructureSnapshot.fromRustJson(
    Map<String, dynamic> json,
  ) {
    final storageJson = (json['storage'] as Map<String, dynamic>?) ?? const {};
    final polJson =
        (json['migration_policy'] as Map<String, dynamic>?) ?? const {};
    final rawEntries = (json['entries'] as List<dynamic>?) ?? const [];
    return LokaraProjectStructureSnapshot(
      projectId: (json['project_id'] as String?) ?? 'unknown',
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      revision: (json['revision'] as num?)?.toInt() ?? 1,
      deterministicSeed: (json['deterministic_seed'] as num?)?.toInt() ?? 98765,
      generatorVersion: (json['generator_version'] as String?) ?? '1.0.0',
      engineVersion: (json['engine_version'] as String?) ?? '0.1.0',
      stableObjectIdCount:
          (json['stable_object_id_count'] as num?)?.toInt() ?? 0,
      uniqueObjectIdsVerified:
          (json['unique_object_ids_verified'] as bool?) ?? false,
      storage: LokaraProjectStorageBreakdown.fromJson(storageJson),
      migrationPolicy: LokaraProjectMigrationPolicy.fromJson(polJson),
      entries: rawEntries
          .whereType<Map<String, dynamic>>()
          .map(LokaraProjectPathEntry.fromJson)
          .toList(),
      loadedFromRustFfi: true,
    );
  }

  factory LokaraProjectStructureSnapshot.fallbackFor(
    LokaraProjectSummary project, {
    bool clearCache = false,
  }) {
    final cache = clearCache ? 0 : 512;
    final src = project.storageBytes > cache
        ? project.storageBytes - cache
        : project.storageBytes;
    const files = [
      ('project.json', LokaraDataClassification.sourceData),
      ('story/brief.json', LokaraDataClassification.sourceData),
      ('story/story_plan.json', LokaraDataClassification.sourceData),
      ('world/world.json', LokaraDataClassification.sourceData),
      ('world/scene_graph.json', LokaraDataClassification.sourceData),
      ('camera/shots.json', LokaraDataClassification.sourceData),
      ('camera/timeline.json', LokaraDataClassification.sourceData),
    ];
    const dirs = [
      ('story/', LokaraDataClassification.sourceData),
      ('world/', LokaraDataClassification.sourceData),
      ('world/regions/', LokaraDataClassification.sourceData),
      ('characters/', LokaraDataClassification.sourceData),
      ('animation/', LokaraDataClassification.sourceData),
      ('camera/', LokaraDataClassification.sourceData),
      ('materials/', LokaraDataClassification.sourceData),
      ('references/', LokaraDataClassification.sourceData),
      ('generated/', LokaraDataClassification.regenerableCache),
      ('exports/', LokaraDataClassification.userExport),
      ('history/', LokaraDataClassification.recoverySnapshot),
    ];
    return LokaraProjectStructureSnapshot(
      projectId: project.projectId,
      schemaVersion: project.detectedSchemaVersion,
      revision: project.revision,
      deterministicSeed: project.seed,
      generatorVersion: '1.0.0',
      engineVersion: '0.1.0',
      stableObjectIdCount: project.nodeCount,
      uniqueObjectIdsVerified: project.nodeCount > 0,
      storage: LokaraProjectStorageBreakdown(
        sourceBytes: src,
        cacheBytes: cache,
        exportsBytes: 0,
        historyBytes: 0,
        totalBytes: src + cache,
      ),
      migrationPolicy: const LokaraProjectMigrationPolicy(
        minSupportedSchema: 1,
        maxSupportedSchema: 1,
        forwardIncompatibleAction: 'Refuse opening or silent overwrite when schema_version > max_supported; prompt user update.',
        additiveRepairRule: 'Auto-create missing Phase 2.2 directories and seed files non-destructively without overwriting edited files.',
        snapshotBeforeMigration: true,
      ),
      entries: [
        for (final (p, cls) in files)
          LokaraProjectPathEntry(
            relativePath: p,
            isDir: false,
            classification: cls,
            exists: true,
            sizeBytes: 512,
          ),
        for (final (p, cls) in dirs)
          LokaraProjectPathEntry(
            relativePath: p,
            isDir: true,
            classification: cls,
            exists: true,
            sizeBytes: p == 'generated/' ? cache : 0,
          ),
      ],
      loadedFromRustFfi: false,
    );
  }
}

/// Phase 2.3 Storage Reliability & Integrity Audit Result.
@immutable
class LokaraProjectIntegrityReport {
  const LokaraProjectIntegrityReport({
    required this.projectId,
    required this.manifestChecksumValid,
    required this.sceneChecksumValid,
    required this.manifestBackupPresent,
    required this.sceneBackupPresent,
    required this.orphanTmpFiles,
    required this.availableStorageMb,
    required this.storageExhaustionRisk,
    required this.integrityPassed,
    required this.summary,
    required this.loadedFromRustFfi,
  });

  final String projectId;
  final bool manifestChecksumValid;
  final bool sceneChecksumValid;
  final bool manifestBackupPresent;
  final bool sceneBackupPresent;
  final List<String> orphanTmpFiles;
  final int availableStorageMb;
  final bool storageExhaustionRisk;
  final bool integrityPassed;
  final String summary;
  final bool loadedFromRustFfi;

  factory LokaraProjectIntegrityReport.fromRustJson(Map<String, dynamic> json) {
    return LokaraProjectIntegrityReport(
      projectId: (json['project_id'] as String?) ?? 'unknown',
      manifestChecksumValid:
          (json['manifest_checksum_valid'] as bool?) ?? false,
      sceneChecksumValid: (json['scene_checksum_valid'] as bool?) ?? false,
      manifestBackupPresent:
          (json['manifest_backup_present'] as bool?) ?? false,
      sceneBackupPresent: (json['scene_backup_present'] as bool?) ?? false,
      orphanTmpFiles: ((json['orphan_tmp_files'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      availableStorageMb:
          (json['available_storage_mb'] as num?)?.toInt() ?? 2048,
      storageExhaustionRisk:
          (json['storage_exhaustion_risk'] as bool?) ?? false,
      integrityPassed: (json['integrity_passed'] as bool?) ?? false,
      summary: (json['summary'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  factory LokaraProjectIntegrityReport.fallbackFor(
    String projectId, {
    required int availStorageMb,
    List<String> orphans = const [],
  }) {
    final lowDisk = availStorageMb < 64;
    final ok = orphans.isEmpty && !lowDisk;
    return LokaraProjectIntegrityReport(
      projectId: projectId,
      manifestChecksumValid: true,
      sceneChecksumValid: true,
      manifestBackupPresent: true,
      sceneBackupPresent: true,
      orphanTmpFiles: orphans,
      availableStorageMb: availStorageMb,
      storageExhaustionRisk: lowDisk,
      integrityPassed: ok,
      summary: ok
          ? 'Host preview checksums nominal ($availStorageMb MB free, 0 incomplete .tmp files).'
          : 'Integrity alert ($availStorageMb MB free, ${orphans.length} incomplete .tmp files).',
      loadedFromRustFfi: false,
    );
  }
}

@immutable
class LokaraLogicStorageStatus {
  const LokaraLogicStorageStatus({
    required this.activeCopyExists,
    required this.activeFileName,
    required this.recoveryCopyExists,
    required this.recoveryFileName,
    required this.activeRuleCount,
    required this.seedRuleCount,
    required this.customizedFromSeed,
    required this.activeSha256,
    required this.seedSha256,
    required this.lastOperation,
    required this.statusSummary,
    required this.loadedFromRustFfi,
  });

  final bool activeCopyExists;
  final String activeFileName;
  final bool recoveryCopyExists;
  final String recoveryFileName;
  final int activeRuleCount;
  final int seedRuleCount;
  final bool customizedFromSeed;
  final String activeSha256;
  final String seedSha256;
  final String lastOperation;
  final String statusSummary;
  final bool loadedFromRustFfi;

  factory LokaraLogicStorageStatus.fromRustJson(Map<String, dynamic> json) {
    return LokaraLogicStorageStatus(
      activeCopyExists: (json['active_copy_exists'] as bool?) ?? true,
      activeFileName:
          (json['active_file_name'] as String?) ?? 'WORLD_LOGIC_ACTIVE.md',
      recoveryCopyExists: (json['recovery_copy_exists'] as bool?) ?? false,
      recoveryFileName:
          (json['recovery_file_name'] as String?) ??
          'logic_history/WORLD_LOGIC_ACTIVE.md.bak',
      activeRuleCount: (json['active_rule_count'] as num?)?.toInt() ?? 0,
      seedRuleCount: (json['seed_rule_count'] as num?)?.toInt() ?? 11,
      customizedFromSeed: (json['customized_from_seed'] as bool?) ?? false,
      activeSha256: (json['active_sha256'] as String?) ?? '',
      seedSha256: (json['seed_sha256'] as String?) ?? '',
      lastOperation: (json['last_operation'] as String?) ?? 'inspect',
      statusSummary: (json['status_summary'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  factory LokaraLogicStorageStatus.fallbackV1({
    required int ruleCount,
    bool customized = false,
    bool recoveryExists = false,
    String lastOperation = 'seed_copy',
    String? customSummary,
  }) {
    return LokaraLogicStorageStatus(
      activeCopyExists: true,
      activeFileName: 'WORLD_LOGIC_ACTIVE.md',
      recoveryCopyExists: recoveryExists,
      recoveryFileName: 'logic_history/WORLD_LOGIC_ACTIVE.md.bak',
      activeRuleCount: ruleCount,
      seedRuleCount: 11,
      customizedFromSeed: customized,
      activeSha256: '',
      seedSha256: '',
      lastOperation: lastOperation,
      statusSummary:
          customSummary ??
          (customized
              ? 'Active copy WORLD_LOGIC_ACTIVE.md customized ($ruleCount rules); master seed asset untouched.'
              : 'Active copy WORLD_LOGIC_ACTIVE.md matches master seed ($ruleCount rules).'),
      loadedFromRustFfi: false,
    );
  }
}

@immutable
class LokaraLogicParseIssue {
  const LokaraLogicParseIssue({
    required this.line,
    this.ruleId,
    required this.field,
    required this.message,
  });

  final int line;
  final String? ruleId;
  final String field;
  final String message;

  factory LokaraLogicParseIssue.fromRustJson(Map<String, dynamic> json) {
    return LokaraLogicParseIssue(
      line: (json['line'] as num?)?.toInt() ?? 1,
      ruleId: json['rule_id'] as String?,
      field: (json['field'] as String?) ?? 'markdown',
      message: (json['message'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraLogicValidationReport {
  const LokaraLogicValidationReport({
    required this.valid,
    required this.ruleCount,
    required this.parsedRuleIds,
    required this.issues,
    required this.summary,
    required this.loadedFromRustFfi,
  });

  final bool valid;
  final int ruleCount;
  final List<String> parsedRuleIds;
  final List<LokaraLogicParseIssue> issues;
  final String summary;
  final bool loadedFromRustFfi;

  factory LokaraLogicValidationReport.fromRustJson(Map<String, dynamic> json) {
    return LokaraLogicValidationReport(
      valid: (json['valid'] as bool?) ?? false,
      ruleCount: (json['rule_count'] as num?)?.toInt() ?? 0,
      parsedRuleIds: ((json['parsed_rule_ids'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      issues: ((json['issues'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraLogicParseIssue.fromRustJson)
          .toList(),
      summary: (json['summary'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraRuleDependencyLookup {
  const LokaraRuleDependencyLookup({
    required this.ruleId,
    required this.directDependencies,
    required this.transitiveDependencies,
    required this.reverseDependents,
    required this.loadedFromRustFfi,
  });

  final String ruleId;
  final List<String> directDependencies;
  final List<String> transitiveDependencies;
  final List<String> reverseDependents;
  final bool loadedFromRustFfi;

  factory LokaraRuleDependencyLookup.fromRustJson(Map<String, dynamic> json) {
    List<String> strList(String k) => ((json[k] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
        .toList();
    return LokaraRuleDependencyLookup(
      ruleId: (json['rule_id'] as String?) ?? '',
      directDependencies: strList('direct_dependencies'),
      transitiveDependencies: strList('transitive_dependencies'),
      reverseDependents: strList('reverse_dependents'),
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraRegistryIndexStatus {
  const LokaraRegistryIndexStatus({
    required this.indexGeneration,
    required this.ruleCount,
    required this.categoryCount,
    required this.tagCount,
    required this.keywordCount,
    required this.disposable,
    required this.rebuildReason,
    required this.loadedFromRustFfi,
  });

  final int indexGeneration;
  final int ruleCount;
  final int categoryCount;
  final int tagCount;
  final int keywordCount;
  final bool disposable;
  final String rebuildReason;
  final bool loadedFromRustFfi;

  factory LokaraRegistryIndexStatus.fromRustJson(Map<String, dynamic> json) {
    return LokaraRegistryIndexStatus(
      indexGeneration: (json['index_generation'] as num?)?.toInt() ?? 1,
      ruleCount: (json['rule_count'] as num?)?.toInt() ?? 0,
      categoryCount: (json['category_count'] as num?)?.toInt() ?? 0,
      tagCount: (json['tag_count'] as num?)?.toInt() ?? 0,
      keywordCount: (json['keyword_count'] as num?)?.toInt() ?? 0,
      disposable: (json['disposable'] as bool?) ?? true,
      rebuildReason: (json['rebuild_reason'] as String?) ?? 'startup',
      loadedFromRustFfi: true,
    );
  }

  factory LokaraRegistryIndexStatus.fallback({
    required int indexGeneration,
    required int ruleCount,
    required int categoryCount,
    required int tagCount,
    required int keywordCount,
    String rebuildReason = 'startup',
  }) {
    return LokaraRegistryIndexStatus(
      indexGeneration: indexGeneration,
      ruleCount: ruleCount,
      categoryCount: categoryCount,
      tagCount: tagCount,
      keywordCount: keywordCount,
      disposable: true,
      rebuildReason: rebuildReason,
      loadedFromRustFfi: false,
    );
  }
}

@immutable
class LokaraRuleRetrievalResult {
  const LokaraRuleRetrievalResult({
    required this.matchedRules,
    required this.includedDependencyIds,
    required this.matchedKeywords,
    required this.indexGeneration,
    required this.totalIndexedRules,
    required this.uniqueKeywordCount,
    required this.uniqueTagCount,
    required this.disposableIndexNote,
    required this.loadedFromRustFfi,
  });

  final List<LokaraWorldRuleItem> matchedRules;
  final List<String> includedDependencyIds;
  final List<String> matchedKeywords;
  final int indexGeneration;
  final int totalIndexedRules;
  final int uniqueKeywordCount;
  final int uniqueTagCount;
  final String disposableIndexNote;
  final bool loadedFromRustFfi;

  factory LokaraRuleRetrievalResult.fromRustJson(Map<String, dynamic> json) {
    return LokaraRuleRetrievalResult(
      matchedRules: ((json['matched_rules'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraWorldRuleItem.fromRustJson)
          .toList(),
      includedDependencyIds:
          ((json['included_dependency_ids'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
      matchedKeywords:
          ((json['matched_keywords'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
      indexGeneration: (json['index_generation'] as num?)?.toInt() ?? 1,
      totalIndexedRules: (json['total_indexed_rules'] as num?)?.toInt() ?? 0,
      uniqueKeywordCount: (json['unique_keyword_count'] as num?)?.toInt() ?? 0,
      uniqueTagCount: (json['unique_tag_count'] as num?)?.toInt() ?? 0,
      disposableIndexNote:
          (json['disposable_index_note'] as String?) ??
          'Index rebuilt on demand from active logic file.',
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraRuleConflict {
  const LokaraRuleConflict({
    required this.kind,
    this.existingRuleId,
    required this.incomingRuleId,
    required this.explanation,
    required this.suggestedResolutions,
    required this.isBlockingContradiction,
    this.similarityScore,
    this.scopeRelation = '',
    this.priorityNote = '',
    this.conditionOverlap = '',
    this.outcomeComparison = '',
  });

  final String kind;
  final String? existingRuleId;
  final String incomingRuleId;
  final String explanation;
  final List<String> suggestedResolutions;
  final bool isBlockingContradiction;
  final double? similarityScore;
  final String scopeRelation;
  final String priorityNote;
  final String conditionOverlap;
  final String outcomeComparison;

  factory LokaraRuleConflict.fromRustJson(Map<String, dynamic> json) {
    return LokaraRuleConflict(
      kind: (json['kind'] as String?) ?? 'contradictory_outcome',
      existingRuleId: json['existing_rule_id'] as String?,
      incomingRuleId: (json['incoming_rule_id'] as String?) ?? '',
      explanation: (json['explanation'] as String?) ?? '',
      suggestedResolutions:
          ((json['suggested_resolutions'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
      isBlockingContradiction:
          (json['is_blocking_contradiction'] as bool?) ?? true,
      similarityScore: (json['similarity_score'] as num?)?.toDouble(),
      scopeRelation: (json['scope_relation'] as String?) ?? '',
      priorityNote: (json['priority_note'] as String?) ?? '',
      conditionOverlap: (json['condition_overlap'] as String?) ?? '',
      outcomeComparison: (json['outcome_comparison'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraConflictAnalysisReport {
  const LokaraConflictAnalysisReport({
    required this.incomingRuleId,
    required this.hasBlockingContradiction,
    required this.hasAdvisoryCandidates,
    required this.conditionalExceptions,
    required this.conflicts,
    required this.summary,
    required this.loadedFromRustFfi,
  });

  final String incomingRuleId;
  final bool hasBlockingContradiction;
  final bool hasAdvisoryCandidates;
  final List<String> conditionalExceptions;
  final List<LokaraRuleConflict> conflicts;
  final String summary;
  final bool loadedFromRustFfi;

  factory LokaraConflictAnalysisReport.fromRustJson(Map<String, dynamic> json) {
    return LokaraConflictAnalysisReport(
      incomingRuleId: (json['incoming_rule_id'] as String?) ?? '',
      hasBlockingContradiction:
          (json['has_blocking_contradiction'] as bool?) ?? false,
      hasAdvisoryCandidates:
          (json['has_advisory_candidates'] as bool?) ?? false,
      conditionalExceptions:
          ((json['conditional_exceptions'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
      conflicts: ((json['conflicts'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraRuleConflict.fromRustJson)
          .toList(),
      summary: (json['summary'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraRuleTestCaseResult {
  const LokaraRuleTestCaseResult({
    required this.name,
    required this.passed,
    this.actualValue,
    required this.expectedSummary,
    required this.message,
  });

  final String name;
  final bool passed;
  final String? actualValue;
  final String expectedSummary;
  final String message;

  factory LokaraRuleTestCaseResult.fromRustJson(Map<String, dynamic> json) {
    return LokaraRuleTestCaseResult(
      name: (json['name'] as String?) ?? 'test',
      passed: (json['passed'] as bool?) ?? false,
      actualValue: json['actual_value'] as String?,
      expectedSummary: (json['expected_summary'] as String?) ?? '',
      message: (json['message'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraRuleEvaluationReport {
  const LokaraRuleEvaluationReport({
    required this.ruleId,
    required this.validSchema,
    required this.schemaErrors,
    required this.expressionParsed,
    this.expressionError,
    required this.testsPassed,
    required this.testsFailed,
    required this.testResults,
    required this.summary,
    required this.loadedFromRustFfi,
  });

  final String ruleId;
  final bool validSchema;
  final List<String> schemaErrors;
  final bool expressionParsed;
  final String? expressionError;
  final int testsPassed;
  final int testsFailed;
  final List<LokaraRuleTestCaseResult> testResults;
  final String summary;
  final bool loadedFromRustFfi;

  bool get allPassing => validSchema && expressionParsed && testsFailed == 0;

  factory LokaraRuleEvaluationReport.fromRustJson(Map<String, dynamic> json) {
    return LokaraRuleEvaluationReport(
      ruleId: (json['rule_id'] as String?) ?? '',
      validSchema: (json['valid_schema'] as bool?) ?? false,
      schemaErrors: ((json['schema_errors'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      expressionParsed: (json['expression_parsed'] as bool?) ?? false,
      expressionError: json['expression_error'] as String?,
      testsPassed: (json['tests_passed'] as num?)?.toInt() ?? 0,
      testsFailed: (json['tests_failed'] as num?)?.toInt() ?? 0,
      testResults: ((json['test_results'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraRuleTestCaseResult.fromRustJson)
          .toList(),
      summary: (json['summary'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraExecutionLimits {
  const LokaraExecutionLimits({
    required this.maxAstDepth,
    required this.maxAstNodes,
    required this.maxSteps,
    required this.maxExprBytes,
    required this.maxVars,
    required this.maxDurationUs,
  });

  final int maxAstDepth;
  final int maxAstNodes;
  final int maxSteps;
  final int maxExprBytes;
  final int maxVars;
  final int maxDurationUs;

  factory LokaraExecutionLimits.fromRustJson(Map<String, dynamic> json) {
    return LokaraExecutionLimits(
      maxAstDepth: (json['max_ast_depth'] as num?)?.toInt() ?? 64,
      maxAstNodes: (json['max_ast_nodes'] as num?)?.toInt() ?? 256,
      maxSteps: (json['max_steps'] as num?)?.toInt() ?? 512,
      maxExprBytes: (json['max_expr_bytes'] as num?)?.toInt() ?? 512,
      maxVars: (json['max_vars'] as num?)?.toInt() ?? 64,
      maxDurationUs: (json['max_duration_us'] as num?)?.toInt() ?? 2000,
    );
  }

  static const LokaraExecutionLimits mobileDefault = LokaraExecutionLimits(
    maxAstDepth: 64,
    maxAstNodes: 256,
    maxSteps: 512,
    maxExprBytes: 512,
    maxVars: 64,
    maxDurationUs: 2000,
  );
}

@immutable
class LokaraAllowlistedOpSpec {
  const LokaraAllowlistedOpSpec({
    required this.opId,
    required this.rustBinding,
    required this.category,
    required this.description,
    required this.outputType,
    required this.outputUnit,
    required this.unitConversionNote,
    required this.isConfigurationOnly,
  });

  final String opId;
  final String rustBinding;
  final String category;
  final String description;
  final String outputType;
  final String outputUnit;
  final String unitConversionNote;
  final bool isConfigurationOnly;

  factory LokaraAllowlistedOpSpec.fromRustJson(Map<String, dynamic> json) {
    final output = (json['output'] as Map<String, dynamic>?) ?? const {};
    return LokaraAllowlistedOpSpec(
      opId: (json['op_id'] as String?) ?? '',
      rustBinding: (json['rust_binding'] as String?) ?? '',
      category: (json['category'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      outputType: (output['value_type'] as String?) ?? 'float',
      outputUnit: (output['unit'] as String?) ?? 'ratio',
      unitConversionNote: (json['unit_conversion_note'] as String?) ?? '',
      isConfigurationOnly: (json['is_configuration_only'] as bool?) ?? true,
    );
  }
}

@immutable
class LokaraSafeExecutionSpec {
  const LokaraSafeExecutionSpec({
    required this.limits,
    required this.forbiddenCapabilities,
    required this.supportedUnitConversions,
    required this.operations,
    required this.loadedFromRustFfi,
  });

  final LokaraExecutionLimits limits;
  final List<String> forbiddenCapabilities;
  final List<String> supportedUnitConversions;
  final List<LokaraAllowlistedOpSpec> operations;
  final bool loadedFromRustFfi;

  factory LokaraSafeExecutionSpec.fromRustJson(Map<String, dynamic> json) {
    final lim = (json['limits'] as Map<String, dynamic>?) ?? const {};
    return LokaraSafeExecutionSpec(
      limits: LokaraExecutionLimits.fromRustJson(lim),
      forbiddenCapabilities:
          ((json['forbidden_capabilities'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
      supportedUnitConversions:
          ((json['supported_unit_conversions'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
      operations: ((json['operations'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraAllowlistedOpSpec.fromRustJson)
          .toList(),
      loadedFromRustFfi: true,
    );
  }

  static const LokaraSafeExecutionSpec fallbackV1 = LokaraSafeExecutionSpec(
    limits: LokaraExecutionLimits.mobileDefault,
    forbiddenCapabilities: <String>[
      'shell / subprocess execution',
      'arbitrary filesystem read/write',
      'network / HTTP / socket calls',
      'dynamic native code / dlopen / FFI plugins',
      'unsafe memory pointers & transmutes',
    ],
    supportedUnitConversions: <String>[
      'mm <-> cm <-> m',
      'deg <-> rad',
      'm/s <-> km/h',
    ],
    operations: <LokaraAllowlistedOpSpec>[
      LokaraAllowlistedOpSpec(
        opId: 'physics.set_gravity_y',
        rustBinding: 'lokara_domain::logic::safe_exec::exec_set_gravity_y',
        category: 'physics',
        description: 'Sets world vertical gravitational acceleration along -Y.',
        outputType: 'float',
        outputUnit: 'm/s^2',
        unitConversionNote: 'Canonical SI m/s^2.',
        isConfigurationOnly: true,
      ),
      LokaraAllowlistedOpSpec(
        opId: 'scatter.allow_vegetation',
        rustBinding: 'lokara_domain::logic::safe_exec::exec_allow_vegetation',
        category: 'vegetation',
        description: 'Gates vegetation placement against terrain slope.',
        outputType: 'bool',
        outputUnit: 'bool',
        unitConversionNote: 'Accepts deg or rad (auto-converted to deg).',
        isConfigurationOnly: true,
      ),
      LokaraAllowlistedOpSpec(
        opId: 'terrain.clamp_slope',
        rustBinding: 'lokara_domain::logic::safe_exec::exec_clamp_slope',
        category: 'terrain',
        description: 'Clamps ridge slopes to prevent UV stretching.',
        outputType: 'float',
        outputUnit: 'deg',
        unitConversionNote: 'Accepts deg or rad (auto-converted to deg).',
        isConfigurationOnly: true,
      ),
      LokaraAllowlistedOpSpec(
        opId: 'water.validate_downhill',
        rustBinding: 'lokara_domain::logic::safe_exec::exec_validate_downhill',
        category: 'water',
        description: 'Checks that river start elevation exceeds end elevation.',
        outputType: 'bool',
        outputUnit: 'bool',
        unitConversionNote: 'Accepts m, cm, or mm (auto-converted to m).',
        isConfigurationOnly: true,
      ),
      LokaraAllowlistedOpSpec(
        opId: 'camera.enforce_clearance',
        rustBinding: 'lokara_domain::logic::safe_exec::exec_enforce_clearance',
        category: 'cinematography',
        description: 'Ensures camera stays safely above terrain height.',
        outputType: 'float',
        outputUnit: 'm',
        unitConversionNote: 'Accepts m, cm, or mm (auto-converted to m).',
        isConfigurationOnly: true,
      ),
      LokaraAllowlistedOpSpec(
        opId: 'camera.fov_bounds',
        rustBinding: 'lokara_domain::logic::safe_exec::exec_fov_bounds',
        category: 'cinematography',
        description: 'Clamps camera vertical FOV to undistorted lens bounds.',
        outputType: 'float',
        outputUnit: 'deg',
        unitConversionNote: 'Accepts deg or rad (auto-converted to deg).',
        isConfigurationOnly: true,
      ),
      LokaraAllowlistedOpSpec(
        opId: 'character.ground_snap',
        rustBinding: 'lokara_domain::logic::safe_exec::exec_ground_snap',
        category: 'character',
        description: 'Caps locomotion speed to reduce foot sliding.',
        outputType: 'float',
        outputUnit: 'm/s',
        unitConversionNote: 'Accepts m/s or km/h (auto-converted to m/s).',
        isConfigurationOnly: true,
      ),
      LokaraAllowlistedOpSpec(
        opId: 'lighting.sun_elevation',
        rustBinding: 'lokara_domain::logic::safe_exec::exec_sun_elevation',
        category: 'lighting',
        description:
            'Clamps minimum solar elevation angle for readable relief.',
        outputType: 'float',
        outputUnit: 'deg',
        unitConversionNote: 'Accepts deg or rad (auto-converted to deg).',
        isConfigurationOnly: true,
      ),
      LokaraAllowlistedOpSpec(
        opId: 'weather.mist_density',
        rustBinding: 'lokara_domain::logic::safe_exec::exec_mist_density',
        category: 'weather',
        description:
            'Clamps valley mist density ratio to keep heroes readable.',
        outputType: 'float',
        outputUnit: 'ratio',
        unitConversionNote: 'Dimensionless ratio in [0.0..1.0].',
        isConfigurationOnly: true,
      ),
      LokaraAllowlistedOpSpec(
        opId: 'perf.lod_budget',
        rustBinding: 'lokara_domain::logic::safe_exec::exec_lod_budget',
        category: 'performance',
        description:
            'Clamps LOD scale factor under mobile RAM/thermal pressure.',
        outputType: 'float',
        outputUnit: 'ratio',
        unitConversionNote: 'Dimensionless ratio in [0.1..1.0].',
        isConfigurationOnly: true,
      ),
      LokaraAllowlistedOpSpec(
        opId: 'mesh.validate_printable',
        rustBinding: 'lokara_domain::logic::safe_exec::exec_validate_printable',
        category: 'export_print',
        description: 'Verifies manifold watertightness and min wall thickness.',
        outputType: 'bool',
        outputUnit: 'bool',
        unitConversionNote: 'Accepts mm, cm, or m (auto-converted to mm).',
        isConfigurationOnly: true,
      ),
    ],
    loadedFromRustFfi: false,
  );
}

@immutable
class LokaraSafeExecutionResult {
  const LokaraSafeExecutionResult({
    required this.allowed,
    required this.opId,
    this.rustBinding,
    required this.classificationKind,
    required this.classificationGuidance,
    this.outputValue,
    this.outputUnit,
    this.outputType,
    required this.astDepth,
    required this.astNodes,
    required this.stepsUsed,
    required this.elapsedUs,
    required this.unitConversionsApplied,
    this.error,
    required this.summary,
    required this.loadedFromRustFfi,
  });

  final bool allowed;
  final String opId;
  final String? rustBinding;
  final String classificationKind;
  final String classificationGuidance;
  final Object? outputValue;
  final String? outputUnit;
  final String? outputType;
  final int astDepth;
  final int astNodes;
  final int stepsUsed;
  final int elapsedUs;
  final List<String> unitConversionsApplied;
  final String? error;
  final String summary;
  final bool loadedFromRustFfi;

  factory LokaraSafeExecutionResult.fromRustJson(Map<String, dynamic> json) {
    final cls = (json['classification'] as Map<String, dynamic>?) ?? const {};
    return LokaraSafeExecutionResult(
      allowed: (json['allowed'] as bool?) ?? false,
      opId: (json['op_id'] as String?) ?? '',
      rustBinding: json['rust_binding'] as String?,
      classificationKind: (cls['kind'] as String?) ?? 'new_algorithm_request',
      classificationGuidance: (cls['guidance'] as String?) ?? '',
      outputValue: json['output_value'],
      outputUnit: json['output_unit'] as String?,
      outputType: json['output_type'] as String?,
      astDepth: (json['ast_depth'] as num?)?.toInt() ?? 0,
      astNodes: (json['ast_nodes'] as num?)?.toInt() ?? 0,
      stepsUsed: (json['steps_used'] as num?)?.toInt() ?? 0,
      elapsedUs: (json['elapsed_us'] as num?)?.toInt() ?? 0,
      unitConversionsApplied:
          ((json['unit_conversions_applied'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
      error: json['error'] as String?,
      summary: (json['summary'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraLogicRevisionEntry {
  const LokaraLogicRevisionEntry({
    required this.revisionId,
    required this.createdAtUtc,
    required this.reason,
    required this.ruleCount,
    required this.sha256,
    required this.byteSize,
  });

  final String revisionId;
  final String createdAtUtc;
  final String reason;
  final int ruleCount;
  final String sha256;
  final int byteSize;

  factory LokaraLogicRevisionEntry.fromRustJson(Map<String, dynamic> json) {
    return LokaraLogicRevisionEntry(
      revisionId: (json['revision_id'] as String?) ?? '',
      createdAtUtc: (json['created_at_utc'] as String?) ?? '',
      reason: (json['reason'] as String?) ?? '',
      ruleCount: (json['rule_count'] as num?)?.toInt() ?? 0,
      sha256: (json['sha256'] as String?) ?? '',
      byteSize: (json['byte_size'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class LokaraRuleRevisionChange {
  const LokaraRuleRevisionChange({
    required this.ruleId,
    required this.changeKind,
    this.oldExpression,
    this.newExpression,
    this.oldScope,
    this.newScope,
    this.oldPriority,
    this.newPriority,
    required this.summary,
  });

  final String ruleId;
  final String changeKind;
  final String? oldExpression;
  final String? newExpression;
  final String? oldScope;
  final String? newScope;
  final int? oldPriority;
  final int? newPriority;
  final String summary;

  factory LokaraRuleRevisionChange.fromRustJson(Map<String, dynamic> json) {
    return LokaraRuleRevisionChange(
      ruleId: (json['rule_id'] as String?) ?? '',
      changeKind: (json['change_kind'] as String?) ?? 'modified',
      oldExpression: json['old_expression'] as String?,
      newExpression: json['new_expression'] as String?,
      oldScope: json['old_scope'] as String?,
      newScope: json['new_scope'] as String?,
      oldPriority: (json['old_priority'] as num?)?.toInt(),
      newPriority: (json['new_priority'] as num?)?.toInt(),
      summary: (json['summary'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraLogicRevisionDiff {
  const LokaraLogicRevisionDiff({
    required this.baseRevisionId,
    required this.targetRevisionId,
    required this.baseSha256,
    required this.targetSha256,
    required this.baseRuleCount,
    required this.targetRuleCount,
    required this.addedCount,
    required this.removedCount,
    required this.modifiedCount,
    required this.changes,
    required this.summary,
    required this.loadedFromRustFfi,
  });

  final String baseRevisionId;
  final String targetRevisionId;
  final String baseSha256;
  final String targetSha256;
  final int baseRuleCount;
  final int targetRuleCount;
  final int addedCount;
  final int removedCount;
  final int modifiedCount;
  final List<LokaraRuleRevisionChange> changes;
  final String summary;
  final bool loadedFromRustFfi;

  factory LokaraLogicRevisionDiff.fromRustJson(Map<String, dynamic> json) {
    return LokaraLogicRevisionDiff(
      baseRevisionId: (json['base_revision_id'] as String?) ?? '',
      targetRevisionId: (json['target_revision_id'] as String?) ?? '',
      baseSha256: (json['base_sha256'] as String?) ?? '',
      targetSha256: (json['target_sha256'] as String?) ?? '',
      baseRuleCount: (json['base_rule_count'] as num?)?.toInt() ?? 0,
      targetRuleCount: (json['target_rule_count'] as num?)?.toInt() ?? 0,
      addedCount: (json['added_count'] as num?)?.toInt() ?? 0,
      removedCount: (json['removed_count'] as num?)?.toInt() ?? 0,
      modifiedCount: (json['modified_count'] as num?)?.toInt() ?? 0,
      changes: ((json['changes'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraRuleRevisionChange.fromRustJson)
          .toList(),
      summary: (json['summary'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraLogicMarkdownExport {
  const LokaraLogicMarkdownExport({
    required this.fileName,
    required this.markdown,
    required this.sha256,
    required this.ruleCount,
    required this.byteSize,
  });

  final String fileName;
  final String markdown;
  final String sha256;
  final int ruleCount;
  final int byteSize;

  factory LokaraLogicMarkdownExport.fromRustJson(Map<String, dynamic> json) {
    return LokaraLogicMarkdownExport(
      fileName: (json['file_name'] as String?) ?? 'WORLD_LOGIC_ACTIVE.md',
      markdown: (json['markdown'] as String?) ?? '',
      sha256: (json['sha256'] as String?) ?? '',
      ruleCount: (json['rule_count'] as num?)?.toInt() ?? 0,
      byteSize: (json['byte_size'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class LokaraLogicRecoveryReport {
  const LokaraLogicRecoveryReport({
    required this.wasCorrupted,
    required this.recoveredFrom,
    this.quarantinedCorruptFile,
    required this.activeRuleCount,
    required this.activeSha256,
    required this.summary,
  });

  final bool wasCorrupted;
  final String recoveredFrom;
  final String? quarantinedCorruptFile;
  final int activeRuleCount;
  final String activeSha256;
  final String summary;

  factory LokaraLogicRecoveryReport.fromRustJson(Map<String, dynamic> json) {
    return LokaraLogicRecoveryReport(
      wasCorrupted: (json['was_corrupted'] as bool?) ?? false,
      recoveredFrom: (json['recovered_from'] as String?) ?? 'healthy',
      quarantinedCorruptFile: json['quarantined_corrupt_file'] as String?,
      activeRuleCount: (json['active_rule_count'] as num?)?.toInt() ?? 0,
      activeSha256: (json['active_sha256'] as String?) ?? '',
      summary: (json['summary'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraRuleScenarioResult {
  const LokaraRuleScenarioResult({
    required this.ruleId,
    required this.scenarioName,
    required this.passed,
    required this.allowed,
    this.actualValue,
    this.expectedValue,
    required this.elapsedUs,
    required this.message,
  });

  final String ruleId;
  final String scenarioName;
  final bool passed;
  final bool allowed;
  final String? actualValue;
  final String? expectedValue;
  final int elapsedUs;
  final String message;

  factory LokaraRuleScenarioResult.fromRustJson(Map<String, dynamic> json) {
    return LokaraRuleScenarioResult(
      ruleId: (json['rule_id'] as String?) ?? '',
      scenarioName: (json['scenario_name'] as String?) ?? '',
      passed: (json['passed'] as bool?) ?? false,
      allowed: (json['allowed'] as bool?) ?? false,
      actualValue: json['actual_value'] as String?,
      expectedValue: json['expected_value'] as String?,
      elapsedUs: (json['elapsed_us'] as num?)?.toInt() ?? 0,
      message: (json['message'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraRuleScenarioSuiteReport {
  const LokaraRuleScenarioSuiteReport({
    required this.totalRules,
    required this.scenariosRun,
    required this.passedCount,
    required this.failedCount,
    required this.allPassed,
    required this.results,
    required this.summary,
    required this.loadedFromRustFfi,
  });

  final int totalRules;
  final int scenariosRun;
  final int passedCount;
  final int failedCount;
  final bool allPassed;
  final List<LokaraRuleScenarioResult> results;
  final String summary;
  final bool loadedFromRustFfi;

  factory LokaraRuleScenarioSuiteReport.fromRustJson(
    Map<String, dynamic> json,
  ) {
    return LokaraRuleScenarioSuiteReport(
      totalRules: (json['total_rules'] as num?)?.toInt() ?? 0,
      scenariosRun: (json['scenarios_run'] as num?)?.toInt() ?? 0,
      passedCount: (json['passed_count'] as num?)?.toInt() ?? 0,
      failedCount: (json['failed_count'] as num?)?.toInt() ?? 0,
      allPassed: (json['all_passed'] as bool?) ?? false,
      results: ((json['results'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraRuleScenarioResult.fromRustJson)
          .toList(),
      summary: (json['summary'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraPrecisionPolicy {
  const LokaraPrecisionPolicy({
    required this.runtimePrecision,
    required this.accumulationPrecision,
    required this.positionEpsilonM,
    required this.angleEpsilonRad,
    required this.timeEpsilonS,
    required this.normalEpsilon,
    required this.floatingOriginShiftThresholdM,
    required this.maxSafeWorldCoordM,
    required this.summary,
  });

  final String runtimePrecision;
  final String accumulationPrecision;
  final double positionEpsilonM;
  final double angleEpsilonRad;
  final double timeEpsilonS;
  final double normalEpsilon;
  final double floatingOriginShiftThresholdM;
  final double maxSafeWorldCoordM;
  final String summary;

  factory LokaraPrecisionPolicy.fromRustJson(Map<String, dynamic> json) {
    return LokaraPrecisionPolicy(
      runtimePrecision: (json['runtime_precision'] as String?) ?? 'f32',
      accumulationPrecision:
          (json['accumulation_precision'] as String?) ?? 'f64',
      positionEpsilonM:
          (json['position_epsilon_m'] as num?)?.toDouble() ?? 1e-4,
      angleEpsilonRad: (json['angle_epsilon_rad'] as num?)?.toDouble() ?? 1e-5,
      timeEpsilonS: (json['time_epsilon_s'] as num?)?.toDouble() ?? 1e-6,
      normalEpsilon: (json['normal_epsilon'] as num?)?.toDouble() ?? 1e-6,
      floatingOriginShiftThresholdM:
          (json['floating_origin_shift_threshold_m'] as num?)?.toDouble() ??
          10000.0,
      maxSafeWorldCoordM:
          (json['max_safe_world_coord_m'] as num?)?.toDouble() ?? 100000.0,
      summary: (json['summary'] as String?) ?? '',
    );
  }

  static const LokaraPrecisionPolicy fallbackV1 = LokaraPrecisionPolicy(
    runtimePrecision: 'f32',
    accumulationPrecision: 'f64',
    positionEpsilonM: 1e-4,
    angleEpsilonRad: 1e-5,
    timeEpsilonS: 1e-6,
    normalEpsilon: 1e-6,
    floatingOriginShiftThresholdM: 10000.0,
    maxSafeWorldCoordM: 100000.0,
    summary: 'f32 runtime buffers (GPU/Filament friendly) with f64 accumulation for large-world origin offsets & long timelines; rebase origin at 10 km.',
  );
}

@immutable
class LokaraSpatialCoordinateSpec {
  const LokaraSpatialCoordinateSpec({
    required this.distanceUnit,
    required this.timeUnit,
    required this.angleUnit,
    required this.handedness,
    required this.upAxis,
    required this.forwardAxis,
    required this.rightAxis,
    required this.basisVerifiedRightHanded,
    required this.spaces,
    required this.conversions,
    required this.precisionPolicy,
    required this.loadedFromRustFfi,
  });

  final String distanceUnit;
  final String timeUnit;
  final String angleUnit;
  final String handedness;
  final List<double> upAxis;
  final List<double> forwardAxis;
  final List<double> rightAxis;
  final bool basisVerifiedRightHanded;
  final List<String> spaces;
  final List<String> conversions;
  final LokaraPrecisionPolicy precisionPolicy;
  final bool loadedFromRustFfi;

  factory LokaraSpatialCoordinateSpec.fromRustJson(Map<String, dynamic> json) {
    List<double> vec3(Object? raw, List<double> fallback) {
      if (raw is List<dynamic> && raw.length == 3) {
        return raw.map((e) => (e as num).toDouble()).toList();
      }
      return fallback;
    }

    return LokaraSpatialCoordinateSpec(
      distanceUnit: (json['distance_unit'] as String?) ?? 'metres',
      timeUnit: (json['time_unit'] as String?) ?? 'seconds',
      angleUnit: (json['angle_unit'] as String?) ?? 'radians',
      handedness: (json['handedness'] as String?) ?? 'right_handed',
      upAxis: vec3(json['up_axis'], const <double>[0, 1, 0]),
      forwardAxis: vec3(json['forward_axis'], const <double>[0, 0, -1]),
      rightAxis: vec3(json['right_axis'], const <double>[1, 0, 0]),
      basisVerifiedRightHanded:
          (json['basis_verified_right_handed'] as bool?) ?? true,
      spaces: ((json['spaces'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      conversions: ((json['conversions'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      precisionPolicy: LokaraPrecisionPolicy.fromRustJson(
        (json['precision_policy'] as Map<String, dynamic>?) ?? const {},
      ),
      loadedFromRustFfi: true,
    );
  }

  static const LokaraSpatialCoordinateSpec fallbackV1 =
      LokaraSpatialCoordinateSpec(
        distanceUnit: 'metres',
        timeUnit: 'seconds',
        angleUnit: 'radians',
        handedness: 'right_handed',
        upAxis: <double>[0, 1, 0],
        forwardAxis: <double>[0, 0, -1],
        rightAxis: <double>[1, 0, 0],
        basisVerifiedRightHanded: true,
        spaces: <String>[
          'local (object-relative origin, meters, radians)',
          'world (scene root origin, meters, right-handed Y-up -Z-forward)',
        ],
        conversions: <String>[
          'length: m <-> cm <-> mm <-> km',
          'time: s <-> ms <-> frames(fps)',
          'angle: rad <-> deg (rad internal, deg at UI boundary)',
          'axes: Y-up <-> Z-up (Blender / STL / 3MF print export)',
          'handedness: RH (-Z forward) <-> LH (+Z forward) for interop',
          'space: local_to_world / world_to_local (point & direction)',
        ],
        precisionPolicy: LokaraPrecisionPolicy.fallbackV1,
        loadedFromRustFfi: false,
      );
}

@immutable
class LokaraMathPrimitivesSpec {
  const LokaraMathPrimitivesSpec({
    required this.vectorOps,
    required this.rotationModel,
    required this.eulerBoundaryPolicy,
    required this.splineTypes,
    required this.easingCurves,
    required this.safeZeroHandling,
    required this.loadedFromRustFfi,
  });

  final List<String> vectorOps;
  final String rotationModel;
  final String eulerBoundaryPolicy;
  final List<String> splineTypes;
  final List<String> easingCurves;
  final String safeZeroHandling;
  final bool loadedFromRustFfi;

  factory LokaraMathPrimitivesSpec.fromRustJson(Map<String, dynamic> json) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraMathPrimitivesSpec(
      vectorOps: list(json['vector_ops']),
      rotationModel: (json['rotation_model'] as String?) ?? '',
      eulerBoundaryPolicy: (json['euler_boundary_policy'] as String?) ?? '',
      splineTypes: list(json['spline_types']),
      easingCurves: list(json['easing_curves']),
      safeZeroHandling: (json['safe_zero_handling'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraMathPrimitivesSpec fallbackV1 = LokaraMathPrimitivesSpec(
    vectorOps: <String>[
      'Vec2/Vec3 add, sub, scale, component_mul, length, distance, clamp_magnitude',
      'dot, cross, project, reflect, angle_between, signed_angle',
      'distance_point_to_segment, signed_distance_point_to_plane',
    ],
    rotationModel: 'Unit Quaternion (canonical internal representation)',
    eulerBoundaryPolicy: 'YXZ Euler degrees converted strictly at UI/authoring edges via EulerUiDegrees',
    splineTypes: <String>[
      'Uniform Catmull-Rom (position, tangent, multi-segment sampling)',
      'Cubic Bezier',
    ],
    easingCurves: <String>[
      'linear',
      'ease_in_quad',
      'ease_out_quad',
      'ease_in_out_quad',
      'ease_in_cubic',
      'ease_out_cubic',
      'ease_in_out_cubic',
      'ease_out_back',
      'smooth_step',
    ],
    safeZeroHandling: 'Zero/sub-epsilon/NaN vectors return ZERO; zero/NaN quaternions return IDENTITY; singular Mat4/Transform returns None.',
    loadedFromRustFfi: false,
  );
}

@immutable
class LokaraSpatialQueriesSpec {
  const LokaraSpatialQueriesSpec({
    required this.boundingVolumes,
    required this.intersectionTests,
    required this.frustumModel,
    required this.spatialIndex,
    required this.determinismGuarantee,
    required this.loadedFromRustFfi,
  });

  final List<String> boundingVolumes;
  final List<String> intersectionTests;
  final String frustumModel;
  final String spatialIndex;
  final String determinismGuarantee;
  final bool loadedFromRustFfi;

  factory LokaraSpatialQueriesSpec.fromRustJson(Map<String, dynamic> json) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraSpatialQueriesSpec(
      boundingVolumes: list(json['bounding_volumes']),
      intersectionTests: list(json['intersection_tests']),
      frustumModel: (json['frustum_model'] as String?) ?? '',
      spatialIndex: (json['spatial_index'] as String?) ?? '',
      determinismGuarantee: (json['determinism_guarantee'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraSpatialQueriesSpec fallbackV1 = LokaraSpatialQueriesSpec(
    boundingVolumes: <String>[
      'Aabb (merge, expand, contains, surface_area, slab ray test)',
      'Obb (15-axis Separating Axis Theorem overlap & containment)',
      'BoundingSphere (from points/AABB, sphere/AABB/ray overlap)',
    ],
    intersectionTests: <String>[
      'ray_intersect_plane',
      'ray_intersect_triangle (Moller-Trumbore)',
      'query_ground_height_triangles',
      'find_overlapping_aabb_pairs',
    ],
    frustumModel: 'ViewFrustum (6-plane Gribb-Hartmann extraction, point/sphere/AABB tests)',
    spatialIndex: 'SpatialHashGrid (deterministic BTreeMap/BTreeSet uniform 3D cell grid)',
    determinismGuarantee: 'Sorted BTreeMap/BTreeSet keys & total_cmp ray hit ordering ensure identical results across platforms.',
    loadedFromRustFfi: false,
  );
}

@immutable
class LokaraSpatialValidationCheck {
  const LokaraSpatialValidationCheck({
    required this.checkId,
    required this.passed,
    required this.detail,
  });

  final String checkId;
  final bool passed;
  final String detail;

  factory LokaraSpatialValidationCheck.fromRustJson(Map<String, dynamic> json) {
    return LokaraSpatialValidationCheck(
      checkId: (json['check_id'] as String?) ?? '',
      passed: (json['passed'] as bool?) ?? false,
      detail: (json['detail'] as String?) ?? '',
    );
  }
}

@immutable
class LokaraSpatialValidationReport {
  const LokaraSpatialValidationReport({
    required this.totalChecks,
    required this.passedCount,
    required this.failedCount,
    required this.allPassed,
    required this.checks,
    required this.summary,
    required this.loadedFromRustFfi,
  });

  final int totalChecks;
  final int passedCount;
  final int failedCount;
  final bool allPassed;
  final List<LokaraSpatialValidationCheck> checks;
  final String summary;
  final bool loadedFromRustFfi;

  factory LokaraSpatialValidationReport.fromRustJson(
    Map<String, dynamic> json,
  ) {
    return LokaraSpatialValidationReport(
      totalChecks: (json['total_checks'] as num?)?.toInt() ?? 0,
      passedCount: (json['passed_count'] as num?)?.toInt() ?? 0,
      failedCount: (json['failed_count'] as num?)?.toInt() ?? 0,
      allPassed: (json['all_passed'] as bool?) ?? false,
      checks: ((json['checks'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraSpatialValidationCheck.fromRustJson)
          .toList(),
      summary: (json['summary'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraSpatialValidationReport fallbackV1 =
      LokaraSpatialValidationReport(
        totalChecks: 6,
        passedCount: 6,
        failedCount: 0,
        allPassed: true,
        checks: <LokaraSpatialValidationCheck>[
          LokaraSpatialValidationCheck(
            checkId: '4.4.1_vector_and_matrix_ops',
            passed: true,
            detail: 'Vec2/Vec3 dot/cross, TRS Mat4 invert round-trip, singular matrix rejection.',
          ),
          LokaraSpatialValidationCheck(
            checkId: '4.4.2_coordinate_conversions',
            passed: true,
            detail: 'Canonical RH Y-up -Z-fwd basis, Y-up<->Z-up, RH<->LH, and local<->world round-trips.',
          ),
          LokaraSpatialValidationCheck(
            checkId: '4.4.3_quaternion_edge_cases',
            passed: true,
            detail: 'Parallel, anti-parallel 180 deg, zero-axis, and antipodal slerp shortest-path.',
          ),
          LokaraSpatialValidationCheck(
            checkId: '4.4.4_large_and_small_world_values',
            passed: true,
            detail: '1 mm precision allowed, 15 km flags floating-origin rebase, 120 km rejected.',
          ),
          LokaraSpatialValidationCheck(
            checkId: '4.4.5_invalid_float_guards',
            passed: true,
            detail: 'NaN/Inf rejected in typed units & world positions; safe_normalize prevents NaN propagation.',
          ),
          LokaraSpatialValidationCheck(
            checkId: '4.4.6_deterministic_spatial_queries',
            passed: true,
            detail: 'Order-independent SpatialHashGrid AABB, sphere & ray queries match identically.',
          ),
        ],
        summary: 'Spatial validation complete (host stub): 6/6 baseline checks listed; attach native Rust bridge to execute live.',
        loadedFromRustFfi: false,
      );
}

@immutable
class LokaraMeshRepresentationSpec {
  const LokaraMeshRepresentationSpec({
    required this.vertexAttributes,
    required this.vertexStrideBytes,
    required this.indexFormats,
    required this.supportedTopologies,
    required this.tangentPolicy,
    required this.uvPolicy,
    required this.materialSlotModel,
    required this.transformSpace,
    required this.boundingVolumes,
    required this.metadataFields,
    required this.loadedFromRustFfi,
  });

  final List<String> vertexAttributes;
  final int vertexStrideBytes;
  final List<String> indexFormats;
  final List<String> supportedTopologies;
  final String tangentPolicy;
  final String uvPolicy;
  final String materialSlotModel;
  final String transformSpace;
  final List<String> boundingVolumes;
  final List<String> metadataFields;
  final bool loadedFromRustFfi;

  factory LokaraMeshRepresentationSpec.fromRustJson(Map<String, dynamic> json) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraMeshRepresentationSpec(
      vertexAttributes: list(json['vertex_attributes']),
      vertexStrideBytes: (json['vertex_stride_bytes'] as num?)?.toInt() ?? 32,
      indexFormats: list(json['index_formats']),
      supportedTopologies: list(json['supported_topologies']),
      tangentPolicy: (json['tangent_policy'] as String?) ?? '',
      uvPolicy: (json['uv_policy'] as String?) ?? '',
      materialSlotModel: (json['material_slot_model'] as String?) ?? '',
      transformSpace: (json['transform_space'] as String?) ?? '',
      boundingVolumes: list(json['bounding_volumes']),
      metadataFields: list(json['metadata_fields']),
      loadedFromRustFfi: true,
    );
  }

  static const LokaraMeshRepresentationSpec fallbackV1 =
      LokaraMeshRepresentationSpec(
        vertexAttributes: <String>[
          'position: [f32; 3] (metres, local space)',
          'normal: [f32; 3] (unit vector, area-weighted)',
          'uv: [f32; 2] (primary texture channel)',
          'tangent: optional [f32; 4] stream (xyz unit tangent, w handedness)',
        ],
        vertexStrideBytes: 32,
        indexFormats: <String>[
          'u16 (<= 65,535 vertices)',
          'u32 (large meshes)',
        ],
        supportedTopologies: <String>[
          'triangle_list (CCW outward)',
          'triangle_strip',
        ],
        tangentPolicy: 'Optional attribute stream computed via Lengyel Gram-Schmidt orthogonalization when PBR normal maps require tangents.',
        uvPolicy: 'Finite primary UV0 channel with unit-range inspection via compute_uv_bounds().',
        materialSlotModel: 'Named MaterialSlot table + contiguous SubmeshRange index slices (defaults to 1 slot covering full mesh).',
        transformSpace: 'Local-space Transform (right-handed +Y up, -Z forward, metres, unit quaternion).',
        boundingVolumes: <String>[
          'Aabb (axis-aligned)',
          'BoundingSphere (exact centroid radius)',
        ],
        metadataFields: <String>[
          'mesh_id',
          'label',
          'generator_id',
          'generator_version',
          'seed',
          'topology',
          'index_format',
          'estimated_gpu_bytes',
        ],
        loadedFromRustFfi: false,
      );
}

@immutable
class LokaraMeshOperationsSpec {
  const LokaraMeshOperationsSpec({
    required this.primitives,
    required this.operations,
    required this.subdivisionMethod,
    required this.simplificationMethod,
    required this.splitModes,
    required this.validationChecks,
    required this.loadedFromRustFfi,
  });

  final List<String> primitives;
  final List<String> operations;
  final String subdivisionMethod;
  final String simplificationMethod;
  final List<String> splitModes;
  final List<String> validationChecks;
  final bool loadedFromRustFfi;

  factory LokaraMeshOperationsSpec.fromRustJson(Map<String, dynamic> json) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraMeshOperationsSpec(
      primitives: list(json['primitives']),
      operations: list(json['operations']),
      subdivisionMethod: (json['subdivision_method'] as String?) ?? '',
      simplificationMethod: (json['simplification_method'] as String?) ?? '',
      splitModes: list(json['split_modes']),
      validationChecks: list(json['validation_checks']),
      loadedFromRustFfi: true,
    );
  }

  static const LokaraMeshOperationsSpec fallbackV1 = LokaraMeshOperationsSpec(
    primitives: <String>[
      'generate_cube',
      'generate_uv_sphere',
      'generate_plane',
      'generate_cylinder',
      'generate_cone',
      'generate_terrain_grid',
    ],
    operations: <String>[
      'recalculate_normals',
      'subdivide_mesh',
      'simplify_mesh_cluster',
      'merge_compatible_meshes',
      'split_mesh_by_material',
      'split_mesh_by_region',
      'validate_indices_and_degenerates',
    ],
    subdivisionMethod: 'Deterministic 1-to-4 midpoint edge-cached subdivision (BTreeMap edge keys).',
    simplificationMethod: 'Deterministic uniform 3D spatial vertex clustering with degenerate triangle culling.',
    splitModes: <String>[
      'by_material (compacted MeshBuffer per MaterialSlot)',
      'by_region (triangle-centroid Aabb inside/outside partition)',
    ],
    validationChecks: <String>[
      'out_of_bounds_indices',
      'degenerate_index_triangles',
      'zero_area_triangles',
      'duplicate_triangles',
      'unused_vertices',
    ],
    loadedFromRustFfi: false,
  );
}

@immutable
class LokaraGeneratorFrameworkSpec {
  const LokaraGeneratorFrameworkSpec({
    required this.builtinGenerators,
    required this.seedPolicy,
    required this.cancellationModel,
    required this.progressReporting,
    required this.memoryBudgetPolicy,
    required this.cachePolicy,
    required this.loadedFromRustFfi,
  });

  final List<String> builtinGenerators;
  final String seedPolicy;
  final String cancellationModel;
  final String progressReporting;
  final String memoryBudgetPolicy;
  final String cachePolicy;
  final bool loadedFromRustFfi;

  factory LokaraGeneratorFrameworkSpec.fromRustJson(Map<String, dynamic> json) {
    return LokaraGeneratorFrameworkSpec(
      builtinGenerators:
          ((json['builtin_generators'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
      seedPolicy: (json['seed_policy'] as String?) ?? '',
      cancellationModel: (json['cancellation_model'] as String?) ?? '',
      progressReporting: (json['progress_reporting'] as String?) ?? '',
      memoryBudgetPolicy: (json['memory_budget_policy'] as String?) ?? '',
      cachePolicy: (json['cache_policy'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraGeneratorFrameworkSpec
  fallbackV1 = LokaraGeneratorFrameworkSpec(
    builtinGenerators: <String>[
      'primitive.cone.v1 (3 params)',
      'primitive.cube.v1 (1 params)',
      'primitive.cylinder.v1 (3 params)',
      'primitive.plane.v1 (4 params)',
      'primitive.sphere.v1 (3 params)',
      'terrain.grid.v1 (5 params)',
    ],
    seedPolicy: 'GeneratorSeed (u64 + stream_salt) with splitmix64 sub-seed derivation.',
    cancellationModel: 'Cooperative GeneratorCancelToken (Arc<AtomicBool>) checked at every generation stage.',
    progressReporting:
        'GeneratorProgress { generator_id, stage, fraction, message } events.',
    memoryBudgetPolicy: 'Pre-flight GeneratorMemoryEstimate blocks invocations exceeding max_peak_bytes (32 MiB mobile default).',
    cachePolicy: 'Bounded SafeGeneratorCache (LRU eviction by entry count & byte cap); validates meshes before caching.',
    loadedFromRustFfi: false,
  );
}

@immutable
class LokaraGeometryPerfReport {
  const LokaraGeometryPerfReport({
    required this.seed,
    required this.primitivesTested,
    required this.terrainTriangles,
    required this.batchInstanceCount,
    required this.drawCallsSaved,
    required this.instancedBufferBytes,
    required this.instancedMemorySavingsRatio,
    required this.lodTriangleCounts,
    required this.cacheTierLabel,
    required this.cacheMaxEntries,
    required this.cacheMaxBytes,
    required this.generationTimeUs,
    required this.estimatedPeakBytes,
    required this.reproducibleFromSeed,
    required this.summary,
    required this.loadedFromRustFfi,
  });

  final int seed;
  final int primitivesTested;
  final int terrainTriangles;
  final int batchInstanceCount;
  final int drawCallsSaved;
  final int instancedBufferBytes;
  final double instancedMemorySavingsRatio;
  final List<int> lodTriangleCounts;
  final String cacheTierLabel;
  final int cacheMaxEntries;
  final int cacheMaxBytes;
  final int generationTimeUs;
  final int estimatedPeakBytes;
  final bool reproducibleFromSeed;
  final String summary;
  final bool loadedFromRustFfi;

  factory LokaraGeometryPerfReport.fromRustJson(Map<String, dynamic> json) {
    final limits = (json['cache_limits'] as Map<String, dynamic>?) ?? const {};
    return LokaraGeometryPerfReport(
      seed: (json['seed'] as num?)?.toInt() ?? 0,
      primitivesTested: (json['primitives_tested'] as num?)?.toInt() ?? 0,
      terrainTriangles: (json['terrain_triangles'] as num?)?.toInt() ?? 0,
      batchInstanceCount: (json['batch_instance_count'] as num?)?.toInt() ?? 0,
      drawCallsSaved: (json['draw_calls_saved'] as num?)?.toInt() ?? 0,
      instancedBufferBytes:
          (json['instanced_buffer_bytes'] as num?)?.toInt() ?? 0,
      instancedMemorySavingsRatio:
          (json['instanced_memory_savings_ratio'] as num?)?.toDouble() ?? 0.0,
      lodTriangleCounts:
          ((json['lod_triangle_counts'] as List<dynamic>?) ?? const [])
              .map((e) => (e as num).toInt())
              .toList(),
      cacheTierLabel: (limits['ram_tier_label'] as String?) ?? 'balanced',
      cacheMaxEntries: (limits['max_entries'] as num?)?.toInt() ?? 96,
      cacheMaxBytes: (limits['max_bytes'] as num?)?.toInt() ?? 48 * 1024 * 1024,
      generationTimeUs: (json['generation_time_us'] as num?)?.toInt() ?? 0,
      estimatedPeakBytes: (json['estimated_peak_bytes'] as num?)?.toInt() ?? 0,
      reproducibleFromSeed: (json['reproducible_from_seed'] as bool?) ?? false,
      summary: (json['summary'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static LokaraGeometryPerfReport fallback(int seed) =>
      LokaraGeometryPerfReport(
        seed: seed,
        primitivesTested: 2,
        terrainTriangles: 1152,
        batchInstanceCount: 16,
        drawCallsSaved: 15,
        instancedBufferBytes: 1280,
        instancedMemorySavingsRatio: 0.92,
        lodTriangleCounts: const <int>[1152, 450, 128],
        cacheTierLabel: 'balanced',
        cacheMaxEntries: 96,
        cacheMaxBytes: 48 * 1024 * 1024,
        generationTimeUs: 0,
        estimatedPeakBytes: 0,
        reproducibleFromSeed: true,
        summary: '5.4 perf stub (attach native Rust bridge to measure live): batch=16x (15 calls saved), seed_reproducible=true.',
        loadedFromRustFfi: false,
      );
}

@immutable
class LokaraRendererCandidateEvaluation {
  const LokaraRendererCandidateEvaluation({
    required this.backendId,
    required this.displayName,
    required this.prototypeStatus,
    required this.androidGpuSupport,
    required this.memoryAndFrameTime,
    required this.flutterSurfaceIntegration,
    required this.materialAndLighting,
    required this.licenceSpdx,
    required this.licenceCompatible,
    required this.strengths,
    required this.tradeOffs,
  });

  final String backendId;
  final String displayName;
  final String prototypeStatus;
  final String androidGpuSupport;
  final String memoryAndFrameTime;
  final String flutterSurfaceIntegration;
  final String materialAndLighting;
  final String licenceSpdx;
  final bool licenceCompatible;
  final List<String> strengths;
  final List<String> tradeOffs;

  factory LokaraRendererCandidateEvaluation.fromRustJson(
    Map<String, dynamic> json,
  ) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraRendererCandidateEvaluation(
      backendId: (json['backend_id'] as String?) ?? '',
      displayName: (json['display_name'] as String?) ?? '',
      prototypeStatus: (json['prototype_status'] as String?) ?? '',
      androidGpuSupport: (json['android_gpu_support'] as String?) ?? '',
      memoryAndFrameTime: (json['memory_and_frame_time'] as String?) ?? '',
      flutterSurfaceIntegration:
          (json['flutter_surface_integration'] as String?) ?? '',
      materialAndLighting: (json['material_and_lighting'] as String?) ?? '',
      licenceSpdx: (json['licence_spdx'] as String?) ?? '',
      licenceCompatible: (json['licence_compatible'] as bool?) ?? true,
      strengths: list(json['strengths']),
      tradeOffs: list(json['trade_offs']),
    );
  }
}

@immutable
class LokaraRendererSelectionReport {
  const LokaraRendererSelectionReport({
    required this.specVersion,
    required this.selectedPrimaryBackend,
    required this.activeMobilePrototype,
    required this.activeDesktopWebFallback,
    required this.decisionRationale,
    required this.candidates,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final String selectedPrimaryBackend;
  final String activeMobilePrototype;
  final String activeDesktopWebFallback;
  final String decisionRationale;
  final List<LokaraRendererCandidateEvaluation> candidates;
  final bool loadedFromRustFfi;

  factory LokaraRendererSelectionReport.fromRustJson(
    Map<String, dynamic> json,
  ) {
    return LokaraRendererSelectionReport(
      specVersion: (json['spec_version'] as String?) ?? '6.1.0',
      selectedPrimaryBackend:
          (json['selected_primary_backend'] as String?) ??
          'google_filament_pbr',
      activeMobilePrototype:
          (json['active_mobile_prototype'] as String?) ??
          'android_egl14_gles3_surfacetexture',
      activeDesktopWebFallback:
          (json['active_desktop_web_fallback'] as String?) ??
          'flutter_perspective_software_rasterizer',
      decisionRationale: (json['decision_rationale'] as String?) ?? '',
      candidates: ((json['candidates'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LokaraRendererCandidateEvaluation.fromRustJson)
          .toList(),
      loadedFromRustFfi: true,
    );
  }

  static const LokaraRendererSelectionReport
  fallbackV1 = LokaraRendererSelectionReport(
    specVersion: '6.1.0',
    selectedPrimaryBackend: 'google_filament_pbr',
    activeMobilePrototype: 'android_egl14_gles3_surfacetexture',
    activeDesktopWebFallback: 'flutter_perspective_software_rasterizer',
    decisionRationale: 'Google Filament (Apache-2.0) provides mobile PBR, shadows, IBL, and zero-copy Android SurfaceTexture integration behind RendererPort. Laptops, desktops, and web render a live interactive 3D preview mesh rasterizer.',
    candidates: <LokaraRendererCandidateEvaluation>[
      LokaraRendererCandidateEvaluation(
        backendId: 'google_filament_pbr',
        displayName: 'Google Filament (GLES3 / Vulkan PBR)',
        prototypeStatus: 'selected_primary (live GLES3 SurfaceTexture prototype active on Android)',
        androidGpuSupport:
            'Adreno, Mali, PowerVR & Xclipse via Vulkan-with-GLES3 fallback.',
        memoryAndFrameTime:
            '~25-45 MB engine overhead; target <= 16.6 ms (60 fps).',
        flutterSurfaceIntegration:
            'Low complexity via zero-copy Android SurfaceTexture.',
        materialAndLighting:
            'Built-in PBR, cascaded shadows, ACES tone mapping, IBL & fog.',
        licenceSpdx: 'Apache-2.0',
        licenceCompatible: true,
        strengths: <String>[
          'Production-proven mobile PBR',
          'GLES3 fallback for older GPUs',
        ],
        tradeOffs: <String>['NDK material compiler complexity'],
      ),
      LokaraRendererCandidateEvaluation(
        backendId: 'wgpu_rust',
        displayName: 'wgpu (Rust WebGPU / Vulkan / Metal / DX12)',
        prototypeStatus: 'evaluated_deferred (not embedded to protect APK size & shader scope)',
        androidGpuSupport: 'Strong on Vulkan 1.1+; GLES3 fallback quirks on older Mali/PowerVR.',
        memoryAndFrameTime: '~35-60 MB runtime with pipeline caches.',
        flutterSurfaceIntegration:
            'Higher complexity requiring custom per-platform texture bridges.',
        materialAndLighting:
            'Custom WGSL PBR/shadow/IBL shaders must be written from scratch.',
        licenceSpdx: 'Apache-2.0 OR MIT',
        licenceCompatible: true,
        strengths: <String>[
          'Pure Rust API & WGSL across desktop/web',
          'Future compute shaders',
        ],
        tradeOffs: <String>[
          'High custom shader cost',
          'Larger Android native binary size',
        ],
      ),
      LokaraRendererCandidateEvaluation(
        backendId: 'flutter_software_raster',
        displayName: 'Flutter Interactive 3D Preview Rasterizer',
        prototypeStatus:
            'active_cross_platform_fallback (laptop, desktop, web & tests)',
        androidGpuSupport:
            'Skia/Impeller Canvas2D — runs everywhere with zero drivers.',
        memoryAndFrameTime: '< 4 MB memory; interactive orbit/zoom/wireframe.',
        flutterSurfaceIntegration: 'Zero platform glue (native CustomPainter).',
        materialAndLighting: 'Directional Lambertian sun shading, grid & wireframe (preview tier).',
        licenceSpdx: 'Apache-2.0 (first-party LOKARA)',
        licenceCompatible: true,
        strengths: <String>['Instant real 3D preview on phones, laptops & web'],
        tradeOffs: <String>['CPU-bound preview tier (no PBR/shadows)'],
      ),
    ],
    loadedFromRustFfi: false,
  );
}

@immutable
class LokaraRendererIntegrationSpec {
  const LokaraRendererIntegrationSpec({
    required this.specVersion,
    required this.lightTypes,
    required this.environmentMoods,
    required this.materialPresets,
    required this.lifecycleEvents,
    required this.cpuCopyPolicy,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final List<String> lightTypes;
  final List<String> environmentMoods;
  final List<String> materialPresets;
  final List<String> lifecycleEvents;
  final String cpuCopyPolicy;
  final bool loadedFromRustFfi;

  factory LokaraRendererIntegrationSpec.fromRustJson(
    Map<String, dynamic> json,
  ) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraRendererIntegrationSpec(
      specVersion: (json['spec_version'] as String?) ?? '6.2.0',
      lightTypes: list(json['light_types']),
      environmentMoods: list(json['environment_moods']),
      materialPresets: list(json['material_presets']),
      lifecycleEvents: list(json['lifecycle_events']),
      cpuCopyPolicy: (json['cpu_copy_policy'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraRendererIntegrationSpec fallbackV1 =
      LokaraRendererIntegrationSpec(
        specVersion: '6.2.0',
        lightTypes: <String>[
          'directional_key (sun elevation >= 8 deg per LIGHT-001, azimuth 0-360 deg)',
          'point_light (warm local lantern with distance attenuation)',
          'spot_light (focused cone highlight with smooth penumbra)',
        ],
        environmentMoods: <String>[
          'golden_hour',
          'daylight',
          'dusk',
          'alpine_mist',
        ],
        materialPresets: <String>['terrain_pbr', 'clay_matte', 'metallic'],
        lifecycleEvents: <String>[
          'create_surface',
          'resize_surface',
          'pause_surface',
          'resume_surface',
          'recreate_surface',
          'dispose_surface',
        ],
        cpuCopyPolicy: 'Dirty-version upload guard ensures buffers are transferred only when the scene seed changes — zero per-frame CPU copies.',
        loadedFromRustFfi: false,
      );
}

@immutable
class LokaraViewportControlsSpec {
  const LokaraViewportControlsSpec({
    required this.specVersion,
    required this.cameraModes,
    required this.gizmoModes,
    required this.debugViews,
    required this.overlays,
    required this.defaultTargetsCount,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final List<String> cameraModes;
  final List<String> gizmoModes;
  final List<String> debugViews;
  final List<String> overlays;
  final int defaultTargetsCount;
  final bool loadedFromRustFfi;

  factory LokaraViewportControlsSpec.fromRustJson(Map<String, dynamic> json) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraViewportControlsSpec(
      specVersion: (json['spec_version'] as String?) ?? '6.3.0',
      cameraModes: list(json['camera_modes']),
      gizmoModes: list(json['gizmo_modes']),
      debugViews: list(json['debug_views']),
      overlays: list(json['overlays']),
      defaultTargetsCount:
          (json['default_targets_count'] as num?)?.toInt() ?? 5,
      loadedFromRustFfi: true,
    );
  }

  static const LokaraViewportControlsSpec fallbackV1 =
      LokaraViewportControlsSpec(
        specVersion: '6.3.0',
        cameraModes: <String>[
          'orbit',
          'pan',
          'free_fly',
          'focus_selected',
          'reset_view',
        ],
        gizmoModes: <String>['move', 'rotate', 'scale'],
        debugViews: <String>['shaded', 'wireframe', 'normals'],
        overlays: <String>[
          'world_grid',
          'xyz_axes',
          'transform_gizmo',
          'generation_progress',
          'developer_perf_hud',
        ],
        defaultTargetsCount: 5,
        loadedFromRustFfi: false,
      );
}

@immutable
class LokaraVisualQualitySpec {
  const LokaraVisualQualitySpec({
    required this.specVersion,
    required this.pbrBaseline,
    required this.shadowBaseline,
    required this.toneMappingModes,
    required this.antiAliasingStrategies,
    required this.environmentLighting,
    required this.fogBaseline,
    required this.qualityPresets,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final String pbrBaseline;
  final String shadowBaseline;
  final List<String> toneMappingModes;
  final List<String> antiAliasingStrategies;
  final String environmentLighting;
  final String fogBaseline;
  final List<String> qualityPresets;
  final bool loadedFromRustFfi;

  factory LokaraVisualQualitySpec.fromRustJson(Map<String, dynamic> json) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraVisualQualitySpec(
      specVersion: (json['spec_version'] as String?) ?? '6.4.0',
      pbrBaseline: (json['pbr_baseline'] as String?) ?? '',
      shadowBaseline: (json['shadow_baseline'] as String?) ?? '',
      toneMappingModes: list(json['tone_mapping_modes']),
      antiAliasingStrategies: list(json['anti_aliasing_strategies']),
      environmentLighting: (json['environment_lighting'] as String?) ?? '',
      fogBaseline: (json['fog_baseline'] as String?) ?? '',
      qualityPresets: list(json['quality_presets']),
      loadedFromRustFfi: true,
    );
  }

  static const LokaraVisualQualitySpec fallbackV1 = LokaraVisualQualitySpec(
    specVersion: '6.4.0',
    pbrBaseline: 'Metallic-roughness + Blinn-Phong mobile specular baseline with smooth vertex normals.',
    shadowBaseline: 'Soft height & slope ambient-occlusion shadow attenuation grounding valleys.',
    toneMappingModes: <String>['aces_filmic', 'reinhard', 'linear'],
    antiAliasingStrategies: <String>['none', 'fxaa', 'msaa_4x'],
    environmentLighting: 'Hemispheric sky-zenith + ground-bounce ambient lighting matched to active mood.',
    fogBaseline: 'Exponential distance haze blended into mood sky color (density clamped 0.05–0.55 per WEAT-001).',
    qualityPresets: <String>[
      'preview (fast interactive editing)',
      'final (ACES Filmic + shadows + AA + full fog)',
    ],
    loadedFromRustFfi: false,
  );
}

@immutable
class LokaraTerrainSystemSpec {
  const LokaraTerrainSystemSpec({
    required this.specVersion,
    required this.noiseModels,
    required this.landformProfiles,
    required this.materialLayers,
    required this.collisionQueries,
    required this.chunkBoundaryGuarantee,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final List<String> noiseModels;
  final List<String> landformProfiles;
  final List<String> materialLayers;
  final List<String> collisionQueries;
  final String chunkBoundaryGuarantee;
  final bool loadedFromRustFfi;

  factory LokaraTerrainSystemSpec.fromRustJson(Map<String, dynamic> json) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraTerrainSystemSpec(
      specVersion: (json['spec_version'] as String?) ?? '7.1.0',
      noiseModels: list(json['noise_models']),
      landformProfiles: list(json['landform_profiles']),
      materialLayers: list(json['material_layers']),
      collisionQueries: list(json['collision_queries']),
      chunkBoundaryGuarantee:
          (json['chunk_boundary_guarantee'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraTerrainSystemSpec fallbackV1 = LokaraTerrainSystemSpec(
    specVersion: '7.1.0',
    noiseModels: <String>['value_noise_2d', 'fbm_2d', 'ridged_fbm_2d'],
    landformProfiles: <String>[
      'alpine_peaks',
      'terraced_canyons',
      'rolling_valley',
    ],
    materialLayers: <String>[
      'Basin Sand',
      'Valley Meadow',
      'Alpine Grass',
      'Cliff Rock',
      'Snow Peak',
    ],
    collisionQueries: <String>[
      'probe_height_normal_slope',
      'walkability_check',
      'raycast_step',
    ],
    chunkBoundaryGuarantee: 'World-space deterministic lattice sampling ensures 0.000m shared edge delta across adjacent terrain chunks.',
    loadedFromRustFfi: false,
  );
}

@immutable
class LokaraTerrainLayerCoverage {
  const LokaraTerrainLayerCoverage({
    required this.layer,
    required this.percent,
  });

  final String layer;
  final double percent;

  factory LokaraTerrainLayerCoverage.fromRustJson(Map<String, dynamic> json) {
    return LokaraTerrainLayerCoverage(
      layer: (json['layer'] as String?) ?? '',
      percent: ((json['percent'] as num?) ?? 0).toDouble(),
    );
  }
}

@immutable
class LokaraTerrainPreviewData {
  const LokaraTerrainPreviewData({
    required this.seed,
    required this.profile,
    required this.chunkSizeM,
    required this.resolution,
    required this.vertexCount,
    required this.triangleCount,
    required this.minHeightM,
    required this.maxHeightM,
    required this.maxSlopeDeg,
    required this.boundarySeamErrorM,
    required this.positions,
    required this.colors,
    required this.indices,
    required this.layerPercentages,
    required this.loadedFromRustFfi,
  });

  final int seed;
  final String profile;
  final double chunkSizeM;
  final int resolution;
  final int vertexCount;
  final int triangleCount;
  final double minHeightM;
  final double maxHeightM;
  final double maxSlopeDeg;
  final double boundarySeamErrorM;
  final List<double> positions;
  final List<double> colors;
  final List<int> indices;
  final List<LokaraTerrainLayerCoverage> layerPercentages;
  final bool loadedFromRustFfi;

  factory LokaraTerrainPreviewData.fromRustJson(Map<String, dynamic> json) {
    return LokaraTerrainPreviewData(
      seed: ((json['seed'] as num?) ?? 0).toInt(),
      profile: (json['profile'] as String?) ?? 'alpine_peaks',
      chunkSizeM: ((json['chunk_size_m'] as num?) ?? 32.0).toDouble(),
      resolution: ((json['resolution'] as num?) ?? 20).toInt(),
      vertexCount: ((json['vertex_count'] as num?) ?? 0).toInt(),
      triangleCount: ((json['triangle_count'] as num?) ?? 0).toInt(),
      minHeightM: ((json['min_height_m'] as num?) ?? 0).toDouble(),
      maxHeightM: ((json['max_height_m'] as num?) ?? 0).toDouble(),
      maxSlopeDeg: ((json['max_slope_deg'] as num?) ?? 0).toDouble(),
      boundarySeamErrorM: ((json['boundary_seam_error_m'] as num?) ?? 0)
          .toDouble(),
      positions: ((json['positions'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      colors: ((json['colors'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      indices: ((json['indices'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      layerPercentages:
          ((json['layer_percentages'] as List<dynamic>?) ?? const [])
              .map(
                (e) => LokaraTerrainLayerCoverage.fromRustJson(
                  e as Map<String, dynamic>,
                ),
              )
              .toList(),
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraTerrainGroundProbe {
  const LokaraTerrainGroundProbe({
    required this.worldX,
    required this.worldZ,
    required this.heightY,
    required this.slopeDeg,
    required this.materialLayer,
    required this.walkable,
    required this.loadedFromRustFfi,
  });

  final double worldX;
  final double worldZ;
  final double heightY;
  final double slopeDeg;
  final String materialLayer;
  final bool walkable;
  final bool loadedFromRustFfi;

  factory LokaraTerrainGroundProbe.fromRustJson(Map<String, dynamic> json) {
    return LokaraTerrainGroundProbe(
      worldX: ((json['world_x'] as num?) ?? 0).toDouble(),
      worldZ: ((json['world_z'] as num?) ?? 0).toDouble(),
      heightY: ((json['height_y'] as num?) ?? 0).toDouble(),
      slopeDeg: ((json['slope_deg'] as num?) ?? 0).toDouble(),
      materialLayer: (json['material_layer'] as String?) ?? 'Valley Meadow',
      walkable: (json['walkable'] as bool?) ?? true,
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraConnectedTerritoriesSpec {
  const LokaraConnectedTerritoriesSpec({
    required this.specVersion,
    required this.biomes,
    required this.blendingMethod,
    required this.boundaryPolicy,
    required this.identityPersistence,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final List<String> biomes;
  final String blendingMethod;
  final String boundaryPolicy;
  final String identityPersistence;
  final bool loadedFromRustFfi;

  factory LokaraConnectedTerritoriesSpec.fromRustJson(
    Map<String, dynamic> json,
  ) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraConnectedTerritoriesSpec(
      specVersion: (json['spec_version'] as String?) ?? '7.2.0',
      biomes: list(json['biomes']),
      blendingMethod: (json['blending_method'] as String?) ?? '',
      boundaryPolicy: (json['boundary_policy'] as String?) ?? '',
      identityPersistence: (json['identity_persistence'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraConnectedTerritoriesSpec fallbackV1 =
      LokaraConnectedTerritoriesSpec(
        specVersion: '7.2.0',
        biomes: <String>[
          'Alpine Ridge',
          'Canyon Terrace',
          'Forest Valley',
          'Meadow Basin',
        ],
        blendingMethod: 'Smoothstep cross-boundary height & biome-tint material blending (2.0–12.0m).',
        boundaryPolicy: 'Single world-space shared edge evaluation enforces 0.000m seam error across all 4 internal 2×2 seams.',
        identityPersistence: 'Deterministic territory_id + FNV-1a checksum snapshot saved as TerritoryIdentityRecord JSON.',
        loadedFromRustFfi: false,
      );
}

@immutable
class LokaraConnectedTerritoryPreviewData {
  const LokaraConnectedTerritoryPreviewData({
    required this.seed,
    required this.blendWidthM,
    required this.vertexCount,
    required this.triangleCount,
    required this.minHeightM,
    required this.maxHeightM,
    required this.maxCrackErrorM,
    required this.zeroCracks,
    required this.seamsChecked,
    required this.patchId,
    required this.checksumHex,
    required this.positions,
    required this.colors,
    required this.indices,
    required this.loadedFromRustFfi,
  });

  final int seed;
  final double blendWidthM;
  final int vertexCount;
  final int triangleCount;
  final double minHeightM;
  final double maxHeightM;
  final double maxCrackErrorM;
  final bool zeroCracks;
  final int seamsChecked;
  final String patchId;
  final String checksumHex;
  final List<double> positions;
  final List<double> colors;
  final List<int> indices;
  final bool loadedFromRustFfi;

  factory LokaraConnectedTerritoryPreviewData.fromRustJson(
    Map<String, dynamic> json,
  ) {
    final ident = (json['identity'] as Map<String, dynamic>?) ?? const {};
    return LokaraConnectedTerritoryPreviewData(
      seed: ((json['seed'] as num?) ?? 0).toInt(),
      blendWidthM: ((json['blend_width_m'] as num?) ?? 6.0).toDouble(),
      vertexCount: ((json['vertex_count'] as num?) ?? 0).toInt(),
      triangleCount: ((json['triangle_count'] as num?) ?? 0).toInt(),
      minHeightM: ((json['min_height_m'] as num?) ?? 0).toDouble(),
      maxHeightM: ((json['max_height_m'] as num?) ?? 0).toDouble(),
      maxCrackErrorM: ((json['max_crack_error_m'] as num?) ?? 0).toDouble(),
      zeroCracks: (json['zero_cracks'] as bool?) ?? true,
      seamsChecked: ((json['seams_checked'] as num?) ?? 4).toInt(),
      patchId: (ident['patch_id'] as String?) ?? 'patch_2x2',
      checksumHex: (ident['identity_checksum_hex'] as String?) ?? '',
      positions: ((json['positions'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      colors: ((json['colors'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      indices: ((json['indices'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraWaterSystemSpec {
  const LokaraWaterSystemSpec({
    required this.specVersion,
    required this.riverModel,
    required this.waterfallModel,
    required this.materialBaseline,
    required this.animationMode,
    required this.floodingBaseline,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final String riverModel;
  final String waterfallModel;
  final String materialBaseline;
  final String animationMode;
  final String floodingBaseline;
  final bool loadedFromRustFfi;

  factory LokaraWaterSystemSpec.fromRustJson(Map<String, dynamic> json) {
    return LokaraWaterSystemSpec(
      specVersion: (json['spec_version'] as String?) ?? '7.3.0',
      riverModel: (json['river_model'] as String?) ?? '',
      waterfallModel: (json['waterfall_model'] as String?) ?? '',
      materialBaseline: (json['material_baseline'] as String?) ?? '',
      animationMode: (json['animation_mode'] as String?) ?? '',
      floodingBaseline: (json['flooding_baseline'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraWaterSystemSpec fallbackV1 = LokaraWaterSystemSpec(
    specVersion: '7.3.0',
    riverModel: 'Deterministic sinuous centerline with carved U-channel riverbed & downhill tangent flow vectors.',
    waterfallModel: 'Parabolic free-fall cascade sheet connecting upper shelf to plunge pool with dynamic foam.',
    materialBaseline: 'IOR 1.333 shallow-to-deep depth tint with shoreline/cascade foam and mobile specular highlights.',
    animationMode:
        'Simplified harmonic wave + travelling flow-phase foam ripples.',
    floodingBaseline: 'Adjustable water-level offset (-0.8m to +3.2m) expanding river/basin flooding cleanly.',
    loadedFromRustFfi: false,
  );
}

@immutable
class LokaraWaterPreviewData {
  const LokaraWaterPreviewData({
    required this.seed,
    required this.waterLevelOffsetM,
    required this.waterfallDropHeightM,
    required this.meanFlowSpeedMps,
    required this.minDepthM,
    required this.maxDepthM,
    required this.intersectedCleanly,
    required this.positions,
    required this.colors,
    required this.indices,
    required this.loadedFromRustFfi,
  });

  final int seed;
  final double waterLevelOffsetM;
  final double waterfallDropHeightM;
  final double meanFlowSpeedMps;
  final double minDepthM;
  final double maxDepthM;
  final bool intersectedCleanly;
  final List<double> positions;
  final List<double> colors;
  final List<int> indices;
  final bool loadedFromRustFfi;

  factory LokaraWaterPreviewData.fromRustJson(Map<String, dynamic> json) {
    final inter = (json['intersection'] as Map<String, dynamic>?) ?? const {};
    return LokaraWaterPreviewData(
      seed: ((json['seed'] as num?) ?? 0).toInt(),
      waterLevelOffsetM: ((json['water_level_offset_m'] as num?) ?? 0)
          .toDouble(),
      waterfallDropHeightM: ((json['waterfall_drop_height_m'] as num?) ?? 0)
          .toDouble(),
      meanFlowSpeedMps: ((json['mean_flow_speed_mps'] as num?) ?? 0).toDouble(),
      minDepthM: ((inter['min_depth_m'] as num?) ?? 0).toDouble(),
      maxDepthM: ((inter['max_depth_m'] as num?) ?? 0).toDouble(),
      intersectedCleanly: (inter['intersected_cleanly'] as bool?) ?? true,
      positions: ((json['positions'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      colors: ((json['colors'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      indices: ((json['indices'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraVegetationSystemSpec {
  const LokaraVegetationSystemSpec({
    required this.specVersion,
    required this.treeComponents,
    required this.groundProps,
    required this.scatterRules,
    required this.biomes,
    required this.windModel,
    required this.instancingLodStrategy,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final List<String> treeComponents;
  final List<String> groundProps;
  final List<String> scatterRules;
  final List<String> biomes;
  final String windModel;
  final String instancingLodStrategy;
  final bool loadedFromRustFfi;

  factory LokaraVegetationSystemSpec.fromRustJson(Map<String, dynamic> json) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraVegetationSystemSpec(
      specVersion: (json['spec_version'] as String?) ?? '7.4.0',
      treeComponents: list(json['tree_components']),
      groundProps: list(json['ground_props']),
      scatterRules: list(json['scatter_rules']),
      biomes: list(json['biomes']),
      windModel: (json['wind_model'] as String?) ?? '',
      instancingLodStrategy: (json['instancing_lod_strategy'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraVegetationSystemSpec fallbackV1 =
      LokaraVegetationSystemSpec(
        specVersion: '7.4.0',
        treeComponents: <String>[
          'trunk_column',
          'secondary_branches',
          'layered_leaf_clusters',
        ],
        groundProps: <String>['grass_tufts', 'displaced_boulders'],
        scatterRules: <String>[
          'deterministic_jittered_grid',
          'fbm_density_map',
          'slope_aware_rejection',
        ],
        biomes: <String>['alpine_forest', 'valley_meadow', 'rocky_canyon'],
        windModel: 'Height-weighted harmonic sway pinning trunks to ground while bending crowns & grass.',
        instancingLodStrategy: '3-tier LOD (LOD0 full, LOD1 reduced, LOD2 billboard) batched into 3 instanced draw groups.',
        loadedFromRustFfi: false,
      );
}

@immutable
class LokaraVegetationPreviewData {
  const LokaraVegetationPreviewData({
    required this.seed,
    required this.biome,
    required this.treeCount,
    required this.grassCount,
    required this.rockCount,
    required this.slopeRejected,
    required this.drawCallsSaved,
    required this.lod0Count,
    required this.lod1Count,
    required this.lod2Count,
    required this.positions,
    required this.colors,
    required this.indices,
    required this.loadedFromRustFfi,
  });

  final int seed;
  final String biome;
  final int treeCount;
  final int grassCount;
  final int rockCount;
  final int slopeRejected;
  final int drawCallsSaved;
  final int lod0Count;
  final int lod1Count;
  final int lod2Count;
  final List<double> positions;
  final List<double> colors;
  final List<int> indices;
  final bool loadedFromRustFfi;

  factory LokaraVegetationPreviewData.fromRustJson(Map<String, dynamic> json) {
    final st = (json['stats'] as Map<String, dynamic>?) ?? const {};
    return LokaraVegetationPreviewData(
      seed: ((json['seed'] as num?) ?? 0).toInt(),
      biome: (json['biome'] as String?) ?? 'alpine_forest',
      treeCount: ((st['tree_count'] as num?) ?? 0).toInt(),
      grassCount: ((st['grass_count'] as num?) ?? 0).toInt(),
      rockCount: ((st['rock_count'] as num?) ?? 0).toInt(),
      slopeRejected: ((st['slope_rejected'] as num?) ?? 0).toInt(),
      drawCallsSaved: ((st['draw_calls_saved'] as num?) ?? 0).toInt(),
      lod0Count: ((st['lod0_count'] as num?) ?? 0).toInt(),
      lod1Count: ((st['lod1_count'] as num?) ?? 0).toInt(),
      lod2Count: ((st['lod2_count'] as num?) ?? 0).toInt(),
      positions: ((json['positions'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      colors: ((json['colors'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      indices: ((json['indices'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraArchitectureSystemSpec {
  const LokaraArchitectureSystemSpec({
    required this.specVersion,
    required this.buildingBlocks,
    required this.infrastructure,
    required this.propsAndFurniture,
    required this.presets,
    required this.constraintsPolicy,
    required this.idStabilityPolicy,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final List<String> buildingBlocks;
  final List<String> infrastructure;
  final List<String> propsAndFurniture;
  final List<String> presets;
  final String constraintsPolicy;
  final String idStabilityPolicy;
  final bool loadedFromRustFfi;

  factory LokaraArchitectureSystemSpec.fromRustJson(Map<String, dynamic> json) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraArchitectureSystemSpec(
      specVersion: (json['spec_version'] as String?) ?? '7.5.0',
      buildingBlocks: list(json['building_blocks']),
      infrastructure: list(json['infrastructure']),
      propsAndFurniture: list(json['props_and_furniture']),
      presets: list(json['presets']),
      constraintsPolicy: (json['constraints_policy'] as String?) ?? '',
      idStabilityPolicy: (json['id_stability_policy'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraArchitectureSystemSpec fallbackV1 =
      LokaraArchitectureSystemSpec(
        specVersion: '7.5.0',
        buildingBlocks: <String>[
          'walls',
          'gable_and_tower_roofs',
          'framed_doors',
          'mullioned_windows',
        ],
        infrastructure: <String>['arched_stream_bridge', 'stepping_stone_path'],
        propsAndFurniture: <String>[
          'courtyard_table',
          'bench',
          'cargo_crates',
          'lantern_post',
        ],
        presets: <String>['alpine_cabin', 'stone_watchtower', 'bridge_outpost'],
        constraintsPolicy:
            'Ground-snapping, non-overlap footprints & slope <= 18° checks.',
        idStabilityPolicy: 'Deterministic object_id from (seed, preset, role, index) + FNV-1a checksum.',
        loadedFromRustFfi: false,
      );
}

@immutable
class LokaraArchitecturePreviewData {
  const LokaraArchitecturePreviewData({
    required this.seed,
    required this.preset,
    required this.floors,
    required this.wallHeightM,
    required this.objectCount,
    required this.checksumHex,
    required this.constraintsPassed,
    required this.overlapViolations,
    required this.positions,
    required this.colors,
    required this.indices,
    required this.loadedFromRustFfi,
  });

  final int seed;
  final String preset;
  final int floors;
  final double wallHeightM;
  final int objectCount;
  final String checksumHex;
  final bool constraintsPassed;
  final int overlapViolations;
  final List<double> positions;
  final List<double> colors;
  final List<int> indices;
  final bool loadedFromRustFfi;

  factory LokaraArchitecturePreviewData.fromRustJson(
    Map<String, dynamic> json,
  ) {
    final pl = (json['placement'] as Map<String, dynamic>?) ?? const {};
    return LokaraArchitecturePreviewData(
      seed: ((json['seed'] as num?) ?? 0).toInt(),
      preset: (json['preset'] as String?) ?? 'alpine_cabin',
      floors: ((json['floors'] as num?) ?? 1).toInt(),
      wallHeightM: ((json['wall_height_m'] as num?) ?? 3.4).toDouble(),
      objectCount: ((json['object_count'] as num?) ?? 0).toInt(),
      checksumHex: (json['stable_ids_checksum_hex'] as String?) ?? '',
      constraintsPassed: (pl['constraints_passed'] as bool?) ?? true,
      overlapViolations: ((pl['overlap_violations'] as num?) ?? 0).toInt(),
      positions: ((json['positions'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      colors: ((json['colors'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      indices: ((json['indices'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      loadedFromRustFfi: true,
    );
  }
}

@immutable
class LokaraWorldStreamingSpec {
  const LokaraWorldStreamingSpec({
    required this.specVersion,
    required this.chunkPolicy,
    required this.priorityModel,
    required this.lodTiers,
    required this.memoryPressureLevels,
    required this.phase7Acceptance,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final String chunkPolicy;
  final String priorityModel;
  final List<String> lodTiers;
  final List<String> memoryPressureLevels;
  final String phase7Acceptance;
  final bool loadedFromRustFfi;

  factory LokaraWorldStreamingSpec.fromRustJson(Map<String, dynamic> json) {
    List<String> list(Object? raw) =>
        ((raw as List<dynamic>?) ?? const []).map((e) => e.toString()).toList();
    return LokaraWorldStreamingSpec(
      specVersion: (json['spec_version'] as String?) ?? '7.6.0',
      chunkPolicy: (json['chunk_policy'] as String?) ?? '',
      priorityModel: (json['priority_model'] as String?) ?? '',
      lodTiers: list(json['lod_tiers']),
      memoryPressureLevels: list(json['memory_pressure_levels']),
      phase7Acceptance: (json['phase_7_acceptance'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraWorldStreamingSpec fallbackV1 = LokaraWorldStreamingSpec(
    specVersion: '7.6.0',
    chunkPolicy:
        'Bounded LRU cache with automatic unload beyond view_radius + 1.',
    priorityModel:
        'Background generation queue sorted by ascending camera distance.',
    lodTiers: <String>['LOD0 (near 8×8)', 'LOD1 (mid 5×5)', 'LOD2 (far 3×3)'],
    memoryPressureLevels: <String>[
      'normal (25 max)',
      'elevated (13 max)',
      'critical (9 max)',
    ],
    phase7Acceptance: 'Connected terrain, territories, water, vegetation, architecture & streamed LOD world verified.',
    loadedFromRustFfi: false,
  );
}

@immutable
class LokaraWorldStreamingPreviewData {
  const LokaraWorldStreamingPreviewData({
    required this.seed,
    required this.memoryPressure,
    required this.activeChunks,
    required this.maxCacheChunks,
    required this.queuedGenerations,
    required this.lod0Chunks,
    required this.lod1Chunks,
    required this.lod2Chunks,
    required this.cacheBytes,
    required this.positions,
    required this.colors,
    required this.indices,
    required this.loadedFromRustFfi,
  });

  final int seed;
  final String memoryPressure;
  final int activeChunks;
  final int maxCacheChunks;
  final int queuedGenerations;
  final int lod0Chunks;
  final int lod1Chunks;
  final int lod2Chunks;
  final int cacheBytes;
  final List<double> positions;
  final List<double> colors;
  final List<int> indices;
  final bool loadedFromRustFfi;

  factory LokaraWorldStreamingPreviewData.fromRustJson(
    Map<String, dynamic> json,
  ) {
    final st = (json['stats'] as Map<String, dynamic>?) ?? const {};
    return LokaraWorldStreamingPreviewData(
      seed: ((json['seed'] as num?) ?? 0).toInt(),
      memoryPressure: (st['memory_pressure'] as String?) ?? 'normal',
      activeChunks: ((st['active_chunks'] as num?) ?? 0).toInt(),
      maxCacheChunks: ((st['max_cache_chunks'] as num?) ?? 25).toInt(),
      queuedGenerations: ((st['queued_generations'] as num?) ?? 0).toInt(),
      lod0Chunks: ((st['lod0_chunks'] as num?) ?? 0).toInt(),
      lod1Chunks: ((st['lod1_chunks'] as num?) ?? 0).toInt(),
      lod2Chunks: ((st['lod2_chunks'] as num?) ?? 0).toInt(),
      cacheBytes: ((st['cache_bytes'] as num?) ?? 0).toInt(),
      positions: ((json['positions'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      colors: ((json['colors'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toDouble())
          .toList(),
      indices: ((json['indices'] as List<dynamic>?) ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      loadedFromRustFfi: true,
    );
  }
}

/// Phase 8 capability contract matching `lokara_get_physics_system_spec`.
class LokaraPhysicsSystemSpec {
  const LokaraPhysicsSystemSpec({
    required this.specVersion,
    required this.backend,
    required this.rapierFeatureDeferred,
    required this.gravityDefaultYMps2,
    required this.bodyTypes,
    required this.collisionShapes,
    required this.weatherKinds,
    required this.fidelityModes,
    required this.honestyNotice,
    required this.loadedFromRustFfi,
  });

  final String specVersion;
  final String backend;
  final bool rapierFeatureDeferred;
  final double gravityDefaultYMps2;
  final List<String> bodyTypes;
  final List<String> collisionShapes;
  final List<String> weatherKinds;
  final List<String> fidelityModes;
  final String honestyNotice;
  final bool loadedFromRustFfi;

  factory LokaraPhysicsSystemSpec.fromRustJson(Map<String, dynamic> json) {
    return LokaraPhysicsSystemSpec(
      specVersion: (json['spec_version'] as String?) ?? '1.0.0',
      backend:
          (json['backend'] as String?) ?? 'lokara_deterministic_fixed_step_v1',
      rapierFeatureDeferred: (json['rapier_feature_deferred'] as bool?) ?? true,
      gravityDefaultYMps2:
          ((json['gravity_default_y_m_s2'] as num?) ?? -9.80665).toDouble(),
      bodyTypes: ((json['body_types'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      collisionShapes:
          ((json['collision_shapes'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
      weatherKinds: ((json['weather_kinds'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      fidelityModes: ((json['fidelity_modes'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      honestyNotice: (json['honesty_notice'] as String?) ?? '',
      loadedFromRustFfi: true,
    );
  }

  static const LokaraPhysicsSystemSpec fallbackV1 = LokaraPhysicsSystemSpec(
    specVersion: '1.0.0',
    backend: 'lokara_deterministic_fixed_step_v1',
    rapierFeatureDeferred: true,
    gravityDefaultYMps2: -9.80665,
    bodyTypes: ['static', 'kinematic', 'dynamic'],
    collisionShapes: ['sphere', 'box', 'capsule', 'heightfield'],
    weatherKinds: ['clear', 'rain', 'snow', 'storm'],
    fidelityModes: ['Simplified', 'Balanced', 'Advanced'],
    honestyNotice: 'Lightweight deterministic rigid-body, capsule grounding, and analytical environmental approximations built for 4 GB+ Android devices.',
    loadedFromRustFfi: false,
  );
}

/// Phase 8 deterministic simulation preview result (`lokara_run_physics_simulation_preview`).
class LokaraPhysicsPreviewData {
  const LokaraPhysicsPreviewData({
    required this.seed,
    required this.fidelity,
    required this.weather,
    required this.gravityBouncePassed,
    required this.frictionSlidePassed,
    required this.layerMaskPassed,
    required this.characterGroundingPassed,
    required this.obstacleBlocked,
    required this.precipitationCount,
    required this.fogVisibilityAt50m,
    required this.temperatureC,
    required this.buoyancyForceN,
    required this.stepElapsedMs,
    required this.frameBudgetMs,
    required this.withinBudget,
    required this.totalBodies,
    required this.approximationWarnings,
    required this.loadedFromRustFfi,
  });

  final int seed;
  final String fidelity;
  final String weather;
  final bool gravityBouncePassed;
  final bool frictionSlidePassed;
  final bool layerMaskPassed;
  final bool characterGroundingPassed;
  final bool obstacleBlocked;
  final int precipitationCount;
  final double fogVisibilityAt50m;
  final double temperatureC;
  final double buoyancyForceN;
  final double stepElapsedMs;
  final double frameBudgetMs;
  final bool withinBudget;
  final int totalBodies;
  final List<String> approximationWarnings;
  final bool loadedFromRustFfi;

  bool get allChecksPassed =>
      gravityBouncePassed &&
      frictionSlidePassed &&
      layerMaskPassed &&
      characterGroundingPassed;

  factory LokaraPhysicsPreviewData.fromRustJson(Map<String, dynamic> json) {
    final diag = (json['diagnostics'] as Map<String, dynamic>?) ?? const {};
    return LokaraPhysicsPreviewData(
      seed: ((json['seed'] as num?) ?? 0).toInt(),
      fidelity: (json['fidelity'] as String?) ?? 'Balanced',
      weather: (json['weather'] as String?) ?? 'Clear',
      gravityBouncePassed: (json['gravity_bounce_passed'] as bool?) ?? false,
      frictionSlidePassed: (json['friction_slide_passed'] as bool?) ?? false,
      layerMaskPassed: (json['layer_mask_passed'] as bool?) ?? false,
      characterGroundingPassed:
          (json['character_grounding_passed'] as bool?) ?? false,
      obstacleBlocked: (json['obstacle_blocked'] as bool?) ?? false,
      precipitationCount: ((json['precipitation_count'] as num?) ?? 0).toInt(),
      fogVisibilityAt50m: ((json['fog_visibility_at_50m'] as num?) ?? 1.0)
          .toDouble(),
      temperatureC: ((json['temperature_c'] as num?) ?? 20.0).toDouble(),
      buoyancyForceN: ((json['buoyancy_force_n'] as num?) ?? 0.0).toDouble(),
      stepElapsedMs: ((diag['step_elapsed_ms'] as num?) ?? 0.0).toDouble(),
      frameBudgetMs: ((diag['frame_budget_ms'] as num?) ?? 4.0).toDouble(),
      withinBudget: (diag['within_budget'] as bool?) ?? true,
      totalBodies: ((diag['total_bodies'] as num?) ?? 0).toInt(),
      approximationWarnings:
          ((diag['approximation_warnings'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
      loadedFromRustFfi: true,
    );
  }
}
