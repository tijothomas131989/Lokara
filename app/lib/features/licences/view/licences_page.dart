import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/theme/app_theme.dart';

/// Flutter's own licence page, on a solid background of the present look.
class LicencesPage extends StatelessWidget {
  const LicencesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final back = context.colors.background.first;
    return Theme(
      data: theme.copyWith(
        scaffoldBackgroundColor: back,
        cardColor: back,
        appBarTheme: AppBarTheme(
          centerTitle: true,
          backgroundColor: back,
          foregroundColor: context.colors.text,
        ),
      ),
      child: const LicensePage(applicationName: 'LOKARA'),
    );
  }
}
