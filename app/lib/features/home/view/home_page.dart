import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/theme/app_theme.dart';
import '../../../core/design_system/widgets/buttons.dart';
import '../../../core/design_system/widgets/lokara_page.dart';
import '../../../core/design_system/widgets/panel.dart';
import '../../../core/navigation/routes.dart';

/// The start of the Stage 0 test app.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => LokaraPage(
    title: 'LOKARA',
    isStart: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ClipRRect(
            // The logo has round corners itself, on black; cut just inside them.
            borderRadius: BorderRadius.circular(28),
            child: Image.asset(
              'assets/brand/logo.webp',
              width: 148,
              height: 148,
              semanticLabel: 'LOKARA logo',
            ),
          ),
        ),
        const SizedBox(height: Gap.medium),
        Text(
          'Stage 0: a test of speed and picture quality on this device.',
          textAlign: TextAlign.center,
          style: context.texts.bodyLarge,
        ),
        const SizedBox(height: Gap.large),
        const _Entry(
          icon: Icons.view_in_ar_outlined,
          title: '3D View',
          text: 'Walk around a small place and see how smoothly it moves.',
          route: Routes.viewport,
        ),
        const SizedBox(height: Gap.medium),
        const _Entry(
          icon: Icons.photo_camera_outlined,
          title: 'Final Picture',
          text: 'Draw one frame at film quality and time it.',
          route: Routes.picture,
        ),
        const SizedBox(height: Gap.medium),
        const _Entry(
          icon: Icons.movie_outlined,
          title: 'Film',
          text: 'Make a 10-second video, piece by piece, and watch it.',
          route: Routes.film,
        ),
        const SizedBox(height: Gap.medium),
        const _Entry(
          icon: Icons.fact_check_outlined,
          title: 'Report',
          text: 'The measured numbers, ready to copy and send.',
          route: Routes.report,
        ),
        const SizedBox(height: Gap.large),
        Center(
          child: QuietButton(
            label: 'Licences',
            icon: Icons.description_outlined,
            onPressed: () => context.push(Routes.licences),
          ),
        ),
      ],
    ),
  );
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.title,
    required this.text,
    required this.route,
  });

  final IconData icon;
  final String title;
  final String text;
  final String route;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Panel(
      onTap: () => context.push(route),
      child: Column(
        children: [
          Icon(icon, size: 32, color: context.colors.accent),
          const SizedBox(height: Gap.small),
          Text(title, style: context.texts.titleLarge),
          const SizedBox(height: 4),
          Text(
            text,
            textAlign: TextAlign.center,
            style: context.texts.bodySmall,
          ),
        ],
      ),
    ),
  );
}
