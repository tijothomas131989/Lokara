import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/theme/lokara_gradients.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Redesigned LOKARA Create New page implementing `CreateNew.dc.html` from the
/// concept archive with 100% live [LokaraColorTokens] support across all 20
/// themes (10 families × Light/Dark) and preserving the full Story & Project
/// Composer wired to [LokaraStudioController.createProject].
class CreateStudioScreen extends StatefulWidget {
  const CreateStudioScreen({
    super.key,
    required this.controller,
    required this.onCreated,
    this.onOpenProjects,
    this.onOpenStoryLogic,
    this.onOpenStudio,
    this.onCancel,
    this.onOpenNewProject,
    this.onOpenNewStory,
    this.onOpenNewScene,
    this.onOpenGenerateWorld,
    this.onOpenCreateCharacter,
    this.onOpenCreateEnvironment,
    this.onOpenImportProject,
  });

  final LokaraStudioController controller;
  final VoidCallback onCreated;
  final VoidCallback? onOpenProjects;
  final VoidCallback? onOpenStoryLogic;
  final VoidCallback? onOpenStudio;
  final VoidCallback? onCancel;
  final VoidCallback? onOpenNewProject;
  final VoidCallback? onOpenNewStory;
  final VoidCallback? onOpenNewScene;
  final VoidCallback? onOpenGenerateWorld;
  final VoidCallback? onOpenCreateCharacter;
  final VoidCallback? onOpenCreateEnvironment;
  final VoidCallback? onOpenImportProject;

  @override
  State<CreateStudioScreen> createState() => _CreateStudioScreenState();
}

class _CreateStudioScreenState extends State<CreateStudioScreen> {
  final _titleController = TextEditingController(
    text: 'Waterfall Valley Expedition',
  );
  final _briefController = TextEditingController(
    text: 'Create a traveller crossing a mountain forest, reaching a waterfall and seeing a deer near the river.',
  );
  LokaraQualityTier _quality = LokaraQualityTier.balanced;
  String _selectedOutput = 'Video';

  @override
  void dispose() {
    _titleController.dispose();
    _briefController.dispose();
    super.dispose();
  }

