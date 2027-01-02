import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/design_system/theme/app_theme.dart';
import 'core/navigation/router.dart';

class LokaraApp extends ConsumerWidget {
  const LokaraApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'LOKARA',
    debugShowCheckedModeBanner: false,
    theme: royalSapphireDark,
    routerConfig: ref.watch(routerProvider),
  );
}
