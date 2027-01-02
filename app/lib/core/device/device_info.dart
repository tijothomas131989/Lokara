import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How hot the device says it is, in Android's own steps.
enum Heat {
  none('Normal'),
  light('Slightly warm'),
  moderate('Warm'),
  severe('Hot, slowing down'),
  critical('Very hot'),
  emergency('Too hot'),
  shutdown('Shutting down'),
  unknown('Not reported');

  const Heat(this.words);

  final String words;
}

class DeviceInfo {
  const DeviceInfo({
    required this.model,
    required this.android,
    required this.memoryMb,
    required this.processorCores,
    required this.processor,
    required this.heat,
  });

  final String model;
  final String android;
  final int memoryMb;
  final int processorCores;
  final String processor;
  final Heat heat;
}

abstract interface class DeviceReader {
  Future<DeviceInfo> read();
}

class AndroidDeviceReader implements DeviceReader {
  static const _channel = MethodChannel('app.lokara.studio/device');

  @override
  Future<DeviceInfo> read() async {
    final map = (await _channel.invokeMapMethod<String, Object?>('read'))!;
    final heat = map['heat']! as int;
    return DeviceInfo(
      model: map['model']! as String,
      android: map['android']! as String,
      memoryMb: map['memoryMb']! as int,
      processorCores: map['cores']! as int,
      processor: map['processor']! as String,
      heat: heat >= 0 && heat < Heat.unknown.index
          ? Heat.values[heat]
          : Heat.unknown,
    );
  }
}

final deviceReaderProvider = Provider<DeviceReader>(
  (_) => AndroidDeviceReader(),
);

final deviceInfoProvider = FutureProvider.autoDispose<DeviceInfo>(
  (ref) => ref.watch(deviceReaderProvider).read(),
  retry: (_, _) => null,
);