  void _openComposerSheet(
    BuildContext context, {
    String? presetTitle,
    String? presetOutput,
  }) {
    if (presetTitle != null) {
      _titleController.text = presetTitle;
    }
    if (presetOutput != null) {
      _selectedOutput = presetOutput;
    }
    final c = LokaraColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final sc = LokaraColors.of(ctx);
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.viewInsetsOf(ctx).bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const LokaraSectionTitleBar(title: 'Story & Creative Brief'),
                  const SizedBox(height: 6),
                  Text(
                    'AI Director converts this into validated JSON using semantic anchors',
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: sc.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _titleController,
                    textAlign: TextAlign.start,
                    style: TextStyle(color: sc.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Project Title',
                      filled: true,
                      fillColor: sc.inputBackground,
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: sc.inputBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: sc.inputFocusedBorder,
                          width: 1.8,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _briefController,
                    minLines: 3,
                    maxLines: 6,
                    textAlign: TextAlign.start,
                    style: TextStyle(color: sc.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Scene Story / Creative Prompt',
                      alignLabelWithHint: true,
                      filled: true,
                      fillColor: sc.inputBackground,
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: sc.inputBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: sc.inputFocusedBorder,
                          width: 1.8,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Simulation & Render Quality',
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.labelLarge
                        ?.copyWith(color: sc.heading),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: LokaraQualityTier.values.map((tier) {
                      final selected = tier == _quality;
                      return ChoiceChip(
                        label: Text(tier.label),
                        selected: selected,
                        selectedColor: sc.chipSelected,
                        backgroundColor: sc.chipBackground,
                        side: BorderSide(
                          color: selected
                              ? sc.cardSelectedBorder
                              : sc.chipBorder,
                        ),
                        onSelected: (_) {
                          setState(() => _quality = tier);
                          setSheetState(() {});
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _quality.description,
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: sc.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Primary Output Target',
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.labelLarge
                        ?.copyWith(color: sc.heading),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children:
                        const [
                          'Explore 3D',
                          'Still Image',
                          'Video',
                          '3D Print (STL/3MF)',
                        ].map((out) {
                          final selected = out == _selectedOutput;
                          return ChoiceChip(
                            label: Text(out),
                            selected: selected,
                            selectedColor: sc.chipSelected,
                            backgroundColor: sc.chipBackground,
                            side: BorderSide(
                              color: selected
                                  ? sc.cardSelectedBorder
                                  : sc.chipBorder,
                            ),
                            onSelected: (_) {
                              setState(() => _selectedOutput = out);
                              setSheetState(() {});
                            },
                          );
                        }).toList(),
                  ),
                  const SizedBox(height: 16),
                  LokaraBevelButton(
                    label: 'Plan & Generate World',
                    icon: Icons.auto_awesome_rounded,
                    minHeight: 46,
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      widget.controller.createProject(
                        title: _titleController.text,
                        description: _briefController.text,
                        quality: _quality,
                      );
                      widget.onCreated();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);
    final isCompact = metrics.sizeClass == LokaraWindowSizeClass.compact;
    final topInset = isCompact ? MediaQuery.paddingOf(context).top : 0.0;
    final gold = LokaraConceptPalette.goldMid(context);
    final goldLight = LokaraConceptPalette.goldHighlight(context);
    final goldRing = LokaraConceptPalette.orbRingGradient(context);

    final options = [
      (
        title: 'New Project',
        desc: 'Start a creative project',
        img: 'assets/concept/create/new_project.jpg',
        align: Alignment.center,
        onTap: widget.onOpenNewProject ?? () => _openComposerSheet(context),
      ),
      (
        title: 'New Story',
        desc: 'Write a story with AI',
        img: 'assets/concept/create/new_story.jpg',
        align: Alignment.center,
        onTap:
            widget.onOpenNewStory ??
            widget.onOpenStoryLogic ??
            () => _openComposerSheet(context),
      ),
      (
        title: 'New Scene',
        desc: 'Create a cinematic scene',
        img: 'assets/concept/create/new_scene.jpg',
        align: Alignment.center,
        onTap: widget.onOpenNewScene ?? widget.onOpenStudio ?? widget.onCreated,
      ),
      (
        title: 'Generate World',
        desc: 'Build a 3D world with AI',
        img: 'assets/concept/create/generate_world.jpg',
        align: Alignment.center,
        onTap:
            widget.onOpenGenerateWorld ??
            () => _openComposerSheet(
              context,
              presetTitle: 'New Procedural World',
              presetOutput: 'Explore 3D',
            ),
      ),
      (
        title: 'Create Character',
        desc: 'Design your own character',
        img: 'assets/concept/create/create_character.jpg',
        align: const Alignment(0, -0.2),
        onTap:
            widget.onOpenCreateCharacter ??
            widget.onOpenStudio ??
            widget.onCreated,
      ),
      (
        title: 'Create Environment',
        desc: 'Build stunning environments',
        img: 'assets/concept/create/create_environment.jpg',
        align: Alignment.center,
        onTap: widget.onOpenCreateEnvironment ?? widget.onCreated,
      ),
    ];

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              14,
              topInset + 14,
              14,
              isCompact ? 118 : 28,
            ),
            child: Column(
              children: [
                // MAIN SHEET CARD (CreateNew.dc.html)
                LokaraBevelCard(
                  highlight: true,
                  borderRadius: 30,
                  lipHeight: 6,
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                  child: Column(
                    children: [
                      // Header: hairline | (+) Create New | hairline
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 2,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(2),
                                gradient: LinearGradient(
                                  colors: [gold.withValues(alpha: 0.0), gold],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            flex: 4,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    padding: const EdgeInsets.all(2.5),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: goldRing,
                                      boxShadow: [
                                        BoxShadow(
                                          color: gold.withValues(alpha: 0.55),
                                          blurRadius: 14,
                                        ),
                                      ],
                                    ),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LokaraGradients.primaryAction(
                                          c,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.add_rounded,
                                        size: 22,
                                        color: goldLight,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  ShaderMask(
                                    blendMode: BlendMode.srcIn,
                                    shaderCallback: (rect) =>
                                        LokaraConceptPalette.wordmarkGradient(
                                          context,
                                        ).createShader(rect),
                                    child: Text(
                                      'Create New',
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            fontSize: 25,
                                            height: 1.0,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.3,
                                            color: c.heading,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Container(
                              height: 2,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(2),
                                gradient: LinearGradient(
                                  begin: Alignment.centerRight,
                                  end: Alignment.centerLeft,
                                  colors: [gold.withValues(alpha: 0.0), gold],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Turn your imagination into reality',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w500,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 14),
                      // 2×3 OPTION CARDS
                      for (var row = 0; row < 3; row++) ...[
                        if (row > 0) const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _CreateOptionCard(item: options[row * 2]),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _CreateOptionCard(
                                item: options[row * 2 + 1],
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      // IMPORT PROJECT FULL-WIDTH ROW
                      LokaraBevelCard(
                        goldTrim: true,
                        borderRadius: 20,
                        padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
                        onTap:
                            widget.onOpenImportProject ??
                            widget.onOpenProjects ??
                            widget.onCreated,
                        semanticLabel:
                            'Import Project: Open an existing project',
                        child: Row(
                          children: [
                            LokaraThemeIconBadge(
                              icon: Icons.drive_folder_upload_rounded,
                              badgeIcon: Icons.add_rounded,
                              tint: c.info,
                              size: 42,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    'Import Project',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          color: c.heading,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Open an existing project',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: c.textSecondary,
                                          fontSize: 11,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: gold, width: 1.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: gold.withValues(alpha: 0.42),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              child: Icon(
                                Icons.arrow_forward_rounded,
                                size: 15,
                                color: gold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // GOLD-BORDERED CANCEL PILL BUTTON
                Semantics(
                  button: true,
                  label: 'Cancel',
                  child: GestureDetector(
                    onTap: widget.onCancel ?? widget.onOpenProjects,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 196,
                        minHeight: 52,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(26),
                        gradient: LokaraGradients.primaryAction(c),
                        border: Border.all(color: gold, width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: LokaraConceptPalette.lipShadow(c)
                                .withValues(alpha: 0.85),
                            offset: const Offset(0, 4),
                            blurRadius: 0,
                          ),
                          BoxShadow(
                            color: gold.withValues(alpha: 0.36),
                            blurRadius: 18,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.close_rounded, size: 20, color: gold),
                          const SizedBox(width: 10),
                          Text(
                            'Cancel',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: c.primaryActionIcon,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateOptionCard extends StatelessWidget {
  const _CreateOptionCard({required this.item});

  final ({
    String title,
    String desc,
    String img,
    Alignment align,
    VoidCallback onTap,
  })
  item;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = LokaraConceptPalette.goldMid(context);

    return LokaraBevelCard(
      borderRadius: 20,
      padding: EdgeInsets.zero,
      onTap: item.onTap,
      semanticLabel: '${item.title}: ${item.desc}',
      child: Column(
        children: [
          SizedBox(
            height: 74,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(item.img, fit: BoxFit.cover, alignment: item.align),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.5, 1.0],
                      colors: [
                        c.backgroundStart.withValues(alpha: 0.0),
                        c.cardStart.withValues(alpha: isDark ? 0.92 : 0.86),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 7,
                  top: 7,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.backgroundStart.withValues(alpha: 0.70),
                      border: Border.all(color: gold, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: gold.withValues(alpha: 0.42),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: gold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 7, 6, 11),
            child: SizedBox(
              height: 44,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      item.title,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.desc,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: c.textSecondary, fontSize: 10.6),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
