import 'package:flutter/material.dart';

import '../../core/bridge/lokara_models.dart';
import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';

class CreateStudioScreen extends StatefulWidget {
  const CreateStudioScreen({
    super.key,
    required this.controller,
    required this.onCreated,
  });

  final LokaraStudioController controller;
  final VoidCallback onCreated;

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

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);

    final storyPane = LokaraCard(
      type: LokaraCardType.blueprint,
      child: Column(
        children: [
          const LokaraSectionHeader(
            title: 'Story & Creative Brief',
            subtitle: 'AI Director converts this into validated JSON using semantic anchors',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _titleController,
            textAlign: TextAlign.start,
            decoration: InputDecoration(
              labelText: 'Project Title',
              filled: true,
              fillColor: c.inputBackground,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.inputBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.inputFocusedBorder, width: 1.8),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Documented center-alignment exception: multi-line story input uses start alignment
          TextField(
            controller: _briefController,
            minLines: 4,
            maxLines: 7,
            textAlign: TextAlign.start,
            decoration: InputDecoration(
              labelText: 'Scene Story / Creative Prompt',
              alignLabelWithHint: true,
              filled: true,
              fillColor: c.inputBackground,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.inputBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.inputFocusedBorder, width: 1.8),
              ),
            ),
          ),
        ],
      ),
    );

    final prefsPane = LokaraCard(
      child: Column(
        children: [
          const LokaraSectionHeader(
            title: 'Production Preferences',
            subtitle: 'Honest simulation fidelity and deterministic generation budgets',
          ),
          const SizedBox(height: 12),
          Text(
            'Simulation & Render Quality',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: c.heading),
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
                selectedColor: c.chipSelected,
                backgroundColor: c.chipBackground,
                side: BorderSide(
                  color: selected ? c.cardSelectedBorder : c.chipBorder,
                ),
                onSelected: (_) => setState(() => _quality = tier),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          Text(
            _quality.description,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 16),
          Text(
            'Primary Output Target',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: c.heading),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children:
                [
                  'Explore 3D',
                  'Still Image',
                  'Video',
                  '3D Print (STL/3MF)',
                ].map((out) {
                  final selected = out == _selectedOutput;
                  return ChoiceChip(
                    label: Text(out),
                    selected: selected,
                    selectedColor: c.chipSelected,
                    backgroundColor: c.chipBackground,
                    side: BorderSide(
                      color: selected ? c.cardSelectedBorder : c.chipBorder,
                    ),
                    onSelected: (_) => setState(() => _selectedOutput = out),
                  );
                }).toList(),
          ),
          const SizedBox(height: 20),
          LokaraPrimaryButton(
            label: 'Plan & Generate World',
            icon: Icons.auto_awesome_rounded,
            onPressed: () {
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
    );

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
        child: ListView(
          padding: EdgeInsets.all(metrics.horizontalPadding),
          children: metrics.isMultiPane
              ? [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: storyPane),
                      const SizedBox(width: 16),
                      Expanded(child: prefsPane),
                    ],
                  ),
                ]
              : [storyPane, const SizedBox(height: 16), prefsPane],
        ),
      ),
    );
  }
}
