import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';

class VoiceDictationManager extends ChangeNotifier {
  VoiceDictationManager._();
  static final VoiceDictationManager instance = VoiceDictationManager._();

  final SpeechToText _speech = SpeechToText();
  final AudioRecorder _recorder = AudioRecorder();

  bool _speechInitialized = false;
  String? _activeFieldKey;
  bool _isListeningOnline = false;
  bool _isRecordingOffline = false;
  bool _isPlayingPreview = false;
  String? _playingAudioPath;
  String _partialText = '';
  int _recordingSeconds = 0;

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

  Future<bool> _iniciarDictadoOnline({
    required TextEditingController controller,
    ValueChanged<String>? onError,
  }) async {
    try {
      if (!_speechInitialized) {
        _speechInitialized = await _speech.initialize(
          onStatus: (status) {
            if ((status == 'done' || status == 'notListening') && _isListeningOnline) {
              _isListeningOnline = false;
              _activeFieldKey = null;
              _partialText = '';
              notifyListeners();
            }
          },
          onError: (err) {
            _isListeningOnline = false;
            _activeFieldKey = null;
            _partialText = '';
            notifyListeners();
          },
        );
      }

      if (!_speechInitialized) {
        return false;
      }

      _baseTextBeforeDictation = controller.text.trim();
      _isListeningOnline = true;
      _partialText = '';
      notifyListeners();

      await _speech.listen(
        localeId: 'es_ES',
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
        ),
        onResult: (result) {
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

      return true;
    } catch (_) {
      _isListeningOnline = false;
      return false;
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

      final baseDir = await getApplicationDocumentsDirectory();
      final audiosDir = Directory(p.join(baseDir.path, 'ginevapp_offline', 'audios_voz'));
      if (!await audiosDir.exists()) {
        await audiosDir.create(recursive: true);
      }

      final safeKey = fieldKey.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final filePath = p.join(
        audiosDir.path,
        'voz_${safeKey}_${DateTime.now().millisecondsSinceEpoch}.m4a',
      );

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: filePath,
      );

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
    _recordTimer?.cancel();
    _recorder.dispose();
    super.dispose();
  }
}