import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import 'app/lokara_app.dart';
import 'core/bridge/lokara_incident_log.dart';

/// Non-blocking startup entry point (Constitution Part VI):
/// Renders frame 1 immediately while installing global crash/incident handlers.
void main() {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    unawaited(
      LokaraIncidentLog.record(
        subsystemName: 'Flutter UI',
        whatHappened: details.exceptionAsString(),
        whyItHappened:
            details.stack?.toString().split('\n').take(6).join(' | ') ??
            'No stack trace available.',
        whatWasAffected: details.library ?? 'Flutter widget tree',
        currentStatus: 'UNCAUGHT_UI_ERROR',
      ),
    );
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    unawaited(
      LokaraIncidentLog.record(
        subsystemName: 'Dart Runtime',
        whatHappened: error.toString(),
        whyItHappened: stack.toString().split('\n').take(6).join(' | '),
        whatWasAffected: 'Async isolate / platform task',
        currentStatus: 'UNCAUGHT_ASYNC_ERROR',
      ),
    );
    return true;
  };

  runApp(const LokaraApp());
}
