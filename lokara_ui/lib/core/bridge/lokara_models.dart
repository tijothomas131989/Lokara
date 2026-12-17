import 'package:flutter/foundation.dart';

enum LokaraQualityTier {
  simplified('Simplified', 'Fast preview, minimal RAM'),
  balanced('Balanced', 'Default for modern mobile devices'),
  advanced('Advanced', 'High detail when hardware budget allows');

  const LokaraQualityTier(this.label, this.description);
  final String label;
  final String description;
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
  });

  final String projectId;
  final String title;
  final String description;
  final int seed;
  final int revision;
  final LokaraQualityTier qualityTier;
  final String lastOpenedUtc;
  final int nodeCount;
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
  });

  final String id;
  final String heading;
  final String category;
  final String ruleType;
  final String scope;
  final String opId;
  final String expression;
  final String explanation;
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

  String get status => 'RESOLVED';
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
