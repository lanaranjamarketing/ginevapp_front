import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class _ArchivoEstudioSeleccionado {
  final String name;
  final Uint8List bytes;
  final int size;
  final String extension;

  _ArchivoEstudioSeleccionado({
    required this.name,
    required this.bytes,
  })  : size = bytes.length,
        extension = name.contains('.') ? name.split('.').last.toLowerCase() : '';
}

class ExamenEstudioFormDialog extends StatefulWidget {
  final int medicoId;
  final List pacientes;
  final List historiasCompletadas;
  final Map? pacientePreseleccionado;
  final int? historiaPreseleccionadaId;
  final Map? examenEditar;
  final VoidCallback? onGuardadoExitoso;

  const ExamenEstudioFormDialog({
    super.key,
    required this.medicoId,
    required this.pacientes,
    required this.historiasCompletadas,
    this.pacientePreseleccionado,
    this.historiaPreseleccionadaId,
    this.examenEditar,
    this.onGuardadoExitoso,
  });

  static Future mostrar(
    BuildContext context, {
    required int medicoId,
    required List pacientes,
    required List historiasCompletadas,
    Map? pacientePreseleccionado,
    int? historiaPreseleccionadaId,
    Map? examenEditar,
    VoidCallback? onGuardadoExitoso,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExamenEstudioFormDialog(
        medicoId: medicoId,
        pacientes: pacientes,
        historiasCompletadas: historiasCompletadas,
        pacientePreseleccionado: pacientePreseleccionado,
        historiaPreseleccionadaId: historiaPreseleccionadaId,
        examenEditar: examenEditar,
        onGuardadoExitoso: onGuardadoExitoso,
      ),
    );
  }

  @override
  State createState() => _ExamenEstudioFormDialogState();
}

class _ExamenEstudioFormDialogState extends State<ExamenEstudioFormDialog> {
  static const List _tiposEstudio = [
    'Citología',
    'Colposcopia',
    'Ecosonograma Pélvico',
    'Ecosonograma Obstétrico',
    'Ecosonograma Mamario',
    'Laboratorio General',
    'Perfil Hormonal',
    'Biopsia',
    'Otro Estudio',
  ];

  int? _pacienteIdSel;
  String _textoInicialPaciente = '';
  int _historiaIdSel = 0;

  String _tipoSel = 'Citología';
  String _estatusSel = 'Pendiente';
  String _responsableCargaSel = 'medico';

  final _otroEstudioCtrl = TextEditingController();
  final _descripcionCtrl = TextEditingController();
  final _observacionesMedicoCtrl = TextEditingController();

  final List _archivosAdjuntos = [];
  final List _archivosExistentes = [];
  bool _guardando = false;

  bool get _esEdicion => widget.examenEditar != null;

  int get _examenId => int.tryParse((widget.examenEditar?['id'] ?? '0').toString()) ?? 0;

