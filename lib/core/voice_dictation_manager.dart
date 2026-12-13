import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gievapp_front/native_audio_recorder.dart';
import 'package:open_filex/open_filex.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

class VoiceDictationManager extends ChangeNotifier {
  VoiceDictationManager._();
  static final VoiceDictationManager instance = VoiceDictationManager._();

  final SpeechToText _speech = SpeechToText();
  final NativeAudioRecorder _recorder = NativeAudioRecorder();

  // Configuración de ventana extendida de espera ante pausas
  static const Duration _duracionMaxEscucha = Duration(minutes: 10);
  static const Duration _pausaSilencioNativa = Duration(seconds: 12);
  static const Duration _ventanaGraciaPausa = Duration(seconds: 10);

  bool _speechInitialized = false;
  String? _activeFieldKey;
  bool _isListeningOnline = false;
  bool _isRecordingOffline = false;
  bool _isPlayingPreview = false;
  String? _playingAudioPath;
  String _partialText = '';
  int _recordingSeconds = 0;

  bool _userStoppedManually = false;
  bool _restartingOnline = false;
  Timer? _silenceGraceTimer;
  Timer? _recordTimer;
  String? _currentRecordingPath;
  TextEditingController? _activeController;
  String _baseTextBeforeDictation = '';
  ValueChanged<String>? _activeOnOfflineAudioSaved;

  String? get activeFieldKey => _activeFieldKey;
  bool get isListeningOnline => _isListeningOnline;
  bool get isRecordingOffline => _isRecordingOffline;
  bool get isPlayingPreview => _isPlayingPreview;
  String? get playingAudioPath => _playingAudioPath;
  String get partialText => _partialText;
  int get recordingSeconds => _recordingSeconds;

  Future<bool> _solicitarPermisoMicrofono() async {
    if (kIsWeb) return true;
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  Future<String?> toggleMicForField({
    required String fieldKey,
    required TextEditingController controller,
    required bool isOnline,
    String? existingOfflineAudioPath,
    ValueChanged<String>? onOfflineAudioSaved,
    ValueChanged<String>? onError,
  }) async {
    if (kIsWeb) {
      onError?.call('El dictado nativo solo está disponible en la app móvil.');
      return null;
    }

    final bool estabaActivoEsteCampo =
        _activeFieldKey == fieldKey && (_isListeningOnline || _isRecordingOffline);

    if (estabaActivoEsteCampo) {
      return await stopCurrentSession();
    }

    if (_isListeningOnline || _isRecordingOffline) {
      await stopCurrentSession();
    }

    final permisoOk = await _solicitarPermisoMicrofono();
    if (!permisoOk) {
      onError?.call('Permiso de micrófono denegado. Habilítalo en los ajustes del teléfono.');
      return null;
    }

    _userStoppedManually = false;
    _activeFieldKey = fieldKey;
    _activeController = controller;
    _activeOnOfflineAudioSaved = onOfflineAudioSaved;
    _partialText = '';

    if (isOnline) {
      final inicioOnlineOk = await _iniciarDictadoOnline(
        controller: controller,
        onError: onError,
      );
      if (!inicioOnlineOk) {
        await _iniciarGrabacionOffline(
          fieldKey: fieldKey,
          existingOfflineAudioPath: existingOfflineAudioPath,
          onError: onError,
        );
      }
    } else {
      await _iniciarGrabacionOffline(
        fieldKey: fieldKey,
        existingOfflineAudioPath: existingOfflineAudioPath,
        onError: onError,
      );
    }

    notifyListeners();
    return null;
  }

  void _reiniciarTemporizadorGracia() {
    _silenceGraceTimer?.cancel();
    _silenceGraceTimer = Timer(_ventanaGraciaPausa, () {
      if (_isListeningOnline && !_userStoppedManually) {
        stopCurrentSession();
      }
    });
  }

  Future<bool> _iniciarDictadoOnline({
    required TextEditingController controller,
    ValueChanged<String>? onError,
  }) async {
    try {
      if (!_speechInitialized) {
        _speechInitialized = await _speech.initialize(
          onStatus: (status) {
            if (!_isListeningOnline || _userStoppedManually || _restartingOnline) {
              return;
            }
            if (status == 'done' || status == 'notListening') {
              _baseTextBeforeDictation = _activeController?.text.trim() ?? '';
              _partialText = '';
              _reanudarEscuchaTrasPausa();
            }
          },
          onError: (err) {
            if (!_isListeningOnline || _userStoppedManually) return;
            final msg = err.errorMsg.toLowerCase();
            final esTimeoutSilencio = msg.contains('speech_timeout') ||
                msg.contains('no_match') ||
                !err.permanent;

            if (esTimeoutSilencio) {
              _baseTextBeforeDictation = _activeController?.text.trim() ?? '';
              _partialText = '';
              _reanudarEscuchaTrasPausa();
            } else {
              _silenceGraceTimer?.cancel();
              _isListeningOnline = false;
              _activeFieldKey = null;
              _partialText = '';
              notifyListeners();
            }
          },
        );
      }

      if (!_speechInitialized) {
        return false;
      }

      _baseTextBeforeDictation = controller.text.trim();
      _isListeningOnline = true;
      _partialText = '';
      _reiniciarTemporizadorGracia();
      notifyListeners();

      await _ejecutarListen();
      return true;
    } catch (_) {
      _silenceGraceTimer?.cancel();
      _isListeningOnline = false;
      return false;
    }
  }

  Future<void> _ejecutarListen() async {
    await _speech.listen(
      localeId: 'es_ES',
      listenFor: _duracionMaxEscucha,
      pauseFor: _pausaSilencioNativa,
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: false,
        listenMode: ListenMode.dictation,
      ),
      onResult: (result) {
        if (!_isListeningOnline || _userStoppedManually) return;

        _reiniciarTemporizadorGracia();

        final palabras = result.recognizedWords.trim();
        _partialText = palabras;

        if (_activeController != null && palabras.isNotEmpty) {
          final combinado = _baseTextBeforeDictation.isEmpty
              ? palabras
              : '$_baseTextBeforeDictation $palabras';
          _activeController!.text = combinado;
          _activeController!.selection = TextSelection.fromPosition(
            TextPosition(offset: _activeController!.text.length),
          );
        }

        if (result.finalResult) {
          _baseTextBeforeDictation = _activeController?.text.trim() ?? '';
          _partialText = '';
        }
        notifyListeners();
      },
    );
  }

