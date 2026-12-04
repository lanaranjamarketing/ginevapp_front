import 'dart:convert';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:http/http.dart' as http;
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/offline_database_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';

class _TrazoFirma {
  final List puntos;
  final Color color;
  final double grosor = 2.8;

  _TrazoFirma({
    required this.puntos,
    required this.color,
  });
}

class FirmaMedicoCard extends StatefulWidget {
  final int medicoId;
  final Map perfil;
  final ValueChanged? onFirmaActualizada;

  const FirmaMedicoCard({
    super.key,
    required this.medicoId,
    required this.perfil,
    this.onFirmaActualizada,
  });

  @override
  State createState() => _FirmaMedicoCardState();
}

class _FirmaMedicoCardState extends State<FirmaMedicoCard> {
  final GlobalKey _canvasKey = GlobalKey();

  bool _expandido = false;
  bool _cargando = true;
  bool _guardando = false;
  bool _pendienteSyncLocal = false;

  // 0 = Firmar en Pantalla | 1 = Subir Imagen (1 a 3 muestras)
  int _modoActivo = 0;

  // Estado del lienzo táctil
  final List _trazos = [];
  _TrazoFirma? _trazoActual;
  Color _colorTinta = const Color(0xFF0F172A);

  // Estado de subida de muestras (hasta 3 imágenes)
  final List _muestrasSeleccionadas = [];

  // Firma persistida en servidor o caché local
  String _firmaUrlGuardada = '';
  String _firmaTipoGuardado = '';

  String get _claveCacheFirma => 'firma_medico_${widget.medicoId}';

  @override
  void initState() {
    super.initState();
    _firmaUrlGuardada = (widget.perfil['firma_url'] ??
            widget.perfil['firma'] ??
            widget.perfil['firma_digital'] ??
            '')
        .toString()
        .trim();
    _cargarFirmaDesdeServidor();
  }

