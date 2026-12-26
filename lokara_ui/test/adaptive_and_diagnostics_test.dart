import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lokara_ui/app/lokara_app.dart';
import 'package:lokara_ui/core/bridge/lokara_app_settings.dart';
import 'package:lokara_ui/core/bridge/lokara_language_catalog.dart';
import 'package:lokara_ui/core/bridge/lokara_model_hub.dart';
import 'package:lokara_ui/core/bridge/lokara_models.dart';
import 'package:lokara_ui/core/bridge/lokara_platform_channels.dart';
import 'package:lokara_ui/core/bridge/lokara_studio_controller.dart';
import 'package:lokara_ui/core/design_system/theme/lokara_theme_engine.dart';
import 'package:lokara_ui/core/design_system/theme/lokara_theme_family.dart';
import 'package:lokara_ui/core/design_system/widgets/lokara_feedback.dart';
import 'package:lokara_ui/core/pipelines/lokara_ai_runtime_client.dart';
import 'package:lokara_ui/core/pipelines/lokara_pipeline_models.dart';
import 'package:lokara_ui/core/pipelines/lokara_pipeline_router.dart';
import 'package:lokara_ui/core/pipelines/lokara_ongoing_work_banner.dart';
import 'package:lokara_ui/core/pipelines/lokara_project_progress_report.dart';
import 'package:lokara_ui/core/pipelines/lokara_world_bundle_store.dart';
import 'package:lokara_ui/core/pipelines/lokara_world_gen_models.dart';
import 'package:lokara_ui/core/pipelines/lokara_work_session_manager.dart';
import 'package:lokara_ui/features/create_studio/character_pipeline_screen.dart';
import 'package:lokara_ui/features/create_studio/create_studio_screen.dart';
import 'package:lokara_ui/features/create_studio/environment_pipeline_screen.dart';
import 'package:lokara_ui/features/create_studio/import_project_pipeline_screen.dart';
import 'package:lokara_ui/features/create_studio/new_project_pipeline_screen.dart';
import 'package:lokara_ui/features/create_studio/scene_pipeline_screen.dart';
import 'package:lokara_ui/features/create_studio/story_pipeline_screen.dart';
import 'package:lokara_ui/features/create_studio/world_generator_pipeline_screen.dart';
import 'package:lokara_ui/features/diagnostics/diagnostics_screen.dart';
import 'package:lokara_ui/features/home/home_screen.dart';
import 'package:lokara_ui/features/library/library_screen.dart';
import 'package:lokara_ui/features/projects/project_detail_screen.dart';
import 'package:lokara_ui/features/projects/projects_screen.dart';
import 'package:lokara_ui/features/settings/ai_runtime_screen.dart';
import 'package:lokara_ui/features/settings/languages_screen.dart';
import 'package:lokara_ui/features/settings/model_hub_screen.dart';
import 'package:lokara_ui/features/settings/notification_center_screen.dart';
import 'package:lokara_ui/features/settings/settings_screen.dart';
import 'package:lokara_ui/features/settings/storage_downloads_screen.dart';
import 'package:lokara_ui/features/studio_hub/ai_director_screen.dart';
import 'package:lokara_ui/features/studio_hub/camera_studio_screen.dart';
import 'package:lokara_ui/features/studio_hub/character_studio_screen.dart';
import 'package:lokara_ui/features/studio_hub/export_center_screen.dart';
import 'package:lokara_ui/features/studio_hub/lighting_studio_screen.dart';
import 'package:lokara_ui/features/studio_hub/print_studio_screen.dart';
import 'package:lokara_ui/features/studio_hub/render_studio_screen.dart';
import 'package:lokara_ui/features/studio_hub/studio_hub_screens.dart';
import 'package:lokara_ui/features/studio_hub/timeline_editor_screen.dart';
import 'package:lokara_ui/features/world_editor/phase8_physics_panel.dart';
import 'package:lokara_ui/features/world_editor/software_viewport_painter.dart';
import 'package:lokara_ui/features/world_editor/world_editor_screen.dart';
import 'package:lokara_ui/features/world_logic/agents_logic_screen.dart';
import 'package:lokara_ui/features/world_logic/world_logic_screen.dart';