  @override
  void initState() {
    super.initState();

    if (_esEdicion) {
      final ex = widget.examenEditar!;
      _pacienteIdSel = int.tryParse((ex['paciente_id'] ?? '0').toString());
      final nom = '${ex['paciente_nombre'] ?? ex['nombre'] ?? ''} ${ex['paciente_apellido'] ?? ex['apellido'] ?? ''}'.trim();
      final ced = (ex['cedula'] ?? ex['paciente_cedula'] ?? '').toString();
      if (nom.isNotEmpty) {
        _textoInicialPaciente = ced.isNotEmpty && ced != 'N/D' ? '$nom - C.I: $ced' : nom;
      } else if (_pacienteIdSel != null && _pacienteIdSel! > 0) {
        final pacEncontrado = widget.pacientes.firstWhere(
          (p) => p is Map && (int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0) == _pacienteIdSel,
          orElse: () => null,
        );
        if (pacEncontrado is Map) {
          final n = '${pacEncontrado['nombre'] ?? ''} ${pacEncontrado['apellido'] ?? ''}'.trim();
          final c = (pacEncontrado['cedula'] ?? '').toString();
          _textoInicialPaciente = c.isNotEmpty ? '$n - C.I: $c' : n;
        }
      }

      _historiaIdSel = int.tryParse((ex['historia_id'] ?? ex['_consulta_origen_id'] ?? '0').toString()) ?? 0;

      final tipoActual = (ex['tipo_examen'] ?? ex['tipo'] ?? 'Citología').toString().trim();
      final coincideLista = _tiposEstudio.any((t) => t.toString().toLowerCase() == tipoActual.toLowerCase());
      if (coincideLista) {
        _tipoSel = _tiposEstudio.firstWhere((t) => t.toString().toLowerCase() == tipoActual.toLowerCase()).toString();
      } else {
        _tipoSel = 'Otro Estudio';
        _otroEstudioCtrl.text = tipoActual;
      }

      final estRaw = (ex['estado_examen'] ?? ex['estatus'] ?? 'Pendiente').toString().toLowerCase();
      _estatusSel = (estRaw.contains('completad') || estRaw.contains('realizad'))
          ? 'Realizado / Completado'
          : 'Pendiente';

      final respRaw = (ex['responsable_carga'] ?? 'medico').toString().toLowerCase().trim();
      _responsableCargaSel = respRaw == 'paciente' ? 'paciente' : 'medico';

      _descripcionCtrl.text = (ex['descripcion_solicitud'] ?? ex['resultado'] ?? '').toString();
      _observacionesMedicoCtrl.text = (ex['observaciones_medico'] ?? ex['observaciones'] ?? '').toString();

      _cargarArchivosExistentes(ex);
    } else {
      if (widget.pacientePreseleccionado != null) {
        final p = widget.pacientePreseleccionado!;
        _pacienteIdSel = int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString());
        final nom = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.trim();
        final ced = (p['cedula'] ?? '').toString();
        _textoInicialPaciente = ced.isNotEmpty ? '$nom - C.I: $ced' : nom;
      }
      if (widget.historiaPreseleccionadaId != null && widget.historiaPreseleccionadaId! > 0) {
        _historiaIdSel = widget.historiaPreseleccionadaId!;
      }
    }
  }

  void _cargarArchivosExistentes(Map ex) {
    void agregar(dynamic v) {
      if (v == null) return;
      final s = v.toString().trim();
      if (s.isEmpty) return;
      if (s.startsWith('[')) {
        try {
          final dec = jsonDecode(s);
          if (dec is List) {
            for (final item in dec) {
              agregar(item);
            }
            return;
          }
        } catch (_) {}
      }
      if (!_archivosExistentes.contains(s)) {
        _archivosExistentes.add(s);
      }
    }

    agregar(ex['archivo_adjunto_url']);
    agregar(ex['url_archivo']);
    final lista = ex['archivos'] ?? ex['archivos_adjuntos'];
    if (lista is List) {
      for (final item in lista) {
        if (item is Map) {
          agregar(item['url'] ?? item['archivo_url'] ?? item['path']);
        } else {
          agregar(item);
        }
      }
    }
  }

  @override
  void dispose() {
    _otroEstudioCtrl.dispose();
    _descripcionCtrl.dispose();
    _observacionesMedicoCtrl.dispose();
    super.dispose();
  }

  bool get _esOtroEstudio =>
      _tipoSel.toLowerCase().trim() == 'otro estudio' || _tipoSel.toLowerCase().trim() == 'otro';

  bool get _subeElPaciente => _responsableCargaSel == 'paciente';

  List get _consultasDelPaciente {
    if (_pacienteIdSel == null || _pacienteIdSel! <= 0) return [];
    return widget.historiasCompletadas.where((h) {
      if (h is! Map) return false;
      final pid = int.tryParse((h['paciente_id'] ?? '0').toString()) ?? 0;
      return pid == _pacienteIdSel;
    }).toList();
  }

  Future _seleccionarArchivos() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'doc', 'docx'],
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;

      for (final file in result.files) {
        final bytes = file.bytes;
        if (bytes == null || bytes.isEmpty) continue;

        final yaExiste = _archivosAdjuntos.any(
          (f) => f is _ArchivoEstudioSeleccionado && f.name == file.name && f.size == bytes.length,
        );

        if (!yaExiste && mounted) {
          setState(() {
            _archivosAdjuntos.add(
              _ArchivoEstudioSeleccionado(
                name: file.name,
                bytes: bytes,
              ),
            );
          });
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: Text('No se pudieron seleccionar los archivos: $e'),
        ),
      );
    }
  }

  Future _enviarConMultipart({
    required String url,
    required String tipoFinal,
  }) async {
    final request = http.MultipartRequest('POST', Uri.parse(url));
    request.headers['Accept'] = 'application/json';

    if (_esEdicion) {
      request.fields['examen_id'] = _examenId.toString();
      request.fields['_method'] = 'PUT';
      request.fields['archivos_existentes'] = jsonEncode(_archivosExistentes);
    }
    request.fields['medico_id'] = widget.medicoId.toString();
    request.fields['paciente_id'] = _pacienteIdSel!.toString();
    request.fields['historia_id'] = _historiaIdSel.toString();
    request.fields['tipo_examen'] = tipoFinal;
    request.fields['estado_examen'] = _estatusSel;
    request.fields['responsable_carga'] = _responsableCargaSel;
    request.fields['descripcion_solicitud'] = _descripcionCtrl.text.trim();
    request.fields['observaciones'] = _observacionesMedicoCtrl.text.trim();
    request.fields['observaciones_medico'] = _observacionesMedicoCtrl.text.trim();

    for (int i = 0; i < _archivosAdjuntos.length; i++) {
      final item = _archivosAdjuntos[i] as _ArchivoEstudioSeleccionado;
      request.files.add(
        http.MultipartFile.fromBytes(
          'archivos[]',
          item.bytes,
          filename: item.name,
        ),
      );
      if (i == 0) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'archivo',
            item.bytes,
            filename: item.name,
          ),
        );
      }
    }

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        return Map.from(decoded);
      }
      return {
        'status': 'error',
        'mensaje': 'Respuesta inesperada del servidor (HTTP ${response.statusCode}): ${response.body}',
      };
    } catch (_) {
      return {
        'status': 'error',
        'mensaje': 'Error al leer respuesta HTTP ${response.statusCode}: ${response.body}',
      };
    }
  }

  Future _enviarExamenBackend({required String tipoFinal}) async {
    final urlStr = _esEdicion
        ? '${ApiService.baseUrl}/archivo/examenes/$_examenId'
        : '${ApiService.baseUrl}/archivo/examenes';

    try {
      if (_archivosAdjuntos.isNotEmpty && !_subeElPaciente) {
        return await _enviarConMultipart(
          url: urlStr,
          tipoFinal: tipoFinal,
        );
      } else {
        final payload = {
          if (_esEdicion) 'examen_id': _examenId,
          if (_esEdicion) 'archivos_existentes': _archivosExistentes,
          'medico_id': widget.medicoId,
          'paciente_id': _pacienteIdSel!,
          'historia_id': _historiaIdSel,
          'tipo_examen': tipoFinal,
          'estado_examen': _estatusSel,
          'responsable_carga': _responsableCargaSel,
          'descripcion_solicitud': _descripcionCtrl.text.trim(),
          'observaciones': _observacionesMedicoCtrl.text.trim(),
          'observaciones_medico': _observacionesMedicoCtrl.text.trim(),
        };

        final resp = _esEdicion
            ? await http.put(
                Uri.parse(urlStr),
                headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
                body: jsonEncode(payload),
              )
            : await http.post(
                Uri.parse(urlStr),
                headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
                body: jsonEncode(payload),
              );

        final decoded = jsonDecode(resp.body);
        if (decoded is Map) return Map.from(decoded);
      }
    } catch (e) {
      return {'status': 'error', 'mensaje': e.toString()};
    }

    return {'status': 'error', 'mensaje': 'No se pudo conectar con /api/archivo/examenes'};
  }

  Future _guardar() async {
    if (_pacienteIdSel == null || _pacienteIdSel! <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: const Text('Busca y selecciona un paciente de la lista.'),
        ),
      );
      return;
    }

    if (_esOtroEstudio && _otroEstudioCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: const Text('Indica el nombre del estudio clínico personalizado.'),
        ),
      );
      return;
    }

    setState(() => _guardando = true);

    final tipoFinal = _esOtroEstudio ? _otroEstudioCtrl.text.trim() : _tipoSel;
    final res = await _enviarExamenBackend(tipoFinal: tipoFinal);

    if (!mounted) return;
    setState(() => _guardando = false);

    if (res is Map && res['status'] == 'success') {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (res['mensaje'] ?? (_esEdicion ? 'Examen actualizado correctamente.' : 'Examen registrado correctamente.')).toString(),
          ),
        ),
      );
      widget.onGuardadoExitoso?.call();
    } else {
      final msg = res is Map ? res['mensaje'] : null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: Text((msg ?? 'Error al guardar el examen.').toString()),
        ),
      );
    }
  }

  String _formatearTamano(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final consultasPaciente = _consultasDelPaciente;

    return AlertDialog(
      backgroundColor: tema.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Icon(_esEdicion ? Icons.edit_note_rounded : Icons.biotech_outlined, color: tema.primary, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _esEdicion ? 'Editar Examen o Estudio Clínico' : 'Agregar Examen o Estudio Clínico',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
          ),
          IconButton(
            onPressed: _guardando ? null : () => Navigator.pop(context),
            icon: Icon(Icons.close, size: 20, color: tema.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Paciente: *',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: tema.textPrimary),
              ),
              const SizedBox(height: 6),
              if (widget.pacientes.isEmpty)
                const Text(
                  'No tienes pacientes registrados aún.',
                  style: TextStyle(color: Colors.red, fontSize: 13),
                )
              else
                Autocomplete(
                  initialValue: TextEditingValue(text: _textoInicialPaciente),
                  displayStringForOption: (Object option) {
                    if (option is! Map) return option.toString();
                    final nom = '${option['nombre'] ?? ''} ${option['apellido'] ?? ''}'.trim();
                    final ced = (option['cedula'] ?? '').toString();
                    return ced.isNotEmpty ? '$nom - C.I: $ced' : nom;
                  },
                  optionsBuilder: (TextEditingValue textEditingValue) {
                    final q = textEditingValue.text.trim().toLowerCase();
                    final listaMaps = widget.pacientes.whereType<Object>();
                    if (q.isEmpty) {
                      return listaMaps.take(25);
                    }
                    return listaMaps.where((item) {
                      if (item is! Map) return false;
                      final nom = '${item['nombre'] ?? ''} ${item['apellido'] ?? ''}'.toLowerCase();
                      final ced = (item['cedula'] ?? '').toString().toLowerCase();
                      return nom.contains(q) || ced.contains(q);
                    }).take(40);
                  },
                  onSelected: (Object seleccion) {
                    if (seleccion is! Map) return;
                    final id = int.tryParse((seleccion['user_id'] ?? seleccion['id'] ?? '0').toString()) ?? 0;
                    setState(() {
                      _pacienteIdSel = id;
                      _historiaIdSel = 0;
                    });
                  },
                  fieldViewBuilder: (context, textController, focusNode, onFieldSubmitted) {
                    return TextField(
                      controller: textController,
                      focusNode: focusNode,
                      enabled: !_esEdicion,
                      onChanged: (val) {
                        if (val.trim().isEmpty && _pacienteIdSel != null) {
                          setState(() {
                            _pacienteIdSel = null;
                            _historiaIdSel = 0;
                          });
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'Buscar por nombre, apellido o cédula...',
                        prefixIcon: Icon(Icons.search_rounded, size: 19, color: tema.primary),
                        suffixIcon: (!_esEdicion && textController.text.isNotEmpty)
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  textController.clear();
                                  setState(() {
                                    _pacienteIdSel = null;
                                    _historiaIdSel = 0;
                                  });
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: tema.background,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    );
                  },
                  optionsViewBuilder: (context, onSelected, options) {
                    return Align(
                      alignment: Alignment.topLeft,
                      child: Material(
                        elevation: 6,
                        borderRadius: BorderRadius.circular(12),
                        color: tema.surface,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 220, maxWidth: 500),
                          child: ListView.separated(
                            padding: EdgeInsets.zero,
                            shrinkWrap: true,
                            itemCount: options.length,
                            separatorBuilder: (_, __) => Divider(height: 1, color: tema.borderSoft),
                            itemBuilder: (context, index) {
                              final opt = options.elementAt(index);
                              final p = opt is Map ? opt : {};
                              final nom = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.trim();
                              final ced = (p['cedula'] ?? 'N/D').toString();
                              return ListTile(
                                dense: true,
                                leading: CircleAvatar(
                                  radius: 15,
                                  backgroundColor: tema.primary.withValues(alpha: 0.12),
                                  child: Icon(Icons.person_outline, size: 16, color: tema.primary),
                                ),
                                title: Text(
                                  nom.isEmpty ? 'Paciente #${p['user_id'] ?? p['id'] ?? ''}' : nom,
                                  style: TextStyle(fontWeight: FontWeight.w600, color: tema.textPrimary),
                                ),
                                subtitle: Text(
                                  'C.I: $ced',
                                  style: TextStyle(fontSize: 12, color: tema.textSecondary),
                                ),
                                onTap: () => onSelected(opt),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
              const SizedBox(height: 12),

              Text(
                'Asociar a Consulta Completada (Opcional):',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: tema.textPrimary),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField(
                initialValue: consultasPaciente.any((c) => c is Map && (int.tryParse((c['id'] ?? '0').toString()) ?? 0) == _historiaIdSel)
                    ? _historiaIdSel
                    : 0,
                isExpanded: true,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: tema.background,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: [
                  const DropdownMenuItem(
                    value: 0,
                    child: Text('Sin consulta asociada (Estudio independiente)'),
                  ),
                  ...consultasPaciente.map((item) {
                    final h = item is Map ? item : {};
                    final hId = int.tryParse((h['id'] ?? '0').toString()) ?? 0;
                    final fecha = (h['fecha_registro'] ?? '').toString();
                    final diag = (h['diagnostico'] ?? 'Consulta').toString();
                    return DropdownMenuItem(
                      value: hId,
                      child: Text(
                        'Consulta #$hId ($fecha) - $diag',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }),
                ],
                onChanged: (val) {
                  if (val is int) {
                    setState(() => _historiaIdSel = val);
                  }
                },
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tipo de Estudio: *',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: tema.textPrimary),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField(
                          initialValue: _tipoSel,
                          isExpanded: true,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: tema.background,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          items: _tiposEstudio
                              .map((t) => DropdownMenuItem(
                                    value: t.toString(),
                                    child: Text(t.toString(), overflow: TextOverflow.ellipsis),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _tipoSel = v.toString());
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Estatus: *',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: tema.textPrimary),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField(
                          initialValue: _estatusSel,
                          isExpanded: true,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: tema.background,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'Pendiente', child: Text('Pendiente')),
                            DropdownMenuItem(
                              value: 'Realizado / Completado',
                              child: Text('Realizado / Completado'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _estatusSel = v.toString());
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              if (_esOtroEstudio) ...[
                const SizedBox(height: 12),
                Text(
                  'Nombre del Estudio: *',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: tema.primary),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _otroEstudioCtrl,
                  decoration: InputDecoration(
                    hintText: 'Ej. Resonancia Magnética Pélvica, Ecocardiograma...',
                    filled: true,
                    fillColor: tema.background,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: tema.primary.withValues(alpha: 0.5)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: tema.primary, width: 1.6),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),

              Text(
                '¿Quién subirá los resultados / archivos del estudio? *',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: tema.textPrimary),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField(
                initialValue: _responsableCargaSel,
                isExpanded: true,
                decoration: InputDecoration(
                  prefixIcon: Icon(
                    _subeElPaciente ? Icons.person_pin_outlined : Icons.medical_services_outlined,
                    color: tema.primary,
                    size: 19,
                  ),
                  filled: true,
                  fillColor: tema.background,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'medico',
                    child: Text('Médico (Subir imágenes o PDF)'),
                  ),
                  DropdownMenuItem(
                    value: 'paciente',
                    child: Text('Paciente (Estudio externo — el paciente subirá el resultado)'),
                  ),
                ],
                onChanged: (val) {
                  if (val == null) return;
                  setState(() {
                    _responsableCargaSel = val.toString();
                    if (_subeElPaciente && !_esEdicion) {
                      _archivosAdjuntos.clear();
                      _estatusSel = 'Pendiente';
                    }
                  });
                },
              ),
              const SizedBox(height: 12),

              Text(
                'Descripción / Solicitud del Estudio:',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: tema.textPrimary),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _descripcionCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Detalle del examen o estudio solicitado...',
                  filled: true,
                  fillColor: tema.background,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),

              Text(
                'Observaciones del Médico:',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: tema.textPrimary),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _observacionesMedicoCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Indicaciones médicas, hallazgos o comentarios para el paciente...',
                  filled: true,
                  fillColor: tema.background,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 14),

              if (_esEdicion && _archivosExistentes.isNotEmpty) ...[
                Text(
                  'Archivos ya adjuntos (${_archivosExistentes.length}):',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: tema.textPrimary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(_archivosExistentes.length, (idx) {
                    final url = _archivosExistentes[idx].toString();
                    final nombre = Uri.decodeFull(url.split('/').last.split('?').first);
                    final esPdf = nombre.toLowerCase().endsWith('.pdf');
                    return Chip(
                      backgroundColor: Colors.green.shade50,
                      avatar: Icon(
                        esPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                        size: 16,
                        color: Colors.green.shade800,
                      ),
                      label: Text(
                        nombre,
                        style: TextStyle(fontSize: 12, color: Colors.green.shade900),
                        overflow: TextOverflow.ellipsis,
                      ),
                      deleteIcon: Icon(Icons.close, size: 16, color: Colors.red.shade700),
                      onDeleted: _guardando
                          ? null
                          : () => setState(() => _archivosExistentes.removeAt(idx)),
                    );
                  }),
                ),
                const SizedBox(height: 12),
              ],

              if (_subeElPaciente && !_esEdicion)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.blue.shade800, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Orden externa: El examen quedará pendiente para que el paciente suba las imágenes o PDF desde su portal.',
                          style: TextStyle(fontSize: 12.5, color: Colors.blue.shade900),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                Text(
                  _esEdicion
                      ? 'Agregar más Imágenes, PDF o Archivos:'
                      : 'Adjuntar Imágenes, PDF o Archivos del Estudio:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: tema.textPrimary),
                ),
                const SizedBox(height: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _guardando ? null : _seleccionarArchivos,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                    decoration: BoxDecoration(
                      color: tema.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: tema.primary.withValues(alpha: 0.45), width: 1.4),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.cloud_upload_outlined, color: tema.primary, size: 22),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'Seleccionar imágenes (JPG/PNG), PDF o documentos',
                            style: TextStyle(
                              color: tema.primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_archivosAdjuntos.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(_archivosAdjuntos.length, (idx) {
                      final f = _archivosAdjuntos[idx] as _ArchivoEstudioSeleccionado;
                      final esPdf = f.extension == 'pdf';
                      return Chip(
                        backgroundColor: tema.primary.withValues(alpha: 0.1),
                        avatar: Icon(
                          esPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                          size: 16,
                          color: tema.primary,
                        ),
                        label: Text(
                          '${f.name} (${_formatearTamano(f.size)})',
                          style: TextStyle(fontSize: 12, color: tema.textPrimary),
                          overflow: TextOverflow.ellipsis,
                        ),
                        deleteIcon: Icon(Icons.close, size: 16, color: tema.primaryDark),
                        onDeleted: _guardando
                            ? null
                            : () => setState(() => _archivosAdjuntos.removeAt(idx)),
                      );
                    }),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: tema.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: _guardando ? null : _guardar,
          child: _guardando
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(
                  _esEdicion ? 'Actualizar Examen' : 'Guardar Examen',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
        ),
      ],
    );
  }
}