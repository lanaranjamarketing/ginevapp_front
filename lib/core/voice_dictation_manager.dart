import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum VoiceSessionMode {
  none,
  onlineSpeech,
  offlineRecord,
}

class VoiceDictationManager extends ChangeNotifier {
  VoiceDictationManager._();
  static final VoiceDictationManager instance = VoiceDictationManager._();

  final SpeechToText _speechToText = SpeechToText();
  final AudioRecorder _audioRecorder = AudioRecorder();

  bool _speechInitialized = false;
  String? _activeFieldKey;
  VoiceSessionMode _activeMode = VoiceSessionMode.none;
  String? _currentOfflinePath;
  Timer? _recordingTicker;
  int _recordingSeconds = 0;

  // Callbacks asociados al campo actualmente activo
  void Function(String text, bool isFinal)? _onSpeechResult;
  void Function(String? savedFilePath)? _onOfflineFinished;
  void Function(String message)? _onError;

  String? get activeFieldKey => _activeFieldKey;
  VoiceSessionMode get activeMode => _activeMode;
  int get recordingSeconds => _recordingSeconds;

  bool get isSupportedMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  bool isFieldListening(String fieldKey) =>
      _activeFieldKey == fieldKey && _activeMode == VoiceSessionMode.onlineSpeech;

  bool isFieldRecording(String fieldKey) =>
      _activeFieldKey == fieldKey && _activeMode == VoiceSessionMode.offlineRecord;

  /// Solicita permiso de micrófono de forma limpia
  Future<bool> _asegurarPermisoMicrofono() async {
    if (!isSupportedMobile) return false;
    final status = await Permission.microphone.status;
    if (status.isGranted) return true;
    final result = await Permission.microphone.request();
    return result.isGranted;
  }

  /// Detiene cualquier sesión activa (online u offline) antes de iniciar otra
  Future<void> stopCurrentSession({bool notify = true}) async {
    final prevMode = _activeMode;
    final prevPath = _currentOfflinePath;
    final offlineCallback = _onOfflineFinished;

    _recordingTicker?.cancel();
    _recordingTicker = null;
    _recordingSeconds = 0;

    _activeFieldKey = null;
    _activeMode = VoiceSessionMode.none;
    _currentOfflinePath = null;
    _onSpeechResult = null;
    _onOfflineFinished = null;
    _onError = null;

    if (prevMode == VoiceSessionMode.onlineSpeech) {
      try {
        if (_speechToText.isListening) {
          await _speechToText.stop();
        }
      } catch (_) {}
    } else if (prevMode == VoiceSessionMode.offlineRecord) {
      String? finalPath;
      try {
        final stoppedPath = await _audioRecorder.stop();
        finalPath = stoppedPath ?? prevPath;
      } catch (_) {
        finalPath = prevPath;
      }

      if (finalPath != null && finalPath.isNotEmpty) {
        final file = File(finalPath);
        if (await file.exists() && await file.length() > 512) {
          offlineCallback?.call(finalPath);
        } else {
          if (await file.exists()) {
            try {
              await file.delete();
            } catch (_) {}
          }
          offlineCallback?.call(null);
        }
      } else {
        offlineCallback?.call(null);
      }
    }

    if (notify) {
      notifyListeners();
    }
  }

