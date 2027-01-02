import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/licences.dart';

/// Nothing is loaded here: the engine starts when a page first needs it.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerLicences();
  runApp(const ProviderScope(child: LokaraApp()));
}