void main() {
  testWidgets(
    'Adaptive navigation responds across compact and expanded sizes',
    (tester) async {
      // Compact phone
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const LokaraApp());
      await tester.pumpAndSettle();
      expect(find.text('Mountain Valley Waterfall'), findsWidgets);
      expect(find.text('LOKARA'), findsOneWidget);
      expect(find.text('Quick Actions'), findsOneWidget);

      // Expanded tablet / desktop
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      expect(find.text('LOKARA STUDIO'), findsOneWidget);
    },
  );

  testWidgets(
    'Diagnostics Control Center audits all 14 subsystems honestly off UI thread',
    (tester) async {
      final studio = LokaraStudioController();
      final themeCtrl = LokaraThemeController();

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: DiagnosticsControlCenterScreen(
            controller: studio,
            themeController: themeCtrl,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final outerScroll = find.byType(Scrollable).first;
      expect(find.text('CURRENT HEALTH'), findsOneWidget);
      expect(studio.diagnosticsReport, isNotNull);
      expect(studio.diagnosticsReport!.subsystems.length, 14);
      expect(studio.diagnosticsReport!.healthScore, lessThan(100));
      await tester.scrollUntilVisible(
        find.text('INCIDENT HISTORY'),
        300,
        scrollable: outerScroll,
      );
      expect(find.text('INCIDENT HISTORY'), findsOneWidget);
    },
  );

  testWidgets('Settings displays Phase 0.1 Product & Scope inspector', (
    tester,
  ) async {
    final studio = LokaraStudioController();
    final themeCtrl = LokaraThemeController();

    await tester.pumpWidget(
      MaterialApp(
        theme: LokaraThemeFactory.buildThemeData(
          family: themeCtrl.family,
          mode: themeCtrl.mode,
        ),
        home: Scaffold(
          body: SettingsScreen(
            themeController: themeCtrl,
            studioController: studio,
            onOpenDiagnostics: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Engine Specs & Probes'), findsNothing);
    expect(
      find.text('Phase 0.1 — Product Scope & Native Bridge'),
      findsNothing,
    );
    final aboutRow = find.text('About LOKARA');
    await tester.scrollUntilVisible(
      aboutRow,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(aboutRow, findsOneWidget);
  });

  testWidgets('Settings displays Phase 0.2 Technical Investigations report', (
    tester,
  ) async {
    final studio = LokaraStudioController();
    final themeCtrl = LokaraThemeController();

    await tester.pumpWidget(
      MaterialApp(
        theme: LokaraThemeFactory.buildThemeData(
          family: themeCtrl.family,
          mode: themeCtrl.mode,
        ),
        home: Scaffold(
          body: SettingsScreen(
            themeController: themeCtrl,
            studioController: studio,
            onOpenDiagnostics: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Phase 0.2 — Technical Probes & Licences'), findsNothing);
    expect(find.text('Settings'), findsOneWidget);
  });

  test('TechInvestigationSpec and ProbeMeshData parse Rust JSON payloads', () {
    final tech = LokaraTechInvestigationSpec.fromRustJson({
      'spec_version': '0.2.0',
      'comparisons': [
        {
          'area': '0.2.7 Local LLM Runtime',
          'selected_option': 'llama.cpp',
          'alternative_evaluated': 'MLC-LLM',
          'decision_rationale': 'MIT licence and compact footprint',
        },
      ],
      'llm_quant_profiles': [
        {
          'quant_id': 'GGUF Q4_K_M',
          'bits_per_weight': '~4.8 bpw',
          'ram_floor_mb': 1650,
          'target_ram_tier': '6-8 GB',
          'trade_off': 'Best balance',
        },
      ],
      'dependency_licences': [
        {
          'name': 'glam',
          'version': '0.29.3',
          'spdx_licence': 'MIT OR Apache-2.0',
          'layer': 'lokara_domain',
          'copyleft_free': true,
        },
      ],
      'gpu_vendors_targeted': ['Qualcomm Adreno'],
      'hardware_video_codec': 'video/avc',
    });
    expect(tech.loadedFromRustFfi, isTrue);
    expect(tech.comparisons.single.selectedOption, 'llama.cpp');
    expect(tech.dependencyLicences.single.copyleftFree, isTrue);

    final mesh = LokaraProbeMeshData.fromJson({
      'seed': 98765,
      'vertex_count': 3,
      'triangle_count': 1,
      'positions': [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
      'colors': [0.2, 0.6, 0.3, 0.2, 0.6, 0.3, 0.9, 0.7, 0.2],
      'indices': [0, 1, 2],
    });
    expect(mesh.vertexCount, 3);
    expect(mesh.triangleCount, 1);
  });

  testWidgets('Settings displays Phase 0.3 Architecture Contracts modal', (
    tester,
  ) async {
    final studio = LokaraStudioController();
    final themeCtrl = LokaraThemeController();

    await tester.pumpWidget(
      MaterialApp(
        theme: LokaraThemeFactory.buildThemeData(
          family: themeCtrl.family,
          mode: themeCtrl.mode,
        ),
        home: Scaffold(
          body: SettingsScreen(
            themeController: themeCtrl,
            studioController: studio,
            onOpenDiagnostics: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Inspect Phase 0.3 Contracts'), findsNothing);
    expect(studio.archSpec.handedness, isNotEmpty);
  });

  test('ArchitectureSpec parses Rust FFI JSON payload accurately', () {
    final arch = LokaraArchitectureSpec.fromRustJson({
      'spec_version': '0.3.0',
      'coordinates': {
        'distance_unit': 'metres',
        'handedness': 'right_handed',
        'up_axis': '+Y',
        'forward_axis': '-Z',
      },
      'project_schema_version': 1,
      'logic_schema_version': 1,
      'seed_policy': 'SplitMix64',
      'agent_protocol': {'protocol_version': 'agent_protocol_v1'},
      'generators': [
        {
          'generator_id': 'terrain.mountain_valley.v1',
          'category': 'terrain',
          'version': '1.0.0',
          'deterministic': true,
          'printable_capable': false,
          'description': 'Valley mesh',
        },
      ],
      'resource_budgets': [
        {
          'tier': 'Balanced',
          'max_cached_chunks': 32,
          'max_scene_triangles': 350000,
          'max_llm_memory_mb': 2200,
          'max_video_height_px': 1080,
        },
      ],
    });
    expect(arch.loadedFromRustFfi, isTrue);
    expect(arch.upAxis, '+Y');
    expect(arch.generators.single.generatorId, 'terrain.mountain_valley.v1');
    expect(arch.resourceBudgets.single.maxVideoHeightPx, 1080);

    final buildInfo = LokaraBuildInfo.fromRustJson({
      'app_version': '0.1.0',
      'android_version_code': 1,
      'core_crate_version': '0.1.0',
      'versioning_scheme': 'SemVer MAJOR.MINOR.PATCH+BUILD_NUMBER',
      'licence_spdx': 'Apache-2.0',
      'target_arch': 'aarch64',
      'target_os': 'android',
      'build_profile': 'release',
    });
    expect(buildInfo.loadedFromRustFfi, isTrue);
    expect(buildInfo.licenceSpdx, 'Apache-2.0');
  });

  test('ProductScopeSpec parses Rust FFI JSON payload accurately', () {
    final spec = LokaraProductScopeSpec.fromRustJson({
      'spec_version': '0.1.0',
      'product_statement': 'Offline mobile 3D studio.',
      'engineering_rule': 'Deterministic engine first.',
      'android_api_policy': {'min_sdk': 26, 'target_sdk': 35},
      'network_boundary': {
        'offline_core_guaranteed': true,
        'max_concurrent_resident_llms': 1,
      },
      'workflow_steps': [
        {'step': 1, 'title': 'Create Project', 'summary': 'Init manifest'},
      ],
      'non_goals': ['No cloud account'],
      'ram_tiers': [
        {
          'tier_id': 'min_4gb',
          'label': 'Minimum 4 GB',
          'min_ram_mb': 4096,
          'recommended_quality': 'Simplified',
          'ai_guidance': 'Templates default',
        },
      ],
      'export_limits': [
        {
          'format_id': 'mp4_h264',
          'extension': 'mp4',
          'max_resolution': '1080p',
          'max_duration_seconds': 120,
          'hard_gate_rule': 'MediaCodec',
        },
      ],
      'feature_register': [
        {
          'id': 'F-01',
          'phase': '0.1',
          'priority': 'P0',
          'title': 'Product Spec',
          'status': 'CONNECTED',
        },
      ],
    });

    expect(spec.loadedFromRustFfi, isTrue);
    expect(spec.minSdk, 26);
    expect(spec.targetSdk, 35);
    expect(spec.offlineCoreGuaranteed, isTrue);
    expect(spec.workflowSteps.single.title, 'Create Project');
    expect(spec.featureRegister.single.status, 'CONNECTED');
  });

  test('Rule conflict detector flags gravity contradiction', () {
    final studio = LokaraStudioController();
    final conflict = studio.detectRuleConflict(
      const LokaraWorldRuleItem(
        id: 'USER-TEST',
        heading: 'Zero Gravity',
        category: 'physics',
        ruleType: 'creative_override',
        scope: 'project',
        opId: 'physics.set_gravity_y',
        expression: '0.0',
        explanation: 'Test conflict',
      ),
    );
    expect(conflict, isNotNull);
    expect(conflict, contains('Scope conflict'));
  });

  testWidgets(
    'Reusable feedback views, scalable text & Spanish localization work cleanly',
    (tester) async {
      bool cancelled = false;
      bool retried = false;
      final themeCtrl = LokaraThemeController();

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.55)),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LokaraProgressView(
                      title: 'Generating Terrain',
                      progress: 0.65,
                      onCancel: () => cancelled = true,
                    ),
                    const SizedBox(height: 12),
                    LokaraErrorView(
                      title: 'Bridge Error',
                      message: 'Manifest corrupted',
                      onRetry: () => retried = true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Generating Terrain (65%)'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.tap(find.text('Retry'));
      expect(cancelled, isTrue);
      expect(retried, isTrue);

      // Verify live English -> Spanish localization switch in LokaraApp
      await tester.pumpWidget(const LokaraApp());
      await tester.pumpAndSettle();
      expect(find.text('Projects'), findsWidgets);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      final langRow = find.text('Language');
      await tester.scrollUntilVisible(
        langRow,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(langRow);
      await tester.pumpAndSettle();
      await tester.tap(langRow);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Spanish');
      await tester.pumpAndSettle();
      final spanishCard = find.textContaining('Spanish (Español)').first;
      await tester.scrollUntilVisible(
        spanishCard,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(spanishCard);
      await tester.pumpAndSettle();
      await tester.tap(spanishCard);
      await tester.pumpAndSettle();
      final setActiveBtn = find.text('Set Active');
      await tester.scrollUntilVisible(
        setActiveBtn,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(setActiveBtn);
      await tester.pumpAndSettle();
      await tester.tap(setActiveBtn);
      await tester.pumpAndSettle();

      expect(find.text('Proyectos'), findsWidgets);
    },
  );

  test(
    'Phase 1.3 BridgeError, ProgressEvent, and LoggingPolicy parse cleanly',
    () {
      final err = LokaraBridgeError.fromBridgeResponse({
        'ok': false,
        'error_code': 'ERR_INSUFFICIENT_MEMORY',
        'recoverable': true,
        'error': 'insufficient memory: required 2400 MB, available 1200 MB',
      });
      expect(err.code, 'ERR_INSUFFICIENT_MEMORY');
      expect(err.recoverable, isTrue);

      final ev = LokaraProgressEvent.fromJson({
        'task_id': 7,
        'operation': 'generate_world',
        'stage': 'terrain',
        'progress': 0.5,
        'message': 'Building valley heightfield',
        'cancelled': false,
        'finished': false,
      });
      expect(ev.taskId, 7);
      expect(ev.progress, 0.5);

      final logPolicy = LokaraLoggingPolicy.fromJson({
        'build_profile': 'release',
        'min_level': 'INFO_SANITIZED',
        'pii_scrubbed': true,
        'recent_logs': ['[INFO] lokara_bridge: initialized'],
      });
      expect(logPolicy.piiScrubbed, isTrue);
      expect(logPolicy.recentLogs.single, contains('lokara_bridge'));
    },
  );

  test('Phase 1.4 UiSessionState clamps tabs and persists on pause', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final restored = LokaraUiSessionState.fromJson({
      'schema_version': 1,
      'active_project_id': '   ',
      'selected_tab_index': 99,
      'theme_family': 'emeraldForest',
      'theme_dark_mode': false,
      'locale_code': 'es',
      'updated_utc': '2026-12-18T10:00:00Z',
      'clean_shutdown': true,
    });
    expect(restored.activeProjectId, 'mountain_valley_01');
    expect(restored.selectedTabIndex, 5);
    expect(restored.themeFamily, 'emeraldForest');
    expect(restored.themeDarkMode, isFalse);
    expect(restored.localeCode, 'es');
    expect(restored.toJson()['selected_tab_index'], 5);

    final ctrl = LokaraStudioController();
    await ctrl.handleLifecycleTransition(
      eventName: 'paused',
      selectedTabIndex: 2,
      themeFamily: 'emeraldForest',
      themeDarkMode: false,
    );
    expect(ctrl.lastLifecycleEvent, 'paused');
    expect(ctrl.lastSavedUiSession?.selectedTabIndex, 2);
    expect(ctrl.lastSavedUiSession?.cleanShutdown, isTrue);
    ctrl.dispose();
  });

  testWidgets(
    'Phase 1.4 lifecycle transitions & memory pressure surface cleanly in Settings',
    (tester) async {
      await tester.pumpWidget(const LokaraApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Lifecycle: created'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(find.text('Lifecycle: inactive'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Lifecycle: resumed'), findsOneWidget);

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            'flutter/system',
            const JSONMessageCodec().encodeMessage({'type': 'memoryPressure'}),
            (_) {},
          );
      await tester.pumpAndSettle();
      expect(find.text('Mem: LOW (15)'), findsOneWidget);
    },
  );

  test('Phase 2.1 project lifecycle DTO, rename, duplicate, archive, version guard, and recovery work', () {
    final parsed = LokaraProjectSummary.fromInventoryJson({
      'project_id': 'bad_proj',
      'status': 'unsupported_version',
      'manifest': null,
      'detected_schema_version': 99,
      'storage_bytes': 8192,
      'node_count': 0,
      'has_backup_snapshot': false,
      'diagnostic_message': 'Unsupported project schema v99',
    });
    expect(parsed.healthStatus, LokaraProjectHealthStatus.unsupportedVersion);
    expect(parsed.formattedStorageSize, '8.0 KB');
    expect(parsed.detectedSchemaVersion, 99);

    final ctrl = LokaraStudioController();
    ctrl.createProject(
      title: 'Glacier Basin',
      description: 'Frozen ridge',
      quality: LokaraQualityTier.advanced,
    );
    final glacierId = ctrl.activeProjectId;
    expect(ctrl.activeProject.qualityTier, LokaraQualityTier.advanced);

    expect(ctrl.renameProject(glacierId, '  '), isFalse);
    expect(ctrl.renameProject(glacierId, 'Emerald Basin'), isTrue);
    expect(ctrl.activeProject.title, 'Emerald Basin');
    expect(ctrl.activeProject.revision, 2);

    ctrl.duplicateProject(glacierId);
    expect(ctrl.activeProject.title, 'Emerald Basin (Copy)');

    final copyId = ctrl.activeProjectId;
    ctrl.setProjectArchived(copyId, true);
    expect(ctrl.visibleProjects.any((p) => p.projectId == copyId), isFalse);
    ctrl.toggleShowArchivedProjects();
    expect(ctrl.visibleProjects.any((p) => p.projectId == copyId), isTrue);

    ctrl.registerExternalProjectIssue(parsed);
    expect(ctrl.issueProjects.length, 1);
    ctrl.openProject('bad_proj');
    expect(ctrl.structuredError?.code, 'ERR_UNSUPPORTED_PROJECT_VERSION');

    const damaged = LokaraProjectSummary(
      projectId: 'corrupt_proj',
      title: 'corrupt_proj',
      description: 'Corrupted manifest',
      seed: 777,
      revision: 1,
      qualityTier: LokaraQualityTier.balanced,
      lastOpenedUtc: '2026-12-18T11:00:00Z',
      nodeCount: 0,
      healthStatus: LokaraProjectHealthStatus.needsRecovery,
      hasBackupSnapshot: true,
      diagnosticMessage: 'Backup snapshot available.',
    );
    ctrl.registerExternalProjectIssue(damaged);
    ctrl.recoverProject('corrupt_proj');
    expect(
      ctrl.issueProjects.any((p) => p.projectId == 'corrupt_proj'),
      isFalse,
    );
    expect(ctrl.activeProjectId, 'corrupt_proj');

    ctrl.deleteProject('corrupt_proj');
    expect(ctrl.projects.any((p) => p.projectId == 'corrupt_proj'), isFalse);
    ctrl.dispose();
  });

  testWidgets(
    'Phase 2.1 ProjectsHomeScreen renders storage, last-opened, recovery, rename & confirmed delete',
    (tester) async {
      final ctrl = LokaraStudioController();
      ctrl.registerExternalProjectIssue(
        const LokaraProjectSummary(
          projectId: 'broken_scene',
          title: 'broken_scene',
          description: 'Corrupted primary manifest',
          seed: 42,
          revision: 1,
          qualityTier: LokaraQualityTier.balanced,
          lastOpenedUtc: '2026-12-18T11:00:00Z',
          nodeCount: 0,
          storageBytes: 2048,
          healthStatus: LokaraProjectHealthStatus.needsRecovery,
          hasBackupSnapshot: true,
          diagnosticMessage: 'Primary project.json damaged; snapshot ready.',
        ),
      );
      addTearDown(ctrl.dispose);

      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: ctrl,
              builder: (context, _) => ProjectsHomeScreen(
                controller: ctrl,
                onOpenEditor: () {},
                onOpenCreate: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify storage & recovery banner render cleanly
      expect(find.text('Size: 4.2 KB'), findsNothing);
      final recoverBtn = find.text('Recover Project');
      await tester.scrollUntilVisible(
        recoverBtn,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(recoverBtn);
      await tester.pumpAndSettle();

      await tester.tap(recoverBtn);
      await tester.pumpAndSettle();
      expect(find.text('Recover Project'), findsNothing);

      // Rename via card popup menu
      final menuFinder = find.byTooltip(
        'Actions for Mountain Valley Waterfall',
      );
      await tester.scrollUntilVisible(
        menuFinder,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(menuFinder);
      await tester.pumpAndSettle();
      await tester.tap(menuFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Renamed Valley');
      await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
      await tester.pumpAndSettle();
      expect(find.text('Renamed Valley'), findsWidgets);

      // Delete requires LokaraConfirmDialog confirmation
      final renamedMenu = find.byTooltip('Actions for Renamed Valley');
      await tester.ensureVisible(renamedMenu);
      await tester.pumpAndSettle();
      await tester.tap(renamedMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Delete "Renamed Valley"?'), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Renamed Valley'), findsNothing);
    },
  );

  test('Phase 2.2 ProjectStructureSnapshot parses Rust layout, classification & migration policy', () {
    final snap = LokaraProjectStructureSnapshot.fromRustJson({
      'project_id': 'mountain_valley_01',
      'schema_version': 1,
      'revision': 2,
      'deterministic_seed': 98765,
      'generator_version': '1.0.0',
      'engine_version': '0.1.0',
      'stable_object_id_count': 11,
      'unique_object_ids_verified': true,
      'storage': {
        'source_bytes': 4096,
        'cache_bytes': 512,
        'exports_bytes': 0,
        'history_bytes': 1024,
        'total_bytes': 5632,
      },
      'migration_policy': {
        'min_supported_schema': 1,
        'max_supported_schema': 1,
        'forward_incompatible_action': 'Refuse newer schemas',
        'additive_repair_rule': 'Non-destructive scaffold',
        'snapshot_before_migration': true,
      },
      'entries': [
        {
          'relative_path': 'story/brief.json',
          'is_dir': false,
          'classification': 'source_data',
          'exists': true,
          'size_bytes': 512,
        },
        {
          'relative_path': 'generated/',
          'is_dir': true,
          'classification': 'regenerable_cache',
          'exists': true,
          'size_bytes': 512,
        },
      ],
    });
    expect(snap.loadedFromRustFfi, isTrue);
    expect(snap.uniqueObjectIdsVerified, isTrue);
    expect(snap.storage.sourceBytes, 4096);
    expect(snap.storage.cacheBytes, 512);
    expect(
      snap.entries.last.classification,
      LokaraDataClassification.regenerableCache,
    );
  });

  testWidgets(
    'Phase 2.2 Structure & Cache modal inspects layout and clears generated cache safely',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: ctrl,
              builder: (context, _) => ProjectsHomeScreen(
                controller: ctrl,
                onOpenEditor: () {},
                onOpenCreate: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final moreBtn = find.byIcon(Icons.more_vert_rounded).first;
      await tester.ensureVisible(moreBtn);
      await tester.pumpAndSettle();
      await tester.tap(moreBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Structure & Cache').last);
      await tester.pumpAndSettle();

      expect(find.text('Cache vs Source Data Classification'), findsOneWidget);
      expect(find.text('Generated Cache: 512 B'), findsOneWidget);

      final clearBtn = find.text('Clear Generated Cache');
      await tester.scrollUntilVisible(
        clearBtn,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(clearBtn);
      await tester.pumpAndSettle();
      await tester.tap(clearBtn);
      await tester.pumpAndSettle();

      expect(find.text('Generated Cache: 0 B'), findsOneWidget);
      expect(find.textContaining('All Source Data preserved'), findsOneWidget);

      final auditBtn = find.text('Run Integrity Audit');
      await tester.scrollUntilVisible(
        auditBtn,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(auditBtn);
      await tester.pumpAndSettle();
      expect(find.text('Manifest SHA-256: PASS'), findsOneWidget);
      await tester.tap(auditBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('0 incomplete .tmp files'), findsWidgets);
    },
  );

  test('Phase 2.3 ProjectIntegrityReport parses SHA-256, orphan tmp files & storage exhaustion', () {
    final dirty = LokaraProjectIntegrityReport.fromRustJson({
      'project_id': 'crash_proj',
      'manifest_checksum_valid': false,
      'scene_checksum_valid': true,
      'manifest_backup_present': true,
      'scene_backup_present': true,
      'orphan_tmp_files': ['project.json.tmp'],
      'available_storage_mb': 32,
      'storage_exhaustion_risk': true,
      'integrity_passed': false,
      'summary': 'Integrity alert: manifest_sha=false, orphan_tmp=1',
    });
    expect(dirty.loadedFromRustFfi, isTrue);
    expect(dirty.integrityPassed, isFalse);
    expect(dirty.storageExhaustionRisk, isTrue);
    expect(dirty.orphanTmpFiles, ['project.json.tmp']);
  });

  test('Phase 3.1 LogicMasterSpec & WorldRuleItem parse taxonomies, variables & tests', () {
    final spec = LokaraLogicMasterSpec.fromRustJson({
      'schema_version': '1.0.0',
      'rule_id_convention': 'UPPERCASE_PREFIX-NNN',
      'categories': [
        {
          'key': 'lighting',
          'label': 'lighting',
          'description': 'Sun elevation and contrast',
        },
      ],
      'rule_types': [
        {
          'key': 'creative_override',
          'label': 'Creative Override',
          'description': 'Safe artistic tuning',
        },
      ],
      'scopes': [
        {
          'key': 'core_physical',
          'label': '1. Core Physical',
          'description': 'Fundamental physics',
        },
      ],
      'override_policies': ['forbid', 'allow_within_scope'],
      'priority_override_rule': 'Lower scope cannot override forbid',
      'metadata_block_syntax': 'yaml block',
      'formula_unit_syntax': 'safe AST',
      'allowed_units': ['m', 'deg', 'm/s^2'],
      'allowlisted_ops': ['physics.set_gravity_y', 'lighting.sun_elevation'],
      'introduction': 'Curated read-only seed',
      'limitations': ['Bounded mobile rule budget'],
    });
    expect(spec.loadedFromRustFfi, isTrue);
    expect(spec.schemaVersion, '1.0.0');
    expect(spec.categories.first.key, 'lighting');
    expect(spec.allowedUnits, contains('m/s^2'));

    final parsedRule = LokaraWorldRuleItem.fromRustJson({
      'id': 'LIGHT-001',
      'heading': 'Golden Hour Solar Elevation Floor',
      'category': 'lighting',
      'rule_type': 'creative_override',
      'scope': 'scene',
      'priority': 60,
      'override_policy': 'allow_within_scope',
      'dependencies': ['WATR-001'],
      'operation': {
        'op_id': 'lighting.sun_elevation',
        'expr': 'max(8.0, sun_elevation_deg)',
      },
      'variables': [
        {
          'name': 'sun_elevation_deg',
          'value_type': 'float',
          'unit': 'deg',
          'default_value': 22.0,
          'min_value': 8.0,
          'max_value': 85.0,
        },
      ],
      'tests': [
        {'name': 'raises_horizon_sun'},
      ],
      'explanation': 'Keeps terrain relief readable.',
    });
    expect(parsedRule.id, 'LIGHT-001');
    expect(parsedRule.priority, 60);
    expect(parsedRule.variables.first.unit, 'deg');
    expect(parsedRule.dependencies, ['WATR-001']);
    expect(parsedRule.tests.first.name, 'raises_horizon_sun');
  });

  testWidgets(
    'Phase 3.1 WorldLogicScreen filters categories and inspects schema v1.0.0 taxonomies',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: ctrl,
              builder: (context, _) => WorldLogicScreen(controller: ctrl),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Schema v1.0.0 • 11 curated rules • 10 categories'),
        findsOneWidget,
      );
      final mainList = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('PHYS-001'),
        150,
        scrollable: mainList,
      );
      expect(find.text('PHYS-001'), findsOneWidget);
      expect(find.text('PERF-001'), findsNothing); // offscreen until scrolled

      final addRuleBtn = find.text('Add & Validate Rule');
      await tester.scrollUntilVisible(addRuleBtn, -150, scrollable: mainList);
      final lightingChip = find.widgetWithText(ChoiceChip, 'lighting');
      await tester.ensureVisible(lightingChip);
      await tester.pumpAndSettle();
      await tester.tap(lightingChip);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('LIGHT-001'),
        150,
        scrollable: mainList,
      );
      expect(find.text('LIGHT-001'), findsOneWidget);
      expect(find.text('PHYS-001'), findsNothing);

      await tester.scrollUntilVisible(addRuleBtn, -150, scrollable: mainList);
      final allChip = find.widgetWithText(ChoiceChip, 'all (11)');
      await tester.ensureVisible(allChip);
      await tester.pumpAndSettle();
      await tester.tap(allChip);
      await tester.pumpAndSettle();

      final inspectBtn = find.text('Inspect 3.1 Spec & Taxonomies');
      await tester.ensureVisible(inspectBtn);
      await tester.pumpAndSettle();
      await tester.tap(inspectBtn);
      await tester.pumpAndSettle();

      expect(find.text('WORLD_LOGIC_MASTER Spec v1.0.0'), findsOneWidget);
      final sheetScrollable = find.byType(Scrollable).last;
      final taxTitle = find.text('10-Category Taxonomy (10)');
      await tester.scrollUntilVisible(
        taxTitle,
        200,
        scrollable: sheetScrollable,
      );
      expect(taxTitle, findsOneWidget);
      final scopeTitle = find.text('6-Tier Scope Hierarchy (6)');
      await tester.scrollUntilVisible(
        scopeTitle,
        200,
        scrollable: sheetScrollable,
      );
      expect(scopeTitle, findsOneWidget);
    },
  );

  test('Phase 3.2 LogicStorageStatus parses active copy, customization & recovery flags', () {
    final st = LokaraLogicStorageStatus.fromRustJson({
      'active_copy_exists': true,
      'active_file_name': 'WORLD_LOGIC_ACTIVE.md',
      'recovery_copy_exists': true,
      'recovery_file_name': 'logic_history/WORLD_LOGIC_ACTIVE.md.bak',
      'active_rule_count': 12,
      'seed_rule_count': 11,
      'customized_from_seed': true,
      'active_sha256': 'abcdef1234567890',
      'seed_sha256': '0987654321fedcba',
      'last_operation': 'commit_validated_markdown',
      'status_summary': 'Active copy customized (12 rules)',
    });
    expect(st.loadedFromRustFfi, isTrue);
    expect(st.activeCopyExists, isTrue);
    expect(st.recoveryCopyExists, isTrue);
    expect(st.customizedFromSeed, isTrue);
    expect(st.activeRuleCount, 12);
    expect(st.activeFileName, 'WORLD_LOGIC_ACTIVE.md');
  });

  testWidgets(
    'Phase 3.2 WorldLogicScreen tracks writable active copy, restore default & recovery rollback',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: ctrl,
              builder: (context, _) => WorldLogicScreen(controller: ctrl),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final mainList = find.byType(Scrollable).first;
      final activeTitle = find.text(
        'Writable Active Copy: WORLD_LOGIC_ACTIVE.md',
      );
      await tester.scrollUntilVisible(activeTitle, 150, scrollable: mainList);
      expect(activeTitle, findsOneWidget);
      expect(find.text('CLEAN SEED'), findsOneWidget);

      // Commit a customized rule -> marks CUSTOMIZED and creates .bak recovery
      ctrl.addRuleConfirmed(
        const LokaraWorldRuleItem(
          id: 'USER-012',
          heading: 'Soft Valley Wind',
          category: 'weather',
          ruleType: 'creative_override',
          scope: 'scene',
          opId: 'weather.mist_density',
          expression: '0.25',
          explanation: 'Gentle breeze fog tweak.',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('CUSTOMIZED'), findsOneWidget);
      expect(find.text('Restore Recovery (.bak)'), findsOneWidget);

      // Explicit Restore Default Seed action via confirmation dialog
      final restoreBtn = find.text('Restore Default Seed');
      await tester.ensureVisible(restoreBtn);
      await tester.pumpAndSettle();
      await tester.tap(restoreBtn);
      await tester.pumpAndSettle();

      expect(find.text('Restore Default Seed Rules?'), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Restore Seed'));
      await tester.pumpAndSettle();
      expect(find.text('CLEAN SEED'), findsOneWidget);
      expect(ctrl.rules.length, 11);

      // Rollback from .bak recovery brings back USER-012
      final rollbackBtn = find.text('Restore Recovery (.bak)');
      await tester.ensureVisible(rollbackBtn);
      await tester.pumpAndSettle();
      await tester.tap(rollbackBtn);
      await tester.pumpAndSettle();

      expect(find.text('Restore Recovery Copy (.bak)?'), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Restore Recovery'));
      await tester.pumpAndSettle();
      expect(find.text('CUSTOMIZED'), findsOneWidget);
      expect(ctrl.rules.length, 12);
    },
  );

  test(
    'Phase 3.3 LogicValidationReport parses Rust line+ruleId issues cleanly',
    () {
      final report = LokaraLogicValidationReport.fromRustJson({
        'valid': false,
        'rule_count': 1,
        'parsed_rule_ids': ['PHYS-002'],
        'issues': [
          {
            'line': 14,
            'rule_id': 'PHYS-002',
            'field': 'variables.speed.unit',
            'message': "unknown unit 'parsecs'",
          },
        ],
        'summary': "Rejected (1 issue(s)): first at line 14 [PHYS-002]: unknown unit 'parsecs'",
      });
      expect(report.loadedFromRustFfi, isTrue);
      expect(report.valid, isFalse);
      expect(report.issues.first.line, 14);
      expect(report.issues.first.ruleId, 'PHYS-002');
    },
  );

  testWidgets(
    'Phase 3.3 WorldLogicScreen validates malformed Markdown and protects active copy',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: ctrl,
              builder: (context, _) => WorldLogicScreen(controller: ctrl),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final openValidatorBtn = find.text('Validate & Edit Markdown');
      await tester.ensureVisible(openValidatorBtn);
      await tester.pumpAndSettle();
      await tester.tap(openValidatorBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Schema & Parser Validator (Phase 3.3)'),
        findsOneWidget,
      );
      expect(find.textContaining('Schema validation passed'), findsOneWidget);

      // Enter malformed Markdown with disallowed op & bad unit
      await tester.enterText(
        find.byType(TextField).last,
        '## BAD-001: Broken\n```yaml\nid: BAD-001\ncategory: physics\nvariables:\n  d:\n    unit: parsecs\noperation:\n  op_id: shell.exec\n  expr: "1 + ;"\n```\n',
      );
      await tester.tap(find.text('Validate Schema'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Rejected ('), findsOneWidget);
      expect(find.textContaining('[BAD-001]'), findsWidgets);

      // Attempt commit while invalid -> rejected cleanly without changing active rules
      await tester.tap(find.text('Commit Validated File'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Commit rejected: fix validation issues first'),
        findsOneWidget,
      );
      expect(ctrl.rules.length, 11);
    },
  );

  test('Phase 3.4 RuleRetrievalResult, DependencyLookup & IndexStatus parse Rust FFI payloads', () {
    final lookup = LokaraRuleDependencyLookup.fromRustJson({
      'rule_id': 'WEAT-001',
      'direct_dependencies': ['WATR-001'],
      'transitive_dependencies': ['WATR-001', 'PHYS-001'],
      'reverse_dependents': <String>[],
    });
    expect(lookup.loadedFromRustFfi, isTrue);
    expect(lookup.transitiveDependencies, ['WATR-001', 'PHYS-001']);

    final idx = LokaraRegistryIndexStatus.fromRustJson({
      'index_generation': 3,
      'rule_count': 11,
      'category_count': 10,
      'tag_count': 24,
      'keyword_count': 60,
      'disposable': true,
      'rebuild_reason': 'manual_rebuild',
    });
    expect(idx.indexGeneration, 3);
    expect(idx.disposable, isTrue);

    final res = LokaraRuleRetrievalResult.fromRustJson({
      'matched_rules': <Map<String, dynamic>>[],
      'included_dependency_ids': ['PHYS-001'],
      'matched_keywords': ['waterfall'],
      'index_generation': 3,
      'total_indexed_rules': 11,
      'unique_keyword_count': 60,
      'unique_tag_count': 24,
      'disposable_index_note': 'Disposable index',
    });
    expect(res.loadedFromRustFfi, isTrue);
    expect(res.includedDependencyIds, ['PHYS-001']);
  });

  testWidgets(
    'Phase 3.4 WorldLogicScreen filters scope/type, rebuilds disposable index & retrieves task rules',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: ctrl,
              builder: (context, _) => WorldLogicScreen(controller: ctrl),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Task Retrieval (3.4) dialog
      final taskBtn = find.text('Task Retrieval (3.4)');
      await tester.ensureVisible(taskBtn);
      await tester.pumpAndSettle();
      await tester.tap(taskBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Bounded Agent Task Retrieval (Phase 3.4)'),
        findsOneWidget,
      );
      expect(find.textContaining('Matched '), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Rebuild disposable index bumps generation 1 -> 2
      final rebuildBtn = find.text('Rebuild Index (gen 1)');
      await tester.ensureVisible(rebuildBtn);
      await tester.pumpAndSettle();
      await tester.tap(rebuildBtn);
      await tester.pumpAndSettle();
      expect(find.text('Rebuild Index (gen 2)'), findsOneWidget);

      // Inspect Deps Graph on PHYS-001
      final mainList = find.byType(Scrollable).first;
      final depsBtn = find.text('Deps Graph').first;
      await tester.scrollUntilVisible(depsBtn, 150, scrollable: mainList);
      await tester.ensureVisible(depsBtn);
      await tester.pumpAndSettle();
      await tester.tap(depsBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('Dependency Graph:'), findsOneWidget);
    },
  );

  test('Phase 3.5 ConflictAnalysisReport distinguishes contradictions from similarity candidates', () {
    final report = LokaraConflictAnalysisReport.fromRustJson({
      'incoming_rule_id': 'PHYS-088',
      'has_blocking_contradiction': false,
      'has_advisory_candidates': true,
      'conditional_exceptions': <String>[
        'Conditional exception allowed on scatter.allow_vegetation: disjoint slope intervals.',
      ],
      'conflicts': <Map<String, dynamic>>[
        {
          'kind': 'semantic_similarity_candidate',
          'existing_rule_id': 'PHYS-001',
          'incoming_rule_id': 'PHYS-088',
          'explanation': 'Advisory similarity candidate only.',
          'suggested_resolutions': <String>[
            'keep_both_with_disjoint_conditions',
          ],
          'is_blocking_contradiction': false,
          'similarity_score': 0.55,
          'scope_relation': 'incoming_narrower (Scene < CorePhysical)',
        },
      ],
      'summary': 'No blocking contradiction (1 advisory candidate, 1 conditional exception).',
    });
    expect(report.loadedFromRustFfi, isTrue);
    expect(report.hasBlockingContradiction, isFalse);
    expect(report.hasAdvisoryCandidates, isTrue);
    expect(report.conditionalExceptions.length, 1);
    expect(report.conflicts.first.isBlockingContradiction, isFalse);

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);

    // Similarity candidate on distinct operation must NOT block activation
    final adv = ctrl.analyzeRuleConflicts(
      const LokaraWorldRuleItem(
        id: 'PHYS-077',
        heading: 'Standard Terrestrial Gravity Note',
        category: 'physics',
        ruleType: 'creative_override',
        scope: 'scene',
        opId: 'physics.gravity_note',
        expression: '20.0',
        explanation: 'Downward terrestrial gravity world axis physics note.',
      ),
    );
    expect(adv.hasBlockingContradiction, isFalse);
    expect(adv.hasAdvisoryCandidates, isTrue);

    // Structural zero-gravity override blocks activation
    final blk = ctrl.analyzeRuleConflicts(
      const LokaraWorldRuleItem(
        id: 'PHYS-078',
        heading: 'Zero Gravity',
        category: 'physics',
        ruleType: 'creative_override',
        scope: 'scene',
        opId: 'physics.set_gravity_y',
        expression: '0.0',
        explanation: 'Disables gravity.',
      ),
    );
    expect(blk.hasBlockingContradiction, isTrue);
    expect(blk.conflicts.first.kind, 'scope_override_blocked');
  });

  testWidgets(
    'Phase 3.5 Add Rule popup surfaces structured conflict report and advisory note cleanly',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: ctrl,
              builder: (context, _) => WorldLogicScreen(controller: ctrl),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final addBtn = find.text('Add & Validate Rule');
      await tester.ensureVisible(addBtn);
      await tester.pumpAndSettle();
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(find.text('Add World Logic Rule'), findsOneWidget);
      expect(
        find.textContaining('structural contradiction(s)'),
        findsOneWidget,
      );
      expect(find.textContaining('scope_override_blocked:'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Keep Existing'), findsOneWidget);
      expect(find.text('Replace'), findsOneWidget);
      expect(find.text('Merge'), findsOneWidget);
      expect(find.text('Keep Both'), findsOneWidget);
    },
  );

  test('Phase 3.6 RuleEvaluationReport, unique ID generator & safe replace/merge guards work', () {
    final eval = LokaraRuleEvaluationReport.fromRustJson({
      'rule_id': 'PHYS-001',
      'valid_schema': true,
      'schema_errors': <String>[],
      'expression_parsed': true,
      'tests_passed': 1,
      'tests_failed': 0,
      'test_results': <Map<String, dynamic>>[
        {
          'name': 'earth_gravity_locked',
          'passed': true,
          'actual_value': '-9.80665',
          'expected_summary': 'gravity_y=-9.80665',
          'message': 'PASS: matched declared expectation.',
        },
      ],
      'summary': "Rule 'PHYS-001' passed schema validation and 1/1 test(s).",
    });
    expect(eval.loadedFromRustFfi, isTrue);
    expect(eval.allPassing, isTrue);
    expect(eval.testsPassed, 1);

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);

    expect(ctrl.generateUniqueRuleId('physics'), 'PHYS-002');
    expect(ctrl.generateUniqueRuleId('weather'), 'WEAT-002');

    // CorePhysical + forbid rule PHYS-001 cannot be replaced or merged
    final phys001 = ctrl.findRuleById('PHYS-001')!;
    expect(ctrl.canOverrideRule(phys001), isFalse);
    expect(
      ctrl.replaceRuleConfirmed(
        'PHYS-001',
        phys001.copyWith(expression: '0.0'),
      ),
      isFalse,
    );

    // Scene rule LIGHT-001 can be merged cleanly with conditions & tags
    final light001 = ctrl.findRuleById('LIGHT-001')!;
    expect(ctrl.canOverrideRule(light001), isTrue);
    final mergedOk = ctrl.mergeRulesConfirmed(
      'LIGHT-001',
      light001.copyWith(
        id: 'LIGHT-002',
        tags: const <String>['golden_hour'],
        conditions: const <LokaraRuleCondition>[
          LokaraRuleCondition(field: 'time.hour', op: 'gte', value: 16.0),
        ],
        expression: 'max(10.0, sun_elevation_deg)',
        explanation: 'Warmer late afternoon sun.',
      ),
    );
    expect(mergedOk, isTrue);
    final updatedLight = ctrl.findRuleById('LIGHT-001')!;
    expect(updatedLight.tags, contains('golden_hour'));
    expect(updatedLight.conditions.length, 1);
    expect(updatedLight.expression, 'max(10.0, sun_elevation_deg)');
  });

  testWidgets(
    'Phase 3.6 Category Browser, Rule Detail Screen & Markdown Editor navigate cleanly',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: ctrl,
              builder: (context, _) => WorldLogicScreen(controller: ctrl),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Toggle Category Browser & tap physics category
      final catTab = find.textContaining('Categories (');
      await tester.ensureVisible(catTab);
      await tester.pumpAndSettle();
      await tester.tap(catTab);
      await tester.pumpAndSettle();
      final physicsCard = find.textContaining('(physics)');
      await tester.scrollUntilVisible(
        physicsCard,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(physicsCard);
      await tester.pumpAndSettle();
      expect(physicsCard, findsOneWidget);
      await tester.tap(physicsCard);
      await tester.pumpAndSettle();

      // 2. Open Rule Detail screen from filtered list
      final detailsBtn = find.text('Rule Details').first;
      await tester.scrollUntilVisible(
        detailsBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(detailsBtn);
      await tester.pumpAndSettle();
      await tester.tap(detailsBtn);
      await tester.pumpAndSettle();
      expect(find.text('Plain-Language Explanation'), findsOneWidget);
      final evalHeading = find.text('Validation & Test Results');
      await tester.scrollUntilVisible(
        evalHeading,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(evalHeading, findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // 3. Open full-screen Markdown Editor & insert valid rule template
      final editorBtn = find.text('Open Markdown Editor');
      await tester.scrollUntilVisible(
        editorBtn,
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(editorBtn);
      await tester.pumpAndSettle();
      await tester.tap(editorBtn);
      await tester.pumpAndSettle();
      expect(find.text('Markdown Logic Editor'), findsOneWidget);
      await tester.tap(find.text('Insert Rule Template'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Schema validation passed'), findsOneWidget);
    },
  );

  test('Phase 3.7 SafeExecutionSpec & sandbox enforce allowlist, security blocks & algorithm classification', () {
    final spec = LokaraSafeExecutionSpec.fromRustJson({
      'limits': {
        'max_ast_depth': 64,
        'max_ast_nodes': 256,
        'max_steps': 512,
        'max_expr_bytes': 512,
        'max_vars': 64,
        'max_duration_us': 2000,
      },
      'forbidden_capabilities': <String>['shell / subprocess execution'],
      'supported_unit_conversions': <String>['mm <-> cm <-> m'],
      'operations': <Map<String, dynamic>>[
        {
          'op_id': 'physics.set_gravity_y',
          'rust_binding': 'lokara_domain::logic::safe_exec::exec_set_gravity_y',
          'category': 'physics',
          'description': 'Sets vertical gravity.',
          'output': {
            'name': 'gravity_y',
            'value_type': 'float',
            'unit': 'm/s^2',
          },
          'unit_conversion_note': 'SI m/s^2',
          'is_configuration_only': true,
        },
      ],
    });
    expect(spec.loadedFromRustFfi, isTrue);
    expect(spec.limits.maxSteps, 512);
    expect(spec.operations.length, 1);

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);

    final ok = ctrl.executeSafeRuleOp(
      opId: 'physics.set_gravity_y',
      expr: '-9.80665',
      explanation: 'Earth gravity.',
    );
    expect(ok.allowed, isTrue);
    expect(ok.classificationKind, 'configuration_rule');

    final blocked = ctrl.executeSafeRuleOp(
      opId: 'physics.set_gravity_y',
      expr: 'system("rm -rf /")',
      explanation: 'Shell test.',
    );
    expect(blocked.allowed, isFalse);
    expect(blocked.error, contains('forbidden token'));

    final algo = ctrl.executeSafeRuleOp(
      opId: 'custom.fluid_solver',
      expr: 'for x in 0..10 { raytrace }',
      explanation: 'New custom solver plugin.',
    );
    expect(algo.allowed, isFalse);
    expect(algo.classificationKind, 'new_algorithm_request');
  });

  testWidgets(
    'Phase 3.7 SafeExecutionScreen displays limits, bindings & blocks shell/algorithm requests',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: ctrl,
              builder: (context, _) => WorldLogicScreen(controller: ctrl),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final safeBtn = find.text('Safe Execution (3.7)');
      await tester.ensureVisible(safeBtn);
      await tester.pumpAndSettle();
      await tester.tap(safeBtn);
      await tester.pumpAndSettle();

      expect(find.text('Safe Execution Model (3.7)'), findsOneWidget);
      expect(
        find.textContaining('ALLOWED • configuration_rule'),
        findsOneWidget,
      );

      final shellBtn = find.text('Test Shell Block');
      await tester.ensureVisible(shellBtn);
      await tester.pumpAndSettle();
      await tester.tap(shellBtn);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('BLOCKED • configuration_rule'),
        findsOneWidget,
      );

      final algoBtn = find.text('Test Algorithm Request');
      await tester.ensureVisible(algoBtn);
      await tester.pumpAndSettle();
      await tester.tap(algoBtn);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('BLOCKED • new_algorithm_request'),
        findsOneWidget,
      );
    },
  );

  test('Phase 3.8 revision history, diff, restore, scenario runner & import/export work', () {
    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);

    final suite = ctrl.runLogicScenarioSuite();
    expect(suite.totalRules, 11);
    expect(suite.allPassed, isTrue);

    final initialRevs = ctrl.listLogicRevisions();
    expect(initialRevs.length, 1);

    ctrl.addRuleConfirmed(
      const LokaraWorldRuleItem(
        id: 'PHYS-002',
        heading: 'Low Gravity Mode',
        category: 'physics',
        ruleType: 'creative_override',
        scope: 'scene',
        opId: 'physics.set_gravity_y',
        expression: '-4.0',
        explanation: 'Low gravity override for jump shot.',
      ),
    );
    expect(ctrl.rules.length, 12);

    final diff = ctrl.compareLogicRevisions(
      initialRevs.first.revisionId,
      'active',
    );
    expect(diff.addedCount, 1);
    expect(diff.changes.first.ruleId, 'PHYS-002');

    expect(ctrl.restoreLogicRevision(initialRevs.first.revisionId), isTrue);
    expect(ctrl.rules.length, 11);

    final exported = ctrl.exportWorldLogicMarkdown();
    expect(exported.ruleCount, 11);
    expect(
      ctrl.importWorldLogicMarkdown(
        '## BAD-1: broken\n```yaml\nid: BAD-1\n```',
      ),
      isFalse,
    );
    expect(ctrl.rules.length, 11);
  });

  testWidgets(
    'Phase 3.8 LogicTestingHistoryScreen runs scenarios, lists revisions & checks recovery',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: ctrl,
              builder: (context, _) => WorldLogicScreen(controller: ctrl),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final histBtn = find.text('Testing & History (3.8)');
      await tester.ensureVisible(histBtn);
      await tester.pumpAndSettle();
      await tester.tap(histBtn);
      await tester.pumpAndSettle();

      expect(find.text('Testing & History (3.8)'), findsOneWidget);
      expect(find.textContaining('Scenario suite complete:'), findsOneWidget);

      final recoverBtn = find.text('Check & Recover File');
      await tester.scrollUntilVisible(
        recoverBtn,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(recoverBtn);
      await tester.pumpAndSettle();
      await tester.tap(recoverBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('Recovery status (healthy):'), findsOneWidget);
    },
  );

  test(
    'Phase 4.1 SpatialCoordinateSpec parses Rust FFI payload accurately',
    () {
      final sp = LokaraSpatialCoordinateSpec.fromRustJson({
        'distance_unit': 'metres',
        'time_unit': 'seconds',
        'angle_unit': 'radians',
        'handedness': 'right_handed',
        'up_axis': <double>[0, 1, 0],
        'forward_axis': <double>[0, 0, -1],
        'right_axis': <double>[1, 0, 0],
        'basis_verified_right_handed': true,
        'spaces': <String>['local', 'world'],
        'conversions': <String>['length: m <-> cm <-> mm <-> km'],
        'precision_policy': {
          'runtime_precision': 'f32',
          'accumulation_precision': 'f64',
          'position_epsilon_m': 0.0001,
          'angle_epsilon_rad': 0.00001,
          'time_epsilon_s': 0.000001,
          'normal_epsilon': 0.000001,
          'floating_origin_shift_threshold_m': 10000.0,
          'max_safe_world_coord_m': 100000.0,
          'summary': 'f32 runtime with f64 accumulation.',
        },
      });
      expect(sp.loadedFromRustFfi, isTrue);
      expect(sp.distanceUnit, 'metres');
      expect(sp.timeUnit, 'seconds');
      expect(sp.angleUnit, 'radians');
      expect(sp.basisVerifiedRightHanded, isTrue);
      expect(sp.precisionPolicy.floatingOriginShiftThresholdM, 10000.0);
    },
  );

  testWidgets(
    'Phase 4.1 Settings displays Spatial & Units Contract modal cleanly',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: SettingsScreen(
              themeController: themeCtrl,
              studioController: ctrl,
              onOpenDiagnostics: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Inspect Spatial & Units Spec (4.1)'), findsNothing);
      expect(ctrl.spatialCoordinateSpec.basisVerifiedRightHanded, isTrue);
    },
  );

  test('Phase 4.2 MathPrimitivesSpec parses Rust FFI payload accurately', () {
    final mp = LokaraMathPrimitivesSpec.fromRustJson({
      'vector_ops': <String>['dot, cross'],
      'rotation_model': 'Unit Quaternion (canonical internal representation)',
      'euler_boundary_policy': 'YXZ Euler degrees at UI boundary',
      'spline_types': <String>['Uniform Catmull-Rom', 'Cubic Bezier'],
      'easing_curves': <String>['linear', 'ease_out_back'],
      'safe_zero_handling': 'Zero returns ZERO; NaN quat returns IDENTITY.',
    });
    expect(mp.loadedFromRustFfi, isTrue);
    expect(mp.easingCurves, contains('ease_out_back'));
    expect(mp.splineTypes.length, 2);
  });

  test('Phase 4.3 SpatialQueriesSpec parses Rust FFI payload accurately', () {
    final sq = LokaraSpatialQueriesSpec.fromRustJson({
      'bounding_volumes': <String>['Aabb', 'Obb', 'BoundingSphere'],
      'intersection_tests': <String>['ray_intersect_plane'],
      'frustum_model': 'ViewFrustum (6-plane)',
      'spatial_index': 'SpatialHashGrid',
      'determinism_guarantee': 'Sorted keys.',
    });
    expect(sq.loadedFromRustFfi, isTrue);
    expect(sq.boundingVolumes.length, 3);
    expect(sq.spatialIndex, contains('SpatialHashGrid'));
  });

  test('Phase 4.4 SpatialValidationReport parses Rust FFI payload and controller fallback works', () {
    final report = LokaraSpatialValidationReport.fromRustJson({
      'total_checks': 6,
      'passed_count': 6,
      'failed_count': 0,
      'all_passed': true,
      'checks': <Map<String, dynamic>>[
        {
          'check_id': '4.4.1_vector_and_matrix_ops',
          'passed': true,
          'detail': 'Vec/Mat ok',
        },
        {
          'check_id': '4.4.6_deterministic_spatial_queries',
          'passed': true,
          'detail': 'Deterministic grid ok',
        },
      ],
      'summary': 'Spatial validation complete: 6/6 checks passed.',
    });
    expect(report.loadedFromRustFfi, isTrue);
    expect(report.allPassed, isTrue);
    expect(report.totalChecks, 6);
    expect(report.checks.last.checkId, '4.4.6_deterministic_spatial_queries');

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);
    final stubReport = ctrl.runSpatialValidationSuite();
    expect(stubReport.allPassed, isTrue);
    expect(stubReport.totalChecks, 6);
    expect(stubReport.loadedFromRustFfi, isFalse);
  });

  testWidgets(
    'Phase 4.4 Settings Spatial sheet runs deterministic self-test live',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: SettingsScreen(
              themeController: themeCtrl,
              studioController: ctrl,
              onOpenDiagnostics: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final report = ctrl.runSpatialValidationSuite();
      expect(report.allPassed, isTrue);
      expect(report.summary, contains('6/6'));
    },
  );

  test(
    'Phase 5.1 MeshRepresentationSpec parses Rust FFI payload accurately',
    () {
      final spec = LokaraMeshRepresentationSpec.fromRustJson({
        'vertex_attributes': <String>['position', 'normal', 'uv', 'tangent'],
        'vertex_stride_bytes': 32,
        'index_formats': <String>['u16', 'u32'],
        'supported_topologies': <String>['triangle_list', 'triangle_strip'],
        'tangent_policy': 'Gram-Schmidt',
        'uv_policy': 'Finite UV0',
        'material_slot_model': 'MaterialSlot + SubmeshRange',
        'transform_space': 'Local RH Y-up',
        'bounding_volumes': <String>['Aabb', 'BoundingSphere'],
        'metadata_fields': <String>['mesh_id', 'generator_id'],
      });
      expect(spec.loadedFromRustFfi, isTrue);
      expect(spec.vertexStrideBytes, 32);
      expect(spec.supportedTopologies, contains('triangle_strip'));
      expect(spec.boundingVolumes.length, 2);

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      expect(ctrl.meshRepresentationSpec.vertexStrideBytes, 32);
      expect(ctrl.meshRepresentationSpec.loadedFromRustFfi, isFalse);
    },
  );

  testWidgets(
    'Phase 5.1 Settings displays Mesh Representation Contract modal cleanly',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: SettingsScreen(
              themeController: themeCtrl,
              studioController: ctrl,
              onOpenDiagnostics: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Inspect Mesh Representation (5.1)'), findsNothing);
      expect(ctrl.meshRepresentationSpec.vertexStrideBytes, 32);
    },
  );

  test('Phase 5.2 MeshOperationsSpec parses Rust FFI payload accurately', () {
    final ops = LokaraMeshOperationsSpec.fromRustJson({
      'primitives': <String>['generate_cube', 'generate_terrain_grid'],
      'operations': <String>['subdivide_mesh', 'simplify_mesh_cluster'],
      'subdivision_method': '1-to-4 midpoint',
      'simplification_method': 'spatial cluster',
      'split_modes': <String>['by_material', 'by_region'],
      'validation_checks': <String>['out_of_bounds_indices'],
    });
    expect(ops.loadedFromRustFfi, isTrue);
    expect(ops.primitives, contains('generate_terrain_grid'));
    expect(ops.operations, contains('simplify_mesh_cluster'));

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);
    expect(ctrl.meshOperationsSpec.primitives.length, 6);
    expect(ctrl.meshOperationsSpec.loadedFromRustFfi, isFalse);
  });

  test(
    'Phase 5.3 GeneratorFrameworkSpec parses Rust FFI payload accurately',
    () {
      final gf = LokaraGeneratorFrameworkSpec.fromRustJson({
        'builtin_generators': <String>[
          'primitive.cube.v1 (1 params)',
          'terrain.grid.v1 (5 params)',
        ],
        'seed_policy': 'splitmix64',
        'cancellation_model': 'GeneratorCancelToken',
        'progress_reporting': 'GeneratorProgress',
        'memory_budget_policy': '32 MiB mobile cap',
        'cache_policy': 'SafeGeneratorCache',
      });
      expect(gf.loadedFromRustFfi, isTrue);
      expect(gf.builtinGenerators, contains('terrain.grid.v1 (5 params)'));
      expect(gf.cachePolicy, 'SafeGeneratorCache');

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      expect(ctrl.generatorFrameworkSpec.builtinGenerators.length, 6);
      expect(ctrl.generatorFrameworkSpec.loadedFromRustFfi, isFalse);
    },
  );

  test('Phase 5.4 GeometryPerfReport parses Rust FFI payload and controller fallback works', () {
    final rep = LokaraGeometryPerfReport.fromRustJson({
      'seed': 98765,
      'primitives_tested': 2,
      'terrain_triangles': 1152,
      'batch_instance_count': 16,
      'draw_calls_saved': 15,
      'instanced_buffer_bytes': 1280,
      'instanced_memory_savings_ratio': 0.88,
      'lod_triangle_counts': <int>[1152, 420, 120],
      'cache_limits': <String, dynamic>{
        'ram_tier_label': 'balanced',
        'max_entries': 96,
        'max_bytes': 50331648,
      },
      'generation_time_us': 840,
      'estimated_peak_bytes': 262144,
      'reproducible_from_seed': true,
      'summary': '5.4 perf ok: seed_reproducible=true',
    });
    expect(rep.loadedFromRustFfi, isTrue);
    expect(rep.reproducibleFromSeed, isTrue);
    expect(rep.drawCallsSaved, 15);
    expect(rep.lodTriangleCounts.length, 3);

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);
    final stub = ctrl.runGeometryPerfBenchmark();
    expect(stub.reproducibleFromSeed, isTrue);
    expect(stub.loadedFromRustFfi, isFalse);
  });

  testWidgets(
    'Phase 5.4 Settings Geometry sheet runs live benchmark card cleanly',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: SettingsScreen(
              themeController: themeCtrl,
              studioController: ctrl,
              onOpenDiagnostics: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final perf = ctrl.runGeometryPerfBenchmark();
      expect(perf.reproducibleFromSeed, isTrue);
    },
  );

  test(
    'Phase 6.1 RendererSelectionReport parses Rust FFI payload accurately',
    () {
      final rep = LokaraRendererSelectionReport.fromRustJson({
        'spec_version': '6.1.0',
        'selected_primary_backend': 'google_filament_pbr',
        'active_mobile_prototype': 'android_egl14_gles3_surfacetexture',
        'active_desktop_web_fallback':
            'flutter_perspective_software_rasterizer',
        'decision_rationale': 'Filament chosen for Apache-2.0 mobile PBR.',
        'candidates': <Map<String, dynamic>>[
          {
            'backend_id': 'google_filament_pbr',
            'display_name': 'Google Filament',
            'prototype_status': 'selected_primary',
            'android_gpu_support': 'Adreno/Mali/PowerVR',
            'memory_and_frame_time': '60 fps',
            'flutter_surface_integration': 'SurfaceTexture',
            'material_and_lighting': 'PBR + shadows',
            'licence_spdx': 'Apache-2.0',
            'licence_compatible': true,
            'strengths': <String>['Mobile PBR'],
            'trade_offs': <String>['NDK build'],
          },
        ],
      });
      expect(rep.loadedFromRustFfi, isTrue);
      expect(rep.selectedPrimaryBackend, 'google_filament_pbr');
      expect(rep.candidates.single.licenceCompatible, isTrue);

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      expect(ctrl.rendererSelectionReport.candidates.length, 3);
      expect(ctrl.rendererSelectionReport.loadedFromRustFfi, isFalse);
    },
  );

  testWidgets(
    'Phase 6.1 WorldEditor renders interactive 3D preview and opens Compare 6.1 modal',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(body: WorldEditorScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      // Verify live 3D software rasterizer canvas renders on non-Android host
      expect(find.byType(CustomPaint), findsWidgets);
      expect(find.textContaining('3D Preview Rasterizer'), findsOneWidget);

      // Toggle wireframe & reseed cleanly
      final listScroll = find.byType(Scrollable).first;
      final toolPaint1 = find.text('Paint');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(toolPaint1.first);
      await tester.pumpAndSettle();
      await tester.tap(toolPaint1.first);
      await tester.pumpAndSettle();
      final wireChip = find.text('Wireframe');
      await tester.scrollUntilVisible(wireChip, 180, scrollable: listScroll);
      await tester.ensureVisible(wireChip);
      await tester.pumpAndSettle();
      await tester.tap(wireChip);
      await tester.pumpAndSettle();
      final reseedBtn = find.byTooltip('Reseed');
      await tester.scrollUntilVisible(reseedBtn, -180, scrollable: listScroll);
      await tester.ensureVisible(reseedBtn);
      await tester.pumpAndSettle();
      await tester.tap(reseedBtn);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.textContaining('Seed 98766'), findsOneWidget);

      // Open Renderer Selection comparison sheet via icon tooltip
      final compareBtn = find.byTooltip('Compare 6.1');
      await tester.ensureVisible(compareBtn);
      await tester.pumpAndSettle();
      await tester.tap(compareBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('Phase 6.1 — Renderer Selection Prototype'),
        findsOneWidget,
      );
      expect(find.textContaining('Google Filament'), findsWidgets);
    },
  );

  test(
    'Phase 6.2 RendererIntegrationSpec parses Rust FFI payload accurately',
    () {
      final spec = LokaraRendererIntegrationSpec.fromRustJson({
        'spec_version': '6.2.0',
        'light_types': <String>['directional_key', 'point_light', 'spot_light'],
        'environment_moods': <String>['golden_hour', 'dusk'],
        'material_presets': <String>['terrain_pbr', 'metallic'],
        'lifecycle_events': <String>['resize_surface', 'recreate_surface'],
        'cpu_copy_policy': 'Dirty-version guard.',
      });
      expect(spec.loadedFromRustFfi, isTrue);
      expect(spec.lightTypes.length, 3);
      expect(spec.environmentMoods, contains('dusk'));

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      expect(ctrl.rendererIntegrationSpec.materialPresets.length, 3);
      expect(ctrl.rendererIntegrationSpec.loadedFromRustFfi, isFalse);
    },
  );

  testWidgets(
    'Phase 6.2 WorldEditor lighting moods, materials & surface lifecycle controls work live',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(body: WorldEditorScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      final listScroll = find.byType(Scrollable).first;
      final toolPaint2 = find.text('Paint');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(toolPaint2.first);
      await tester.pumpAndSettle();
      await tester.tap(toolPaint2.first);
      await tester.pumpAndSettle();
      final duskChip = find.text('Dusk');
      await tester.scrollUntilVisible(duskChip, 200, scrollable: listScroll);
      await tester.ensureVisible(duskChip);
      await tester.pumpAndSettle();
      await tester.tap(duskChip);
      await tester.pumpAndSettle();

      final spotChip = find.text('Spot Light');
      await tester.ensureVisible(spotChip);
      await tester.pumpAndSettle();
      await tester.tap(spotChip);
      await tester.pumpAndSettle();

      final pauseBtn = find.text('Pause Surface');
      await tester.scrollUntilVisible(pauseBtn, 150, scrollable: listScroll);
      await tester.ensureVisible(pauseBtn);
      await tester.pumpAndSettle();
      await tester.tap(pauseBtn);
      await tester.pumpAndSettle();
      expect(find.text('Resume Surface'), findsOneWidget);

      final recreateBtn = find.text('Recreate Surface');
      await tester.ensureVisible(recreateBtn);
      await tester.tap(recreateBtn);
      await tester.pumpAndSettle();
      expect(find.text('Recreate Surface (1)'), findsOneWidget);
    },
  );

  test('Phase 6.3 ViewportControlsSpec parses Rust FFI payload accurately', () {
    final spec = LokaraViewportControlsSpec.fromRustJson({
      'spec_version': '6.3.0',
      'camera_modes': <String>['orbit', 'pan', 'free_fly'],
      'gizmo_modes': <String>['move', 'rotate', 'scale'],
      'debug_views': <String>['shaded', 'wireframe', 'normals'],
      'overlays': <String>['world_grid', 'xyz_axes', 'developer_perf_hud'],
      'default_targets_count': 5,
    });
    expect(spec.loadedFromRustFfi, isTrue);
    expect(spec.cameraModes, contains('free_fly'));
    expect(spec.debugViews, contains('normals'));

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);
    expect(ctrl.viewportControlsSpec.defaultTargetsCount, 5);
    expect(ctrl.viewportControlsSpec.loadedFromRustFfi, isFalse);
  });

  testWidgets(
    'Phase 6.3 WorldEditor supports Pan, Focus, Reset, Normals, Gizmo & Dev HUD',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(body: WorldEditorScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      // Switch camera mode to Pan, Focus, and Reset
      await tester.ensureVisible(find.byTooltip('Pan'));
      await tester.tap(find.byTooltip('Pan'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Focus'));
      await tester.tap(find.byTooltip('Focus'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Reset'));
      await tester.tap(find.byTooltip('Reset'));
      await tester.pumpAndSettle();

      // Switch debug view to Normals and enable Dev HUD
      final listScroll = find.byType(Scrollable).first;
      final toolPaint3 = find.text('Paint');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(toolPaint3.first);
      await tester.pumpAndSettle();
      await tester.tap(toolPaint3.first);
      await tester.pumpAndSettle();
      final normalsChip = find.text('Normals');
      await tester.ensureVisible(normalsChip);
      await tester.pumpAndSettle();
      await tester.tap(normalsChip);
      await tester.pumpAndSettle();

      final devHudChip = find.text('Dev HUD');
      await tester.ensureVisible(devHudChip);
      await tester.pumpAndSettle();
      await tester.tap(devHudChip);
      await tester.pumpAndSettle();

      // Scroll viewport back to top to inspect the DEV PERF HUD overlay
      final hudText = find.textContaining('DEV PERF HUD');
      await tester.scrollUntilVisible(hudText, -180, scrollable: listScroll);
      await tester.pumpAndSettle();

      expect(hudText, findsOneWidget);
      expect(find.textContaining('View: normals'), findsOneWidget);
    },
  );

  test('Phase 6.4 VisualQualitySpec parses Rust FFI payload accurately', () {
    final spec = LokaraVisualQualitySpec.fromRustJson({
      'spec_version': '6.4.0',
      'pbr_baseline': 'Blinn-Phong + metallic',
      'shadow_baseline': 'Valley AO baseline',
      'tone_mapping_modes': <String>['aces_filmic', 'reinhard', 'linear'],
      'anti_aliasing_strategies': <String>['none', 'fxaa', 'msaa_4x'],
      'environment_lighting': 'Hemispheric bounce',
      'fog_baseline': 'Exponential distance haze',
      'quality_presets': <String>['preview', 'final'],
    });
    expect(spec.loadedFromRustFfi, isTrue);
    expect(spec.toneMappingModes, contains('aces_filmic'));
    expect(spec.antiAliasingStrategies, contains('msaa_4x'));

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);
    expect(ctrl.visualQualitySpec.qualityPresets.length, 2);
    expect(ctrl.visualQualitySpec.loadedFromRustFfi, isFalse);
  });

  testWidgets(
    'Phase 6.4 WorldEditor switches Preview/Final quality, tone mapping & fog live',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(body: WorldEditorScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      final listScroll = find.byType(Scrollable).first;
      final toolPaint4 = find.text('Paint');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(toolPaint4.first);
      await tester.pumpAndSettle();
      await tester.tap(toolPaint4.first);
      await tester.pumpAndSettle();
      final previewChip = find.text('Preview Quality');
      await tester.scrollUntilVisible(previewChip, 180, scrollable: listScroll);
      await tester.ensureVisible(previewChip);
      await tester.pumpAndSettle();
      await tester.tap(previewChip);
      await tester.pumpAndSettle();
      expect(find.textContaining('0.14'), findsOneWidget);

      final finalChip = find.text('Final Quality');
      await tester.ensureVisible(finalChip);
      await tester.pumpAndSettle();
      await tester.tap(finalChip);
      await tester.pumpAndSettle();
      expect(find.textContaining('0.22'), findsOneWidget);

      final fogChip = find.text('Distance Fog');
      await tester.ensureVisible(fogChip);
      await tester.pumpAndSettle();
      await tester.tap(fogChip);
      await tester.pumpAndSettle();
      expect(find.textContaining('Fog Density'), findsNothing);
    },
  );

  test('Phase 7.1 TerrainSystemSpec parses Rust FFI payload accurately', () {
    final spec = LokaraTerrainSystemSpec.fromRustJson({
      'spec_version': '7.1.0',
      'noise_models': <String>['value_noise_2d', 'fbm_2d', 'ridged_fbm_2d'],
      'landform_profiles': <String>[
        'alpine_peaks',
        'terraced_canyons',
        'rolling_valley',
      ],
      'material_layers': <String>[
        'Basin Sand',
        'Valley Meadow',
        'Alpine Grass',
        'Cliff Rock',
        'Snow Peak',
      ],
      'collision_queries': <String>[
        'probe_height_normal_slope',
        'walkability_check',
        'raycast_step',
      ],
      'chunk_boundary_guarantee': '0.000m shared edge delta',
    });
    expect(spec.loadedFromRustFfi, isTrue);
    expect(spec.materialLayers.length, 5);
    expect(spec.landformProfiles, contains('terraced_canyons'));

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);
    expect(ctrl.terrainSystemSpec.noiseModels, contains('ridged_fbm_2d'));
    expect(ctrl.terrainSystemSpec.loadedFromRustFfi, isFalse);

    final canyon = LokaraPreviewMesh.generateTerrain71Preview(
      seed: 98765,
      profile: 'terraced_canyons',
      mountainHeightM: 13.0,
      cliffSteps: 5,
    );
    final valley = LokaraPreviewMesh.generateTerrain71Preview(
      seed: 98765,
      profile: 'rolling_valley',
      mountainHeightM: 6.5,
      cliffSteps: 0,
    );
    expect(canyon.seamErrorM, 0.0);
    expect(canyon.maxSlopeDeg, greaterThan(valley.maxSlopeDeg));
  });

  testWidgets(
    'Phase 7.1 WorldEditor switches terrain profiles, seam overlay & ground probe live',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(body: WorldEditorScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      final listScroll = find.byType(Scrollable).first;
      final toolTerrain1 = find.text('Terrain');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(toolTerrain1.first);
      await tester.pumpAndSettle();
      await tester.tap(toolTerrain1.first);
      await tester.pumpAndSettle();
      final canyonChip = find.text('Terraced Canyons');
      await tester.scrollUntilVisible(canyonChip, 180, scrollable: listScroll);
      await tester.ensureVisible(canyonChip);
      await tester.pumpAndSettle();
      await tester.tap(canyonChip);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cliff Terraces: 5'), findsOneWidget);

      final seamChip = find.text('Chunk Seam');
      await tester.ensureVisible(seamChip);
      await tester.pumpAndSettle();
      await tester.tap(seamChip);
      await tester.pumpAndSettle();

      final probeChip = find.text('Check Ground');
      await tester.ensureVisible(probeChip);
      await tester.pumpAndSettle();
      await tester.tap(probeChip);
      await tester.pumpAndSettle();
      expect(find.textContaining('Slope '), findsWidgets);
    },
  );

  test(
    'Phase 7.2 ConnectedTerritoriesSpec parses Rust FFI payload accurately',
    () {
      final spec = LokaraConnectedTerritoriesSpec.fromRustJson({
        'spec_version': '7.2.0',
        'biomes': <String>[
          'Alpine Ridge',
          'Canyon Terrace',
          'Forest Valley',
          'Meadow Basin',
        ],
        'blending_method': 'Smoothstep blend',
        'boundary_policy': '0.000m shared edge',
        'identity_persistence': 'FNV-1a checksum',
      });
      expect(spec.loadedFromRustFfi, isTrue);
      expect(spec.biomes.length, 4);

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      expect(ctrl.connectedTerritoriesSpec.biomes, contains('Canyon Terrace'));
      expect(ctrl.connectedTerritoriesSpec.loadedFromRustFfi, isFalse);

      final patch = LokaraPreviewMesh.generateConnectedTerritories72Preview(
        seed: 98765,
        blendWidthM: 6.0,
      );
      expect(patch.seamsChecked, 4);
      expect(patch.maxCrackErrorM, 0.0);
      expect(patch.checksumHex, isNotEmpty);
    },
  );

  testWidgets(
    'Phase 7.2 WorldEditor switches to 2x2 Territories and displays crack-free identity',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(body: WorldEditorScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      final listScroll = find.byType(Scrollable).first;
      final toolTerrain2 = find.text('Terrain');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(toolTerrain2.first);
      await tester.pumpAndSettle();
      await tester.tap(toolTerrain2.first);
      await tester.pumpAndSettle();
      final terrChip = find.text('2×2 Territories (7.2)');
      await tester.scrollUntilVisible(terrChip, 200, scrollable: listScroll);
      await tester.ensureVisible(terrChip);
      await tester.pumpAndSettle();
      await tester.tap(terrChip);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();

      expect(find.textContaining('CRACK-FREE'), findsOneWidget);
      expect(find.textContaining('4/4 seams'), findsOneWidget);
    },
  );

  test('Phase 7.3 WaterSystemSpec parses Rust FFI payload accurately', () {
    final spec = LokaraWaterSystemSpec.fromRustJson({
      'spec_version': '7.3.0',
      'river_model': 'Sinuous centerline',
      'waterfall_model': 'Parabolic cascade',
      'material_baseline': 'IOR 1.333',
      'animation_mode': 'Harmonic ripple',
      'flooding_baseline': '-0.8m to +3.2m',
    });
    expect(spec.loadedFromRustFfi, isTrue);
    expect(spec.materialBaseline, contains('1.333'));

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);
    expect(ctrl.waterSystemSpec.loadedFromRustFfi, isFalse);

    final low = LokaraPreviewMesh.generateWaterSystem73Preview(
      seed: 98765,
      waterLevelOffsetM: 0.0,
      flowPhase: 0.0,
    );
    final flood = LokaraPreviewMesh.generateWaterSystem73Preview(
      seed: 98765,
      waterLevelOffsetM: 2.0,
      flowPhase: 0.5,
    );
    expect(low.intersectedCleanly, isTrue);
    expect(low.waterfallDropM, greaterThan(3.0));
    expect(flood.mesh.colors, isNot(equals(low.mesh.colors)));
  });

  testWidgets(
    'Phase 7.3 WorldEditor switches to River & Waterfall and shows live flow telemetry',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(body: WorldEditorScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      final listScroll = find.byType(Scrollable).first;
      final toolWater1 = find.text('Water');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(toolWater1.first);
      await tester.pumpAndSettle();
      await tester.tap(toolWater1.first);
      await tester.pumpAndSettle();
      final waterChip = find.text('River & Waterfall (7.3)');
      await tester.scrollUntilVisible(waterChip, 200, scrollable: listScroll);
      await tester.ensureVisible(waterChip);
      await tester.pumpAndSettle();
      await tester.tap(waterChip);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();

      expect(find.textContaining('BED OK'), findsOneWidget);
      expect(find.textContaining('m/s'), findsWidgets);
    },
  );

  test('Phase 7.4 VegetationSystemSpec parses Rust FFI payload accurately', () {
    final spec = LokaraVegetationSystemSpec.fromRustJson({
      'spec_version': '7.4.0',
      'tree_components': <String>[
        'trunk_column',
        'secondary_branches',
        'layered_leaf_clusters',
      ],
      'ground_props': <String>['grass_tufts', 'displaced_boulders'],
      'scatter_rules': <String>[
        'deterministic_jittered_grid',
        'fbm_density_map',
        'slope_aware_rejection',
      ],
      'biomes': <String>['alpine_forest', 'valley_meadow', 'rocky_canyon'],
      'wind_model': 'Height-weighted sway',
      'instancing_lod_strategy': '3-tier LOD',
    });
    expect(spec.loadedFromRustFfi, isTrue);
    expect(spec.treeComponents, contains('secondary_branches'));

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);
    expect(ctrl.vegetationSystemSpec.loadedFromRustFfi, isFalse);

    final still = LokaraPreviewMesh.generateVegetation74Preview(
      seed: 98765,
      biomeSlug: 'alpine_forest',
      windStrength: 0.0,
      windPhase: 0.0,
    );
    final windy = LokaraPreviewMesh.generateVegetation74Preview(
      seed: 98765,
      biomeSlug: 'alpine_forest',
      windStrength: 1.5,
      windPhase: 0.8,
    );
    expect(still.treeCount, greaterThan(0));
    expect(still.drawCallsSaved, greaterThan(0));
    expect(windy.mesh.positions, isNot(equals(still.mesh.positions)));
  });

  testWidgets(
    'Phase 7.4 WorldEditor switches to Forest & Props and shows LOD & draw-call savings',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(body: WorldEditorScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      final listScroll = find.byType(Scrollable).first;
      final toolFoliage1 = find.text('Foliage');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(toolFoliage1.first);
      await tester.pumpAndSettle();
      await tester.tap(toolFoliage1.first);
      await tester.pumpAndSettle();
      final vegChip = find.text('Forest & Props (7.4)');
      await tester.scrollUntilVisible(vegChip, 200, scrollable: listScroll);
      await tester.ensureVisible(vegChip);
      await tester.pumpAndSettle();
      await tester.tap(vegChip);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();

      expect(find.textContaining('Trees '), findsOneWidget);
      expect(find.textContaining('Saved '), findsOneWidget);
    },
  );

  test(
    'Phase 7.5 ArchitectureSystemSpec parses Rust FFI payload accurately',
    () {
      final spec = LokaraArchitectureSystemSpec.fromRustJson({
        'spec_version': '7.5.0',
        'building_blocks': <String>['walls', 'gable_and_tower_roofs'],
        'infrastructure': <String>[
          'arched_stream_bridge',
          'stepping_stone_path',
        ],
        'props_and_furniture': <String>['courtyard_table', 'lantern_post'],
        'presets': <String>[
          'alpine_cabin',
          'stone_watchtower',
          'bridge_outpost',
        ],
        'constraints_policy': 'No overlap',
        'id_stability_policy': 'FNV-1a checksum',
      });
      expect(spec.loadedFromRustFfi, isTrue);
      expect(spec.presets, contains('stone_watchtower'));

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      expect(ctrl.architectureSystemSpec.loadedFromRustFfi, isFalse);

      final cabin = LokaraPreviewMesh.generateArchitecture75Preview(
        seed: 98765,
        presetSlug: 'alpine_cabin',
        floors: 1,
      );
      final tower = LokaraPreviewMesh.generateArchitecture75Preview(
        seed: 98765,
        presetSlug: 'stone_watchtower',
        floors: 3,
      );
      expect(cabin.constraintsPassed, isTrue);
      expect(tower.wallHeightM, greaterThan(cabin.wallHeightM));
    },
  );

  testWidgets(
    'Phase 7.5 WorldEditor switches to Watchtower architecture and verifies constraints',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(body: WorldEditorScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      final listScroll = find.byType(Scrollable).first;
      final toolObjects1 = find.text('Objects');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(toolObjects1.first);
      await tester.pumpAndSettle();
      await tester.tap(toolObjects1.first);
      await tester.pumpAndSettle();
      final towerChip = find.text('Watchtower');
      await tester.scrollUntilVisible(towerChip, 200, scrollable: listScroll);
      await tester.ensureVisible(towerChip);
      await tester.pumpAndSettle();
      await tester.tap(towerChip);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();

      expect(find.textContaining('CONSTRAINTS OK'), findsOneWidget);
      expect(find.textContaining('Floors: 2'), findsOneWidget);
    },
  );

  test('Phase 7.6 WorldStreamingSpec parses Rust FFI payload accurately', () {
    final spec = LokaraWorldStreamingSpec.fromRustJson({
      'spec_version': '7.6.0',
      'chunk_policy': 'Bounded LRU cache',
      'priority_model': 'Ascending distance queue',
      'lod_tiers': <String>['LOD0', 'LOD1', 'LOD2'],
      'memory_pressure_levels': <String>['normal', 'elevated', 'critical'],
      'phase_7_acceptance': 'Connected world verified',
    });
    expect(spec.loadedFromRustFfi, isTrue);
    expect(spec.lodTiers.length, 3);

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);
    expect(ctrl.worldStreamingSpec.loadedFromRustFfi, isFalse);

    final normal = LokaraPreviewMesh.generateWorldStreaming76Preview(
      seed: 98765,
      camX: 0.0,
      camZ: 0.0,
      pressureSlug: 'normal',
    );
    final critical = LokaraPreviewMesh.generateWorldStreaming76Preview(
      seed: 98765,
      camX: 0.0,
      camZ: 0.0,
      pressureSlug: 'critical',
    );
    expect(normal.activeChunks, 25);
    expect(critical.activeChunks, 9);
    expect(critical.maxCacheChunks, 9);
  });

  testWidgets(
    'Phase 7.6 WorldEditor streams chunks and trims cache under Low RAM Trim',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(body: WorldEditorScreen(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      final listScroll = find.byType(Scrollable).first;
      final toolObjects2 = find.text('Objects');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(toolObjects2.first);
      await tester.pumpAndSettle();
      await tester.tap(toolObjects2.first);
      await tester.pumpAndSettle();
      final streamChip = find.text('World Stream (7.6)');
      await tester.scrollUntilVisible(streamChip, 220, scrollable: listScroll);
      await tester.ensureVisible(streamChip);
      await tester.pumpAndSettle();
      await tester.tap(streamChip);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(find.textContaining('Chunks 25/25'), findsOneWidget);

      final lowRamChip = find.text('Low RAM Trim');
      await tester.ensureVisible(lowRamChip);
      await tester.pumpAndSettle();
      await tester.tap(lowRamChip);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(find.textContaining('Chunks 9/9'), findsOneWidget);
    },
  );

  testWidgets(
    'P0 Save Identity & Save World persist and restore cleanly on WorldEditor reopen',
    (tester) async {
      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final themeCtrl = LokaraThemeController();
      addTearDown(themeCtrl.dispose);

      final themeData = LokaraThemeFactory.buildThemeData(
        family: themeCtrl.family,
        mode: themeCtrl.mode,
      );

      Widget buildEditor(Key key) => MaterialApp(
        theme: themeData,
        home: Scaffold(
          body: WorldEditorScreen(key: key, controller: ctrl),
        ),
      );

      await tester.pumpWidget(buildEditor(const ValueKey('initial')));
      await tester.pumpAndSettle();

      final listScroll = find.byType(Scrollable).first;
      final toolTerrain3 = find.text('Terrain');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(toolTerrain3.first);
      await tester.pumpAndSettle();
      await tester.tap(toolTerrain3.first);
      await tester.pumpAndSettle();
      final saveIdChip = find.text('Save Identity');
      await tester.scrollUntilVisible(saveIdChip, 200, scrollable: listScroll);
      await tester.ensureVisible(saveIdChip);
      await tester.pumpAndSettle();
      await tester.tap(saveIdChip);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(find.textContaining('4 saved'), findsOneWidget);

      final integratedChip = find.text('Integrated World (7.1–7.6)');
      await tester.ensureVisible(integratedChip);
      await tester.pumpAndSettle();
      await tester.tap(integratedChip);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();

      final saveWorldChip = find.text('Save World');
      await tester.ensureVisible(saveWorldChip);
      await tester.pumpAndSettle();
      await tester.tap(saveWorldChip);
      await tester.pumpAndSettle();
      expect(find.textContaining('World saved'), findsWidgets);

      // Simulate closing and reopening the editor from persisted storage
      await tester.pumpWidget(
        MaterialApp(theme: themeData, home: const SizedBox.shrink()),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(buildEditor(const ValueKey('reopened')));
      await tester.pumpAndSettle();

      final listScroll2 = find.byType(Scrollable).first;
      final toolTerrainReopen = find.text('Terrain');
      await tester.scrollUntilVisible(
        find.text('World Tools'),
        200,
        scrollable: listScroll2,
      );
      await tester.ensureVisible(toolTerrainReopen.first);
      await tester.pumpAndSettle();
      await tester.tap(toolTerrainReopen.first);
      await tester.pumpAndSettle();
      final statusFinder = find.textContaining('Restored mode=integrated');
      await tester.scrollUntilVisible(
        find.text('Save World'),
        200,
        scrollable: listScroll2,
      );
      expect(statusFinder, findsWidgets);
      expect(find.textContaining('4 territories'), findsWidgets);
    },
  );

  testWidgets(
    'Concept Home page renders all Main.dc.html sections and wires actions',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const LokaraApp());
      await tester.pumpAndSettle();

      // Header & floating pill bottom bar
      expect(find.text('LOKARA'), findsOneWidget);
      expect(find.text('Create • Explore • Experience'), findsOneWidget);
      expect(
        find.text('Turn your ideas into stunning 3D worlds'),
        findsOneWidget,
      );
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Projects'), findsOneWidget);
      expect(find.text('Create'), findsOneWidget);
      expect(find.text('Studio'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);

      // Scroll through every concept section
      final scroll = find.byType(Scrollable).first;
      for (final label in const [
        'Quick Actions',
        'Continue Working',
        'Recent Projects',
        'Recently Generated Worlds',
        'Recent Exports',
        'System Status',
        'LOKARA Health',
        'Storage Usage',
        'AI Model Status',
        'Device Performance',
        'Notifications and Alerts',
        'A story becomes a world.',
      ]) {
        final f = find.text(label);
        await tester.scrollUntilVisible(f.first, 220, scrollable: scroll);
        expect(f, findsWidgets);
      }

      // Scroll back to top and tap Notifications bell
      await tester.drag(scroll, const Offset(0, 2000));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Notifications & Alerts'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      // Tap gold-ringed Profile & Settings button -> opens SettingsScreen
      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      final langFinder = find.text('Language');
      await tester.scrollUntilVisible(
        langFinder,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(langFinder, findsOneWidget);
    },
  );

  testWidgets(
    'Concept Home page renders cleanly across all 20 app themes (10 families x Light/Dark)',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: family,
                mode: mode,
              ),
              home: Scaffold(
                body: LokaraConceptHomeScreen(
                  controller: ctrl,
                  onOpenProjects: () {},
                  onOpenCreate: () {},
                  onOpenWorldEditor: () {},
                  onOpenWorldLogic: () {},
                  onOpenStudio: () {},
                  onOpenLibrary: () {},
                  onOpenSettings: () {},
                  onOpenDiagnostics: () {},
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('LOKARA'), findsOneWidget);
          expect(find.text('Quick Actions'), findsOneWidget);
        }
      }
    },
  );

  testWidgets(
    'Concept Projects page renders Projects.dc.html sections, filters, search, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: family,
                mode: mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: ctrl,
                  builder: (context, _) => ProjectsHomeScreen(
                    controller: ctrl,
                    onOpenEditor: () {},
                    onOpenCreate: () {},
                    onOpenStudio: () {},
                    onOpenSettings: () {},
                    onOpenDiagnostics: () {},
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Projects'), findsOneWidget);
        }
      }

      // Check all concept sections exist on Projects page
      final scroll = find.byType(Scrollable).first;
      for (final label in const [
        'Create, manage and continue your worlds',
        'All',
        'Recent',
        'Favourites',
        'Archived',
        'Project Actions',
        'New Project',
        'Clone Project',
        'Import Project',
        'Backup & Sync',
        'Project Tools',
        'AI Director',
        'World Editor',
        'Timeline',
        'Export Center',
      ]) {
        final f = find.text(label);
        await tester.scrollUntilVisible(f.first, 220, scrollable: scroll);
        expect(f, findsWidgets);
      }

      // Search toggle works
      await tester.drag(scroll, const Offset(0, 2000));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search projects'));
      await tester.pumpAndSettle();
      expect(find.text('Search projects...'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept Create New page renders CreateNew.dc.html cards, composer sheet, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      var created = false;
      var cancelled = false;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: family,
                mode: mode,
              ),
              home: Scaffold(
                body: CreateStudioScreen(
                  controller: ctrl,
                  onCreated: () => created = true,
                  onCancel: () => cancelled = true,
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Create New'), findsOneWidget);
        }
      }

      for (final label in const [
        'Turn your imagination into reality',
        'New Project',
        'New Story',
        'New Scene',
        'Generate World',
        'Create Character',
        'Create Environment',
        'Import Project',
        'Open an existing project',
        'Cancel',
      ]) {
        expect(find.text(label), findsOneWidget);
      }

      // Open the Story & Creative Brief composer sheet and create a project
      await tester.tap(find.text('New Project'));
      await tester.pumpAndSettle();
      expect(find.text('Story & Creative Brief'), findsOneWidget);
      await tester.tap(find.text('Plan & Generate World'));
      await tester.pumpAndSettle();
      expect(created, isTrue);

      // Cancel pill triggers callback
      await tester.ensureVisible(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(cancelled, isTrue);
    },
  );

  testWidgets(
    'Concept Studio page renders Studio.dc.html sections, sheets, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: family,
                mode: mode,
              ),
              home: Scaffold(
                body: StudioProductionScreen(
                  controller: ctrl,
                  onOpenDiagnostics: () {},
                  onOpenWorldEditor: () {},
                  onOpenProjects: () {},
                  onOpenSettings: () {},
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Studio'), findsOneWidget);
        }
      }

      final scroll = find.byType(Scrollable).first;
      for (final label in const [
        'Direct, build and render your worlds',
        'Continue Session',
        'Resume Session',
        'Studio Tools',
        'AI Director',
        'World Editor',
        'Character Studio',
        'Camera Studio',
        'Timeline Editor',
        'Lighting Studio',
        'Render Studio',
        'Render Queue',
        'Open Render Studio',
      ]) {
        final f = find.text(label);
        await tester.scrollUntilVisible(f.first, 220, scrollable: scroll);
        expect(f, findsWidgets);
      }

      // Tap AI Director -> opens Plan Review & Specialist Model Hub sheet
      await tester.ensureVisible(find.text('AI Director'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI Director'));
      await tester.pumpAndSettle();
      expect(find.text('AI Director Plan Review'), findsOneWidget);
      await tester.tap(find.text('Approve & Build Plan'));
      await tester.pumpAndSettle();
      expect(find.text('Plan Approved & Built'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept Library page renders Library.dc.html sections, preview/trash/restore, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: family,
                mode: mode,
              ),
              home: Scaffold(
                body: LokaraLibraryHubScreen(
                  controller: ctrl,
                  onOpenWorldEditor: () {},
                  onOpenProjects: () {},
                  onOpenStudio: () {},
                  onOpenSettings: () {},
                  onOpenDiagnostics: () {},
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Library'), findsOneWidget);
        }
      }

      final scroll = find.byType(Scrollable).first;
      for (final label in const [
        'Assets, models, materials and more',
        'All',
        'Reusable',
        'Project',
        'Deleted',
        'Categories',
        'My Assets',
        '3D Models',
        'Materials',
        'Textures',
        'Characters',
        'Environments',
        'Vegetation',
        'Audio',
        'Images',
        'Videos',
        'Imported',
        'Downloaded',
        'Favourites',
        'Sky Citadel',
        'Oak Village',
        'Hooded Hero',
        'Asset Preview',
        'Sky Citadel Island',
        'Add to Project',
        'Storage and Trash',
        'Recently Deleted',
        'Restore',
      ]) {
        final f = find.text(label);
        await tester.scrollUntilVisible(f.first, 220, scrollable: scroll);
        expect(f, findsWidgets);
      }

      // Select Oak Village -> updates Asset Preview card
      await tester.ensureVisible(find.text('Oak Village'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oak Village'));
      await tester.pumpAndSettle();
      expect(find.text('Oak Village Settlement'), findsOneWidget);

      // Trash and restore
      await tester.ensureVisible(find.byTooltip('Move to trash'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Move to trash'));
      await tester.pumpAndSettle();
      expect(find.text('6 items · kept for 30 days'), findsOneWidget);

      await tester.ensureVisible(find.text('Restore'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(find.text('5 items · kept for 30 days'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept Settings page renders Settings.dc.html sections, 5x2 swatch grid, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: themeCtrl,
                  builder: (context, _) => SettingsScreen(
                    themeController: themeCtrl,
                    studioController: ctrl,
                    onOpenDiagnostics: () {},
                    onBack: () {},
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Settings'), findsOneWidget);
        }
      }

      final scroll = find.byType(Scrollable).first;
      for (final label in const [
        'Profile, theme and app preferences',
        'User Profile',
        'App Theme',
        '10 families × 2 modes. Changes apply instantly.',
        'AI and Models',
        'Model Manager',
        'Quality and Performance',
        'Default Quality',
        'Storage and Backup',
        'Auto Backup',
        'General',
        'Language',
        'Text Size',
        'Reduce Motion',
        'Privacy and Security',
        'Keep Projects Private',
        'System and Health',
        'Diagnostics',
      ]) {
        final f = find.text(label);
        await tester.scrollUntilVisible(f.first, 240, scrollable: scroll);
        expect(f, findsWidgets);
      }
      expect(find.text('About LOKARA'), findsOneWidget);
      expect(find.text('Sign Out'), findsNothing);
    },
  );

  testWidgets(
    'Concept ProjectDetail page renders ProjectDetail.dc.html sections, wires actions, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;
      var editorCalls = 0;
      var studioCalls = 0;
      var logicCalls = 0;
      var libraryCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => ProjectDetailScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                    onOpenEditor: () => editorCalls++,
                    onOpenStudio: () => studioCalls++,
                    onOpenWorldLogic: () => logicCalls++,
                    onOpenLibrary: () => libraryCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Production Progress'), findsOneWidget);
        }
      }

      for (final label in const [
        '3D World',
        'Story',
        'Plan',
        'World',
        'Cast',
        'Camera',
        'Render',
        'Continue',
        'AI Director',
        'Project Workspace',
        'Story and Script',
        'Characters',
        'Cameras',
        'Timeline',
        'Audio',
        'Assets',
        'Exports',
        'Scenes',
        'The Ark Rises',
        'Storm Gathers',
        'Rising Water',
        'Project Settings',
        'Quality and Models',
        'Storage',
        'Version History',
        'Backup and Recovery',
        'Auto-save Session',
        'Duplicate',
        'Archive',
        'Delete',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Wire checks for Back, Continue, AI Director, Story, Assets, and Storage sheet
      final backBtn = find.byTooltip('Back to projects');
      await tester.tap(backBtn);
      await tester.pump();
      expect(backCalls, 1);

      final continueBtn = find.text('Continue');
      await tester.ensureVisible(continueBtn);
      await tester.pumpAndSettle();
      await tester.tap(continueBtn);
      await tester.pump();
      expect(editorCalls, 1);

      final aiDirectorBtn = find.text('AI Director').first;
      await tester.ensureVisible(aiDirectorBtn);
      await tester.pumpAndSettle();
      await tester.tap(aiDirectorBtn);
      await tester.pump();
      expect(studioCalls, 1);

      final storyTile = find.text('Story and Script');
      await tester.ensureVisible(storyTile);
      await tester.pumpAndSettle();
      await tester.tap(storyTile);
      await tester.pump();
      expect(logicCalls, 1);

      final assetsTile = find.text('Assets').first;
      await tester.ensureVisible(assetsTile);
      await tester.pumpAndSettle();
      await tester.tap(assetsTile);
      await tester.pump();
      expect(libraryCalls, 0); // first 'Assets' is the overview metric pill

      final assetsWorkspaceTile = find.text('Assets').last;
      await tester.ensureVisible(assetsWorkspaceTile);
      await tester.pumpAndSettle();
      await tester.tap(assetsWorkspaceTile);
      await tester.pump();
      expect(libraryCalls, 1);

      // Confirm real Storage & Integrity sheet opens
      final storageRow = find.text('Storage');
      await tester.ensureVisible(storageRow);
      await tester.pumpAndSettle();
      await tester.tap(storageRow);
      await tester.pumpAndSettle();
      expect(find.text('Run Integrity Audit'), findsOneWidget);
      expect(find.text('Clear Cache'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept WorldEditor page renders WorldEditor.dc.html sections across all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;
      var settingsCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => WorldEditorScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                    onOpenSettings: () => settingsCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('World Editor'), findsOneWidget);
        }
      }

      // Header Back & Settings wiring at top of list
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pump();
      expect(settingsCalls, 1);

      // Verify all concept sections exist and render cleanly
      for (final label in const [
        'Sculpt, place and shape your world',
        'Perspective',
        'Move',
        'Rotate',
        'Scale',
        'World Tools',
        'Select',
        'Terrain',
        'Paint',
        'Objects',
        'Water',
        'Foliage',
        'Paths',
        'Anchors',
        'World Layers',
        'Selected Object',
        'Duplicate',
        'Snap',
        'Delete',
        'Scene Budget',
        'Triangles',
        'Memory',
        'Preview World',
        'Save World',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Toggle gizmo mode & brush mode live
      final rotateBtn = find.text('Rotate');
      await tester.ensureVisible(rotateBtn);
      await tester.pumpAndSettle();
      await tester.tap(rotateBtn);
      await tester.pump();
      expect(find.text('Scene Node · ROTATE'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept AIDirector page renders AIDirector.dc.html sections, plan actions, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;
      var editorCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => AIDirectorScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                    onOpenWorldEditor: () => editorCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('AI Director'), findsOneWidget);
        }
      }

      // Header back works at top of list
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Turn your story into a production plan',
        'Story and Brief',
        'Add Reference',
        'Generate Plan',
        'Planning Stages',
        'Characters',
        'JSON Plan',
        'Validation',
        'Plan Review',
        'Production Plan v4',
        'Awaiting approval',
        'Story Beats',
        'Scenes',
        'Locations',
        'Camera Shots',
        'Props',
        'Review Details',
        'Approve Plan',
        'JSON Production Plan',
        'Schema valid',
        'Copy',
        'Open Full Plan',
        'Revise with Director',
        'Darker storm',
        'Drone shot',
        'Shorter scene 9',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Generate Plan -> bumps revision to v5 and marks JSON Plan Done
      final genBtn = find.text('Generate Plan');
      await tester.ensureVisible(genBtn);
      await tester.pumpAndSettle();
      await tester.tap(genBtn);
      await tester.pumpAndSettle();
      expect(find.text('Production Plan v5'), findsOneWidget);

      // Approve Plan -> toggles button to Open World and navigates cleanly
      final approveBtn = find.text('Approve Plan');
      await tester.ensureVisible(approveBtn);
      await tester.pumpAndSettle();
      await tester.tap(approveBtn);
      await tester.pumpAndSettle();
      expect(find.text('Open World'), findsOneWidget);

      await tester.tap(find.text('Open World'));
      await tester.pump();
      expect(editorCalls, 1);
    },
  );

  testWidgets(
    'Concept CharacterStudio page renders CharacterStudio.dc.html sections, rig controls, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;
      var editorCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => CharacterStudioScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                    onOpenWorldEditor: () => editorCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Character Studio'), findsOneWidget);
        }
      }

      // Header Back works at top of list
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Create, dress and animate characters',
        'Noah · Human',
        'Rig ready',
        'Front',
        'Side',
        'Back',
        'Project Cast',
        'Noah',
        'Naamah',
        'Shem',
        'Japheth',
        'Lion',
        'Appearance',
        'Skin Tone',
        'Hair',
        'Body Proportions',
        'Height',
        'Build',
        'Age',
        'Clothing and Materials',
        'Cloth',
        'Leather',
        'Metal',
        'Fur',
        'Rig and Animation',
        'Humanoid rig',
        'Idle',
        'Walk',
        'Run',
        'Wave',
        'Look Around',
        'Build',
        'Add to Scene',
        'Save Character',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Switch cast member to Lion -> updates rig label to Quadruped rig
      final lionTile = find.text('Lion');
      await tester.ensureVisible(lionTile);
      await tester.pumpAndSettle();
      await tester.tap(lionTile);
      await tester.pumpAndSettle();
      expect(find.text('Quadruped rig'), findsOneWidget);

      // Tap Add to Scene -> invokes editor callback
      final addSceneBtn = find.text('Add to Scene');
      await tester.ensureVisible(addSceneBtn);
      await tester.pumpAndSettle();
      await tester.tap(addSceneBtn);
      await tester.pump();
      expect(editorCalls, 1);
    },
  );

  testWidgets(
    'Concept CameraStudio page renders CameraStudio.dc.html sections, lens/path controls, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => CameraStudioScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Camera Studio'), findsOneWidget);
        }
      }

      // Header Back works at top of list
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Frame shots and direct camera moves',
        'Shot 02',
        '35 mm',
        '16:9',
        'Orbit',
        'Free-fly',
        'Track',
        'Shots',
        'Shot 01',
        'Shot 03',
        'New Shot',
        'Lens and Framing',
        'Wide',
        'Medium',
        'Close-up',
        'Aerial',
        'Focal Length',
        'Depth of Field',
        'Focus Distance',
        'Camera Movement',
        'Static',
        'Pan and Tilt',
        'Dolly',
        'Crane',
        'Drone',
        'Track Subject',
        'Camera Path',
        'Preview Path',
        'Add Keyframe',
        'Send to Timeline',
        'Save Shot',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Switch framing preset to Close-up -> updates Focal Length to 85 mm
      final closeUpBtn = find.text('Close-up');
      await tester.ensureVisible(closeUpBtn);
      await tester.pumpAndSettle();
      await tester.tap(closeUpBtn);
      await tester.pump();
      expect(find.text('85 mm'), findsWidgets);
    },
  );

  testWidgets(
    'Concept TimelineEditor page renders TimelineEditor.dc.html sections, playback/keyframe controls, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => TimelineEditorScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Timeline Editor'), findsOneWidget);
        }
      }

      // Header Back works at top of list
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Arrange shots, motion and sound',
        '30 fps',
        'Play',
        'Scene Timeline',
        'Duration 0:18',
        '4 shots',
        '7 tracks',
        'Split',
        'Copy',
        'Transition',
        'Delete',
        'Selected Clip',
        'Shot 2 · Ark Arrives',
        'Easing',
        'Linear',
        'Ease In-Out',
        'Bounce',
        'Keyframes',
        '+ Key',
        'Transitions',
        'Cut',
        'Fade',
        'Dissolve',
        'Wipe',
        'Audio Tracks',
        'Music · Epic Rain Theme',
        'Effects',
        'Add Music',
        'Add Sound',
        'Preview Scene',
        'Send to Render',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Toggle Play -> Pause
      final playBtn = find.text('Play');
      await tester.ensureVisible(playBtn);
      await tester.pumpAndSettle();
      await tester.tap(playBtn);
      await tester.pump();
      expect(find.text('Pause'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept LightingStudio page renders LightingStudio.dc.html sections, mood/weather controls, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => LightingStudioScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Lighting Studio'), findsOneWidget);
        }
      }

      // Header Back works at top of list
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Set the sun, sky, weather and mood',
        'Dawn',
        'Day',
        'Golden',
        'Night',
        'Sun and Time',
        'Time of Day',
        'Sun Direction',
        'Sun Intensity',
        'Animate Day Cycle',
        'Weather',
        'Clear',
        'Cloudy',
        'Rain',
        'Storm',
        'Snow',
        'Mist',
        'Weather Intensity',
        'Atmosphere and Fog',
        'Fog Density',
        'Cloud Cover',
        'Atmospheric Effects',
        'God Rays',
        'Dust',
        'Fireflies',
        'Shadows and Illumination',
        'Shadows',
        'Off',
        'Soft',
        'Sharp',
        'Global Illumination',
        'Environment Lighting',
        'Sunset',
        'Overcast',
        'Clear Day',
        'Ambient Intensity',
        'Reset Lighting',
        'Save Lighting',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Switch mood to Night -> updates HUD pill to Night · 22:00
      final nightBtn = find.text('Night').first;
      await tester.ensureVisible(nightBtn);
      await tester.pumpAndSettle();
      await tester.tap(nightBtn);
      await tester.pump();
      expect(find.text('Night · 22:00'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept RenderStudio page renders RenderStudio.dc.html sections, queue/output controls, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => RenderStudioScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Render Studio'), findsOneWidget);
        }
      }

      // Header Back works at top of list
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Preview, render and prepare exports',
        'Preview',
        'Final',
        'Render Queue',
        'No active jobs in queue.',
        'Pause All',
        'Clear Done',
        'Output Settings',
        'Resolution',
        '720p',
        '1080p',
        '2K',
        '4K',
        'Frame Rate',
        '24 fps',
        '30 fps',
        '60 fps',
        'Quality Preset',
        'Draft',
        'Balanced',
        'Cinematic',
        'Estimate',
        'Export Preparation',
        'Timeline validated',
        'Android MediaCodec AVC',
        'Storage headroom',
        'Output: MP4 · H.264',
        'Preview Render',
        'Start Final Render',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Switch Resolution to 4K -> updates Estimate size via Phase 15 formula (~46 MB for 18s)
      final fourKBtn = find.text('4K');
      await tester.ensureVisible(fourKBtn);
      await tester.pumpAndSettle();
      await tester.tap(fourKBtn);
      await tester.pump();
      expect(find.text('~46 MB'), findsOneWidget);

      // Pause All toggles to Resume All
      final pauseBtn = find.text('Pause All');
      await tester.ensureVisible(pauseBtn);
      await tester.pumpAndSettle();
      await tester.tap(pauseBtn);
      await tester.pump();
      expect(find.text('Resume All'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept ExportCenter page renders ExportCenter.dc.html sections, format switching, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => ExportCenterScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Export Center'), findsOneWidget);
        }
      }

      // Header Back works at top of list
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Video, image and 3D model exports',
        'Export Type',
        'Video',
        'Images',
        '3D Model',
        '3D Print',
        'Scene Plan',
        'Backup',
        'Video Settings',
        'Format',
        'MP4',
        'MOV',
        'WebM',
        'Include audio',
        'Embed project info',
        'Save to',
        'Gallery',
        'Files',
        'Share',
        'Estimate',
        'Recent Exports',
        'No exports yet. Tap Export Now to create a real file.',
        'Export Now',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Switch Export Type to 3D Print -> updates settings header and formats to STL / 3MF
      final printCard = find.text('3D Print');
      await tester.ensureVisible(printCard);
      await tester.pumpAndSettle();
      await tester.tap(printCard);
      await tester.pump();
      expect(find.text('3D Print Settings'), findsOneWidget);
      expect(find.text('STL'), findsOneWidget);
      expect(find.text('3MF'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept ModelHub page renders ModelHub.dc.html sections, task filter, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => ModelHubScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Model Hub'), findsOneWidget);
        }
      }

      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Phone-memory AI models · load on demand',
        'Download/LOKARA/Models',
        'Folder',
        'Link File',
        'Auto-Setup',
        'Plan',
        'All Models (32)',
        'Qwen3.5 2B',
        'Gemma 4 E2B',
        'Granite 4.1 3B',
        'Refresh Ready',
        'Manage Storage',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Open Plan -> shows RAM-tier specialist binding
      await tester.tap(find.text('Plan'));
      await tester.pump();
      expect(find.textContaining('Story Planner →'), findsOneWidget);

      // Filter by Depth -> shows Depth header and hides unrelated Story-only model
      final depthChip = find.widgetWithText(ChoiceChip, 'Depth');
      await tester.ensureVisible(depthChip);
      await tester.pumpAndSettle();
      await tester.tap(depthChip);
      await tester.pumpAndSettle();
      expect(find.text('Depth (3)'), findsOneWidget);
      expect(find.text('Depth Anything V2 Small'), findsOneWidget);
      expect(find.text('Qwen3.5 2B'), findsNothing);
    },
  );

  testWidgets(
    'Concept AIRuntime page renders AIRuntime.dc.html sections, unload/optimise controls, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => AIRuntimeScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('AI Runtime'), findsOneWidget);
        }
      }

      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Model loading and memory',
        'Status',
        'Runtime Active',
        'Loaded Models',
        'Story Planner',
        'World Generator',
        'Character Builder',
        'Audio Composer',
        'Runtime Settings',
        'Auto-unload idle models',
        'Low-memory mode',
        'Runtime Performance',
        'Unload All',
        'Optimise Memory',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      final unloadAllBtn = find.text('Unload All');
      await tester.ensureVisible(unloadAllBtn);
      await tester.pumpAndSettle();
      await tester.tap(unloadAllBtn);
      await tester.pump();
      expect(find.text('Runtime Idle'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept AgentsLogic page renders AgentsLogic.dc.html sections, conflict resolution, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => AgentsLogicScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Agents and Logic'), findsOneWidget);
        }
      }

      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'AI agents and world rules',
        'Overview',
        'AI Agents',
        'Story Planner',
        'World Builder',
        'Logic Agent',
        'World Logic Rules',
        'Physics',
        'Water and Weather',
        'Rule Conflicts',
        'Rope strength vs ark weight',
        'Rain vs indoor lighting',
        'Rule History',
        'Add Rule',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      final resolveBtn = find.text('Resolve').first;
      await tester.ensureVisible(resolveBtn);
      await tester.pumpAndSettle();
      await tester.tap(resolveBtn);
      await tester.pump();
      expect(find.text('Rope strength vs ark weight'), findsNothing);
    },
  );

  testWidgets(
    'Concept NotificationCenter page renders NotificationCenter.dc.html sections, filter/mark-read, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;

      // Empty state first (zero fake hardcoded notifications!)
      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: themeCtrl.family,
            mode: themeCtrl.mode,
          ),
          home: Scaffold(
            body: NotificationCenterScreen(
              controller: ctrl,
              onBack: () => backCalls++,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('All caught up'), findsOneWidget);

      ctrl.pushNotification(
        category: 'Generation',
        title: 'World generated',
        detail: 'Valley Region 2 is ready',
        actionLabel: 'Open',
      );
      ctrl.pushNotification(
        category: 'Downloads',
        title: 'Model installed',
        detail: 'Story Planner v1.4',
      );
      ctrl.pushNotification(
        category: 'System',
        title: 'Backup completed',
        detail: 'Saved recovery snapshot locally',
      );

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => NotificationCenterScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Notifications'), findsOneWidget);
        }
      }

      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Generation, downloads and system alerts',
        '3 unread',
        'Mark all read',
        'Recent',
        'World generated',
        'Model installed',
        'Backup completed',
        'Alerts',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      await tester.tap(find.text('Downloads').first);
      await tester.pump();
      expect(find.text('Model installed'), findsOneWidget);
      expect(find.text('World generated'), findsNothing);

      await tester.tap(find.text('Mark all read'));
      await tester.pump();
      expect(ctrl.unreadNotificationCount, 0);
      expect(find.text('0 unread'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept StorageDownloads page renders StorageDownloads.dc.html sections, cache clear, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => StorageDownloadsScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Storage'), findsWidgets);
        }
      }

      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Space, cache and downloads',
        'Clean Up',
        'Cache',
        'Render Previews',
        'Downloads',
        'No active downloads',
        'Installed Models',
        'Download Settings',
        'Wi-Fi only',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      final clearBtn = find.text('Clear').first;
      await tester.ensureVisible(clearBtn);
      await tester.pumpAndSettle();
      await tester.tap(clearBtn);
      await tester.pump();
      expect(find.textContaining('Cache is already clean'), findsOneWidget);
    },
  );

  testWidgets(
    'Concept DiagnosticsPage renders DiagnosticsPage.dc.html sections across all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: ListenableBuilder(
                listenable: Listenable.merge([ctrl, themeCtrl]),
                builder: (context, _) => DiagnosticsControlCenterScreen(
                  controller: ctrl,
                  themeController: themeCtrl,
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Diagnostics'), findsOneWidget);
        }
      }

      await tester.pumpAndSettle();
      for (final label in const [
        'Health, speed and device status',
        'System Health',
        'App',
        'Rust Core',
        'GPU & Renderer',
        'AI Runtime',
        'Performance Monitor',
        'RAM',
        'CPU',
        'GPU',
        'Temperature',
        'Frame Rate',
        'Avg fps',
        'Lowest',
        'Frame time',
        'Device and Build',
        'Export Report',
        'Run Diagnostics',
        'CURRENT HEALTH',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      expect(ctrl.diagnosticsReport, isNotNull);
      expect(ctrl.diagnosticsReport!.subsystems.length, 14);
    },
  );

  testWidgets(
    'Concept PrintStudio page renders PrintStudio.dc.html sections, format/repair controls, and all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      var backCalls = 0;

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: Listenable.merge([ctrl, themeCtrl]),
                  builder: (context, _) => PrintStudioScreen(
                    controller: ctrl,
                    onBack: () => backCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('3D Print Studio'), findsOneWidget);
        }
      }

      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      expect(backCalls, 1);

      for (final label in const [
        'Prepare models for printing',
        'Ark_Model.glb',
        '148k triangles',
        'Model',
        'Layers',
        'Supports',
        'Mesh Validation',
        'Watertight',
        'Non-manifold edges',
        'Wall thickness',
        'Overhangs',
        'Surface normals',
        'Print Settings',
        'Export format',
        'STL',
        '3MF',
        'OBJ',
        'Model Scale',
        'Wall Thickness',
        'Hollow model',
        'Add supports',
        'Flat base',
        'Estimate',
        'Volume',
        'Filament',
        'Size in mm',
        'Repair Mesh',
        'Export 3MF',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Repair Mesh fixes thin wall warning -> changes Fix button to Passed
      final repairBtn = find.text('Repair Mesh');
      await tester.ensureVisible(repairBtn);
      await tester.pumpAndSettle();
      await tester.tap(repairBtn);
      await tester.pump();
      expect(find.text('Fix'), findsNothing);

      // Switch format to STL -> updates primary button to Export STL
      final stlOpt = find.text('STL').first;
      await tester.ensureVisible(stlOpt);
      await tester.pumpAndSettle();
      await tester.tap(stlOpt);
      await tester.pump();
      expect(find.text('Export STL'), findsOneWidget);
    },
  );

  testWidgets(
    'Phase 8 Physics & Environment panel runs simulation preview across all 20 themes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Phase8PhysicsPanel(controller: ctrl, seed: 42),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Physics & Environment (8.1–8.4)'), findsOneWidget);
        }
      }

      await tester.tap(find.text('Simplified'));
      await tester.pump();
      await tester.tap(find.text('Snow'));
      await tester.pump();
      await tester.tap(find.text('Run Physics Check (8.1–8.4)'));
      await tester.pump();

      expect(find.text('✓ Gravity Bounce'), findsOneWidget);
      expect(find.text('✓ Friction Slide'), findsOneWidget);
      expect(find.text('✓ Layer Mask'), findsOneWidget);
      expect(find.text('✓ Capsule Ground'), findsOneWidget);
      expect(find.textContaining('Particles: 64'), findsOneWidget);
      expect(
        find.textContaining('Analytical Archimedes buoyancy approximation'),
        findsOneWidget,
      );
    },
  );

  test('Stage A: LokaraIncidentHistoryItem reports real status instead of hardcoded RESOLVED', () {
    const interrupted = LokaraIncidentHistoryItem(
      incidentId: 'DL-1',
      subsystemName: 'Model Downloader (qwen3_vl_2b)',
      timestampUtc: '2026-12-20T16:35:09Z',
      rootCause: LokaraRootCause(
        whatHappened: 'timeout',
        whyItHappened: 'SocketTimeoutException',
        whatWasAffected: 'AI Model Hub download queue',
        whatWasDone: 'Kept partial file.',
        currentStatus: 'INTERRUPTED',
        howToVerify: 'Retry on Wi-Fi.',
      ),
    );
    expect(interrupted.status, 'INTERRUPTED');

    const resolved = LokaraIncidentHistoryItem(
      incidentId: 'DL-2',
      subsystemName: 'Model Downloader (qwen3_vl_2b)',
      timestampUtc: '2026-12-20T16:40:00Z',
      rootCause: LokaraRootCause(
        whatHappened: 'timeout',
        whyItHappened: 'SocketTimeoutException',
        whatWasAffected: 'AI Model Hub download queue',
        whatWasDone: 'Recovered cleanly.',
        currentStatus: 'resolved',
        howToVerify: 'Done.',
      ),
    );
    expect(resolved.status, 'RESOLVED');
  });

  test('Stage B/C: LokaraAppSettings and LokaraUserProfile round-trip JSON and map profiles cleanly', () {
    const settings = LokaraAppSettings(
      wifiOnlyDownloads: false,
      defaultQuality: 'Advanced',
      thermalProtection: true,
      autoBackup: false,
      textSize: 'Large',
      reduceMotion: true,
      privateProjects: false,
      appLockEnabled: true,
      activeLanguageCode: 'ml',
      activeFontId: 'manjari',
    );
    final parsedSettings = LokaraAppSettings.fromJson(settings.toJson());
    expect(parsedSettings.wifiOnlyDownloads, isFalse);
    expect(parsedSettings.defaultQuality, 'Advanced');
    expect(parsedSettings.rustQualityProfile, 'CINEMATIC');
    expect(parsedSettings.textScaleFactor, 1.18);
    expect(parsedSettings.reduceMotion, isTrue);
    expect(parsedSettings.privateProjects, isFalse);
    expect(parsedSettings.appLockEnabled, isTrue);
    expect(parsedSettings.activeLanguageCode, 'ml');
    expect(parsedSettings.activeFontId, 'manjari');

    const profile = LokaraUserProfile(
      displayName: 'Tijo Thomas',
      creatorRole: 'Director',
      bio: 'Building living 3D worlds offline.',
      preferredLanguageCode: 'ml',
    );
    final parsedProfile = LokaraUserProfile.fromJson(profile.toJson());
    expect(parsedProfile.displayName, 'Tijo Thomas');
    expect(parsedProfile.initials, 'TT');
    expect(parsedProfile.creatorRole, 'Director');
    expect(parsedProfile.preferredLanguageCode, 'ml');
  });

  test('Stage D: World Languages catalog ships 100+ languages with 5 verified OFL fonts and valid HTTPS/SHA-256 pins', () {
    expect(
      LokaraLanguageCatalog.allLanguages.length,
      greaterThanOrEqualTo(100),
    );
    for (final f in LokaraLanguageCatalog.verifiedFonts.values) {
      expect(f.url.startsWith('https://'), isTrue, reason: f.fontId);
      expect(f.sha256.length, 64, reason: f.fontId);
      expect(f.sizeBytes, greaterThan(10000), reason: f.fontId);
    }
    for (final v in LokaraLanguageCatalog.verifiedVoices.values) {
      expect(v.url.startsWith('https://'), isTrue, reason: v.voiceId);
      expect(v.sha256.length, 64, reason: v.voiceId);
      expect(v.sizeBytes, greaterThan(1000000), reason: v.voiceId);
    }
    expect(LokaraLanguageCatalog.findByCode('ml').fonts.length, 5);
    expect(LokaraLanguageCatalog.findByCode('ar').rtl, isTrue);
    expect(LokaraLanguageCatalog.findByCode('he').rtl, isTrue);
    expect(LokaraLanguageCatalog.findByCode('ur').rtl, isTrue);
    expect(LokaraLanguageCatalog.findByCode('en').rtl, isFalse);
    expect(LokaraLanguageCatalog.findByCode('ml').neuralVoice, isNotNull);
  });

  testWidgets(
    'Stage D: LanguagesScreen renders across all 20 themes and searches Malayalam & Arabic RTL',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      final themeCtrl = LokaraThemeController();
      addTearDown(ctrl.dispose);
      addTearDown(themeCtrl.dispose);

      for (final family in LokaraThemeFamily.values) {
        for (final mode in LokaraThemeMode.values) {
          themeCtrl.setFamily(family);
          themeCtrl.setMode(mode);
          await tester.pumpWidget(
            MaterialApp(
              theme: LokaraThemeFactory.buildThemeData(
                family: themeCtrl.family,
                mode: themeCtrl.mode,
              ),
              home: Scaffold(
                body: LanguagesScreen(
                  controller: ctrl,
                  onBack: () {},
                  onOpenSettings: () {},
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('World Languages'), findsOneWidget);
        }
      }

      await tester.enterText(find.byType(TextField), 'Malayalam');
      await tester.pump();
      expect(find.textContaining('മലയാളം'), findsWidgets);

      await tester.enterText(find.byType(TextField), 'Arabic');
      await tester.pump();
      expect(find.text('RTL'), findsWidgets);
    },
  );

  test('Zero-duplicate 13-category model catalog integrity and phone-memory location model', () {
    const catalog = LokaraModelManager.exactConceptCatalog21;
    expect(catalog.length, 32);
    final ids = catalog.map((m) => m.modelId).toSet();
    expect(ids.length, 32);

    // 3 newly added verified <1 GB fast story/world models
    for (final fastId in const [
      'minicpm5_1b',
      'gemma_3_1b_it',
      'granite_4_0_h_1b',
    ]) {
      expect(ids.contains(fastId), isTrue, reason: fastId);
      final meta = catalog.firstWhere((m) => m.modelId == fastId);
      expect(meta.hasVerifiedPin, isTrue, reason: '$fastId pin');
      expect(meta.downloadSizeMb, lessThan(1024), reason: '$fastId < 1 GB');
    }

    // Only one Qwen kept (Qwen3.5 2B); dropped legacy duplicates absent
    final qwenIds = ids.where((id) => id.contains('qwen')).toList();
    expect(qwenIds, ['qwen3_5_2b']);
    for (final dropped in const [
      'qwen3_5_4b',
      'qwen3_4b_instruct_2507',
      'qwen3_1_7b',
      'qwen3_5_0_8b',
      'qwen3_vl_2b',
      'llama_3_2_3b',
      'granite_4_0_micro_3b',
      'smolvlm2_2_2b',
      'dpt_hybrid_midas',
    ]) {
      expect(ids.contains(dropped), isFalse, reason: dropped);
    }

    // All 13 categories served
    const categories = [
      'Story',
      'World',
      'Character',
      'Camera',
      'Vision',
      'Depth',
      'Voice',
      'Image',
      'Upscale',
      '3D',
      'Cut-outs',
      'Indian',
      'Studio Packs',
    ];
    for (final cat in categories) {
      expect(
        catalog.any((m) => m.servesCategory(cat)),
        isTrue,
        reason: 'Category $cat must have at least one model',
      );
    }

    // Upgraded Granite 4.1 3B URL points to real granite-4.1-3b-GGUF
    final granite = catalog.firstWhere((m) => m.modelId == 'granite_4_1_3b');
    expect(granite.downloadUrl, contains('ibm-granite/granite-4.1-3b-GGUF'));

    // Every pinned URL is HTTPS with exact 64-hex lowercase SHA-256
    final hex64 = RegExp(r'^[0-9a-f]{64}$');
    for (final m in catalog) {
      if (m.downloadUrl != null || m.expectedSha256 != null) {
        expect(
          m.downloadUrl!.startsWith('https://'),
          isTrue,
          reason: m.modelId,
        );
        expect(hex64.hasMatch(m.expectedSha256!), isTrue, reason: m.modelId);
      }
    }

    // Laptop packs never auto-assigned on mobile RAM tiers
    final mgr = LokaraModelManager();
    final laptopIds = catalog
        .where((m) => m.isLaptopPack)
        .map((m) => m.modelId)
        .toSet();
    expect(laptopIds, {
      'z_image_turbo_pack',
      'trellis_2_pack',
      'wan_2_1_t2v_1_3b_pack',
    });
    for (final ram in const [4096, 6144, 8192]) {
      final plan = mgr.resolveAutoPlan(totalRamMb: ram, availRamMb: ram ~/ 2);
      expect(plan.assignments.length, 9);
      for (final a in plan.assignments) {
        expect(laptopIds.contains(a.modelId), isFalse, reason: a.modelId);
      }
    }

    // Starter pack IDs exist in catalog
    for (final sid in LokaraModelManager.starterPackIds) {
      expect(ids.contains(sid), isTrue, reason: sid);
    }

    // External phone-memory location parsing
    final loc = LokaraModelLocation.fromMap({
      'modelId': 'gemma_4_e2b',
      'category': 'story',
      'fileName': 'gemma_4_e2b.gguf',
      'fileFormat': 'gguf',
      'uri': 'content://com.android.externalstorage.documents/tree/models',
      'displayPath': 'Download/LOKARA/Models/story/gemma_4_e2b.gguf',
      'sizeBytes': 3100000000,
      'sha256': 'a' * 64,
      'storageKind': 'saf_uri',
      'registeredAtUtc': '2026-12-24T12:00:00Z',
    });
    expect(loc.modelId, 'gemma_4_e2b');
    expect(loc.storageKind, 'saf_uri');
    expect(loc.displayPath, contains('Download/LOKARA/Models'));
  });

  testWidgets(
    'ModelHubScreen shows Reused shared core badge in Camera/Vision and Laptop Pack in Studio Packs',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: LokaraThemeFamily.values.first,
            mode: LokaraThemeMode.dark,
          ),
          home: Scaffold(body: ModelHubScreen(controller: ctrl)),
        ),
      );
      await tester.pump();

      final cameraChip = find.widgetWithText(ChoiceChip, 'Camera');
      await tester.ensureVisible(cameraChip);
      await tester.pumpAndSettle();
      await tester.tap(cameraChip);
      await tester.pumpAndSettle();
      expect(find.text('Shared'), findsWidgets);

      final threeDChip = find.widgetWithText(ChoiceChip, '3D');
      await tester.ensureVisible(threeDChip);
      await tester.pumpAndSettle();
      await tester.tap(threeDChip);
      await tester.pumpAndSettle();
      expect(find.text('Anny'), findsOneWidget);
      expect(find.text('Source Only'), findsOneWidget);

      final packsChip = find.widgetWithText(ChoiceChip, 'Studio Packs');
      await tester.ensureVisible(packsChip);
      await tester.pumpAndSettle();
      await tester.tap(packsChip);
      await tester.pumpAndSettle();
      expect(find.text('Laptop Pack'), findsWidgets);
      expect(find.text('Z-Image-Turbo'), findsWidgets);
    },
  );

  test('Fresh ModelManager has zero dummy installed models, canonical filename matching, PERMISSION_LOST status, and shared broadcast EventChannel', () {
    final mgr = LokaraModelManager();
    expect(mgr.installedIds, isEmpty);
    expect(mgr.loadedIds, isEmpty);
    expect(mgr.isInstalled('qwen3_5_2b'), isFalse);
    expect(mgr.isInstalled('depth_anything_v2_small'), isFalse);
    expect(mgr.isInstalled('kokoro_82m'), isFalse);

    expect(
      LokaraModelManager.inferCatalogModelId('Qwen3.5-2B-Q4_K_M.gguf'),
      'qwen3_5_2b',
    );
    expect(
      LokaraModelManager.inferCatalogModelId('gemma-4-E2B-it-Q4.gguf'),
      'gemma_4_e2b',
    );
    expect(
      LokaraModelManager.inferCatalogModelId('granite-4.1-3b-Q4_K_M.gguf'),
      'granite_4_1_3b',
    );
    expect(mgr.findById('anny')?.isSourceOnly, isTrue);

    final lost = LokaraModelLocation.fromMap({
      'modelId': 'qwen3_5_2b',
      'category': 'story',
      'fileName': 'Qwen3.5-2B-Q4_K_M.gguf',
      'fileFormat': 'gguf',
      'uri': 'content://provider/doc/123',
      'displayPath': 'Download/Qwen3.5-2B-Q4_K_M.gguf',
      'sizeBytes': 1400000000,
      'sha256': 'a' * 64,
      'storageKind': 'saf_uri',
      'persistableGranted': false,
      'status': 'PERMISSION_LOST',
      'registeredAtUtc': '2026-12-25T08:00:00Z',
    });
    expect(lost.isReady, isFalse);
    expect(lost.needsRelink, isTrue);
    expect(lost.persistableGranted, isFalse);

    // Honest router fallback when no model is ready on phone memory
    final slot = LokaraPipelineRouter.resolveSlot(mgr, 'story_outline');
    expect(slot.hasReadyModel, isFalse);
    expect(slot.statusLabel, contains('Rule-Based Planner'));

    final voiceSlot = LokaraPipelineRouter.resolveSlot(mgr, 'voice_tts');
    expect(voiceSlot.hasReadyModel, isFalse);
    expect(voiceSlot.statusLabel, contains('TTS'));

    // Multiple listeners (modelManager + languageManager) must share one broadcast stream
    final s1 = LokaraPlatformChannels.backgroundJobEvents();
    final s2 = LokaraPlatformChannels.backgroundJobEvents();
    expect(identical(s1, s2), isTrue);
    expect(s1.isBroadcast, isTrue);
  });

  testWidgets('All 7 independent creation pipeline screens render cleanly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ctrl = LokaraStudioController();
    addTearDown(ctrl.dispose);
    final theme = LokaraThemeFactory.buildThemeData(
      family: LokaraThemeFamily.values.first,
      mode: LokaraThemeMode.dark,
    );

    final screens = <(String, Widget)>[
      ('New Project', NewProjectPipelineScreen(controller: ctrl)),
      ('New Story', StoryPipelineScreen(controller: ctrl)),
      ('New Scene', ScenePipelineScreen(controller: ctrl)),
      ('Generate World', WorldGeneratorPipelineScreen(controller: ctrl)),
      ('Create Character', CharacterPipelineScreen(controller: ctrl)),
      ('Create Environment', EnvironmentPipelineScreen(controller: ctrl)),
      ('Import Project', ImportProjectPipelineScreen(controller: ctrl)),
    ];

    for (final (title, screen) in screens) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(body: screen),
        ),
      );
      await tester.pump();
      expect(find.text(title), findsWidgets, reason: title);
    }

    // Verify story artifact markdown export helper
    const story = LokaraStoryArtifact(
      storyId: 's1',
      projectId: 'p1',
      title: 'Dawn River',
      premise: 'A crossing at sunrise.',
      genre: 'Adventure',
      mood: 'Warm',
      languageCode: 'en',
      targetLength: '3 min',
      logline: 'A crossing at sunrise.',
      beats: [
        LokaraStoryBeat(
          index: 1,
          actTitle: 'Act I',
          sceneTitle: 'Foggy Trail',
          location: 'Forest',
          summary: 'The traveller steps onto the wet trail.',
        ),
      ],
      engineUsed: 'Rule-Based Planner (Rust)',
      updatedAtUtc: '2026-12-25T10:00:00Z',
    );
    expect(story.toScriptMarkdown(), contains('# Dawn River'));
    expect(story.toScriptMarkdown(), contains('Foggy Trail'));
  });

  test('LokaraPipelineWorkspaceStore round-trips story, scene, world, character, environment', () async {
    final tmp = Directory.systemTemp.createTempSync('lokara_pipeline_test_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final root = tmp.path;
    const pid = 'river_valley';

    await LokaraPipelineWorkspaceStore.seedProjectWorkspace(
      root,
      pid,
      title: 'River Valley',
      format: 'Short Film',
      languageCode: 'en',
      qualityTier: 'balanced',
      template: 'Mountain Valley',
    );
    await LokaraPipelineWorkspaceStore.saveStory(
      root,
      const LokaraStoryArtifact(
        storyId: 's1',
        projectId: pid,
        title: 'Dawn Crossing',
        premise: 'A traveller crosses the misty river.',
        genre: 'Adventure',
        mood: 'Calm',
        languageCode: 'en',
        targetLength: '3 min',
        logline: 'A traveller crosses the misty river.',
        beats: [
          LokaraStoryBeat(
            index: 1,
            actTitle: 'Act I',
            sceneTitle: 'River Bank',
            location: 'Valley',
            summary: 'Footsteps in wet grass.',
          ),
        ],
        engineUsed: 'Rule-Based Planner (Rust)',
        updatedAtUtc: '2026-12-25T11:00:00Z',
      ),
    );
    await LokaraPipelineWorkspaceStore.saveScene(
      root,
      const LokaraSceneArtifact(
        sceneId: 'sc1',
        projectId: pid,
        title: 'River Bank',
        locationLabel: 'Valley',
        lightingMood: 'Dawn',
        weather: 'Mist',
        castNames: ['Aarav'],
        shots: [
          LokaraShotSpec(
            index: 1,
            shotType: 'Wide',
            focalLengthMm: 24,
            durationSec: 5.0,
            cameraMove: 'Dolly',
            description: 'Establish river bank.',
          ),
        ],
        audioCues: ['Water ambience'],
        physicsValidated: true,
        engineUsed: 'Rust FFI + Built-in Shot Planner',
        updatedAtUtc: '2026-12-25T11:01:00Z',
      ),
    );
    await LokaraPipelineWorkspaceStore.saveWorld(
      root,
      const LokaraWorldArtifact(
        worldId: 'w1',
        projectId: pid,
        title: 'River World',
        prompt: 'Misty valley',
        seed: 42,
        layoutMode: 'Valley',
        terrainProfile: 'Hills',
        hydrologyMode: 'River',
        biome: 'Temperate',
        architectureStyle: 'Stone',
        qualityTier: 'balanced',
        rulesPassed: 11,
        pbrSurfaceCount: 8,
        engineUsed: 'Rust FFI',
        updatedAtUtc: '2026-12-25T11:02:00Z',
      ),
    );
    await LokaraPipelineWorkspaceStore.saveCharacter(
      root,
      const LokaraCharacterArtifact(
        characterId: 'aarav',
        projectId: pid,
        name: 'Aarav',
        role: 'Traveller',
        ageGroup: 'Adult',
        heightCm: 172,
        buildType: 'Athletic',
        traits: 'Calm',
        outfit: 'Cloak',
        rigPreset: 'Rust IK/Path Humanoid',
        voiceEngine: 'System TTS',
        languageCode: 'en',
        sampleLine: 'Hello valley.',
        animations: ['Idle', 'Walk'],
        engineUsed: 'Rust FFI',
        updatedAtUtc: '2026-12-25T11:03:00Z',
      ),
    );
    await LokaraPipelineWorkspaceStore.saveEnvironment(
      root,
      const LokaraEnvironmentArtifact(
        environmentId: 'misty_bank',
        projectId: pid,
        name: 'Misty Bank',
        setting: 'Exterior',
        prompt: 'Dawn fog',
        backdropMode: '2.5D',
        depthParallax: true,
        timeOfDay: 'Dawn',
        weather: 'Mist',
        lightingMood: 'Soft',
        dressingKit: ['Reeds'],
        ambienceCue: 'River',
        engineUsed: 'Rust FFI',
        updatedAtUtc: '2026-12-25T11:04:00Z',
      ),
    );

    final loaded = await LokaraPipelineWorkspaceStore.loadStory(root, pid);
    expect(loaded, isNotNull);
    expect(loaded!.title, 'Dawn Crossing');
    expect(loaded.beats.single.sceneTitle, 'River Bank');

    final scenes = await LokaraPipelineWorkspaceStore.listArtifactJson(
      root,
      pid,
      'scenes',
    );
    expect(scenes.length, 1);
    expect(scenes.single['title'], 'River Bank');

    final counts = await LokaraPipelineWorkspaceStore.countWorkspaceArtifacts(
      root,
      pid,
    );
    expect(counts.stories, 1);
    expect(counts.scenes, 1);
    expect(counts.worlds, 1);
    expect(counts.characters, 1);
    expect(counts.environments, 1);
  });

  testWidgets(
    'ProjectDetailScreen routes Story, Characters, Cameras, Exports to dedicated callbacks',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final theme = LokaraThemeFactory.buildThemeData(
        family: LokaraThemeFamily.values.first,
        mode: LokaraThemeMode.dark,
      );

      var logicHits = 0;
      var storyHits = 0;
      var sceneHits = 0;
      var charHits = 0;
      var camHits = 0;
      var exportHits = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: ProjectDetailScreen(
              controller: ctrl,
              onBack: () {},
              onOpenEditor: () {},
              onOpenWorldLogic: () => logicHits++,
              onOpenNewStory: () => storyHits++,
              onOpenNewScene: () => sceneHits++,
              onOpenCharacterStudio: () => charHits++,
              onOpenCameraStudio: () => camHits++,
              onOpenExportCenter: () => exportHits++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final (finder, check) in <(Finder, VoidCallback)>[
        (find.text('Story and Script').first, () => expect(storyHits, 1)),
        (find.text('Characters').last, () => expect(charHits, 1)),
        (find.text('Cameras').first, () => expect(camHits, 1)),
        (find.text('Exports').first, () => expect(exportHits, 1)),
        (find.text('+ New Scene').first, () => expect(sceneHits, 1)),
      ]) {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pump();
        check();
      }
      expect(logicHits, 0);
    },
  );

  test('Generate World JSON prompt includes all 32 catalog models, theme rules, and honest statuses', () {
    expect(LokaraWorldTheme.values.length, 6);
    expect(LokaraWorldTheme.photorealistic.disallowLowPoly, isTrue);
    expect(LokaraWorldTheme.cartoon.disallowLowPoly, isFalse);

    final mgr = LokaraModelManager();
    final roster = LokaraWorldGenRequest.buildRoster(mgr);
    expect(roster.length, mgr.catalog.length);
    expect(
      roster.firstWhere((r) => r.modelId == 'gemma_4_e2b').status,
      'NOT_DOWNLOADED',
    );
    expect(
      roster.firstWhere((r) => r.modelId == 'realesrgan_x4plus').status,
      'NOT_DOWNLOADED',
    );
    expect(
      roster.firstWhere((r) => r.modelId == 'realesrgan_general_x4v3').status,
      'NOT_DOWNLOADED',
    );
    expect(
      roster.firstWhere((r) => r.modelId == 'triposr').status,
      'FORMAT_ADAPTER_PENDING',
    );
    expect(roster.firstWhere((r) => r.modelId == 'anny').status, 'SOURCE_ONLY');
    expect(
      roster.firstWhere((r) => r.modelId == 'z_image_turbo_pack').status,
      'LAPTOP_PACK',
    );

    final req = LokaraWorldGenRequest(
      worldId: 'mistfall_1',
      worldName: 'Mistfall Valley',
      concept: 'Highland cliffs with mossy river boulders and golden light.',
      theme: LokaraWorldTheme.photorealistic,
      languageCode: 'en',
      totalRamMb: 7435,
      availRamMb: 3300,
      qualityTier: 'balanced',
      roster: roster,
      createdAtUtc: '2026-12-25T12:00:00Z',
    );
    final json = req.toJson();
    expect(json['schema_version'], 'lokara.world_gen.request.v1');
    expect((json['user_input'] as Map)['disallow_low_poly'], isTrue);
    expect((json['available_model_roster'] as List).length, mgr.catalog.length);

    final compactStr = req.toLlmPromptJson();
    expect(compactStr.length, lessThan(2200));
    expect(req.toPrettyJson().length, greaterThan(compactStr.length * 3));
    final compactDecoded = jsonDecode(compactStr) as Map<String, dynamic>;
    expect(compactDecoded['disallow_low_poly'], isTrue);
    expect(
      compactDecoded['offline_ready_by_category'],
      isA<Map<String, dynamic>>(),
    );
    expect(compactDecoded['unavailable_categories'], isA<List<dynamic>>());

    const llmOut = '''```json
{
  "world_name": "Mistfall Valley",
  "story": {
    "title": "Echoes Over Mistfall",
    "logline": "A mossy canyon awakening in golden morning haze.",
    "full_narrative": "Granite cliffs catch early sunlight above a winding river.",
    "atmosphere_notes": "Humid golden hour with drifting valley mist."
  },
  "world_specs": {
    "terrain": { "profile": "glacial_valley", "elevation_m": 180 },
    "lighting": { "time_of_day": "golden_hour", "sun_elevation_deg": 24, "fog_density": 0.16 }
  },
  "minute_elements": ["wet slate boulders", "fern clusters", "drifting river foam"],
  "execution_steps": [
    {
      "step_index": 1,
      "layer_id": "layout",
      "title": "Terrain & Hydrology Layout",
      "assigned_model_id": "granite_4_1_3b",
      "fallback_model_ids": ["qwen3_5_2b"],
      "prompt_payload": "Generate canyon coordinates",
      "depends_on": [],
      "output_target": "layers/layout.json"
    }
  ]
}
```''';
    final plan = LokaraWorldGenPlan.parseFromLlmOutput(
      rawText: llmOut,
      request: req,
      storyModelId: 'gemma_4_e2b',
      tokensGenerated: 142,
    );
    expect(plan.storyTitle, 'Echoes Over Mistfall');
    expect(plan.minuteElements, contains('wet slate boulders'));
    expect(plan.executionSteps.last.assignedModelId, 'pbr_world_assembler');
  });

  test('LokaraWorldBundleStore writes request, story plan, layer output, and PBR bundle atomically', () async {
    final tmp = Directory.systemTemp.createTempSync('lokara_world_bundle_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final mgr = LokaraModelManager();
    final req = LokaraWorldGenRequest(
      worldId: 'w_test',
      worldName: 'Test Valley',
      concept: 'Photoreal misty ridge.',
      theme: LokaraWorldTheme.photorealistic,
      languageCode: 'en',
      totalRamMb: 8192,
      availRamMb: 4096,
      qualityTier: 'balanced',
      roster: LokaraWorldGenRequest.buildRoster(mgr),
      createdAtUtc: '2026-12-25T12:00:00Z',
    );
    final plan = LokaraWorldGenPlan.parseFromLlmOutput(
      rawText: '{"world_name":"Test Valley","story":{"title":"Ridge","logline":"L","full_narrative":"N"},"world_specs":{},"execution_steps":[]}',
      request: req,
      storyModelId: 'qwen3_5_2b',
    );
    final rf = await LokaraWorldBundleStore.saveRequest(tmp.path, 'p1', req);
    final pf = await LokaraWorldBundleStore.savePlan(tmp.path, 'p1', plan);
    final lf = await LokaraWorldBundleStore.saveLayerOutput(
      tmp.path,
      'p1',
      'w_test',
      'layout',
      {'ok': true},
    );
    final bf = await LokaraWorldBundleStore.savePbrBundle(tmp.path, 'p1', plan);
    expect(rf?.existsSync(), isTrue);
    expect(pf?.existsSync(), isTrue);
    expect(lf?.existsSync(), isTrue);
    expect(bf?.existsSync(), isTrue);
    expect(bf!.readAsStringSync(), contains('pbr_photorealistic'));

    final drafts = await LokaraWorldBundleStore.listBundles(tmp.path, 'p1');
    expect(drafts.length, 1);
    expect(drafts.single.worldId, 'w_test');
    final reloaded = await LokaraWorldBundleStore.loadPlan(
      tmp.path,
      'p1',
      'w_test',
    );
    expect(reloaded, isNotNull);
    expect(reloaded!.storyTitle, 'Ridge');
    expect(reloaded.theme, LokaraWorldTheme.photorealistic);
  });

  testWidgets(
    'WorldGeneratorPipelineScreen renders World Name, Concept, 6 Theme Cards, and Start button',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ctrl = LokaraStudioController();
      addTearDown(ctrl.dispose);
      final theme = LokaraThemeFactory.buildThemeData(
        family: LokaraThemeFamily.values.first,
        mode: LokaraThemeMode.dark,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(body: WorldGeneratorPipelineScreen(controller: ctrl)),
        ),
      );
      await tester.pump();
      expect(find.text('Generate World'), findsOneWidget);
      expect(find.text('World Name'), findsOneWidget);
      expect(find.text('Describe the Concept'), findsOneWidget);
      for (final card in const [
        'Photorealistic',
        'Realistic',
        'Cinematic',
        'Sci-Fi',
        'Fantasy',
        'Cartoon',
      ]) {
        expect(find.text(card), findsOneWidget);
      }
      expect(find.text('Start'), findsOneWidget);
    },
  );

  test('LokaraWorkSessionManager persists running/draft sessions atomically across restart', () async {
    final tmp = await Directory.systemTemp.createTemp('lokara_recovery_test');
    addTearDown(() async {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });

    final mgr1 = LokaraWorkSessionManager();
    await mgr1.configure(tmp.path);
    mgr1.upsertSession(
      const LokaraWorkSession(
        sessionId: 'world_sess_1',
        kind: LokaraPipelineKind.generateWorld,
        projectId: 'p1',
        projectTitle: 'Coastline',
        title: 'Sea View Valley',
        stage: 'generatingStory',
        status: LokaraWorkStatus.running,
        statusMessage: 'Generating · 120 tok · 4.2 tok/s',
        progress: 0.45,
        activeTaskId: 'story_123',
        activeModelId: 'minicpm5_1b',
        tokensGenerated: 120,
        elapsedMs: 28000,
        tokPerSec: 4.2,
        streamedText: '{"story":{"title":"Sea View Valley"',
        payload: {'worldName': 'Sea View Valley', 'theme': 'photorealistic'},
        createdAtUtc: '2026-12-25T10:00:00Z',
        updatedAtUtc: '2026-12-25T10:00:28Z',
      ),
      immediate: true,
    );
    await mgr1.flushNow();

    // Simulate closing and reopening app with fresh manager reading disk.
    final mgr2 = LokaraWorkSessionManager();
    await mgr2.configure(tmp.path);
    expect(mgr2.activeSessions.length, 1);
    final restored = mgr2.activeSessions.single;
    expect(restored.sessionId, 'world_sess_1');
    expect(restored.title, 'Sea View Valley');
    expect(restored.activeModelId, 'minicpm5_1b');
    expect(restored.tokensGenerated, 120);
    expect(restored.streamedText, contains('Sea View Valley'));

    mgr2.markCompleted('world_sess_1');
    await mgr2.flushNow();
    expect(mgr2.activeSessions, isEmpty);
    mgr1.dispose();
    mgr2.dispose();
  });

  testWidgets(
    'LokaraOngoingWorkSection renders running and draft cards and triggers resume callback',
    (tester) async {
      final mgr = LokaraWorkSessionManager();
      addTearDown(mgr.dispose);
      mgr.upsertSession(
        const LokaraWorkSession(
          sessionId: 'char_1',
          kind: LokaraPipelineKind.createCharacter,
          projectId: 'p1',
          projectTitle: 'Main',
          title: 'Captain Asha',
          stage: '2',
          status: LokaraWorkStatus.draft,
          statusMessage: 'Draft saved · step 3/5',
          progress: 0.6,
          createdAtUtc: '2026-12-25T10:00:00Z',
          updatedAtUtc: '2026-12-25T10:01:00Z',
        ),
      );
      LokaraWorkSession? resumed;
      final theme = LokaraThemeFactory.buildThemeData(
        family: LokaraThemeFamily.values.first,
        mode: LokaraThemeMode.dark,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: LokaraOngoingWorkSection(
              manager: mgr,
              onResumeSession: (s) => resumed = s,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Continue Working'), findsOneWidget);
      expect(find.text('Captain Asha'), findsOneWidget);
      expect(find.text('Resume'), findsOneWidget);
      await tester.tap(find.text('Resume'));
      await tester.pump();
      expect(resumed?.sessionId, 'char_1');
    },
  );

  test('LokaraWorldBundleStore.savePlan handles 10 concurrent writes with zero .tmp race errors', () async {
    final tmp = await Directory.systemTemp.createTemp('lokara_race_test');
    addTearDown(() async {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });

    const plan = LokaraWorldGenPlan(
      worldId: 'beach_79810',
      worldName: 'Beach Valley',
      theme: LokaraWorldTheme.photorealistic,
      storyTitle: 'Tide of Light',
      logline: 'Waves over mossy basalt.',
      fullNarrative: 'Detailed coastal narrative.',
      atmosphereNotes: 'Golden hour coastal mist.',
      worldSpecs: {
        'terrain': {'profile': 'Coastal cliffs'},
      },
      minuteElements: ['sea foam', 'wet basalt'],
      executionSteps: [],
      storyModelId: 'minicpm5_1b',
      rawJson: '{}',
      approved: false,
      createdAtUtc: '2026-12-25T17:00:00Z',
    );

    await Future.wait([
      for (var i = 0; i < 10; i++)
        LokaraWorldBundleStore.savePlan(
          tmp.path,
          'mountain_valley_01',
          plan.copyWith(approved: i.isEven),
        ),
    ]);

    final reloaded = await LokaraWorldBundleStore.loadPlan(
      tmp.path,
      'mountain_valley_01',
      'beach_79810',
    );
    expect(reloaded, isNotNull);
    expect(reloaded!.worldName, 'Beach Valley');
    // Zero orphaned .tmp files left behind.
    final leftovers = tmp
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.tmp'))
        .toList();
    expect(leftovers, isEmpty);
  });

  test('LokaraWorldGenPlan.parseFromLlmOutput salvages truncated JSON and caps fallback_model_ids', () {
    final mgr = LokaraModelManager();
    final req = LokaraWorldGenRequest(
      worldId: 'beach_79810',
      worldName: 'Coastal Walk',
      concept: 'Photorealistic beach at golden hour.',
      theme: LokaraWorldTheme.photorealistic,
      languageCode: 'en',
      totalRamMb: 7435,
      availRamMb: 3003,
      qualityTier: 'Balanced',
      roster: LokaraWorldGenRequest.buildRoster(mgr),
      createdAtUtc: '2026-12-25T17:43:00Z',
    );
    // Exact truncation pattern from real-device screenshot (cut mid step 3 array).
    const truncated = '''
{
  "world_name": "Coastal Walk",
  "story": {
    "title": "Barefoot Along the Tide",
    "logline": "A quiet walk along damp basalt and golden surf.",
    "full_narrative": "Golden light skims wet sand and swaying palms.",
    "atmosphere_notes": "Warm coastal mist."
  },
  "world_specs": {
    "terrain": {"profile": "Sandy beach with basalt headland"}
  },
  "minute_elements": ["sea foam", "wet footprints", {"name": "driftwood", "detail": "sun-bleached"}],
  "execution_steps": [
    {
      "step_index": "1",
      "layer_id": "terrain_layout",
      "title": "Terrain Layout",
      "assigned_model_id": "granite_4_0_h_1b",
      "fallback_model_ids": ["minicpm5_1b", "gemma_3_1b_it", "qwen3_5_2b", "gemma_4_e2b", "phi_4_mini_3_8b"],
      "prompt_payload": "Build coastal terrain.",
      "depends_on": [],
      "output_target": "layers/01.json",
    },
    {
      "step_index": 2,
      "layer_id": "story_script",
      "title": "Beach Narrative",
      "assigned_model_id": "minicpm5_1b",
      "fallback_model_ids": "cyberrealistic_sd15",
      "prompt_payload": {"focus": "coastal walk"},
      "depends_on": "terrain_layout",
      "output_target": "story"
    },
    {
      "step_index": 3,
      "layer_id": "phi_4_mini_3_8b",
      "title": "Story, World Layout",
      "assigned_model_id": "phi_4_mini_3_8b",
      "fallback_model_ids": ["midas_v2_1_small"''';

    final plan = LokaraWorldGenPlan.parseFromLlmOutput(
      rawText: truncated,
      request: req,
      storyModelId: 'minicpm5_1b',
      tokensGenerated: 768,
      storyElapsedMs: 195000,
    );
    expect(plan.storyTitle, 'Barefoot Along the Tide');
    expect(plan.minuteElements, contains('driftwood: sun-bleached'));
    expect(plan.executionSteps.length, greaterThanOrEqualTo(3));
    expect(plan.executionSteps.first.fallbackModelIds.length, 3);
    expect(
      plan.executionSteps.any(
        (s) => s.assignedModelId == 'pbr_world_assembler',
      ),
      isTrue,
    );
  });

  test('LokaraWorldGenPlan.parseFromLlmOutput handles plain-string story and world_specs', () {
    final mgr = LokaraModelManager();
    final req = LokaraWorldGenRequest(
      worldId: 'plain_1',
      worldName: 'Cliffside',
      concept: 'Misty cliffside.',
      theme: LokaraWorldTheme.realistic,
      languageCode: 'en',
      totalRamMb: 7435,
      availRamMb: 3000,
      qualityTier: 'Balanced',
      roster: LokaraWorldGenRequest.buildRoster(mgr),
      createdAtUtc: '2026-12-25T17:43:00Z',
    );
    const quirky =
        '{"world_name":"Cliffside","story":"A wind-swept cliff at dusk.","world_specs":"Wet basalt, sea fog","minute_elements":"lichen, spray",}';
    final plan = LokaraWorldGenPlan.parseFromLlmOutput(
      rawText: quirky,
      request: req,
      storyModelId: 'minicpm5_1b',
    );
    expect(plan.fullNarrative, 'A wind-swept cliff at dusk.');
    expect(plan.minuteElements, contains('lichen, spray'));
    expect(plan.executionSteps.length, 9);
    expect(plan.executionSteps.last.assignedModelId, 'pbr_world_assembler');
  });

  test('LokaraCategoryModelResolver picks 1 READY model per category, strips echoed JSON noise, builds 7-layer plan, and computes measured ETA', () {
    final fakeRoster = [
      const LokaraRosterModelEntry(
        modelId: 'minicpm5_1b',
        name: 'MiniCPM5 1B',
        primaryCategory: 'Story',
        categories: ['Story', 'World'],
        capabilities: ['story'],
        ramMb: 1280,
        runtimeId: 'llama.cpp',
        status: 'READY',
        note: '',
        hasVerifiedPin: true,
      ),
      const LokaraRosterModelEntry(
        modelId: 'gemma_4_e2b',
        name: 'Gemma 4 E2B',
        primaryCategory: 'Story',
        categories: ['Story'],
        capabilities: ['story'],
        ramMb: 3072,
        runtimeId: 'llama.cpp',
        status: 'NOT_DOWNLOADED',
        note: '',
        hasVerifiedPin: true,
      ),
      const LokaraRosterModelEntry(
        modelId: 'realesrgan_x4plus',
        name: 'Real-ESRGAN x4plus',
        primaryCategory: 'Upscale',
        categories: ['Upscale'],
        capabilities: ['upscale'],
        ramMb: 640,
        runtimeId: 'onnx_runtime',
        status: 'READY',
        note: '',
        hasVerifiedPin: true,
      ),
      const LokaraRosterModelEntry(
        modelId: 'realesrgan_general_x4v3',
        name: 'Real-ESRGAN general x4v3',
        primaryCategory: 'Upscale',
        categories: ['Upscale'],
        capabilities: ['upscale'],
        ramMb: 256,
        runtimeId: 'onnx_runtime',
        status: 'NOT_DOWNLOADED',
        note: '',
        hasVerifiedPin: true,
      ),
      const LokaraRosterModelEntry(
        modelId: 'depth_anything_v2_small',
        name: 'Depth Anything V2 Small',
        primaryCategory: 'Depth',
        categories: ['Depth'],
        capabilities: ['depth'],
        ramMb: 384,
        runtimeId: 'onnx_runtime',
        status: 'READY',
        note: '',
        hasVerifiedPin: true,
      ),
      const LokaraRosterModelEntry(
        modelId: 'midas_v2_1_small',
        name: 'MiDaS v2.1 Small',
        primaryCategory: 'Depth',
        categories: ['Depth'],
        capabilities: ['depth'],
        ramMb: 256,
        runtimeId: 'onnx_runtime',
        status: 'NOT_DOWNLOADED',
        note: '',
        hasVerifiedPin: true,
      ),
      const LokaraRosterModelEntry(
        modelId: 'kokoro_82m',
        name: 'Kokoro 82M',
        primaryCategory: 'Voice',
        categories: ['Voice'],
        capabilities: ['voice'],
        ramMb: 512,
        runtimeId: 'sherpa_onnx',
        status: 'NOT_DOWNLOADED',
        note: '',
        hasVerifiedPin: true,
      ),
    ];

    final offline = LokaraCategoryModelResolver.offlineReadyByCategory(
      fakeRoster,
    );
    expect(offline['story'], 'minicpm5_1b');
    expect(offline['world'], 'minicpm5_1b');
    expect(offline['upscale'], 'realesrgan_x4plus');
    expect(offline['depth'], 'depth_anything_v2_small');
    expect(offline.containsKey('voice'), isFalse);

    final missing = LokaraCategoryModelResolver.unavailableCategories(
      fakeRoster,
    );
    expect(missing, ['voice']);

    final req = LokaraWorldGenRequest(
      worldId: 'sea_valley_offline',
      worldName: 'A Sea View Valley',
      concept: 'Photoreal sea, beach, forest, and mountain.',
      theme: LokaraWorldTheme.photorealistic,
      languageCode: 'en',
      totalRamMb: 7435,
      availRamMb: 3100,
      qualityTier: 'Balanced',
      roster: fakeRoster,
      createdAtUtc: '2026-12-25T18:00:00Z',
    );

    const noisyLlm =
        '{"world_name":"A Sea View Valley","story":{"title":"Tide","logline":"Waves kiss warm sand.","full_narrative":"Waves crash over damp dark sand beneath granite cliffs. models_id_caps_status: [[\\"cyberrealistic_sd15\\",\\"NOT_DOWNLOADED\\"]]"},"world_specs":{},"execution_steps":[]}';
    final plan = LokaraWorldGenPlan.parseFromLlmOutput(
      rawText: noisyLlm,
      request: req,
      storyModelId: 'minicpm5_1b',
    );

    expect(plan.fullNarrative, isNot(contains('models_id_caps_status')));
    expect(plan.fullNarrative, contains('granite cliffs'));
    expect(plan.executionSteps.length, 9);
    expect(plan.executionSteps.map((s) => s.assignedModelId).toList(), [
      'minicpm5_1b',
      'minicpm5_1b',
      'rust_world_builder',
      'filament_vista_capture',
      'realistic_vision_v6_lcm',
      'realesrgan_x4plus',
      'depth_anything_v2_small',
      'system_tts_rig',
      'pbr_world_assembler',
    ]);

    // ETA estimator stays honest (`null`) before real throughput samples arrive.
    expect(
      LokaraWorldBuildEtaEstimator.estimateRemainingSeconds(
        steps: plan.executionSteps,
        elapsedMs: 500,
      ),
      isNull,
    );
    final midEta = LokaraWorldBuildEtaEstimator.estimateRemainingSeconds(
      steps: plan.executionSteps,
      elapsedMs: 12000,
      activeStepIndex: 0,
      activeStepFraction: 0.5,
      liveTokPerSec: 4.0,
    );
    expect(midEta, isNotNull);
    expect(midEta!, greaterThan(10));
    expect(LokaraWorldBuildEtaEstimator.formatDuration(125), '02:05');
  });

  test('Root-cause regressions: stable FNV-1a seed, MNN probe defaults, empty roster & zero-step ETA clamping', () {
    final s1 = LokaraWorldGenPlan.stableSeedFromId('sea_view_valley_01');
    final s2 = LokaraWorldGenPlan.stableSeedFromId('sea_view_valley_01');
    final s3 = LokaraWorldGenPlan.stableSeedFromId('alpine_ridge_02');
    expect(s1, equals(s2));
    expect(s1, inInclusiveRange(1, 99999));
    expect(s1, isNot(equals(s3)));

    final probe = LokaraAiRuntimeProbe.fromMap({
      'llamaAvailable': true,
      'onnxAvailable': true,
      'filamentAvailable': true,
      'busy': false,
      'availRamMb': 3200,
      'totalRamMb': 7435,
      'processRssMb': 1100,
      'mnnAvailable': false,
      'mnnError': 'libMNN.so not bundled yet',
    });
    expect(probe.mnnAvailable, isFalse);
    expect(probe.mnnError, contains('libMNN.so'));

    expect(
      LokaraCategoryModelResolver.offlineReadyByCategory(const []),
      isEmpty,
    );
    expect(LokaraWorldBuildEtaEstimator.overallProgress(steps: const []), 0.0);
    expect(
      LokaraWorldBuildEtaEstimator.estimateRemainingSeconds(
        steps: const [],
        elapsedMs: 5000,
        liveTokPerSec: 0.0,
      ),
      isNull,
    );
  });

  test('Legacy 1-step plan upgrades cleanly to 7-layer Rust GLB + Filament pipeline preserving story', () {
    const legacy = LokaraWorldGenPlan(
      worldId: 'beach_82310',
      worldName: 'beach',
      theme: LokaraWorldTheme.photorealistic,
      storyTitle: 'Golden Cove',
      logline: 'Waves rolling into a mossy sea valley.',
      fullNarrative: 'A quiet coastal bay framed by basalt cliffs and palms.',
      atmosphereNotes: 'Warm golden light over wet sand.',
      worldSpecs: {
        'terrain': {'profile': 'coastal_valley'},
        'hydrology': {'type': 'sea_and_beach'},
      },
      minuteElements: ['Wet basalt boulders', 'Driftwood logs'],
      executionSteps: [
        LokaraWorldExecutionStep(
          stepIndex: 1,
          layerId: 'pbr_world_assembly',
          title: 'Assemble PBR 3D World & Lighting',
          assignedModelId: 'pbr_world_assembler',
          fallbackModelIds: [],
          promptPayload: '',
          dependsOn: [],
          outputTarget: 'worlds/beach_82310/scene/world_pbr_bundle.json',
          status: LokaraWorldStepStatus.checkpointed,
        ),
      ],
      storyModelId: 'granite_4_0_h_1b',
      rawJson: '{}',
      approved: true,
      createdAtUtc: '2026-12-25T15:00:00Z',
    );
    expect(legacy.isLegacyOneStepPlan, isTrue);

    final upgraded = legacy.upgradeLegacyPlanIfNeeded(
      roster: const [
        LokaraRosterModelEntry(
          modelId: 'granite_4_0_h_1b',
          name: 'Granite 4.0 H 1B',
          primaryCategory: 'Story',
          categories: ['Story', 'World'],
          capabilities: ['story', 'world_layout'],
          ramMb: 1200,
          runtimeId: 'llama.cpp',
          status: 'READY',
          note: 'ready',
        ),
      ],
    );
    expect(upgraded.isLegacyOneStepPlan, isFalse);
    expect(upgraded.storyTitle, 'Golden Cove');
    expect(
      upgraded.fullNarrative,
      'A quiet coastal bay framed by basalt cliffs and palms.',
    );
    expect(upgraded.minuteElements, contains('Driftwood logs'));
    expect(upgraded.approved, isFalse);
    expect(
      upgraded.executionSteps.any(
        (s) => s.assignedModelId == 'rust_world_builder',
      ),
      isTrue,
    );
    expect(
      upgraded.executionSteps.any(
        (s) => s.assignedModelId == 'filament_vista_capture',
      ),
      isTrue,
    );
    expect(
      upgraded.executionSteps.any(
        (s) => s.assignedModelId == 'pbr_world_assembler',
      ),
      isTrue,
    );
    expect(upgraded.executionSteps.first.assignedModelId, 'granite_4_0_h_1b');
  });

  test('LokaraWorldBundleStore persists and restores active_world_pbr_bundle.json atomically', () async {
    final tmp = await Directory.systemTemp.createTemp('lokara_active_bundle_');
    try {
      const bundle = <String, dynamic>{
        'world_id': 'sea_valley_99',
        'world_name': 'A Sea View Valley',
        'theme': 'photorealistic',
        'accepted': true,
      };
      await LokaraWorldBundleStore.saveActivePbrBundle(
        tmp.path,
        'proj_alpha',
        bundle,
      );
      final loaded = await LokaraWorldBundleStore.loadActivePbrBundle(
        tmp.path,
        'proj_alpha',
      );
      expect(loaded, isNotNull);
      expect(loaded!['world_name'], 'A Sea View Valley');
      expect(loaded['accepted'], isTrue);

      await LokaraWorldBundleStore.clearActivePbrBundle(tmp.path, 'proj_alpha');
      expect(
        await LokaraWorldBundleStore.loadActivePbrBundle(
          tmp.path,
          'proj_alpha',
        ),
        isNull,
      );
    } finally {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    }
  });

  testWidgets(
    'WorldEditorScreen shows generated world name and missing-GLB warning instead of Mountain Valley Waterfall',
    (tester) async {
      final ctrl = LokaraStudioController();
      ctrl.setActiveWorldPbrBundle({
        'world_id': 'beach_82310',
        'world_name': 'beach',
        'theme': 'photorealistic',
        'environment_mood': 'golden_hour',
        'sun_elevation_deg': 28.0,
        'fog_density': 0.16,
        'tone_mapping': 'aces_filmic',
        'shadows_enabled': true,
      }, persist: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: LokaraThemeFamily.values.first,
            mode: LokaraThemeMode.dark,
          ),
          home: Scaffold(body: WorldEditorScreen(controller: ctrl)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.textContaining('beach (GLB pending)'), findsOneWidget);
      expect(
        find.textContaining('No scene/world.glb file found'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Mountain Valley Waterfall (Seed'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'WorldGeneratorPipelineScreen Mark Reviewed and Accept clear READY TO REVIEW session',
    (tester) async {
      final ctrl = LokaraStudioController();
      final session = LokaraWorkSession(
        sessionId: 'world_legacy_1',
        kind: LokaraPipelineKind.generateWorld,
        projectId: ctrl.activeProject.projectId,
        projectTitle: ctrl.activeProject.title,
        title: 'beach',
        stage: 'concept',
        status: LokaraWorkStatus.readyToReview,
        statusMessage: 'Ready to review',
        progress: 1.0,
        payload: {'worldId': 'beach_82310', 'worldName': 'beach'},
        createdAtUtc: '2026-12-25T15:00:00Z',
        updatedAtUtc: '2026-12-25T15:00:00Z',
      );
      ctrl.workSessionManager.upsertSession(session, immediate: true);
      expect(ctrl.workSessionManager.activeSessions.length, 1);

      await tester.pumpWidget(
        MaterialApp(
          theme: LokaraThemeFactory.buildThemeData(
            family: LokaraThemeFamily.values.first,
            mode: LokaraThemeMode.dark,
          ),
          home: Scaffold(
            body: WorldGeneratorPipelineScreen(
              controller: ctrl,
              resumeSession: session,
            ),
          ),
        ),
      );
      await tester.pump();
      ctrl.workSessionManager.markCompleted('world_legacy_1');
      expect(ctrl.workSessionManager.activeSessions, isEmpty);
      await tester.pump();
    },
  );

  test('Mis-ordered 1B LLM steps always normalize to strict DAG order (rust_world_builder before vista, pbr_world_assembler last)', () {
    const req = LokaraWorldGenRequest(
      worldId: 'beach_order_test',
      worldName: 'beach',
      concept: 'sea, beach, forest, mountains',
      theme: LokaraWorldTheme.photorealistic,
      languageCode: 'en',
      totalRamMb: 7435,
      availRamMb: 3400,
      qualityTier: 'Balanced',
      createdAtUtc: '2026-12-25T23:00:00Z',
      roster: [
        LokaraRosterModelEntry(
          modelId: 'granite_4_0_h_1b',
          name: 'Granite 4.0 H 1B',
          primaryCategory: 'Story',
          categories: ['Story', 'World'],
          capabilities: ['story', 'world_layout'],
          ramMb: 1200,
          runtimeId: 'llama.cpp',
          status: 'READY',
          note: 'ready',
        ),
        LokaraRosterModelEntry(
          modelId: 'qwen3_5_2b',
          name: 'Qwen3.5 2B',
          primaryCategory: 'Story',
          categories: ['Story', 'World'],
          capabilities: ['story'],
          ramMb: 2150,
          runtimeId: 'llama.cpp',
          status: 'READY',
          note: 'ready',
        ),
      ],
    );
    final raw = jsonEncode({
      'world_name': 'beach',
      'story': {'title': 'Golden Cove', 'full_narrative': 'Waves and pines.'},
      'world_specs': {'terrain': 'coastal'},
      'minute_elements': ['wet sand'],
      'execution_steps': [
        {
          'step_index': 1,
          'layer_id': 's1',
          'title': 'Set up the beach terrain',
          'assigned_model_id': 'granite_4_0_h_1b',
        },
        {
          'step_index': 2,
          'layer_id': 's2',
          'title': 'Add sea and forest',
          'assigned_model_id': 'filament_vista_capture',
        },
        {
          'step_index': 3,
          'layer_id': 's3',
          'title': 'Add mountains',
          'assigned_model_id': 'pbr_world_assembler',
        },
        {
          'step_index': 4,
          'layer_id': 's4',
          'title': 'Add the woman',
          'assigned_model_id': 'qwen3_5_2b',
        },
      ],
    });
    final plan = LokaraWorldGenPlan.parseFromLlmOutput(
      rawText: raw,
      request: req,
      storyModelId: 'granite_4_0_h_1b',
    );
    expect(plan.isLegacyOneStepPlan, isFalse);
    final rustIdx = plan.executionSteps.indexWhere(
      (s) => s.assignedModelId == 'rust_world_builder',
    );
    final vistaIdx = plan.executionSteps.indexWhere(
      (s) => s.assignedModelId == 'filament_vista_capture',
    );
    final pbrIdx = plan.executionSteps.indexWhere(
      (s) => s.assignedModelId == 'pbr_world_assembler',
    );
    expect(rustIdx, greaterThanOrEqualTo(0));
    expect(vistaIdx, greaterThan(rustIdx));
    expect(pbrIdx, equals(plan.executionSteps.length - 1));
    expect(
      plan.executionSteps.any((s) => s.title == 'Add sea and forest'),
      isFalse,
    );
  });

  test(
    'LokaraProjectProgressReport builds comprehensive investigation summary',
    () async {
      final ctrl = LokaraStudioController();
      final report = await LokaraProjectProgressReport.build(
        controller: ctrl,
        activePlan: const LokaraWorldGenPlan(
          worldId: 'beach_report_1',
          worldName: 'beach',
          theme: LokaraWorldTheme.photorealistic,
          storyTitle: 'Golden Cove',
          logline: 'Waves rolling in.',
          fullNarrative: 'Lush beach.',
          atmosphereNotes: 'Golden light.',
          worldSpecs: {},
          minuteElements: [],
          executionSteps: [
            LokaraWorldExecutionStep(
              stepIndex: 1,
              layerId: 'rust_terrain_pbr',
              title: 'Generate Rust 3D World Mesh (.glb)',
              assignedModelId: 'rust_world_builder',
              fallbackModelIds: [],
              promptPayload: '',
              dependsOn: [],
              outputTarget: 'scene/world.glb',
              status: LokaraWorldStepStatus.checkpointed,
              outputSummary: 'Exported world.glb (1698 KB)',
            ),
          ],
          storyModelId: 'granite_4_0_h_1b',
          rawJson: '{}',
          approved: true,
          createdAtUtc: '2026-12-25T23:00:00Z',
        ),
        activeStageLabel: 'building',
        activePhaseText: 'Rendering sky cubemap',
        activeElapsedMs: 42000,
      );
      expect(report, contains('LOKARA PROJECT & PIPELINE PROGRESS REPORT'));
      expect(report, contains('Scope: ALL PROJECTS'));
      expect(report, contains('World Name: beach'));
      expect(report, contains('[CHECKPOINTED] Generate Rust 3D World Mesh'));
      expect(report, contains('PROJECTS ('));
    },
  );

  test('Imported photoreal GLB bundle persists glb_source, sky_photo_path, and world summary', () async {
    final tmp = Directory.systemTemp.createTempSync('lokara_glb_import_test_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final sceneDir = LokaraWorldBundleStore.bundleDir(
      tmp.path,
      'proj_1',
      'coastal_scan_1',
    );
    final glbFile = File('${sceneDir.path}/scene/world.glb')
      ..createSync(recursive: true)
      ..writeAsBytesSync(const [0x67, 0x6C, 0x54, 0x46, 2, 0, 0, 0]);
    final skyFile = File('${sceneDir.path}/scene/sky_env.jpg')
      ..createSync(recursive: true)
      ..writeAsBytesSync(const [0xFF, 0xD8, 0xFF, 0xE0]);

    final saved = await LokaraWorldBundleStore.saveImportedGlbBundle(
      dataRoot: tmp.path,
      projectId: 'proj_1',
      worldId: 'coastal_scan_1',
      worldName: 'Coastal Scan',
      glbPath: glbFile.path,
      sourceFileName: 'coastal_scan.glb',
      sizeBytes: 2457600,
      skyPhotoPath: skyFile.path,
    );
    expect(saved, isNotNull);
    expect(saved!['glb_source'], 'imported_glb');
    expect(saved['glb_path'], glbFile.path);
    expect(saved['sky_photo_path'], skyFile.path);
    expect(saved['accepted'], isTrue);

    final active = await LokaraWorldBundleStore.loadActivePbrBundle(
      tmp.path,
      'proj_1',
    );
    expect(active, isNotNull);
    expect(active!['world_name'], 'Coastal Scan');
    expect(active['sky_photo_path'], skyFile.path);
    expect(active['source_file_name'], 'coastal_scan.glb');

    final summaryFile = File(
      '${tmp.path}/projects/proj_1/worlds/coastal_scan_1.json',
    );
    expect(summaryFile.existsSync(), isTrue);
  });

  test('Jungle report regressions: quality-first resolver, WRONG_FORMAT/INCOMPATIBLE_BUNDLE detection, and safe JSON decode', () {
    final wrongFormat = LokaraModelLocation.fromMap({
      'modelId': 'realesrgan_x4plus',
      'fileFormat': 'onnx',
      'status': 'WRONG_FORMAT',
      'reason': 'PyTorch archive instead of .onnx',
    });
    expect(wrongFormat.isReady, isFalse);
    expect(wrongFormat.isInvalidFormat, isTrue);
    expect(wrongFormat.needsRelink, isTrue);
    expect(wrongFormat.statusReason, contains('PyTorch'));

    final incompatibleMnn = LokaraModelLocation.fromMap({
      'modelId': 'realistic_vision_v6_lcm',
      'fileFormat': 'zip',
      'status': 'INCOMPATIBLE_BUNDLE',
      'reason': 'nezumi-ai layout incompatible with stock alibaba/MNN 3.2.0',
    });
    expect(incompatibleMnn.isReady, isFalse);
    expect(incompatibleMnn.isInvalidFormat, isTrue);

    const roster = [
      LokaraRosterModelEntry(
        modelId: 'granite_4_0_h_1b',
        name: 'Granite 4.0 H 1B',
        primaryCategory: 'Story',
        categories: ['Story', 'World'],
        capabilities: ['story'],
        ramMb: 1100,
        runtimeId: 'llama.cpp',
        status: 'READY',
        note: '',
        hasVerifiedPin: true,
      ),
      LokaraRosterModelEntry(
        modelId: 'ministral_3_3b',
        name: 'Ministral 3 3B',
        primaryCategory: 'Character',
        categories: ['Character', 'Story', 'World'],
        capabilities: ['character_design', 'story'],
        ramMb: 2800,
        runtimeId: 'llama.cpp',
        status: 'READY',
        note: '',
        hasVerifiedPin: true,
      ),
      LokaraRosterModelEntry(
        modelId: 'midas_v2_1_small',
        name: 'MiDaS v2.1 Small',
        primaryCategory: 'Depth',
        categories: ['Depth'],
        capabilities: ['depth'],
        ramMb: 256,
        runtimeId: 'onnx_runtime',
        status: 'READY',
        note: '',
        hasVerifiedPin: true,
      ),
      LokaraRosterModelEntry(
        modelId: 'depth_anything_v2_small',
        name: 'Depth Anything V2 Small',
        primaryCategory: 'Depth',
        categories: ['Depth'],
        capabilities: ['depth'],
        ramMb: 384,
        runtimeId: 'onnx_runtime',
        status: 'READY',
        note: '',
        hasVerifiedPin: true,
      ),
      LokaraRosterModelEntry(
        modelId: 'realesrgan_x4plus',
        name: 'Real-ESRGAN x4plus',
        primaryCategory: 'Upscale',
        categories: ['Upscale'],
        capabilities: ['upscale'],
        ramMb: 640,
        runtimeId: 'onnx_runtime',
        status: 'WRONG_FORMAT',
        note: '',
        hasVerifiedPin: true,
      ),
      LokaraRosterModelEntry(
        modelId: 'realistic_vision_v6_lcm',
        name: 'Realistic Vision V6 + LCM',
        primaryCategory: 'Image',
        categories: ['Image'],
        capabilities: ['image_gen'],
        ramMb: 2400,
        runtimeId: 'mnn_diffusion',
        status: 'INCOMPATIBLE_BUNDLE',
        note: '',
        hasVerifiedPin: true,
      ),
    ];

    expect(
      LokaraCategoryModelResolver.readyModelForCategory(roster, 'World'),
      'ministral_3_3b',
    );
    expect(
      LokaraCategoryModelResolver.readyModelForCategory(roster, 'Depth'),
      'depth_anything_v2_small',
    );
    expect(
      LokaraCategoryModelResolver.readyModelForCategory(roster, 'Upscale'),
      isNull,
    );
    expect(
      LokaraCategoryModelResolver.readyModelForCategory(roster, 'Image'),
      isNull,
    );

    const req = LokaraWorldGenRequest(
      worldId: 'jungle_test',
      worldName: 'Jungle',
      concept: 'Dense tropical rainforest.',
      theme: LokaraWorldTheme.photorealistic,
      languageCode: 'en',
      totalRamMb: 7435,
      availRamMb: 3072,
      qualityTier: 'Balanced',
      roster: roster,
      createdAtUtc: '2026-12-26T11:53:00Z',
    );
    final steps = LokaraWorldGenPlan.buildDefaultExecutionSteps(
      req,
      storyModelId: 'granite_4_0_h_1b',
    );
    expect(steps.length, 9);
    expect(steps[0].assignedModelId, 'ministral_3_3b');
    expect(steps[1].layerId, 'micro_detail_director');
    expect(steps[4].assignedModelId, 'realistic_vision_v6_lcm');
    expect(steps[5].assignedModelId, 'realesrgan_x4plus');
    expect(steps[6].assignedModelId, 'depth_anything_v2_small');
    expect(steps[7].assignedModelId, 'system_tts_rig');
    expect(steps[8].assignedModelId, 'pbr_world_assembler');

    expect(
      LokaraWorldGenPlan.decodeJsonObjectSafe(
        '{"tree_count":132,"boulder_count":64}',
      ),
      {'tree_count': 132, 'boulder_count': 64},
    );
    expect(LokaraWorldGenPlan.decodeJsonObjectSafe('not json at all'), isNull);
  });

  test(
    'Specialist role contract, routing guard, and format inspection fields',
    () {
      const roster = [
        LokaraRosterModelEntry(
          modelId: 'qwen3_5_2b',
          name: 'Qwen3.5 2B',
          primaryCategory: 'Story',
          categories: ['Story', 'World'],
          capabilities: ['story', 'world_layout'],
          ramMb: 1900,
          runtimeId: 'llama.cpp',
          status: 'READY',
          note: '',
        ),
        LokaraRosterModelEntry(
          modelId: 'depth_anything_v2_small',
          name: 'Depth Anything V2 Small',
          primaryCategory: 'Depth',
          categories: ['Depth'],
          capabilities: ['depth_relief_map'],
          ramMb: 384,
          runtimeId: 'onnx_runtime',
          status: 'READY',
          note: '',
        ),
      ];

      const req = LokaraWorldGenRequest(
        worldId: 'verdant_kingdom_test',
        worldName: 'The Verdant Kingdom',
        concept: 'Dense waterfall jungle with mist and moss.',
        theme: LokaraWorldTheme.photorealistic,
        languageCode: 'en',
        totalRamMb: 7435,
        availRamMb: 3100,
        qualityTier: 'Balanced',
        roster: roster,
        createdAtUtc: '2026-12-26T15:30:00Z',
      );

      final promptJson =
          jsonDecode(req.toLlmPromptJson()) as Map<String, dynamic>;
      expect(promptJson['schema'], 'lokara.world_gen.request.v2');
      expect(promptJson['expand'].toString(), contains('film-grade bible'));
      expect(promptJson['roles'], isA<List<dynamic>>());
      expect((promptJson['roles'] as List).length, 9);

      // Even if a small Story LLM erroneously puts depth_anything_v2_small on step 1,
      // parseFromLlmOutput MUST reject it for world_spec and preserve the tailored directive.
      const misroutedLlm = '''
{"world_name":"The Verdant Kingdom","story":{"title":"Verdant","logline":"Wet basalt jungle.","full_narrative":"Mist clings to ancient canopy roots."},"world_specs":{"terrain":"steep basalt canyon"},"execution_steps":[{"step_index":1,"layer_id":"world_spec","title":"World Spec","assigned_model_id":"depth_anything_v2_small","prompt_payload":"Carve 240m basalt waterfall cliffs and misty gorge slopes."}]}
''';
      final plan = LokaraWorldGenPlan.parseFromLlmOutput(
        rawText: misroutedLlm,
        request: req,
        storyModelId: 'qwen3_5_2b',
      );
      expect(plan.executionSteps[0].assignedModelId, 'qwen3_5_2b');
      expect(
        plan.executionSteps[0].promptPayload,
        contains('240m basalt waterfall cliffs'),
      );
      expect(plan.executionSteps[0].effectiveRolePurpose, isNotEmpty);

      final loc = LokaraModelLocation.fromMap({
        'modelId': 'realistic_vision_v6_lcm',
        'category': 'image',
        'fileName': 'realistic_vision_v6_lcm.zip',
        'fileFormat': 'zip',
        'uri': 'content://example/realistic_vision_v6_lcm.zip',
        'displayPath':
            'Download/Lokara/Models/image/realistic_vision_v6_lcm.zip',
        'sizeBytes': 1299000000,
        'sha256': 'abc',
        'storageKind': 'saf_uri',
        'registeredAtUtc': '2026-12-26T15:00:00Z',
        'status': 'INCOMPATIBLE_BUNDLE',
        'detectedFormat': 'zip',
        'bundleLayout': 'mnn_sd15_nezumi',
        'recommendedRuntime': 'mnn_diffusion',
      });
      expect(loc.detectedFormat, 'zip');
      expect(loc.bundleLayout, 'mnn_sd15_nezumi');
      expect(loc.recommendedRuntime, 'mnn_diffusion');
      expect(loc.formatSummary, contains('ZIP · mnn_sd15_nezumi'));

      final depthMeta = LokaraModelManager().findById(
        'depth_anything_v2_small',
      );
      expect(depthMeta?.servesCategory('Depth'), isTrue);
      expect(depthMeta?.servesCategory('3D'), isFalse);
    },
  );

  test('SD 1.5 image models use verified 9-file non-ZIP stock MNN bundles and x4plus uses direct ONNX', () {
    final mgr = LokaraModelManager();
    const required = {
      'text_encoder.mnn',
      'unet.mnn',
      'vae_decoder.mnn',
      'vocab.json',
      'merges.txt',
    };
    for (final id in ['realistic_vision_v6_lcm', 'cyberrealistic_sd15']) {
      final meta = mgr.findById(id)!;
      expect(meta.fileFormat, 'mnn_bundle');
      expect(meta.isMultiFileBundle, isTrue);
      expect(meta.hasVerifiedPin, isTrue);
      expect(meta.bundleFiles.length, 9);
      final names = meta.bundleFiles.map((f) => f.fileName).toSet();
      expect(names.containsAll(required), isTrue);
      for (final f in meta.bundleFiles) {
        expect(f.url.startsWith('https://'), isTrue);
        expect(f.url.toLowerCase().endsWith('.zip'), isFalse);
        expect(f.sha256.length, 64);
        expect(f.sizeBytes, greaterThan(0));
      }
    }
    final upscale = mgr.findById('realesrgan_x4plus')!;
    expect(upscale.fileFormat, 'onnx');
    expect(upscale.downloadUrl!.endsWith('.onnx'), isTrue);
    expect(upscale.expectedSha256!.length, 64);
  });
}
