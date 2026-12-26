import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/bridge/lokara_platform_channels.dart';
import '../core/bridge/lokara_studio_controller.dart';
import '../core/design_system/layout/adaptive_scaffold.dart';
import '../core/design_system/theme/lokara_color_tokens.dart';
import '../core/design_system/theme/lokara_theme_engine.dart';
import '../core/design_system/theme/lokara_theme_family.dart';
import '../core/design_system/widgets/lokara_concept_primitives.dart';
import '../core/l10n/lokara_strings.dart';
import '../core/pipelines/lokara_pipeline_models.dart';
import '../features/create_studio/character_pipeline_screen.dart';
import '../features/create_studio/create_studio_screen.dart';
import '../features/create_studio/environment_pipeline_screen.dart';
import '../features/create_studio/import_project_pipeline_screen.dart';
import '../features/create_studio/new_project_pipeline_screen.dart';
import '../features/create_studio/scene_pipeline_screen.dart';
import '../features/create_studio/story_pipeline_screen.dart';
import '../features/create_studio/world_generator_pipeline_screen.dart';
import '../features/diagnostics/diagnostics_screen.dart';
import '../features/home/home_screen.dart';
import '../features/library/library_screen.dart';
import '../features/projects/project_detail_screen.dart';
import '../features/projects/projects_screen.dart';
import '../features/settings/about_lokara_screen.dart';
import '../features/settings/ai_runtime_screen.dart';
import '../features/settings/languages_screen.dart';
import '../features/settings/model_hub_screen.dart';
import '../features/settings/notification_center_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/settings/storage_downloads_screen.dart';
import '../features/studio_hub/ai_director_screen.dart';
import '../features/studio_hub/camera_studio_screen.dart';
import '../features/studio_hub/character_studio_screen.dart';
import '../features/studio_hub/export_center_screen.dart';
import '../features/studio_hub/lighting_studio_screen.dart';
import '../features/studio_hub/print_studio_screen.dart';
import '../features/studio_hub/render_studio_screen.dart';
import '../features/studio_hub/studio_hub_screens.dart';
import '../features/studio_hub/timeline_editor_screen.dart';
import '../features/world_editor/world_editor_screen.dart';
import '../features/world_logic/agents_logic_screen.dart';
import '../core/pipelines/lokara_work_session_manager.dart';
import '../features/world_logic/world_logic_screen.dart';

class LokaraApp extends StatefulWidget {
  const LokaraApp({super.key});

  @override
  State<LokaraApp> createState() => _LokaraAppState();
}