  Future<void> _reanudarEscuchaTrasPausa() async {
    if (_restartingOnline ||
        !_isListeningOnline ||
        _userStoppedManually ||
        _activeController == null) {
      return;
    }

    _restartingOnline = true;
    try {
      await Future.delayed(const Duration(milliseconds: 220));
      if (!_isListeningOnline || _userStoppedManually || _activeController == null) {
        return;
      }
      await _ejecutarListen();
    } catch (_) {
      // Si el motor nativo no permite reabrir, el temporizador de gracia cerrará limpio
    } finally {
      _restartingOnline = false;
    }
  }

  Future<void> _iniciarGrabacionOffline({
    required String fieldKey,
    String? existingOfflineAudioPath,
    ValueChanged<String>? onError,
  }) async {
    try {
      final puedeGrabar = await _recorder.hasPermission();
      if (!puedeGrabar) {
        _activeFieldKey = null;
        onError?.call('No se otorgó permiso para grabar audio.');
        notifyListeners();
        return;
      }

      if (existingOfflineAudioPath != null && existingOfflineAudioPath.isNotEmpty) {
        await eliminarArchivoAudio(existingOfflineAudioPath);
      }

      final filePath = await _recorder.start(fieldKey: fieldKey);

      _currentRecordingPath = filePath;
      _isRecordingOffline = true;
      _recordingSeconds = 0;

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        _recordingSeconds++;
        notifyListeners();
      });

      notifyListeners();
    } catch (e) {
      _isRecordingOffline = false;
      _activeFieldKey = null;
      _currentRecordingPath = null;
      onError?.call('No se pudo iniciar la grabación offline: $e');
      notifyListeners();
    }
  }

  Future<String?> stopCurrentSession({bool notify = true}) async {
    _userStoppedManually = true;
    _silenceGraceTimer?.cancel();
    _silenceGraceTimer = null;
    String? audioGuardado;

    if (_isListeningOnline) {
      try {
        await _speech.stop();
      } catch (_) {}
      _isListeningOnline = false;
    }

    if (_isRecordingOffline) {
      _recordTimer?.cancel();
      _recordTimer = null;
      try {
        final stoppedPath = await _recorder.stop();
        final finalPath = (stoppedPath != null && stoppedPath.isNotEmpty)
            ? stoppedPath
            : _currentRecordingPath;
        if (finalPath != null && finalPath.isNotEmpty && await File(finalPath).exists()) {
          audioGuardado = finalPath;
          _activeOnOfflineAudioSaved?.call(finalPath);
        }
      } catch (_) {}
      _isRecordingOffline = false;
      _currentRecordingPath = null;
      _recordingSeconds = 0;
    }

    _activeFieldKey = null;
    _activeController = null;
    _activeOnOfflineAudioSaved = null;
    _partialText = '';

    if (notify) {
      notifyListeners();
    }
    return audioGuardado;
  }

  Future<void> togglePlayPreview(
    String audioPath, {
    ValueChanged<String>? onError,
  }) async {
    if (audioPath.isEmpty) return;
    final archivo = File(audioPath);
    if (!await archivo.exists()) {
      onError?.call('El archivo de audio grabado ya no existe.');
      return;
    }

    try {
      _isPlayingPreview = true;
      _playingAudioPath = audioPath;
      notifyListeners();

      await OpenFilex.open(audioPath);
    } catch (e) {
      onError?.call('No se pudo reproducir la nota de voz: $e');
    } finally {
      _isPlayingPreview = false;
      _playingAudioPath = null;
      notifyListeners();
    }
  }

  Future<void> eliminarArchivoAudio(String? audioPath) async {
    if (audioPath == null || audioPath.isEmpty) return;
    try {
      final f = File(audioPath);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _silenceGraceTimer?.cancel();
    _recordTimer?.cancel();
    _recorder.dispose();
    super.dispose();
  }
}