  /// Inicia dictado en tiempo real (Modo Online) para un campo específico
  Future<bool> startOnlineDictation({
    required String fieldKey,
    required void Function(String text, bool isFinal) onResult,
    void Function(String message)? onError,
  }) async {
    if (!isSupportedMobile) return false;

    // Si ya estaba dictando en este mismo campo, lo detenemos (toggle)
    if (isFieldListening(fieldKey)) {
      await stopCurrentSession();
      return false;
    }

    // Cerrar limpiamente cualquier otro campo activo antes de abrir este
    await stopCurrentSession(notify: false);

    final tienePermiso = await _asegurarPermisoMicrofono();
    if (!tienePermiso) {
      onError?.call('Permiso de micrófono denegado. Habilítalo en los ajustes del teléfono.');
      notifyListeners();
      return false;
    }

    if (!_speechInitialized) {
      try {
        _speechInitialized = await _speechToText.initialize(
          onError: _handleSpeechError,
          onStatus: _handleSpeechStatus,
        );
      } catch (e) {
        _speechInitialized = false;
      }
    }

    if (!_speechInitialized) {
      onError?.call('El reconocimiento de voz no está disponible en este dispositivo.');
      notifyListeners();
      return false;
    }

    _activeFieldKey = fieldKey;
    _activeMode = VoiceSessionMode.onlineSpeech;
    _onSpeechResult = onResult;
    _onError = onError;
    notifyListeners();

    try {
      await _speechToText.listen(
        onResult: _handleSpeechResult,
        localeId: 'es_ES',
        listenFor: const Duration(minutes: 5),
        pauseFor: const Duration(seconds: 6),
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
        ),
      );
      return true;
    } catch (e) {
      await stopCurrentSession();
      onError?.call('No se pudo iniciar el dictado por voz.');
      return false;
    }
  }

  /// Inicia grabación local .m4a (Modo Offline) para un campo específico
  Future<bool> startOfflineRecording({
    required String fieldKey,
    required void Function(String? savedFilePath) onFinished,
    void Function(String message)? onError,
  }) async {
    if (!isSupportedMobile) return false;

    // Si ya estaba grabando en este mismo campo, detenemos y guardamos el archivo
    if (isFieldRecording(fieldKey)) {
      await stopCurrentSession();
      return false;
    }

    // Detener y guardar cualquier sesión previa en otro campo
    await stopCurrentSession(notify: false);

    final tienePermiso = await _asegurarPermisoMicrofono();
    if (!tienePermiso) {
      onError?.call('Permiso de micrófono denegado. Habilítalo en los ajustes del teléfono.');
      notifyListeners();
      return false;
    }

    try {
      final baseDir = await getApplicationDocumentsDirectory();
      final audioDir = Directory(p.join(baseDir.path, 'ginevapp_offline', 'audios'));
      if (!await audioDir.exists()) {
        await audioDir.create(recursive: true);
      }

      final safeKey = fieldKey.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
      final fileName = 'voz_${safeKey}_${DateTime.now().millisecondsSinceEpoch}.m4a';
      final fullPath = p.join(audioDir.path, fileName);

      const config = RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000,
        sampleRate: 16000,
        numChannels: 1,
      );

      await _audioRecorder.start(config, path: fullPath);

      _activeFieldKey = fieldKey;
      _activeMode = VoiceSessionMode.offlineRecord;
      _currentOfflinePath = fullPath;
      _onOfflineFinished = onFinished;
      _onError = onError;
      _recordingSeconds = 0;

      _recordingTicker?.cancel();
      _recordingTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        _recordingSeconds++;
        notifyListeners();
      });

      notifyListeners();
      return true;
    } catch (e) {
      await stopCurrentSession();
      onError?.call('No se pudo iniciar la grabación de audio offline.');
      return false;
    }
  }

  void _handleSpeechResult(SpeechRecognitionResult result) {
    if (_activeMode != VoiceSessionMode.onlineSpeech) return;
    _onSpeechResult?.call(result.recognizedWords, result.finalResult);
  }

  void _handleSpeechError(SpeechRecognitionError error) {
    if (_activeMode != VoiceSessionMode.onlineSpeech) return;
    final errCallback = _onError;
    if (error.permanent) {
      stopCurrentSession();
      errCallback?.call('Dictado detenido (${error.errorMsg}).');
    }
  }

  void _handleSpeechStatus(String status) {
    if (_activeMode != VoiceSessionMode.onlineSpeech) return;
    if (status == 'done' || status == 'notListening') {
      stopCurrentSession();
    }
  }

  /// Elimina un archivo de audio local descartado por el médico
  Future<void> eliminarArchivoAudio(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _recordingTicker?.cancel();
    _audioRecorder.dispose();
    super.dispose();
  }
}