class _LokaraAppState extends State<LokaraApp> with WidgetsBindingObserver {
  final LokaraThemeController _themeController = LokaraThemeController();
  final LokaraStudioController _studioController = LokaraStudioController();
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  int _selectedIndex = 0;
  bool _viewingProjectDetail = false;
  bool _viewingAgentsLogic = false;
  String? _createSubpage;
  LokaraStoryBeat? _promotedBeat;
  LokaraWorkSession? _activeResumeSession;
  String? _studioSubpage;
  String? _settingsSubpage;
  final List<int> _tabHistory = <int>[];
  DateTime? _lastBackPressAt;
  bool _viewportFullscreen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _themeController.addListener(_onStatePersistableChanged);
    _studioController.addListener(_onStudioControllerChanged);
    LokaraPlatformChannels.setMemoryPressureHandler((level, availMb) {
      _studioController.handleMemoryPressure(level: level, availRamMb: availMb);
    });
    // Constitution Part VI.1: initialize Rust FFI & storage strictly after Frame 1 renders.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _studioController.initializeRuntime();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LokaraPlatformChannels.setMemoryPressureHandler(null);
    _themeController.removeListener(_onStatePersistableChanged);
    _studioController.removeListener(_onStudioControllerChanged);
    _themeController.dispose();
    _studioController.dispose();
    super.dispose();
  }

  void _onStatePersistableChanged() {
    if (!_studioController.runtimeInitialized) return;
    _studioController.persistUiSession(
      selectedTabIndex: _selectedIndex,
      themeFamily: _themeController.family.name,
      themeDarkMode: _themeController.mode == LokaraThemeMode.dark,
    );
  }

  void _onStudioControllerChanged() {
    if (!_studioController.sessionRestoredPendingApply) return;
    _studioController.markSessionRestoreApplied();
    final restoredFam = _studioController.restoredThemeFamily;
    if (restoredFam != null) {
      final matched = LokaraThemeFamily.values.firstWhere(
        (f) => f.name == restoredFam,
        orElse: () => _themeController.family,
      );
      _themeController.setFamily(matched);
    }
    final restoredDark = _studioController.restoredThemeDarkMode;
    if (restoredDark != null) {
      _themeController.setMode(
        restoredDark ? LokaraThemeMode.dark : LokaraThemeMode.light,
      );
    }
    // Always launch cleanly on Home (tab 0) so cold starts never land inside
    // the Create New (+) modal/card from a previous session.
    if (_selectedIndex != 0 && mounted) {
      setState(() {
        _selectedIndex = 0;
        _createSubpage = null;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _studioController.handleLifecycleTransition(
      eventName: state.name,
      selectedTabIndex: _selectedIndex,
      themeFamily: _themeController.family.name,
      themeDarkMode: _themeController.mode == LokaraThemeMode.dark,
    );
    if (state == AppLifecycleState.resumed) {
      _studioController.modelManager.syncModelLocationsFromAndroid();
      _studioController.modelManager.syncActiveBackgroundJobs();
      _studioController.workSessionManager.reconcileWithNativeRuntime();
    }
  }

  void _resumeWorkSession(LokaraWorkSession session) {
    if (_studioController.activeProject.projectId != session.projectId) {
      for (final p in _studioController.projects) {
        if (p.projectId == session.projectId) {
          _studioController.selectProject(p.projectId);
          break;
        }
      }
    }
    setState(() {
      _selectedIndex = 2;
      _viewingProjectDetail = false;
      _viewingAgentsLogic = false;
      _studioSubpage = null;
      _settingsSubpage = null;
      _viewportFullscreen = false;
      _promotedBeat = null;
      _activeResumeSession = session;
      _createSubpage = session.kind.routeKey;
    });
  }

  @override
  void didHaveMemoryPressure() {
    super.didHaveMemoryPressure();
    _studioController.handleMemoryPressure(level: 15);
  }

  void _selectTab(int nextIndex, {bool recordHistory = true}) {
    final safeIndex = nextIndex.clamp(0, 7);
    if (recordHistory && safeIndex != _selectedIndex) {
      _tabHistory.remove(safeIndex);
      _tabHistory.add(_selectedIndex);
      if (_tabHistory.length > 10) _tabHistory.removeAt(0);
    }
    setState(() {
      _selectedIndex = safeIndex;
      _viewingProjectDetail = false;
      _viewingAgentsLogic = false;
      _createSubpage = null;
      _promotedBeat = null;
      _activeResumeSession = null;
      _studioSubpage = null;
      _settingsSubpage = null;
      _viewportFullscreen = false;
    });
    _studioController.persistUiSession(
      selectedTabIndex: safeIndex,
      themeFamily: _themeController.family.name,
      themeDarkMode: _themeController.mode == LokaraThemeMode.dark,
    );
  }

  void _handleSystemBack() {
    final nav = _navKey.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
      return;
    }
    if (_viewportFullscreen) {
      setState(() => _viewportFullscreen = false);
      return;
    }
    if (_selectedIndex == 1 && _viewingProjectDetail) {
      setState(() => _viewingProjectDetail = false);
      return;
    }
    if (_selectedIndex == 2 && _createSubpage != null) {
      setState(() {
        _createSubpage = null;
        _promotedBeat = null;
      });
      return;
    }
    if (_selectedIndex == 6 && _viewingAgentsLogic) {
      setState(() => _viewingAgentsLogic = false);
      return;
    }
    if (_selectedIndex == 3 && _studioSubpage != null) {
      setState(() {
        _studioSubpage = switch (_studioSubpage) {
          'print' => 'export',
          'export' => 'render',
          _ => null,
        };
      });
      return;
    }
    if (_selectedIndex == 7 && _settingsSubpage != null) {
      setState(() => _settingsSubpage = null);
      return;
    }
    if (_tabHistory.isNotEmpty) {
      final prev = _tabHistory.removeLast();
      _selectTab(prev, recordHistory: false);
      return;
    }
    if (_selectedIndex != 0) {
      _selectTab(0, recordHistory: false);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPressAt != null &&
        now.difference(_lastBackPressAt!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackPressAt = now;
    final ctx = _navKey.currentContext;
    if (ctx != null) {
      ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
        const SnackBar(
          content: Text('Press back again to exit LOKARA'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  List<LokaraNavDestination> _buildDestinations(LokaraStrings s) => [
    LokaraNavDestination(
      id: 'home',
      label: s.homeTab,
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
    LokaraNavDestination(
      id: 'projects',
      label: s.projectsTab,
      icon: Icons.folder_outlined,
      selectedIcon: Icons.folder_rounded,
    ),
    LokaraNavDestination(
      id: 'create',
      label: s.createTab,
      icon: Icons.auto_awesome_outlined,
      selectedIcon: Icons.auto_awesome_rounded,
    ),
    LokaraNavDestination(
      id: 'studio',
      label: s.studioTab,
      icon: Icons.view_in_ar_outlined,
      selectedIcon: Icons.view_in_ar_rounded,
    ),
    LokaraNavDestination(
      id: 'library',
      label: s.libraryTab,
      icon: Icons.grid_view_outlined,
      selectedIcon: Icons.grid_view_rounded,
    ),
    LokaraNavDestination(
      id: 'world',
      label: s.worldTab,
      icon: Icons.public_outlined,
      selectedIcon: Icons.public_rounded,
    ),
    LokaraNavDestination(
      id: 'logic',
      label: s.logicTab,
      icon: Icons.rule_folder_outlined,
      selectedIcon: Icons.rule_folder_rounded,
    ),
    LokaraNavDestination(
      id: 'settings',
      label: s.settingsTab,
      icon: Icons.tune_outlined,
      selectedIcon: Icons.tune_rounded,
    ),
  ];

  void _openDiagnostics() {
    _navKey.currentState?.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'settings/diagnostics'),
        builder: (_) => DiagnosticsControlCenterScreen(
          controller: _studioController,
          themeController: _themeController,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_themeController, _studioController]),
      builder: (context, _) {
        final profile = _studioController.userProfile;
        LokaraProfileAvatarNotifier.update(
          avatarPath: profile.avatarPath,
          initials: profile.initials,
        );
        final settings = _studioController.appSettings;
        final baseTheme = LokaraThemeFactory.buildThemeData(
          family: _themeController.family,
          mode: _themeController.mode,
        );
        final activeFont = _studioController.activeFontFamily;
        final theme = activeFont == null
            ? baseTheme
            : baseTheme.copyWith(
                textTheme: baseTheme.textTheme.apply(fontFamily: activeFont),
              );

        final s = LokaraStrings(_studioController.locale.languageCode);
        final destinations = _buildDestinations(s);

        return MaterialApp(
          title: 'LOKARA',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navKey,
          theme: theme,
          locale: _studioController.locale,
          supportedLocales: const [Locale('en'), Locale('es')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return Directionality(
              textDirection: _studioController.activeLanguageRtl
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              child: MediaQuery(
                data: mq.copyWith(
                  textScaler: TextScaler.linear(settings.textScaleFactor),
                  disableAnimations: settings.reduceMotion,
                ),
                child: Stack(
                  children: [
                    child ?? const SizedBox.shrink(),
                    if (_studioController.isAppLocked)
                      _AppLockOverlay(
                        controller: _studioController,
                        theme: theme,
                      ),
                  ],
                ),
              ),
            );
          },
          home: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              _handleSystemBack();
            },
            child: MediaQuery.withClampedTextScaling(
              minScaleFactor: 0.85,
              maxScaleFactor: 1.65,
              child: LokaraAdaptiveScaffold(
                title: destinations[_selectedIndex].label,
                destinations: destinations,
                selectedIndex: _selectedIndex,
                onSelectIndex: _selectTab,
                themeController: _themeController,
                showCompactAppBar: _selectedIndex == 6,
                topBarActions: [
                  if (_selectedIndex != 7)
                    IconButton(
                      tooltip: s.settingsTab,
                      icon: const Icon(Icons.tune_rounded),
                      onPressed: () => _selectTab(7),
                    ),
                ],
                compactBottomNav: LokaraFloatingPillNav(
                  activeTab: _selectedIndex <= 4 ? _selectedIndex : -1,
                  onSelectTab: _selectTab,
                  labels: [
                    s.homeTab,
                    s.projectsTab,
                    s.createTab,
                    s.studioTab,
                    s.libraryTab,
                  ],
                ),
                body: switch (_selectedIndex) {
                  0 => LokaraConceptHomeScreen(
                    controller: _studioController,
                    onOpenProjects: () => _selectTab(1),
                    onOpenCreate: () => _selectTab(2),
                    onOpenWorldEditor: () => _selectTab(5),
                    onOpenWorldLogic: () => _selectTab(6),
                    onOpenStudio: () => _selectTab(3),
                    onOpenLibrary: () => _selectTab(4),
                    onOpenSettings: () => _selectTab(7),
                    onOpenDiagnostics: _openDiagnostics,
                    onResumeWorkSession: _resumeWorkSession,
                  ),
                  1 =>
                    _viewingProjectDetail
                        ? ProjectDetailScreen(
                            controller: _studioController,
                            onBack: () =>
                                setState(() => _viewingProjectDetail = false),
                            onOpenEditor: () => _selectTab(5),
                            onOpenStudio: () => _selectTab(3),
                            onOpenAiDirector: () => setState(() {
                              _selectedIndex = 3;
                              _viewingProjectDetail = false;
                              _studioSubpage = 'ai_director';
                            }),
                            onOpenWorldLogic: () => _selectTab(6),
                            onOpenLibrary: () => _selectTab(4),
                            onOpenNewStory: () => setState(() {
                              _selectedIndex = 2;
                              _viewingProjectDetail = false;
                              _createSubpage = 'new_story';
                            }),
                            onOpenNewScene: () => setState(() {
                              _promotedBeat = null;
                              _selectedIndex = 2;
                              _viewingProjectDetail = false;
                              _createSubpage = 'new_scene';
                            }),
                            onOpenGenerateWorld: () => setState(() {
                              _selectedIndex = 2;
                              _viewingProjectDetail = false;
                              _createSubpage = 'generate_world';
                            }),
                            onOpenCreateCharacter: () => setState(() {
                              _selectedIndex = 2;
                              _viewingProjectDetail = false;
                              _createSubpage = 'create_character';
                            }),
                            onOpenCreateEnvironment: () => setState(() {
                              _selectedIndex = 2;
                              _viewingProjectDetail = false;
                              _createSubpage = 'create_environment';
                            }),
                            onOpenCharacterStudio: () => setState(() {
                              _selectedIndex = 3;
                              _viewingProjectDetail = false;
                              _studioSubpage = 'character';
                            }),
                            onOpenCameraStudio: () => setState(() {
                              _selectedIndex = 3;
                              _viewingProjectDetail = false;
                              _studioSubpage = 'camera';
                            }),
                            onOpenLightingStudio: () => setState(() {
                              _selectedIndex = 3;
                              _viewingProjectDetail = false;
                              _studioSubpage = 'lighting';
                            }),
                            onOpenTimelineEditor: () => setState(() {
                              _selectedIndex = 3;
                              _viewingProjectDetail = false;
                              _studioSubpage = 'timeline';
                            }),
                            onOpenExportCenter: () => setState(() {
                              _selectedIndex = 3;
                              _viewingProjectDetail = false;
                              _studioSubpage = 'export';
                            }),
                          )
                        : ProjectsHomeScreen(
                            controller: _studioController,
                            onOpenEditor: () => _selectTab(5),
                            onOpenProjectDetail: () =>
                                setState(() => _viewingProjectDetail = true),
                            onOpenCreate: () => _selectTab(2),
                            onOpenStudio: () => _selectTab(3),
                            onOpenSettings: () => _selectTab(7),
                            onOpenDiagnostics: _openDiagnostics,
                            onResumeWorkSession: _resumeWorkSession,
                          ),
                  2 => switch (_createSubpage) {
                    'new_project' => NewProjectPipelineScreen(
                      controller: _studioController,
                      resumeSession: _activeResumeSession,
                      onBack: () => setState(() {
                        _activeResumeSession = null;
                        _createSubpage = null;
                      }),
                      onOpenModelHub: () => setState(() {
                        _selectedIndex = 7;
                        _settingsSubpage = 'model_hub';
                      }),
                      onFinished: () => setState(() {
                        _activeResumeSession = null;
                        _createSubpage = null;
                        _selectedIndex = 1;
                        _viewingProjectDetail = true;
                      }),
                    ),
                    'new_story' => StoryPipelineScreen(
                      controller: _studioController,
                      resumeSession: _activeResumeSession,
                      onBack: () => setState(() {
                        _activeResumeSession = null;
                        _createSubpage = null;
                      }),
                      onOpenModelHub: () => setState(() {
                        _selectedIndex = 7;
                        _settingsSubpage = 'model_hub';
                      }),
                      onPromoteToScene: (beat) => setState(() {
                        _activeResumeSession = null;
                        _promotedBeat = beat;
                        _createSubpage = 'new_scene';
                      }),
                    ),
                    'new_scene' => ScenePipelineScreen(
                      controller: _studioController,
                      initialBeat: _promotedBeat,
                      resumeSession: _activeResumeSession,
                      onBack: () => setState(() {
                        _promotedBeat = null;
                        _activeResumeSession = null;
                        _createSubpage = null;
                      }),
                      onOpenModelHub: () => setState(() {
                        _selectedIndex = 7;
                        _settingsSubpage = 'model_hub';
                      }),
                      onOpenWorldEditor: () => _selectTab(5),
                      onOpenCameraStudio: () => setState(() {
                        _selectedIndex = 3;
                        _studioSubpage = 'camera';
                      }),
                    ),
                    'generate_world' => WorldGeneratorPipelineScreen(
                      controller: _studioController,
                      resumeSession: _activeResumeSession,
                      onBack: () => setState(() {
                        _activeResumeSession = null;
                        _createSubpage = null;
                      }),
                      onOpenModelHub: () => setState(() {
                        _selectedIndex = 7;
                        _settingsSubpage = 'model_hub';
                      }),
                      onOpenWorldEditor: () => _selectTab(5),
                    ),
                    'create_character' => CharacterPipelineScreen(
                      controller: _studioController,
                      resumeSession: _activeResumeSession,
                      onBack: () => setState(() {
                        _activeResumeSession = null;
                        _createSubpage = null;
                      }),
                      onOpenModelHub: () => setState(() {
                        _selectedIndex = 7;
                        _settingsSubpage = 'model_hub';
                      }),
                      onOpenCharacterStudio: () => setState(() {
                        _selectedIndex = 3;
                        _studioSubpage = 'character';
                      }),
                    ),
                    'create_environment' => EnvironmentPipelineScreen(
                      controller: _studioController,
                      resumeSession: _activeResumeSession,
                      onBack: () => setState(() {
                        _activeResumeSession = null;
                        _createSubpage = null;
                      }),
                      onOpenModelHub: () => setState(() {
                        _selectedIndex = 7;
                        _settingsSubpage = 'model_hub';
                      }),
                      onOpenLightingStudio: () => setState(() {
                        _selectedIndex = 3;
                        _studioSubpage = 'lighting';
                      }),
                      onOpenWorldEditor: () => _selectTab(5),
                    ),
                    'import_project' => ImportProjectPipelineScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _createSubpage = null),
                      onOpenModelHub: () => setState(() {
                        _selectedIndex = 7;
                        _settingsSubpage = 'model_hub';
                      }),
                      onOpenProjectDetail: () => setState(() {
                        _createSubpage = null;
                        _selectedIndex = 1;
                        _viewingProjectDetail = true;
                      }),
                    ),
                    _ => CreateStudioScreen(
                      controller: _studioController,
                      onCreated: () => _selectTab(5),
                      onOpenProjects: () => _selectTab(1),
                      onOpenStoryLogic: () => _selectTab(6),
                      onOpenStudio: () => _selectTab(3),
                      onCancel: () => _selectTab(0),
                      onOpenNewProject: () =>
                          setState(() => _createSubpage = 'new_project'),
                      onOpenNewStory: () =>
                          setState(() => _createSubpage = 'new_story'),
                      onOpenNewScene: () => setState(() {
                        _promotedBeat = null;
                        _createSubpage = 'new_scene';
                      }),
                      onOpenGenerateWorld: () =>
                          setState(() => _createSubpage = 'generate_world'),
                      onOpenCreateCharacter: () =>
                          setState(() => _createSubpage = 'create_character'),
                      onOpenCreateEnvironment: () =>
                          setState(() => _createSubpage = 'create_environment'),
                      onOpenImportProject: () =>
                          setState(() => _createSubpage = 'import_project'),
                    ),
                  },
                  3 => switch (_studioSubpage) {
                    'ai_director' => AIDirectorScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _studioSubpage = null),
                      onOpenSettings: () => _selectTab(7),
                      onOpenWorldEditor: () => _selectTab(5),
                    ),
                    'character' => CharacterStudioScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _studioSubpage = null),
                      onOpenSettings: () => _selectTab(7),
                      onOpenWorldEditor: () => _selectTab(5),
                    ),
                    'camera' => CameraStudioScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _studioSubpage = null),
                      onOpenSettings: () => _selectTab(7),
                      onOpenWorldEditor: () => _selectTab(5),
                    ),
                    'timeline' => TimelineEditorScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _studioSubpage = null),
                      onOpenSettings: () => _selectTab(7),
                      onSendToRender: () =>
                          setState(() => _studioSubpage = 'render'),
                    ),
                    'lighting' => LightingStudioScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _studioSubpage = null),
                      onOpenSettings: () => _selectTab(7),
                    ),
                    'render' => RenderStudioScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _studioSubpage = null),
                      onOpenSettings: () => _selectTab(7),
                      onOpenExportCenter: () =>
                          setState(() => _studioSubpage = 'export'),
                    ),
                    'export' => ExportCenterScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _studioSubpage = 'render'),
                      onOpenSettings: () => _selectTab(7),
                      onOpenPrintStudio: () =>
                          setState(() => _studioSubpage = 'print'),
                    ),
                    'print' => PrintStudioScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _studioSubpage = 'export'),
                      onOpenSettings: () => _selectTab(7),
                    ),
                    _ => StudioProductionScreen(
                      controller: _studioController,
                      onOpenDiagnostics: _openDiagnostics,
                      onOpenWorldEditor: () => _selectTab(5),
                      onOpenProjects: () => _selectTab(1),
                      onOpenSettings: () => _selectTab(7),
                      onOpenAiDirector: () =>
                          setState(() => _studioSubpage = 'ai_director'),
                      onOpenCharacterStudio: () =>
                          setState(() => _studioSubpage = 'character'),
                      onOpenCameraStudio: () =>
                          setState(() => _studioSubpage = 'camera'),
                      onOpenTimelineEditor: () =>
                          setState(() => _studioSubpage = 'timeline'),
                      onOpenLightingStudio: () =>
                          setState(() => _studioSubpage = 'lighting'),
                      onOpenRenderStudio: () =>
                          setState(() => _studioSubpage = 'render'),
                      onResumeWorkSession: _resumeWorkSession,
                    ),
                  },
                  4 => LokaraLibraryHubScreen(
                    controller: _studioController,
                    onOpenWorldEditor: () => _selectTab(5),
                    onOpenProjects: () => _selectTab(1),
                    onOpenStudio: () => _selectTab(3),
                    onOpenSettings: () => _selectTab(7),
                    onOpenDiagnostics: _openDiagnostics,
                  ),
                  5 => WorldEditorScreen(
                    controller: _studioController,
                    onBack: _handleSystemBack,
                    onOpenSettings: () => _selectTab(7),
                    onFullscreenChanged: (fs) {
                      if (_viewportFullscreen != fs && mounted) {
                        setState(() => _viewportFullscreen = fs);
                      }
                    },
                  ),
                  6 =>
                    _viewingAgentsLogic
                        ? AgentsLogicScreen(
                            controller: _studioController,
                            onBack: () =>
                                setState(() => _viewingAgentsLogic = false),
                            onOpenWorldLogic: () =>
                                setState(() => _viewingAgentsLogic = false),
                          )
                        : WorldLogicScreen(
                            controller: _studioController,
                            onOpenAgentsLogic: () =>
                                setState(() => _viewingAgentsLogic = true),
                          ),
                  _ => switch (_settingsSubpage) {
                    'model_hub' => ModelHubScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _settingsSubpage = null),
                      onOpenRuntime: () =>
                          setState(() => _settingsSubpage = 'ai_runtime'),
                      onOpenStorage: () =>
                          setState(() => _settingsSubpage = 'storage'),
                    ),
                    'ai_runtime' => AIRuntimeScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _settingsSubpage = null),
                      onOpenModelHub: () =>
                          setState(() => _settingsSubpage = 'model_hub'),
                    ),
                    'notifications' => NotificationCenterScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _settingsSubpage = null),
                      onOpenWorldEditor: () => _selectTab(5),
                      onOpenRenderStudio: () => setState(() {
                        _selectedIndex = 3;
                        _settingsSubpage = null;
                        _studioSubpage = 'render';
                      }),
                      onOpenAiDirector: () => setState(() {
                        _selectedIndex = 3;
                        _settingsSubpage = null;
                        _studioSubpage = 'ai_director';
                      }),
                    ),
                    'storage' => StorageDownloadsScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _settingsSubpage = null),
                    ),
                    'about' => AboutLokaraScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _settingsSubpage = null),
                    ),
                    'languages' => LanguagesScreen(
                      controller: _studioController,
                      onBack: () => setState(() => _settingsSubpage = null),
                      onOpenSettings: () =>
                          setState(() => _settingsSubpage = null),
                    ),
                    _ => SettingsScreen(
                      themeController: _themeController,
                      studioController: _studioController,
                      onOpenDiagnostics: _openDiagnostics,
                      onOpenModelHub: () =>
                          setState(() => _settingsSubpage = 'model_hub'),
                      onOpenAiRuntime: () =>
                          setState(() => _settingsSubpage = 'ai_runtime'),
                      onOpenNotifications: () =>
                          setState(() => _settingsSubpage = 'notifications'),
                      onOpenStorage: () =>
                          setState(() => _settingsSubpage = 'storage'),
                      onOpenAbout: () =>
                          setState(() => _settingsSubpage = 'about'),
                      onOpenLanguages: () =>
                          setState(() => _settingsSubpage = 'languages'),
                      onBack: _handleSystemBack,
                    ),
                  },
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AppLockOverlay extends StatefulWidget {
  const _AppLockOverlay({required this.controller, required this.theme});

  final LokaraStudioController controller;
  final ThemeData theme;

  @override
  State<_AppLockOverlay> createState() => _AppLockOverlayState();
}

