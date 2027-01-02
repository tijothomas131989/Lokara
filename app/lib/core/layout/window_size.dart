import 'package:flutter/widgets.dart';

/// Lines longer than this are tiring to read.
const double readingWidth = 640;

/// Android's own classes, so the layout matches other apps.
enum WindowSize {
  compact,
  medium,
  expanded;

  static WindowSize of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return switch (width) {
      < 600 => compact,
      < 840 => medium,
      _ => expanded,
    };
  }
}
