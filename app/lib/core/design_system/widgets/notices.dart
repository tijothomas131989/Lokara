import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'buttons.dart';

/// Something takes a while.
class Waiting extends StatelessWidget {
  const Waiting(this.what, {super.key});

  final String what;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Gap.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: Gap.medium),
          Text(
            what,
            textAlign: TextAlign.center,
            style: context.texts.bodyLarge,
          ),
        ],
      ),
    ),
  );
}

/// Something went wrong: what, and what to do.
class Trouble extends StatelessWidget {
  const Trouble({required this.message, required this.onRetry, super.key});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(Gap.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.error_outline,
            size: touchTarget,
            color: context.colors.problem,
          ),
          const SizedBox(height: Gap.medium),
          Text(
            message,
            textAlign: TextAlign.center,
            style: context.texts.bodyLarge,
          ),
          const SizedBox(height: Gap.medium),
          QuietButton(
            label: 'Try again',
            icon: Icons.refresh,
            onPressed: onRetry,
          ),
        ],
      ),
    ),
  );
}