  dynamic _guardarCacheFirmaLocal({
    required String firmaUrl,
    required String firmaTipo,
    bool pendienteSync = false,
  }) async {
    if (kIsWeb || widget.medicoId <= 0) return;
    try {
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_paciente_datos',
        registro: {
          'clave': _claveCacheFirma,
          'datos_json': jsonEncode({
            'firma_url': firmaUrl,
            'firma_tipo': firmaTipo,
            'pendiente_sync': pendienteSync,
            'actualizado_en': DateTime.now().toIso8601String(),
          }),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  dynamic _leerCacheFirmaLocal() async {
    if (kIsWeb || widget.medicoId <= 0) return false;
    try {
      final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_paciente_datos',
        columnaClave: 'clave',
        valorClave: _claveCacheFirma,
      );
      if (snap is! Map || snap['datos_json'] == null) return false;
      final datos = jsonDecode(snap['datos_json'].toString());
      if (datos is! Map) return false;

      final urlCache = (datos['firma_url'] ?? '').toString().trim();
      final tipoCache = (datos['firma_tipo'] ?? '').toString().trim();
      final pend = datos['pendiente_sync'] == true;

      if (!mounted) return false;
      setState(() {
        if (urlCache.isNotEmpty && urlCache != 'null') {
          _firmaUrlGuardada = urlCache;
        }
        if (tipoCache.isNotEmpty) {
          _firmaTipoGuardado = tipoCache;
        }
        _pendienteSyncLocal = pend;
        _cargando = false;
      });
      if (urlCache.isNotEmpty && urlCache != 'null') {
        widget.onFirmaActualizada?.call(urlCache);
      }
      return urlCache.isNotEmpty && urlCache != 'null';
    } catch (_) {
      return false;
    }
  }

  dynamic _cargarFirmaDesdeServidor() async {
    if (widget.medicoId <= 0) {
      if (mounted) setState(() => _cargando = false);
      return;
    }

    await _leerCacheFirmaLocal();

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      if (mounted) setState(() => _cargando = false);
      return;
    }

    try {
      final uri = Uri.parse('${ApiService.baseUrl}/medico/firma')
          .replace(queryParameters: {'medico_id': widget.medicoId.toString()});
      final res = await http.get(uri);
      final data = jsonDecode(res.body);
      if (mounted && data is Map && data['status'] == 'success') {
        final urlServidor = (data['firma_url'] ??
                data['firma'] ??
                data['firma_digital'] ??
                '')
            .toString()
            .trim();
        final tipoServidor = (data['firma_tipo'] ?? '').toString().trim();

        if (_pendienteSyncLocal && urlServidor.isEmpty && _firmaUrlGuardada.startsWith('data:image/')) {
          setState(() => _cargando = false);
          return;
        }

        setState(() {
          _firmaUrlGuardada = urlServidor;
          _firmaTipoGuardado = tipoServidor;
          _pendienteSyncLocal = false;
          _cargando = false;
        });
        await _guardarCacheFirmaLocal(
          firmaUrl: urlServidor,
          firmaTipo: tipoServidor,
          pendienteSync: false,
        );
        if (urlServidor.isNotEmpty && urlServidor != 'null') {
          widget.onFirmaActualizada?.call(urlServidor);
        }
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _cargando = false);
  }

  void _notificar(String mensaje, {bool esError = false, bool esOffline = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError
            ? Colors.red.shade700
            : (esOffline ? Colors.orange.shade800 : const Color(0xFF10B981)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _colorToHex(Color c) {
    final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
    return '#${r.toUpperCase()}${g.toUpperCase()}${b.toUpperCase()}';
  }

  String _generarSvgDesdeTrazos(double width, double height) {
    final w = width > 0 ? width.round() : 520;
    final h = height > 0 ? height.round() : 190;
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $w $h" width="$w" height="$h">',
    );

    for (final item in _trazos) {
      final trazo = item as _TrazoFirma;
      if (trazo.puntos.isEmpty) continue;
      final hex = _colorToHex(trazo.color);
      if (trazo.puntos.length == 1) {
        final p = trazo.puntos.first as Offset;
        buffer.writeln(
          '<circle cx="${p.dx.toStringAsFixed(1)}" cy="${p.dy.toStringAsFixed(1)}" r="${(trazo.grosor / 2).toStringAsFixed(1)}" fill="$hex"/>',
        );
        continue;
      }

      final pathStr = StringBuffer();
      final p0 = trazo.puntos[0] as Offset;
      pathStr.write('M ${p0.dx.toStringAsFixed(1)} ${p0.dy.toStringAsFixed(1)}');

      for (int i = 1; i < trazo.puntos.length - 1; i++) {
        final p1 = trazo.puntos[i] as Offset;
        final p2 = trazo.puntos[i + 1] as Offset;
        final midX = (p1.dx + p2.dx) / 2;
        final midY = (p1.dy + p2.dy) / 2;
        pathStr.write(
          ' Q ${p1.dx.toStringAsFixed(1)} ${p1.dy.toStringAsFixed(1)} ${midX.toStringAsFixed(1)} ${midY.toStringAsFixed(1)}',
        );
      }

      final ultimo = trazo.puntos.last as Offset;
      pathStr.write(' L ${ultimo.dx.toStringAsFixed(1)} ${ultimo.dy.toStringAsFixed(1)}');

      buffer.writeln(
        '<path d="$pathStr" stroke="$hex" stroke-width="${trazo.grosor.toStringAsFixed(1)}" stroke-linecap="round" stroke-linejoin="round" fill="none"/>',
      );
    }

    buffer.writeln('</svg>');
    return buffer.toString();
  }

  dynamic _capturarPngCanvasBase64() async {
    try {
      final boundary = _canvasKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return '';
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return '';
      final bytes = byteData.buffer.asUint8List();
      return base64Encode(bytes);
    } catch (_) {
      return '';
    }
  }

  dynamic _encolarFirmaOffline({
    required Map<String, dynamic> payload,
    required String previewDataUri,
    required String firmaTipo,
    required String mensajeExito,
  }) async {
    await OfflineSyncService.instance.encolarOperacion(
      tipoAccion: 'firma_medico',
      endpoint: '/medicos/firma',
      metodo: 'POST',
      payload: payload,
    );
    await _guardarCacheFirmaLocal(
      firmaUrl: previewDataUri,
      firmaTipo: firmaTipo,
      pendienteSync: true,
    );
    if (!mounted) return;
    setState(() {
      _firmaUrlGuardada = previewDataUri;
      _firmaTipoGuardado = firmaTipo;
      _pendienteSyncLocal = true;
      _trazos.clear();
      _muestrasSeleccionadas.clear();
    });
    widget.onFirmaActualizada?.call(previewDataUri);
    _notificar(mensajeExito, esOffline: true);
  }

  dynamic _guardarFirmaCanvas() async {
    if (_trazos.isEmpty) {
      _notificar('Dibuja tu firma en el recuadro antes de guardar.', esError: true);
      return;
    }

    setState(() => _guardando = true);
    try {
      final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
      final w = box?.size.width ?? 520;
      final h = box?.size.height ?? 190;

      final svgData = _generarSvgDesdeTrazos(w, h);
      final pngBase64 = (await _capturarPngCanvasBase64()).toString();
      final payload = <String, dynamic>{
        'modo': 'canvas',
        'medico_id': widget.medicoId,
        'svg_data': svgData,
        'png_base64': pngBase64,
      };
      final previewLocal = pngBase64.isNotEmpty
          ? 'data:image/png;base64,$pngBase64'
          : 'data:image/svg+xml;base64,${base64Encode(utf8.encode(svgData))}';

      final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
      if (!hayRed && !kIsWeb) {
        await _encolarFirmaOffline(
          payload: payload,
          previewDataUri: previewLocal,
          firmaTipo: 'canvas',
          mensajeExito: 'Sin conexión: firma guardada localmente y se sincronizará al volver la red.',
        );
        return;
      }

      final response = await http.post(
        Uri.parse('${ApiService.baseUrl}/medico/firma/canvas'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'medico_id': widget.medicoId,
          'svg_data': svgData,
          'png_base64': pngBase64,
        }),
      );

      final data = jsonDecode(response.body);
      if (data is Map && data['status'] == 'success') {
        final nuevaUrl = (data['firma_url'] ?? '').toString();
        setState(() {
          _firmaUrlGuardada = nuevaUrl;
          _firmaTipoGuardado = 'canvas';
          _pendienteSyncLocal = false;
          _trazos.clear();
        });
        await _guardarCacheFirmaLocal(
          firmaUrl: nuevaUrl,
          firmaTipo: 'canvas',
          pendienteSync: false,
        );
        widget.onFirmaActualizada?.call(nuevaUrl);
        _notificar((data['mensaje'] ?? 'Firma digital guardada correctamente.').toString());
      } else {
        _notificar(
          ((data is Map ? data['mensaje'] : null) ?? 'No se pudo guardar la firma.').toString(),
          esError: true,
        );
      }
    } catch (e) {
      if (!kIsWeb) {
        final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
        final svgData = _generarSvgDesdeTrazos(box?.size.width ?? 520, box?.size.height ?? 190);
        final pngBase64 = (await _capturarPngCanvasBase64()).toString();
        final previewLocal = pngBase64.isNotEmpty
            ? 'data:image/png;base64,$pngBase64'
            : 'data:image/svg+xml;base64,${base64Encode(utf8.encode(svgData))}';
        await _encolarFirmaOffline(
          payload: {
            'modo': 'canvas',
            'medico_id': widget.medicoId,
            'svg_data': svgData,
            'png_base64': pngBase64,
          },
          previewDataUri: previewLocal,
          firmaTipo: 'canvas',
          mensajeExito: 'Red inestable: firma guardada en cola offline para sincronizar automáticamente.',
        );
      } else {
        _notificar('Error de conexión: $e', esError: true);
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  dynamic _seleccionarMuestrasImagen() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );

    if (result == null || result.files.isEmpty) return;

    final disponibles = 3 - _muestrasSeleccionadas.length;
    if (disponibles <= 0) {
      _notificar('Ya tienes el máximo de 3 muestras cargadas.', esError: true);
      return;
    }

    final nuevas = [];
    for (final file in result.files.take(disponibles)) {
      final bytes = file.bytes;
      if (bytes != null && bytes.isNotEmpty) {
        nuevas.add({
          'nombre': file.name,
          'bytes': bytes,
        });
      }
    }

    if (nuevas.isNotEmpty && mounted) {
      setState(() {
        _muestrasSeleccionadas.addAll(nuevas);
      });
    }
  }

  dynamic _procesarYGuardarMuestras() async {
    if (_muestrasSeleccionadas.isEmpty) {
      _notificar('Selecciona de 1 a 3 imágenes de tu firma sobre fondo blanco.', esError: true);
      return;
    }

    setState(() => _guardando = true);
    try {
      final muestrasB64 = [];
      for (final item in _muestrasSeleccionadas) {
        if (item is Map && item['bytes'] is Uint8List) {
          muestrasB64.add(base64Encode(item['bytes'] as Uint8List));
        }
      }
      final colorHex = _colorToHex(_colorTinta);
      final previewLocal = muestrasB64.isNotEmpty ? 'data:image/png;base64,${muestrasB64.first}' : '';

      final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
      if (!hayRed && !kIsWeb) {
        await _encolarFirmaOffline(
          payload: {
            'modo': 'imagen',
            'medico_id': widget.medicoId,
            'color_tinta': colorHex,
            'muestras_base64': muestrasB64,
          },
          previewDataUri: previewLocal,
          firmaTipo: 'imagen_vectorizada',
          mensajeExito: 'Sin conexión: muestras guardadas localmente; se vectorizarán al volver la red.',
        );
        return;
      }

      final response = await http.post(
        Uri.parse('${ApiService.baseUrl}/medico/firma/imagen'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'medico_id': widget.medicoId,
          'color_tinta': colorHex,
          'muestras_base64': muestrasB64,
        }),
      );

      final data = jsonDecode(response.body);
      if (data is Map && data['status'] == 'success') {
        final nuevaUrl = (data['firma_url'] ?? '').toString();
        setState(() {
          _firmaUrlGuardada = nuevaUrl;
          _firmaTipoGuardado = 'imagen_vectorizada';
          _pendienteSyncLocal = false;
          _muestrasSeleccionadas.clear();
        });
        await _guardarCacheFirmaLocal(
          firmaUrl: nuevaUrl,
          firmaTipo: 'imagen_vectorizada',
          pendienteSync: false,
        );
        widget.onFirmaActualizada?.call(nuevaUrl);
        _notificar((data['mensaje'] ?? 'Firma vectorizada y guardada correctamente.').toString());
      } else {
        _notificar(
          ((data is Map ? data['mensaje'] : null) ?? 'No se pudieron procesar las muestras.').toString(),
          esError: true,
        );
      }
    } catch (e) {
      if (!kIsWeb && _muestrasSeleccionadas.isNotEmpty) {
        final muestrasB64 = [];
        for (final item in _muestrasSeleccionadas) {
          if (item is Map && item['bytes'] is Uint8List) {
            muestrasB64.add(base64Encode(item['bytes'] as Uint8List));
          }
        }
        await _encolarFirmaOffline(
          payload: {
            'modo': 'imagen',
            'medico_id': widget.medicoId,
            'color_tinta': _colorToHex(_colorTinta),
            'muestras_base64': muestrasB64,
          },
          previewDataUri: muestrasB64.isNotEmpty ? 'data:image/png;base64,${muestrasB64.first}' : '',
          firmaTipo: 'imagen_vectorizada',
          mensajeExito: 'Red inestable: muestras encoladas offline para vectorizar al reconectar.',
        );
      } else {
        _notificar('Error de conexión: $e', esError: true);
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  dynamic _eliminarFirmaActual() async {
    setState(() => _guardando = true);
    try {
      final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
      if (!hayRed && !kIsWeb) {
        await OfflineSyncService.instance.encolarOperacion(
          tipoAccion: 'eliminar_firma_medico',
          endpoint: '/medico/firma',
          metodo: 'DELETE',
          payload: {'medico_id': widget.medicoId},
        );
        await _guardarCacheFirmaLocal(
          firmaUrl: '',
          firmaTipo: '',
          pendienteSync: false,
        );
        if (mounted) {
          setState(() {
            _firmaUrlGuardada = '';
            _firmaTipoGuardado = '';
            _pendienteSyncLocal = false;
          });
        }
        widget.onFirmaActualizada?.call('');
        _notificar('Firma eliminada localmente. Se actualizará en el servidor al volver la red.', esOffline: true);
        return;
      }

      final uri = Uri.parse('${ApiService.baseUrl}/medico/firma')
          .replace(queryParameters: {'medico_id': widget.medicoId.toString()});
      final response = await http.delete(uri);
      final data = jsonDecode(response.body);
      if (data is Map && data['status'] == 'success') {
        await _guardarCacheFirmaLocal(
          firmaUrl: '',
          firmaTipo: '',
          pendienteSync: false,
        );
        setState(() {
          _firmaUrlGuardada = '';
          _firmaTipoGuardado = '';
          _pendienteSyncLocal = false;
        });
        widget.onFirmaActualizada?.call('');
        _notificar('Firma eliminada.');
      }
    } catch (e) {
      _notificar('Error al eliminar firma: $e', esError: true);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Widget _construirImagenFirmaGuardada(String fuente) {
    final limpio = fuente.trim();
    if (limpio.startsWith('data:image/')) {
      final idxComa = limpio.indexOf(',');
      if (idxComa != -1) {
        try {
          final bytes = base64Decode(limpio.substring(idxComa + 1));
          return Image.memory(
            bytes,
            height: 85,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Text(
              'Firma guardada localmente (pendiente de sincronización)',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            ),
          );
        } catch (_) {}
      }
    }

    return Image.network(
      limpio,
      height: 85,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Text(
        'Firma guardada lista para PDF',
        style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esEscritorio = MediaQuery.of(context).size.width >= 900;
    final tieneFirma = _firmaUrlGuardada.isNotEmpty;

    final genero = (widget.perfil['genero'] ?? widget.perfil['sexo'] ?? '').toString().toLowerCase();
    final prefijo = genero.startsWith('f') ? 'Dra.' : 'Dr.';
    final nombre = (widget.perfil['nombre'] ?? '').toString().trim();
    final apellido = (widget.perfil['apellido'] ?? '').toString().trim();
    final especialidad = (widget.perfil['especialidad'] ?? 'Especialista Médico').toString().trim();
    final mpps = (widget.perfil['mpps'] ?? '').toString().trim();
    final cmm = (widget.perfil['cmm'] ?? '').toString().trim();

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tema.borderSoft),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _expandido = !_expandido),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: tema.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.draw_rounded, color: tema.primary, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Firma Digital del Médico',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: tema.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Se estampará automáticamente en tus informes médicos, récipes y presupuestos PDF.',
                          style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  if (_cargando)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: _pendienteSyncLocal
                            ? Colors.orange.withValues(alpha: 0.16)
                            : (tieneFirma
                                ? const Color(0xFF10B981).withValues(alpha: 0.14)
                                : Colors.amber.withValues(alpha: 0.16)),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _pendienteSyncLocal
                                ? Icons.cloud_upload_rounded
                                : (tieneFirma ? Icons.check_circle_rounded : Icons.pending_rounded),
                            size: 14,
                            color: _pendienteSyncLocal
                                ? Colors.orange.shade800
                                : (tieneFirma ? const Color(0xFF059669) : Colors.amber.shade800),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _pendienteSyncLocal
                                ? 'Pendiente sync'
                                : (tieneFirma ? 'Configurada' : 'Pendiente'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _pendienteSyncLocal
                                  ? Colors.orange.shade900
                                  : (tieneFirma ? const Color(0xFF059669) : Colors.amber.shade900),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(width: 10),
                  Icon(
                    _expandido ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    color: tema.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (_expandido) ...[
            Divider(height: 1, color: tema.borderSoft),
            Padding(
              padding: const EdgeInsets.all(20),
              child: esEscritorio
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: _construirPanelCaptura(tema)),
                        const SizedBox(width: 24),
                        Expanded(
                          flex: 4,
                          child: _construirPanelVistaPrevia(
                            tema,
                            prefijo: prefijo,
                            nombreCompleto: '$nombre $apellido'.trim(),
                            especialidad: especialidad,
                            mpps: mpps,
                            cmm: cmm,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        _construirPanelCaptura(tema),
                        const SizedBox(height: 20),
                        _construirPanelVistaPrevia(
                          tema,
                          prefijo: prefijo,
                          nombreCompleto: '$nombre $apellido'.trim(),
                          especialidad: especialidad,
                          mpps: mpps,
                          cmm: cmm,
                        ),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _construirPanelCaptura(AppThemeController tema) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  avatar: const Icon(Icons.gesture_rounded, size: 17),
                  label: const Text('Firmar en Pantalla'),
                  selected: _modoActivo == 0,
                  onSelected: (_) => setState(() => _modoActivo = 0),
                ),
                ChoiceChip(
                  avatar: const Icon(Icons.upload_file_rounded, size: 17),
                  label: const Text('Subir Imagen (1-3)'),
                  selected: _modoActivo == 1,
                  onSelected: (_) => setState(() => _modoActivo = 1),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Tinta:', style: TextStyle(fontSize: 12.5, color: tema.textSecondary)),
                const SizedBox(width: 8),
                _botonColorTinta(const Color(0xFF0F172A), 'Negro'),
                const SizedBox(width: 6),
                _botonColorTinta(const Color(0xFF1D4ED8), 'Azul'),
                const SizedBox(width: 6),
                _botonColorTinta(tema.primaryDark, 'Institucional'),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_modoActivo == 0) ...[
          Container(
            height: 195,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tema.primary.withValues(alpha: 0.45), width: 1.5),
            ),
            child: Stack(
              children: [
                Positioned(
                  left: 28,
                  right: 28,
                  bottom: 42,
                  child: Container(height: 1, color: Colors.grey.shade300),
                ),
                if (_trazos.isEmpty && _trazoActual == null)
                  Center(
                    child: Text(
                      'Traza tu firma aquí con el dedo, lápiz óptico o mouse',
                      style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                    ),
                  ),
                GestureDetector(
                  onPanStart: (details) {
                    setState(() {
                      _trazoActual = _TrazoFirma(
                        puntos: [details.localPosition],
                        color: _colorTinta,
                      );
                      _trazos.add(_trazoActual!);
                    });
                  },
                  onPanUpdate: (details) {
                    if (_trazoActual == null) return;
                    setState(() {
                      _trazoActual!.puntos.add(details.localPosition);
                    });
                  },
                  onPanEnd: (_) {
                    setState(() => _trazoActual = null);
                  },
                  child: RepaintBoundary(
                    key: _canvasKey,
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _FirmaBezierPainter(trazos: _trazos),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _trazos.isEmpty || _guardando
                    ? null
                    : () => setState(() => _trazos.removeLast()),
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: const Text('Deshacer'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _trazos.isEmpty || _guardando
                    ? null
                    : () => setState(() => _trazos.clear()),
                icon: const Icon(Icons.delete_sweep_rounded, size: 18),
                label: const Text('Limpiar'),
              ),
              const Spacer(),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primaryDark,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _guardando ? null : _guardarFirmaCanvas,
                icon: _guardando
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.check_rounded, size: 18),
                label: Text(_guardando ? 'Vectorizando...' : 'Guardar Firma'),
              ),
            ],
          ),
        ] else ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sube de 1 a 3 fotos de tu firma en hoja blanca',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: tema.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'El sistema evaluará las muestras, seleccionará la más nítida, eliminará el fondo blanco y la vectorizará automáticamente.',
                  style: TextStyle(fontSize: 12, color: tema.textSecondary),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ...List.generate(_muestrasSeleccionadas.length, (i) {
                      final m = _muestrasSeleccionadas[i] as Map;
                      return Stack(
                        children: [
                          Container(
                            width: 110,
                            height: 75,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: tema.borderSoft),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.memory(
                                m['bytes'] as Uint8List,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                          Positioned(
                            top: 2,
                            right: 2,
                            child: InkWell(
                              onTap: () => setState(() => _muestrasSeleccionadas.removeAt(i)),
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close, size: 13, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      );
                    }),
                    if (_muestrasSeleccionadas.length < 3)
                      InkWell(
                        onTap: _guardando ? null : _seleccionarMuestrasImagen,
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 110,
                          height: 75,
                          decoration: BoxDecoration(
                            color: tema.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: tema.primary.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo_outlined, color: tema.primary, size: 22),
                              const SizedBox(height: 4),
                              Text(
                                'Muestra ${_muestrasSeleccionadas.length + 1}/3',
                                style: TextStyle(fontSize: 11.5, color: tema.primary),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primaryDark,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _guardando || _muestrasSeleccionadas.isEmpty
                        ? null
                        : _procesarYGuardarMuestras,
                    icon: _guardando
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_fix_high_rounded, size: 18),
                    label: Text(_guardando ? 'Procesando...' : 'Procesar y Vectorizar Firma'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _botonColorTinta(Color color, String tooltip) {
    final seleccionado = _colorTinta == color;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () => setState(() => _colorTinta = color),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: seleccionado ? Colors.amber.shade600 : Colors.grey.shade300,
              width: seleccionado ? 2.5 : 1,
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirPanelVistaPrevia(
    AppThemeController tema, {
    required String prefijo,
    required String nombreCompleto,
    required String especialidad,
    required String mpps,
    required String cmm,
  }) {
    final tieneFirma = _firmaUrlGuardada.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Vista Previa en Documentos PDF',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: tema.textSecondary,
                ),
              ),
              if (tieneFirma)
                IconButton(
                  tooltip: 'Eliminar firma actual',
                  icon: Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red.shade600),
                  onPressed: _guardando ? null : _eliminarFirmaActual,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 85,
                  child: _trazos.isNotEmpty
                      ? CustomPaint(
                          size: const Size(240, 85),
                          painter: _FirmaBezierPainter(trazos: _trazos),
                        )
                      : tieneFirma
                          ? _construirImagenFirmaGuardada(_firmaUrlGuardada)
                          : Center(
                              child: Text(
                                'Sin firma registrada aún',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontStyle: FontStyle.italic,
                                  color: Colors.grey.shade400,
                                ),
                              ),
                            ),
                ),
                Container(
                  width: 210,
                  height: 1.2,
                  color: Colors.grey.shade700,
                  margin: const EdgeInsets.only(top: 4, bottom: 6),
                ),
                Text(
                  '$prefijo ${nombreCompleto.isNotEmpty ? nombreCompleto : "Nombre del Médico"}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Color(0xFF0F172A),
                  ),
                ),
                if (especialidad.isNotEmpty)
                  Text(
                    especialidad,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                  ),
                if (mpps.isNotEmpty || cmm.isNotEmpty)
                  Text(
                    [
                      if (mpps.isNotEmpty) 'MPPS: $mpps',
                      if (cmm.isNotEmpty) 'CMM: $cmm',
                    ].join('  |  '),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
              ],
            ),
          ),
          if (_firmaTipoGuardado.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _firmaTipoGuardado == 'canvas'
                  ? 'Origen: Firma digital vectorizada en pantalla'
                  : 'Origen: Imagen vectorizada sin fondo',
              style: TextStyle(fontSize: 11, color: tema.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _FirmaBezierPainter extends CustomPainter {
  final List trazos;

  _FirmaBezierPainter({required this.trazos});

  @override
  void paint(Canvas canvas, Size size) {
    for (final item in trazos) {
      final trazo = item as _TrazoFirma;
      if (trazo.puntos.isEmpty) continue;
      final paint = Paint()
        ..color = trazo.color
        ..strokeWidth = trazo.grosor
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      if (trazo.puntos.length == 1) {
        final p0 = trazo.puntos.first as Offset;
        canvas.drawCircle(
          p0,
          trazo.grosor / 2,
          paint..style = PaintingStyle.fill,
        );
        continue;
      }

      final path = Path();
      final p0 = trazo.puntos[0] as Offset;
      path.moveTo(p0.dx, p0.dy);

      for (int i = 1; i < trazo.puntos.length - 1; i++) {
        final p1 = trazo.puntos[i] as Offset;
        final p2 = trazo.puntos[i + 1] as Offset;
        final midPoint = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
        path.quadraticBezierTo(p1.dx, p1.dy, midPoint.dx, midPoint.dy);
      }

      final ultimo = trazo.puntos.last as Offset;
      path.lineTo(ultimo.dx, ultimo.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FirmaBezierPainter oldDelegate) => true;
}