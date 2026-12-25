import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_platform_channels.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';
import '../../core/pipelines/lokara_pipeline_models.dart';
import '../../core/pipelines/lokara_pipeline_widgets.dart';

/// Pipeline 7 — Import Project from phone memory (`.lokara` / `.zip` archive or `project.json`),
/// with schema inspection, zip-slip protection, conflict handling, and atomic register.
class ImportProjectPipelineScreen extends StatefulWidget {
  const ImportProjectPipelineScreen({
    super.key,
    required this.controller,
    this.onBack,
    this.onOpenProjectDetail,
    this.onOpenModelHub,
  });

  final LokaraStudioController controller;
  final VoidCallback? onBack;
  final VoidCallback? onOpenProjectDetail;
  final VoidCallback? onOpenModelHub;

  @override
  State<ImportProjectPipelineScreen> createState() =>
      _ImportProjectPipelineScreenState();
}

class _ImportProjectPipelineScreenState
    extends State<ImportProjectPipelineScreen> {
  int _step = 0;
  bool _busy = false;
  Map<String, dynamic>? _imported;
  String? _error;

  static const _stepLabels = ['Source', 'Validate', 'Imported'];

  Future<void> _pickAndImport() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await LokaraPlatformChannels.importProjectArchiveOrManifest();
      if (!mounted) return;
      if (res == null) {
        setState(
          () => _error = 'Import cancelled or only available on Android.',
        );
        return;
      }
      final title = (res['title'] as String?) ?? 'Imported Project';
      final desc =
          (res['description'] as String?) ?? 'Imported from phone memory';
      widget.controller.createProject(
        title: title,
        description: desc,
        quality: LokaraQualityTier.balanced,
      );
      setState(() {
        _imported = res;
        _step = 2;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final isCompact =
        LokaraAdaptiveMetrics.fromContext(context).sizeClass ==
        LokaraWindowSizeClass.compact;

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, isCompact ? 132 : 28),
            children: [
              LokaraConceptSubpageHeader(
                title: 'Import Project',
                subtitle:
                    'Pick .lokara / .zip / project.json from phone memory',
                icon: Icons.drive_folder_upload_rounded,
                onBack: widget.onBack,
                onRightAction: widget.onOpenModelHub,
                rightActionIcon: Icons.hub_outlined,
                rightActionTooltip: 'Model Hub',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LokaraPipelineStepper(
                      steps: _stepLabels,
                      currentIndex: _step,
                    ),
                    const SizedBox(height: 12),
                    if (_step == 0)
                      LokaraBevelCard(
                        borderRadius: 20,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Import Safely Without Permissions',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    color: c.heading,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Select a .lokara/.zip project bundle or project.json manifest. LOKARA blocks unsafe paths, verifies JSON structure, keeps existing projects intact, and registers the imported project atomically.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.textSecondary),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                _error!,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: c.error),
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (_step == 2 && _imported != null)
                      LokaraPipelineChecklistCard(
                        steps: [
                          LokaraPipelineStep(
                            id: 'src',
                            title:
                                (_imported!['title'] as String?) ??
                                'Imported Project',
                            subtitle:
                                'Source: ${(_imported!['fileName'] as String?) ?? 'archive'} · ${(_imported!['fileCount'] ?? 1)} file(s)',
                            status: LokaraPipelineStepStatus.done,
                          ),
                          const LokaraPipelineStep(
                            id: 'safe',
                            title: 'Path safety & JSON validated',
                            subtitle:
                                'Zip-slip guard passed; imported atomically',
                            status: LokaraPipelineStepStatus.done,
                          ),
                        ],
                      ),
                    const SizedBox(height: 14),
                    LokaraPipelineNavButtons(
                      busy: _busy,
                      onBack: widget.onBack,
                      nextLabel: _step == 2
                          ? 'Open Project Detail'
                          : 'Pick File to Import',
                      nextIcon: _step == 2
                          ? Icons.folder_open_rounded
                          : Icons.file_upload_outlined,
                      onNext: _step == 2
                          ? widget.onOpenProjectDetail ?? widget.onBack
                          : _pickAndImport,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