class _AppLockOverlayState extends State<_AppLockOverlay> {
  String? _error;
  bool _unlocking = false;

  Future<void> _unlock() async {
    setState(() {
      _unlocking = true;
      _error = null;
    });
    final res = await widget.controller.unlockAppWithBiometric();
    if (!mounted) return;
    setState(() {
      _unlocking = false;
      _error = res.ok ? null : (res.error ?? 'Authentication cancelled.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.theme.extension<LokaraColorTokens>()!;
    return Material(
      color: c.backgroundStart.withValues(alpha: 0.97),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.cardStart,
                      border: Border.all(color: c.cardBorder),
                    ),
                    child: Icon(
                      Icons.lock_outline_rounded,
                      size: 34,
                      color: c.accentLight,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'LOKARA Locked',
                    style: widget.theme.textTheme.headlineSmall?.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Verify with biometric or device PIN to access your studio.',
                    textAlign: TextAlign.center,
                    style: widget.theme.textTheme.bodyMedium?.copyWith(
                      color: c.textSecondary,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: widget.theme.textTheme.bodySmall?.copyWith(
                        color: c.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: _unlocking ? null : _unlock,
                    icon: const Icon(Icons.fingerprint_rounded),
                    label: Text(_unlocking ? 'Verifying...' : 'Unlock'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
