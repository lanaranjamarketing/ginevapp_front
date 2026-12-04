import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../connectivity_service.dart';
import '../voice_dictation_manager.dart';

class CampoTextoConVoz extends StatefulWidget {
  final String fieldKey;
  final TextEditingController controller;
  final InputDecoration? decoration;
  final int maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final String? initialOfflineAudioPath;
  final ValueChanged<String?>? onOfflineAudioChanged;

  const CampoTextoConVoz({
    super.key,
    required this.fieldKey,
    required this.controller,
    this.decoration,
    this.maxLines = 3,
    this.minLines,
    this.keyboardType,
    this.enabled = true,
    this.onChanged,
    this.initialOfflineAudioPath,
    this.onOfflineAudioChanged,
  });

  @override
  State<CampoTextoConVoz> createState() => _CampoTextoConVozState();
}

class _CampoTextoConVozState extends State<CampoTextoConVoz> {
  final dynamic _manager = VoiceDictationManager.instance;
  final ConnectivityService _connectivity = ConnectivityService.instance;

  String? _offlineAudioPath;

  @override
  void initState() {
    super.initState();
    _offlineAudioPath = widget.initialOfflineAudioPath;
    _manager.addListener(_onManagerChanged);
    _connectivity.addListener(_onConnectivityChanged);
  }

  @override
  void didUpdateWidget(covariant CampoTextoConVoz oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialOfflineAudioPath != oldWidget.initialOfflineAudioPath &&
        widget.initialOfflineAudioPath != _offlineAudioPath) {
      _offlineAudioPath = widget.initialOfflineAudioPath;
    }
  }

  @override
  void dispose() {
    _manager.removeListener(_onManagerChanged);
    _connectivity.removeListener(_onConnectivityChanged);
    super.dispose();
  }

  void _onManagerChanged() {
    if (mounted) setState(() {});
  }

  void _onConnectivityChanged() {
    if (mounted) setState(() {});
  }

  bool get _estaActivoEsteCampo =>
      _manager.activeFieldKey == widget.fieldKey &&
      (_manager.isListeningOnline == true || _manager.isRecordingOffline == true);

  bool get _estaReproduciendoEsteCampo =>
      _manager.isPlayingPreview == true &&
      _manager.playingAudioPath == _offlineAudioPath;

  Future _onMicPressed() async {
    if (!widget.enabled) return;

    final resultado = await _manager.toggleMicForField(
      fieldKey: widget.fieldKey,
      controller: widget.controller,
      isOnline: _connectivity.isOnline,
      existingOfflineAudioPath: _offlineAudioPath,
      onOfflineAudioSaved: (String nuevoPath) {
        if (!mounted) return;
        setState(() {
          _offlineAudioPath = nuevoPath;
        });
        widget.onOfflineAudioChanged?.call(nuevoPath);
      },
      onError: (String mensaje) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(mensaje),
            backgroundColor: Colors.red.shade700,
          ),
        );
      },
    );

    if (resultado != null && resultado.toString().isNotEmpty && mounted) {
      setState(() {
        _offlineAudioPath = resultado.toString();
      });
      widget.onOfflineAudioChanged?.call(resultado.toString());
    }
  }

  Future _onPlayPreview() async {
    if (_offlineAudioPath == null || _offlineAudioPath!.isEmpty) return;
    await _manager.togglePlayPreview(
      _offlineAudioPath!,
      onError: (String mensaje) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(mensaje),
            backgroundColor: Colors.red.shade700,
          ),
        );
      },
    );
  }

  Future _onDescartarAudio() async {
    final ruta = _offlineAudioPath;
    if (ruta == null) return;
    await _manager.eliminarArchivoAudio(ruta);
    if (!mounted) return;
    setState(() {
      _offlineAudioPath = null;
    });
    widget.onOfflineAudioChanged?.call(null);
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || !widget.enabled) {
      return TextField(
        controller: widget.controller,
        decoration: widget.decoration,
        maxLines: widget.maxLines,
        minLines: widget.minLines,
        keyboardType: widget.keyboardType,
        enabled: widget.enabled,
        onChanged: widget.onChanged,
      );
    }

    final bool sinConexion = _connectivity.isOffline;
    final bool activo = _estaActivoEsteCampo;
    final bool escuchandoOnline = activo && (_manager.isListeningOnline == true);
    final bool grabandoOffline = activo && (_manager.isRecordingOffline == true);
    final bool tieneAudioGrabado =
        _offlineAudioPath != null && _offlineAudioPath!.isNotEmpty;

    final baseDeco = widget.decoration ?? const InputDecoration();
    final decoConMic = baseDeco.copyWith(
      suffixIcon: Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Tooltip(
          message: activo
              ? 'Detener grabación / dictado'
              : (sinConexion
                  ? 'Grabar nota de voz offline (se transcribirá al conectar)'
                  : 'Dictar por voz en tiempo real'),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: _onMicPressed,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.all(6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: activo
                    ? Colors.red.shade600
                    : (sinConexion
                        ? Colors.orange.shade100
                        : Theme.of(context).colorScheme.primary.withValues(alpha: 0.12)),
                shape: BoxShape.circle,
              ),
              child: Icon(
                activo ? Icons.stop_rounded : Icons.mic_rounded,
                size: 20,
                color: activo
                    ? Colors.white
                    : (sinConexion
                        ? Colors.orange.shade900
                        : Theme.of(context).colorScheme.primary),
              ),
            ),
          ),
        ),
      ),
    );

    final partial = (_manager.partialText ?? '').toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: widget.controller,
          decoration: decoConMic,
          maxLines: widget.maxLines,
          minLines: widget.minLines,
          keyboardType: widget.keyboardType,
          enabled: widget.enabled,
          onChanged: widget.onChanged,
        ),
        if (escuchandoOnline)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Row(
              children: [
                Icon(Icons.graphic_eq_rounded, size: 16, color: Colors.red.shade600),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    partial.isNotEmpty
                        ? 'Escuchando: "$partial"...'
                        : 'Escuchando dictado en tiempo real...',
                    style: TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: Colors.red.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        if (grabandoOffline)
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.red.shade300),
            ),
            child: Row(
              children: [
                Icon(Icons.fiber_manual_record, size: 14, color: Colors.red.shade700),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Grabando audio offline (${_manager.recordingSeconds}s)... Toca el botón rojo para finalizar.',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.red.shade900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (!grabandoOffline && tieneAudioGrabado)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.shade400),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '🎙️ Audio grabado (se transcribirá al conectar)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.amber.shade900,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: _estaReproduciendoEsteCampo ? 'Detener' : 'Escuchar nota',
                  visualDensity: VisualDensity.compact,
                  onPressed: _onPlayPreview,
                  icon: Icon(
                    _estaReproduciendoEsteCampo
                        ? Icons.stop_circle_outlined
                        : Icons.play_circle_fill_rounded,
                    color: Colors.amber.shade900,
                    size: 22,
                  ),
                ),
                IconButton(
                  tooltip: 'Descartar audio',
                  visualDensity: VisualDensity.compact,
                  onPressed: _onDescartarAudio,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.red.shade700,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}