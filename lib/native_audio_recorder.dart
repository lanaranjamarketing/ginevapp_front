import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class NativeAudioRecorder {
  static const MethodChannel _channel =
      MethodChannel('com.example.gievapp_front/audio_recorder');

  Future<bool> hasPermission() async {
    final status = await Permission.microphone.status;
    if (status.isGranted) return true;
    final req = await Permission.microphone.request();
    return req.isGranted;
  }

  Future<String?> start({String? path, String? fieldKey}) async {
    return await _channel.invokeMethod<String>('start', {
      'path': path,
      'fieldKey': fieldKey,
    });
  }

  Future<String?> stop() async {
    return await _channel.invokeMethod<String>('stop');
  }

  Future<void> dispose() async {
    try {
      await _channel.invokeMethod<void>('dispose');
    } catch (_) {}
  }
}