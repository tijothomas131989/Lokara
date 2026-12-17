import 'package:flutter/material.dart';

import '../../core/design_system/layout/window_size_class.dart';
import '../../core/design_system/theme/lokara_color_tokens.dart';
import '../../core/design_system/theme/lokara_theme_engine.dart';
import '../../core/design_system/theme/lokara_theme_family.dart';
import '../../core/design_system/theme/lokara_theme_palettes.dart';
import '../../core/design_system/widgets/center_aligned_sections.dart';
import '../../core/design_system/widgets/lokara_cards.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.themeController,
    required this.onOpenDiagnostics,
  });

  final LokaraThemeController themeController;
  final VoidCallback onOpenDiagnostics;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final metrics = LokaraAdaptiveMetrics.fromContext(context);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: metrics.maxContentWidth),
        child: ListView(
          padding: EdgeInsets.all(metrics.horizontalPadding),
          children: [
            LokaraCard(
              type: LokaraCardType.highlight,
              child: Column(
                children: [
                  const LokaraSectionHeader(
                    title: 'Diagnostics & Health Control Center',
                    subtitle: 'Live 14-subsystem runtime audit, incident ledger, and sanitized report export',
                  ),
                  const SizedBox(height: 10),
                  LokaraPrimaryButton(
                    label: 'Open Diagnostics Center',
                    icon: Icons.monitor_heart_rounded,
                    onPressed: onOpenDiagnostics,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            LokaraCard(
              child: Column(
                children: [
                  const LokaraSectionHeader(
                    title: 'Global 20-Appearance Theme Engine',
                    subtitle: '10 unmistakable theme families × Light / Dark mode toggle (zero Deep Black / AMOLED duplicates)',
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<LokaraThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: LokaraThemeMode.light,
                        icon: Icon(Icons.light_mode_rounded),
                        label: Text('Light Mode'),
                      ),
                      ButtonSegment(
                        value: LokaraThemeMode.dark,
                        icon: Icon(Icons.dark_mode_rounded),
                        label: Text('Dark Mode'),
                      ),
                    ],
                    selected: {themeController.mode},
                    onSelectionChanged: (set) {
                      themeController.setMode(set.first);
                    },
                  ),
                  const SizedBox(height: 16),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: LokaraThemeFamily.values.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount:
                          metrics.sizeClass == LokaraWindowSizeClass.compact
                          ? 2
                          : metrics.gridColumns,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 126,
                    ),
                    itemBuilder: (context, idx) {
                      final fam = LokaraThemeFamily.values[idx];
                      final selected = fam == themeController.family;
                      final preview = LokaraThemePalettes.tokensFor(
                        fam,
                        themeController.mode,
                      );
                      return LokaraCard(
                        selected: selected,
                        padding: const EdgeInsets.all(10),
                        onTap: () => themeController.setFamily(fam),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              height: 28,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: preview.cardBorder),
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    preview.backgroundStart,
                                    preview.backgroundMiddle,
                                    preview.accent,
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              fam.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(color: c.heading),
                            ),
                            Text(
                              fam.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.textMuted),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
