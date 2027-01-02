import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/theme/app_theme.dart';
import '../design_system/widgets/buttons.dart';
import '../design_system/widgets/lokara_page.dart';
import 'routes.dart';

class UnknownPage extends StatelessWidget {
  const UnknownPage({super.key});

  @override
  Widget build(BuildContext context) => LokaraPage(
    title: 'Page Not Found',
    child: Column(
      children: [
        const SizedBox(height: Gap.large),
        Text(
          'This address does not lead anywhere in LOKARA.',
          textAlign: TextAlign.center,
          style: context.texts.bodyLarge,
        ),
        const SizedBox(height: Gap.large),
        GoldButton(
          label: 'Go to the start',
          icon: Icons.home_outlined,
          onPressed: () => context.go(Routes.home),
        ),
      ],
    ),
  );
}
