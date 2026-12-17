import 'package:flutter/material.dart';

import 'app/lokara_app.dart';

/// Non-blocking startup entry point (Constitution Part VI):
/// Renders frame 1 immediately with zero synchronous disk, checksum, or Rust probes.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LokaraApp());
}
