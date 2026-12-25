/// Web / non-FFI fallback when `dart:ffi` is unavailable.
class LokaraNativeBridge {
  LokaraNativeBridge._();
  static final LokaraNativeBridge instance = LokaraNativeBridge._();

  bool get isNativeLoaded => false;

  String? tryInit(String appDataRoot, int freeRamMb) => null;
  String? tryPing() => null;
  String? tryGetProductSpec() => null;
  String? tryGetTechInvestigations() => null;
  String? tryBenchmarkFfi(int iterations) => null;
  String? tryGetProbeMesh(int seed) => null;
  String? tryGetArchitectureDecisions() => null;
  String? tryGetBuildInfo() => null;
  String? tryBeginTask(String operation) => null;
  String? tryCancelTask(int taskId) => null;
  String? tryPollTaskProgress(int taskId) => null;
  String? tryGetLoggingPolicy() => null;
  String? tryCreateProject({
    required String projectId,
    required String title,
    required String description,
    required int seed,
    required String timestampUtc,
  }) => null;
  String? tryPlanStory({
    required String projectId,
    required String storyBrief,
    required int seed,
  }) => null;
  String? tryListWorldRules() => null;
  String? tryGetMasterLogicSpec() => null;
  String? tryGetLogicStorageStatus() => null;
  String? tryReadActiveWorldLogicMarkdown() => null;
  String? tryCommitWorldLogicMarkdown(String nextMarkdown) => null;
  String? tryRestoreDefaultWorldLogic() => null;
  String? tryRollbackWorldLogicRecovery() => null;
  String? tryValidateWorldLogicMarkdown(String markdown) => null;
  String? tryQueryWorldLogicRegistry(String queryJson) => null;
  String? tryRebuildWorldLogicIndex() => null;
  String? tryLookupRuleDependencies(String ruleId) => null;
  String? tryAnalyzeRuleConflicts(String ruleJson) => null;
  String? tryGenerateRuleId(String category) => null;
  String? tryEvaluateRuleTests(String ruleJson) => null;
  String? tryGetSafeExecutionSpec() => null;
  String? tryExecuteSafeRuleOp(String requestJson) => null;
  String? tryRunLogicScenarioSuite() => null;
  String? tryListLogicRevisions() => null;
  String? tryCompareLogicRevisions(String baseId, String targetId) => null;
  String? tryRestoreLogicRevision(String revisionId) => null;
  String? tryExportWorldLogicMarkdown() => null;
  String? tryImportWorldLogicMarkdown(String markdown) => null;
  String? tryRecoverWorldLogicIfMalformed() => null;
  String? tryGetSpatialCoordinateSpec() => null;
  String? tryGetMathPrimitivesSpec() => null;
  String? tryGetSpatialQueriesSpec() => null;
  String? tryRunSpatialValidationSuite() => null;
  String? tryGetMeshRepresentationSpec() => null;
  String? tryGetMeshOperationsSpec() => null;
  String? tryGetGeneratorFrameworkSpec() => null;
  String? tryRunGeometryPerfBenchmark(int seed) => null;
  String? tryGetRendererSelectionReport() => null;
  String? tryGetRendererIntegrationSpec() => null;
  String? tryGetViewportControlsSpec() => null;
  String? tryGetVisualQualitySpec() => null;
  String? tryGetTerrainSystemSpec() => null;
  String? tryGenerateTerrainPreview(
    int seed,
    String profileSlug,
    double mountainHeightM,
    int cliffSteps,
    int resolution,
  ) => null;
  String? tryProbeTerrainGround(
    int seed,
    String profileSlug,
    double mountainHeightM,
    int cliffSteps,
    double worldX,
    double worldZ,
  ) => null;
  String? tryGetConnectedTerritoriesSpec() => null;
  String? tryGenerateConnectedTerritoriesPreview(
    int seed,
    double blendWidthM,
    int perChunkRes,
  ) => null;
  String? tryGetWaterSystemSpec() => null;
  String? tryGenerateWaterSystemPreview(
    int seed,
    double waterLevelOffsetM,
    double flowPhase,
    int gridRes,
  ) => null;
  String? tryGetVegetationSystemSpec() => null;
  String? tryGenerateVegetationPreview(
    int seed,
    String biomeSlug,
    double windStrength,
    double windPhase,
  ) => null;
  String? tryGetArchitectureSystemSpec() => null;
  String? tryGenerateArchitecturePreview(
    int seed,
    String presetSlug,
    int floors,
  ) => null;
  String? tryGetWorldStreamingSpec() => null;
  String? tryGenerateWorldStreamingPreview(
    int seed,
    double camX,
    double camZ,
    String pressureSlug,
  ) => null;
  String? trySaveWorldState(String projectId, String worldStateJson) => null;
  String? tryLoadWorldState(String projectId) => null;
  String? trySaveTerritoryIdentities(
    String projectId,
    String territoriesJson,
  ) => null;
  String? tryLoadTerritoryIdentities(String projectId) => null;
  String? tryGenerateIntegratedWorldPreview(
    int seed,
    double waterLevelOffsetM,
    double windStrength,
    int architectureFloors,
  ) => null;
  String? tryGetPhysicsSystemSpec() => null;
  String? tryRunPhysicsSimulationPreview(
    int seed,
    int fidelityCode,
    int weatherCode,
    double windSpeedMs,
    int bodyCount,
    int steps,
  ) => null;
  String? tryGetModelHubSpec() => null;
  String? tryResolveAgentModelPlan(int totalRamMb, int availRamMb) => null;
  String? tryListInstalledModels() => null;
  String? tryVerifyModelSha256(String filePath, String expectedSha256) => null;
  String? tryInstallModelManifestEntry(String recordJson) => null;
  String? tryDeleteInstalledModel(String modelId, bool inUse) => null;
  String? trySetModelLastUsed(String modelId, String timestampUtc) => null;
  String? tryGetRuntimeOrchestratorSpec() => null;
  String? tryEstimateModelMemory(
    int weightsMb,
    int contextTokens,
    bool gpuOffload,
  ) => null;
  String? tryRunOrchestratorDemo(int freeRamMb) => null;
  String? tryGetDirectorProtocolSpec() => null;
  String? tryRunAiDirectorPipeline({
    required String projectId,
    required String brief,
    required int seed,
    required int totalRamMb,
    required int availRamMb,
    required bool hasReferences,
    required bool includeAudio,
  }) => null;
  String? tryGetSceneEditingSpec() => null;
  String? tryRunSceneEditAcceptanceDemo(String projectId, int seed) => null;
  String? tryGetCharacterSystemSpec() => null;
  String? tryRunCharacterPathDemo(int seed) => null;
  String? tryGetCinematographySpec() => null;
  String? tryRunCinematographyDemo(int seed) => null;
  String? tryGetExportPipelineSpec() => null;
  String? tryValidateExportJob(String specJson, int availStorageMb) => null;
  String? tryRunExportPipelineDemo(int seed) => null;
  String? tryRunDiagnostics(String auditedAtUtc) => null;
  String? trySaveUiState(String stateJson) => null;
  String? tryLoadUiState() => null;
  String? tryNotifyLifecycleEvent(String eventName, bool memoryPressure) =>
      null;
  String? tryListProjects() => null;
  String? tryCreateProjectWithTier({
    required String projectId,
    required String title,
    required String description,
    required int seed,
    required String qualityTier,
    required String timestampUtc,
  }) => null;
  String? tryOpenProject(String projectId, String timestampUtc) => null;
  String? tryRenameProject(
    String projectId,
    String nextTitle,
    String timestampUtc,
  ) => null;
  String? tryDuplicateProject({
    required String sourceId,
    required String newId,
    required String newTitle,
    required String timestampUtc,
  }) => null;
  String? trySetProjectArchived(
    String projectId,
    bool archived,
    String timestampUtc,
  ) => null;
  String? tryDeleteProject(String projectId) => null;
  String? tryRecoverProject(String projectId, String timestampUtc) => null;
  String? tryInspectProjectStructure(String projectId) => null;
  String? tryClearProjectCache(String projectId) => null;
  String? tryVerifyProjectIntegrity(String projectId, int availStorageMb) =>
      null;
  String? tryCleanupProjectTmp(String projectId) => null;
  String? tryExportWorldGlb(String requestJson, String outputGlbPath) => null;
}
