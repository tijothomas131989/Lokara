import 'package:flutter/material.dart';

import '../../core/bridge/lokara_studio_controller.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/widgets/lokara_concept_primitives.dart';

/// Clean concept-styled placeholder for the Library tab (`Library.dc.html`).
/// Wired directly into World Editor, Projects, and Studio until its dedicated
/// page-by-page redesign pass.
class LokaraLibraryHubScreen extends StatelessWidget {
  const LokaraLibraryHubScreen({
    super.key,
    required this.controller,
    required this.onOpenWorldEditor,
    required this.onOpenProjects,
    required this.onOpenStudio,
  });

  final LokaraStudioController controller;
  final VoidCallback onOpenWorldEditor;
  final VoidCallback onOpenProjects;
  final VoidCallback onOpenStudio;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final entries = [
      (
        title: 'Sky Citadel',
        meta: 'Seed 4821 · 4 zones',
        img: 'assets/concept/home/world_sky_citadel.jpg',
        onTap: onOpenWorldEditor,
      ),
      (
        title: 'Oak Village',
        meta: 'Seed 1307 · 2 zones',
        img: 'assets/concept/home/world_oak_village.jpg',
        onTap: onOpenWorldEditor,
      ),
      (
        title: 'Forest Journey',
        meta: '${controller.visibleProjects.length} active projects',
        img: 'assets/concept/home/proj_forest_journey.jpg',
        onTap: onOpenProjects,
      ),
      (
        title: 'Tower of Babel',
        meta: 'Architecture preset',
        img: 'assets/concept/home/proj_tower_of_babel.jpg',
        onTap: onOpenStudio,
      ),
    ];

    return LokaraAmbientGlowBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 118),
            children: [
              const LokaraSectionTitleBar(title: 'Generated Worlds & Assets'),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 1.08,
                ),
                itemCount: entries.length,
                itemBuilder: (context, i) {
                  final e = entries[i];
                  return LokaraBevelCard(
                    goldTrim: i < 2,
                    borderRadius: 20,
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
                    onTap: e.onTap,
                    semanticLabel: 'Open ${e.title}',
                    child: Column(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.asset(
                              e.img,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          e.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: c.heading,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        Text(
                          e.meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: c.textSecondary, fontSize: 11),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),
              LokaraBevelCard(
                highlight: true,
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Text(
                      'Library Page Redesign Queued',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tap any world above to inspect it in World Editor, or manage projects and exports.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: c.textSecondary),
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
