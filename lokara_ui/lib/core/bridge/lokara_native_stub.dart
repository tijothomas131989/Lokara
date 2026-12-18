/// Web / non-FFI fallback when `dart:ffi` is unavailable.
class LokaraNativeBridge {
  LokaraNativeBridge._();
  static final LokaraNativeBridge instance = LokaraNativeBridge._();

  bool get isNativeLoaded => false;

  String? tryInit(String appDataRoot, int freeRamMb) => null;
  String? tryPing() => null;
  String? tryRunDiagnostics(String auditedAtUtc) => null;
}
