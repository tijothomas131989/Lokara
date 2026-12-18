import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/bridge/lokara_platform_channels.dart';
import '../core/bridge/lokara_studio_controller.dart';
import '../core/design_system/layout/adaptive_scaffold.dart';
import '../core/design_system/theme/lokara_theme_engine.dart';
import '../core/design_system/theme/lokara_theme_family.dart';
import '../core/l10n/lokara_strings.dart';
import '../features/create_studio/create_studio_screen.dart';
import '../features/diagnostics/diagnostics_screen.dart';
import '../features/projects/projects_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/studio_hub/studio_hub_screens.dart';
import '../features/world_editor/world_editor_screen.dart';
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
    final restoredTab = _studioController.restoredTabIndex;
    if (restoredTab != null && restoredTab != _selectedIndex && mounted) {
      setState(() {
        _selectedIndex = restoredTab.clamp(0, 5);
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
  }

  @override
  void didHaveMemoryPressure() {
    super.didHaveMemoryPressure();
    _studioController.handleMemoryPressure(level: 15);
  }

  void _selectTab(int nextIndex) {
    final safeIndex = nextIndex.clamp(0, 5);
    setState(() => _selectedIndex = safeIndex);
    _studioController.persistUiSession(
      selectedTabIndex: safeIndex,
      themeFamily: _themeController.family.name,
      themeDarkMode: _themeController.mode == LokaraThemeMode.dark,
    );
  }

  List<LokaraNavDestination> _buildDestinations(LokaraStrings s) => [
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
      id: 'studio',
      label: s.produceTab,
      icon: Icons.movie_outlined,
      selectedIcon: Icons.movie_rounded,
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
        final theme = LokaraThemeFactory.buildThemeData(
          family: _themeController.family,
          mode: _themeController.mode,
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
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: 0.85,
            maxScaleFactor: 1.65,
            child: LokaraAdaptiveScaffold(
              title: destinations[_selectedIndex].label,
              destinations: destinations,
              selectedIndex: _selectedIndex,
              onSelectIndex: _selectTab,
              themeController: _themeController,
              body: switch (_selectedIndex) {
                0 => ProjectsHomeScreen(
                  controller: _studioController,
                  onOpenEditor: () => _selectTab(2),
                  onOpenCreate: () => _selectTab(1),
                ),
                1 => CreateStudioScreen(
                  controller: _studioController,
                  onCreated: () => _selectTab(2),
                ),
                2 => WorldEditorScreen(controller: _studioController),
                3 => WorldLogicScreen(controller: _studioController),
                4 => StudioProductionScreen(
                  controller: _studioController,
                  onOpenDiagnostics: _openDiagnostics,
                ),
                _ => SettingsScreen(
                  themeController: _themeController,
                  studioController: _studioController,
                  onOpenDiagnostics: _openDiagnostics,
                ),
              },
            ),
          ),
        );
      },
    );
  }
}
