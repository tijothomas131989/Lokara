import 'package:flutter/material.dart';

import '../design_system/theme/lokara_color_tokens.dart';
import '../design_system/widgets/lokara_concept_primitives.dart';
import 'lokara_pipeline_models.dart';
import 'lokara_pipeline_router.dart';

/// Shared 20-theme horizontal stepper header for all 7 creation pipelines.
class LokaraPipelineStepper extends StatelessWidget {
  const LokaraPipelineStepper({
    super.key,
    required this.steps,
    required this.currentIndex,
    this.onStepTap,
  });

  final List<String> steps;
  final int currentIndex;
  final ValueChanged<int>? onStepTap;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);

    return LokaraBevelCard(
      borderRadius: 18,
      lipHeight: 2,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0)
                Container(
                  width: 16,
                  height: 2,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  color: i <= currentIndex
                      ? gold
                      : c.divider.withValues(alpha: 0.4),
                ),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onStepTap != null ? () => onStepTap!(i) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < currentIndex
                              ? c.success.withValues(alpha: 0.22)
                              : i == currentIndex
                              ? gold.withValues(alpha: 0.25)
                              : c.chipBackground,
                          border: Border.all(
                            color: i < currentIndex
                                ? c.success
                                : i == currentIndex
                                ? gold
                                : c.cardBorder.withValues(alpha: 0.45),
                          ),
                        ),
                        child: i < currentIndex
                            ? Icon(Icons.check, size: 12, color: c.success)
                            : Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: i == currentIndex ? gold : c.textMuted,
                                ),
                              ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        steps[i],
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: i == currentIndex
                              ? c.heading
                              : c.textSecondary,
                          fontWeight: i == currentIndex
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Compact honest AI routing pill showing which ready phone-memory model
/// (or Rust fallback) powers the current creation pipeline step.
class LokaraModelSlotBadge extends StatelessWidget {
  const LokaraModelSlotBadge({
    super.key,
    required this.slot,
    this.onOpenModelHub,
  });

  final LokaraRoutedModelSlot slot;
  final VoidCallback? onOpenModelHub;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final tint = slot.hasReadyModel ? c.success : c.info;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onOpenModelHub,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: tint.withValues(alpha: 0.12),
          border: Border.all(color: tint.withValues(alpha: 0.42)),
        ),
        child: Row(
          children: [
            Icon(
              slot.hasReadyModel
                  ? Icons.check_circle_outline_rounded
                  : Icons.auto_awesome_outlined,
              size: 15,
              color: tint,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                slot.statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: c.heading,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (onOpenModelHub != null)
              Text(
                slot.hasReadyModel ? 'Hub' : 'Get Model',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tint,
                  fontWeight: FontWeight.w700,
                  fontSize: 10.5,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shared execution checklist card showing `load -> run -> validate -> save -> unload`.
class LokaraPipelineChecklistCard extends StatelessWidget {
  const LokaraPipelineChecklistCard({super.key, required this.steps});

  final List<LokaraPipelineStep> steps;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final gold = LokaraConceptPalette.goldMid(context);

    return LokaraBevelCard(
      borderRadius: 18,
      lipHeight: 2,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0)
              Divider(height: 12, color: c.divider.withValues(alpha: 0.25)),
            Row(
              children: [
                Icon(
                  switch (steps[i].status) {
                    LokaraPipelineStepStatus.done ||
                    LokaraPipelineStepStatus.checkpointed =>
                      Icons.check_circle_rounded,
                    LokaraPipelineStepStatus.failed => Icons.error_rounded,
                    LokaraPipelineStepStatus.running ||
                    LokaraPipelineStepStatus.loadingModel ||
                    LokaraPipelineStepStatus.validating =>
                      Icons.autorenew_rounded,
                    _ => Icons.radio_button_unchecked,
                  },
                  size: 16,
                  color: switch (steps[i].status) {
                    LokaraPipelineStepStatus.done ||
                    LokaraPipelineStepStatus.checkpointed => c.success,
                    LokaraPipelineStepStatus.failed => c.error,
                    LokaraPipelineStepStatus.running ||
                    LokaraPipelineStepStatus.loadingModel ||
                    LokaraPipelineStepStatus.validating => gold,
                    _ => c.textMuted,
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        steps[i].title,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: c.heading,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      Text(
                        steps[i].error ??
                            steps[i].executionLabel ??
                            steps[i].subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: steps[i].error != null
                              ? c.error
                              : c.textSecondary,
                          fontSize: 10.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Consistent bottom Back / Next (or Run) action row across all 7 pipelines.
class LokaraPipelineNavButtons extends StatelessWidget {
  const LokaraPipelineNavButtons({
    super.key,
    required this.onNext,
    required this.nextLabel,
    this.onBack,
    this.nextIcon = Icons.arrow_forward_rounded,
    this.busy = false,
  });

  final VoidCallback? onBack;
  final VoidCallback? onNext;
  final String nextLabel;
  final IconData nextIcon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Row(
      children: [
        if (onBack != null) ...[
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 46),
                foregroundColor: c.heading,
                side: BorderSide(color: c.cardBorder.withValues(alpha: 0.55)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: busy ? null : onBack,
              icon: const Icon(Icons.arrow_back_rounded, size: 17),
              label: const Text('Back'),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          flex: 2,
          child: LokaraBevelButton(
            label: busy ? 'Working...' : nextLabel,
            icon: busy ? Icons.hourglass_top_rounded : nextIcon,
            minHeight: 46,
            borderRadius: 14,
            onPressed: busy ? null : onNext,
          ),
        ),
      ],
    );
  }
}
