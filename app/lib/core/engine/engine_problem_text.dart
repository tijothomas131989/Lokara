import 'engine_client.dart';

/// Words for people; unknown errors never show their internals.
String problemText(Object error) => error is EngineProblem
    ? error.message
    : 'Something unexpected went wrong in the 3D engine.';
