import 'dart:ffi' as ffi;
import 'dart:io' show Platform;
import 'dart:typed_data';

typedef _LokaraInitNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  ffi.Uint64,
);
typedef _LokaraInitDart = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
  int,
);

typedef _LokaraPingNative = ffi.Pointer<ffi.Char> Function();
typedef _LokaraPingDart = ffi.Pointer<ffi.Char> Function();

typedef _LokaraDiagNative = ffi.Pointer<ffi.Char> Function(
  ffi.Pointer<ffi.Char>,
);
typedef _LokaraDiagDart = ffi.Pointer<ffi.Char> Function(ffi.Pointer<ffi.Char>);

typedef _LokaraFreeNative = ffi.Void Function(ffi.Pointer<ffi.Char>);
typedef _LokaraFreeDart = void Function(ffi.Pointer<ffi.Char>);

/// Native `dart:ffi` binding to `lokara_bridge` across Android, iOS, macOS,
/// Windows, and Linux. Gracefully returns `null` when running UI-only tests
/// without a compiled native dynamic library.
class LokaraNativeBridge {
  LokaraNativeBridge._() {
    _lib = _openLibrary();
    if (_lib != null) {
      _init = _lib!.lookupFunction<_LokaraInitNative, _LokaraInitDart>(
        'lokara_init',
      );
      _ping = _lib!.lookupFunction<_LokaraPingNative, _LokaraPingDart>(
        'lokara_ping',
      );
      _diag = _lib!.lookupFunction<_LokaraDiagNative, _LokaraDiagDart>(
        'lokara_run_diagnostics',
      );
      _free = _lib!.lookupFunction<_LokaraFreeNative, _LokaraFreeDart>(
        'lokara_free_string',
      );
    }
  }

  static final LokaraNativeBridge instance = LokaraNativeBridge._();

  ffi.DynamicLibrary? _lib;
  _LokaraInitDart? _init;
  _LokaraPingDart? _ping;
  _LokaraDiagDart? _diag;
  _LokaraFreeDart? _free;

  bool get isNativeLoaded => _lib != null;

  static ffi.DynamicLibrary? _openLibrary() {
    try {
      if (Platform.isAndroid || Platform.isLinux) {
        return ffi.DynamicLibrary.open('liblokara_bridge.so');
      }
      if (Platform.isWindows) {
        return ffi.DynamicLibrary.open('lokara_bridge.dll');
      }
      if (Platform.isMacOS) {
        return ffi.DynamicLibrary.open('liblokara_bridge.dylib');
      }
      if (Platform.isIOS) {
        return ffi.DynamicLibrary.process();
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  String? tryInit(String appDataRoot, int freeRamMb) {
    final initFn = _init;
    if (initFn == null) return null;
    final ptr = _allocUtf8(appDataRoot);
    try {
      final outPtr = initFn(ptr, freeRamMb);
      return _consumeUtf8(outPtr);
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? tryPing() {
    final pingFn = _ping;
    if (pingFn == null) return null;
    return _consumeUtf8(pingFn());
  }

  String? tryRunDiagnostics(String auditedAtUtc) {
    final diagFn = _diag;
    if (diagFn == null) return null;
    final ptr = _allocUtf8(auditedAtUtc);
    try {
      final outPtr = diagFn(ptr);
      return _consumeUtf8(outPtr);
    } finally {
      _freeAlloc(ptr);
    }
  }

  String? _consumeUtf8(ffi.Pointer<ffi.Char> ptr) {
    if (ptr == ffi.nullptr) return null;
    try {
      final u8 = ptr.cast<ffi.Uint8>();
      int len = 0;
      while (u8[len] != 0) {
        len++;
      }
      return String.fromCharCodes(u8.asTypedList(len));
    } finally {
      _free?.call(ptr);
    }
  }

  // Lightweight self-contained UTF-8 allocator using dart:ffi NativeCallable/calloc-free approach
  // via libc malloc/free resolved dynamically from process symbols.
  static final ffi.Pointer<ffi.Void> Function(int) _malloc =
      ffi.DynamicLibrary.process().lookupFunction<
        ffi.Pointer<ffi.Void> Function(ffi.Size),
        ffi.Pointer<ffi.Void> Function(int)
      >('malloc');
  static final void Function(ffi.Pointer<ffi.Void>) _cFree =
      ffi.DynamicLibrary.process().lookupFunction<
        ffi.Void Function(ffi.Pointer<ffi.Void>),
        void Function(ffi.Pointer<ffi.Void>)
      >('free');

  static ffi.Pointer<ffi.Char> _allocUtf8(String s) {
    final bytes = Uint8List.fromList(s.codeUnits);
    final mem = _malloc(bytes.length + 1).cast<ffi.Uint8>();
    for (int i = 0; i < bytes.length; i++) {
      mem[i] = bytes[i];
    }
    mem[bytes.length] = 0;
    return mem.cast<ffi.Char>();
  }

  static void _freeAlloc(ffi.Pointer<ffi.Char> ptr) {
    _cFree(ptr.cast<ffi.Void>());
  }
}
