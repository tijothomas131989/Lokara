import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/theme/app_theme.dart';
import '../../../core/design_system/widgets/buttons.dart';
import '../../../core/design_system/widgets/lokara_page.dart';
import '../../../core/design_system/widgets/panel.dart';
import '../state/report.dart';

class ReportPage extends ConsumerWidget {
  const ReportPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(reportProvider);
    return LokaraPage(
      title: 'Report',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Move around in the 3D View for a minute, draw a Final Picture and '
            'make a Film first. Then copy this and send it.',
            textAlign: TextAlign.center,
            style: context.texts.bodyMedium,
          ),
          for (final MapEntry(key: title, value: lines)
              in report.sections.entries) ...[
            SectionTitle(title),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final MapEntry(key: name, :value) in lines.entries)
                    Reading(name, value),
                ],
              ),
            ),
          ],
          const SizedBox(height: Gap.large),
          GoldButton(
            label: 'Copy the report',
            icon: Icons.copy_outlined,
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: report.asText));
              messenger.showSnackBar(
                const SnackBar(content: Text('Copied. Paste it in the chat.')),
              );
            },
          ),
        ],
      ),
    );
  }
}
