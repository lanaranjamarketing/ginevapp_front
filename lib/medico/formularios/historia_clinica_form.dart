// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class _ExamenItemForm {
  String tipo = 'Citología';
  DateTime fecha = DateTime.now();
  String estatus = 'Pendiente';
  final TextEditingController observacionesCtrl = TextEditingController();
  Uint8List? archivoBytes;
  String? archivoNombre;

  void dispose() {
    observacionesCtrl.dispose();
  }
}

class HistoriaClinicaForm extends StatefulWidget {
  final int medicoId;
  final Map<String, dynamic> paciente;
  final int citaId;
  final double tasaBcv;
  final VoidCallback onVolver;
  final VoidCallback onGuardadoExitoso;

  const HistoriaClinicaForm({
    super.key,
    required this.medicoId,
    required this.paciente,
    required this.citaId,
    required this.tasaBcv,
    required this.onVolver,
    required this.onGuardadoExitoso,
  });

  @override
  State<HistoriaClinicaForm> createState() => _HistoriaClinicaFormState();
}

class _HistoriaClinicaFormState extends State<HistoriaClinicaForm> {
  int _pasoActual = 1;
  bool _guardando = false;

  late final TextEditingController _pesoCtrl;
  late final TextEditingController _estaturaCtrl;

  final _antPersCtrl = TextEditingController();
  final _habitosCtrl = TextEditingController();
  final _antFamCtrl = TextEditingController();
  final _antQuirCtrl = TextEditingController();

  final _menarquiaCtrl = TextEditingController();
  final _ciclosCtrl = TextEditingController();
  final _furCtrl = TextEditingController();
  final _papanicolaouCtrl = TextEditingController();
  String _activaSexual = 'Sí';
  final _sexarquiaCtrl = TextEditingController();
  final _numParejasCtrl = TextEditingController();
  final _metodosAcosCtrl = TextEditingController();
  final _gtCtrl = TextEditingController();
  final _paCtrl = TextEditingController();
  final _abCtrl = TextEditingController();
  final _csCtrl = TextEditingController();

  final _motivoCtrl = TextEditingController();
  final _tensionCtrl = TextEditingController();
  final _fcCtrl = TextEditingController();
  final _exMamarioCtrl = TextEditingController();
  final _exPelvicoCtrl = TextEditingController();

  final List<_ExamenItemForm> _examenes = [_ExamenItemForm()];

  final _diagnosticoCtrl = TextEditingController();
  final _planCtrl = TextEditingController();
  final _tratamientoCtrl = TextEditingController();
  late final TextEditingController _montoCtrl;

  String _resumenServiciosCita = '';
  bool _montoEditadoManualmente = false;

  static const List<String> _tiposExamenOpciones = [
    'Citología',
    'Colposcopia',
    'Ecosonograma Pélvico',
    'Ecosonograma Mamario',
    'Laboratorio General',
  ];

  static const List<String> _nombresPasosDesktop = [
    '1. Antropometría',
    '2. Antecedentes',
    '3. Gineco-Obs',
    '4. Consulta',
    '5. Exámenes',
    '6. Diagnóstico',
  ];

  int get _pacienteId {
    return int.tryParse((widget.paciente['user_id'] ?? widget.paciente['id'] ?? '0').toString()) ?? 0;
  }

  String _colorAHex(Color c) {
    final rgb = c.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0')}';
  }

  double _parsearMonto(dynamic val) {
    if (val == null) return 0.0;
    if (val is num) return val.toDouble();
    final limpio = val.toString().replaceAll(RegExp(r'[^0-9.,-]'), '').replaceAll(',', '.');
    return double.tryParse(limpio) ?? 0.0;
  }

  double _extraerSumaServiciosDeMapa(Map data) {
    double sumaLista = 0.0;
    final nombres = <String>[];

    dynamic rawServicios = data['servicios'] ??
        data['servicios_seleccionados'] ??
        data['servicios_detalle'] ??
        data['items'];

    if (rawServicios is String && rawServicios.trim().startsWith('[')) {
      try {
        rawServicios = jsonDecode(rawServicios);
      } catch (_) {}
    }

    if (rawServicios is List) {
      for (final item in rawServicios) {
        if (item is Map) {
          final precio = _parsearMonto(
            item['precio_usd'] ?? item['precio'] ?? item['monto'] ?? item['costo'] ?? item['subtotal'],
          );
          final cant = int.tryParse((item['cantidad'] ?? '1').toString()) ?? 1;
          sumaLista += precio * (cant > 0 ? cant : 1);
          final nom = (item['nombre'] ?? item['nombre_servicio'] ?? item['titulo'] ?? '').toString().trim();
          if (nom.isNotEmpty) {
            nombres.add(precio > 0 ? '$nom (\$${precio.toStringAsFixed(2)})' : nom);
          }
        }
      }
    }

    if (nombres.isNotEmpty && mounted) {
      _resumenServiciosCita = nombres.join(' + ');
    }

    if (sumaLista > 0) return sumaLista;

    final candidatosTotal = [
      data['monto_total'],
      data['total_servicios'],
      data['monto_servicios'],
      data['monto_cita'],
      data['precio_total'],
      data['monto'],
      data['total'],
    ];
    for (final c in candidatosTotal) {
      final v = _parsearMonto(c);
      if (v > 0) return v;
    }

    return 0.0;
  }

  @override
  void initState() {
    super.initState();
    _pesoCtrl = TextEditingController(text: (widget.paciente['peso'] ?? '').toString());
    _estaturaCtrl = TextEditingController(text: (widget.paciente['estatura'] ?? '').toString());

    final montoInicial = _extraerSumaServiciosDeMapa(widget.paciente);
    _montoCtrl = TextEditingController(text: montoInicial.toStringAsFixed(2));

    _precargarUltimoAntecedente();
    _precargarMontoServiciosCita();
  }

  @override
  void dispose() {
    _pesoCtrl.dispose();
    _estaturaCtrl.dispose();
    _antPersCtrl.dispose();
    _habitosCtrl.dispose();
    _antFamCtrl.dispose();
    _antQuirCtrl.dispose();
    _menarquiaCtrl.dispose();
    _ciclosCtrl.dispose();
    _furCtrl.dispose();
    _papanicolaouCtrl.dispose();
    _sexarquiaCtrl.dispose();
    _numParejasCtrl.dispose();
    _metodosAcosCtrl.dispose();
    _gtCtrl.dispose();
    _paCtrl.dispose();
    _abCtrl.dispose();
    _csCtrl.dispose();
    _motivoCtrl.dispose();
    _tensionCtrl.dispose();
    _fcCtrl.dispose();
    _exMamarioCtrl.dispose();
    _exPelvicoCtrl.dispose();
    for (final e in _examenes) {
      e.dispose();
    }
    _diagnosticoCtrl.dispose();
    _planCtrl.dispose();
    _tratamientoCtrl.dispose();
    _montoCtrl.dispose();
    super.dispose();
  }

  Future _precargarMontoServiciosCita() async {
    if (widget.medicoId <= 0) return;
    try {
      final res = await ApiService.obtenerCitasMedico(medicoId: widget.medicoId);
      if (!mounted) return;
      if (res is Map && res['status'] == 'success' && res['data'] is List) {
        final citas = res['data'] as List;
        Map? citaEncontrada;

        if (widget.citaId > 0) {
          for (final c in citas) {
            if (c is Map && (int.tryParse((c['id'] ?? '0').toString()) ?? 0) == widget.citaId) {
              citaEncontrada = c;
              break;
            }
          }
        }

        // Respaldo: buscar cita activa del paciente si no vino citaId
        if (citaEncontrada == null && _pacienteId > 0) {
          for (final c in citas) {
            if (c is Map && (int.tryParse((c['paciente_id'] ?? '0').toString()) ?? 0) == _pacienteId) {
              final est = (c['estado_cita'] ?? c['estado'] ?? '').toString().toLowerCase();
              if (!est.contains('cancel') && !est.contains('complet')) {
                citaEncontrada = c;
                break;
              }
            }
          }
        }

        if (citaEncontrada != null) {
          final sumaCita = _extraerSumaServiciosDeMapa(citaEncontrada);
          if (_resumenServiciosCita.isEmpty) {
            final descServ = (citaEncontrada['servicios_nombres'] ??
                    citaEncontrada['nombre_servicio'] ??
                    citaEncontrada['motivo_consulta'] ??
                    '')
                .toString()
                .trim();
            if (descServ.isNotEmpty) {
              _resumenServiciosCita = descServ;
            }
          }

          if (sumaCita > 0 && !_montoEditadoManualmente) {
            setState(() {
              _montoCtrl.text = sumaCita.toStringAsFixed(2);
            });
          } else if (_resumenServiciosCita.isNotEmpty) {
            setState(() {});
          }
        }
      }
    } catch (_) {}
  }

  Future _precargarUltimoAntecedente() async {
    if (_pacienteId <= 0) return;
    final res = await ApiService.obtenerUltimoAntecedentePaciente(_pacienteId);
    if (!mounted) return;
    if (res is Map && res['status'] == 'success' && res['data'] is Map) {
      final ant = res['data'] as Map;
      setState(() {
        _antPersCtrl.text = (ant['antecedentes_personales'] ?? '').toString();
        _habitosCtrl.text = (ant['habitos_psicobiologicos'] ?? '').toString();
        _antFamCtrl.text = (ant['antecedentes_familiares'] ?? '').toString();
        _antQuirCtrl.text = (ant['antecedentes_quirurgicos'] ?? '').toString();
        _menarquiaCtrl.text = (ant['menarquia'] ?? '').toString();
        _sexarquiaCtrl.text = (ant['sexarquia'] ?? '').toString();
        _ciclosCtrl.text = (ant['ciclos_menstruales'] ?? '').toString();
        _papanicolaouCtrl.text = (ant['papanicolaou'] ?? '').toString();
        _numParejasCtrl.text = (ant['num_parejas'] ?? '').toString();
        _metodosAcosCtrl.text = (ant['metodos_acos'] ?? '').toString();
        _gtCtrl.text = (ant['gt'] ?? '').toString();
        _paCtrl.text = (ant['pa'] ?? '').toString();
        _abCtrl.text = (ant['ab'] ?? '').toString();
        _csCtrl.text = (ant['cs'] ?? '').toString();
      });
    }
  }

  String _calcularEdadTexto() {
    final fnStr = (widget.paciente['fecha_nacimiento'] ?? '').toString().trim();
    if (fnStr.isEmpty) return 'N/D';
    final fn = DateTime.tryParse(fnStr);
    if (fn == null) return 'N/D';
    final hoy = DateTime.now();
    int anios = hoy.year - fn.year;
    if (hoy.month < fn.month || (hoy.month == fn.month && hoy.day < fn.day)) {
      anios--;
    }
    return '$anios años';
  }

  Future _adjuntarArchivoExamen(int index) async {
    final input = html.FileUploadInputElement()..accept = '.pdf,image/*';
    final completer = Completer<void>();

    input.onChange.listen((_) {
      final files = input.files;
      if (files != null && files.isNotEmpty) {
        final file = files.first;
        final reader = html.FileReader();
        reader.readAsArrayBuffer(file);
        reader.onLoadEnd.listen((_) {
          final result = reader.result;
          if (result is ByteBuffer) {
            final bytes = result.asUint8List();
            if (mounted) {
              setState(() {
                _examenes[index].archivoBytes = bytes;
                _examenes[index].archivoNombre = file.name;
              });
            }
          } else if (result is Uint8List) {
            if (mounted) {
              setState(() {
                _examenes[index].archivoBytes = result;
                _examenes[index].archivoNombre = file.name;
              });
            }
          }
          if (!completer.isCompleted) completer.complete();
        });
      } else if (!completer.isCompleted) {
        completer.complete();
      }
    });

    input.click();
    await completer.future;
  }

  void _mostrarModalConfirmacionFinal() {
    if (_motivoCtrl.text.trim().isEmpty ||
        _diagnosticoCtrl.text.trim().isEmpty ||
        _tratamientoCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Completa los campos obligatorios: Motivo, Diagnóstico y Tratamiento.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    final tema = AppThemeController.instance;
    final montoUsd = double.tryParse(_montoCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    final montoBs = (montoUsd * widget.tasaBcv).toStringAsFixed(2);

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text(
            '🩺 Confirmación y Resumen de Consulta',
            style: TextStyle(color: tema.primary, fontWeight: FontWeight.bold, fontSize: 17),
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Por favor, revise el resumen clínico y financiero antes de finalizar y cerrar la consulta médica.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: tema.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: tema.borderSoft),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('📋 Motivo: ${_motivoCtrl.text.trim()}', style: const TextStyle(fontSize: 13)),
                        const SizedBox(height: 8),
                        Text(
                          '📝 Diagnóstico: ${_diagnosticoCtrl.text.trim()}',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.primary),
                        ),
                        const SizedBox(height: 8),
                        Text('💊 Tratamiento: ${_tratamientoCtrl.text.trim()}', style: const TextStyle(fontSize: 13)),
                        if (_resumenServiciosCita.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            '🧾 Servicios seleccionados: $_resumenServiciosCita',
                            style: TextStyle(fontSize: 12, color: tema.textSecondary),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          '💳 Honorarios: \$${montoUsd.toStringAsFixed(2)} USD (Bs. $montoBs a tasa BCV)',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.green.shade800),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('✏️ Atrás / Modificar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _guardarHistoriaDefinitiva();
              },
              child: const Text(
                '✅ Terminar Consulta y Generar PDF',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  Future _guardarHistoriaDefinitiva() async {
    setState(() => _guardando = true);

    final tema = AppThemeController.instance;
    final colorPrimarioHex = _colorAHex(tema.primary);
    final colorSecundarioHex = _colorAHex(tema.primaryDark);

    final montoUsd = double.tryParse(_montoCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    final examenesPayload = [];
    final archivosPayload = [];

    for (int i = 0; i < _examenes.length; i++) {
      final ex = _examenes[i];
      examenesPayload.add({
        'tipo': ex.tipo,
        'fecha': '${ex.fecha.year}-${ex.fecha.month.toString().padLeft(2, '0')}-${ex.fecha.day.toString().padLeft(2, '0')}',
        'estatus': ex.estatus,
        'observaciones': ex.observacionesCtrl.text.trim(),
      });
      if (ex.archivoBytes != null) {
        archivosPayload.add({
          'index': i,
          'bytes': ex.archivoBytes,
          'filename': ex.archivoNombre ?? 'examen_$i.pdf',
        });
      }
    }

    final res = await ApiService.guardarHistoriaCompletaMedico(
      datos: {
        'medico_id': widget.medicoId,
        'paciente_id': _pacienteId,
        'cita_id': widget.citaId,
        'color_primario': colorPrimarioHex,
        'color_secundario': colorSecundarioHex,
        'peso_actual': _pesoCtrl.text.trim(),
        'estatura_actual': _estaturaCtrl.text.trim(),
        'antecedentes_personales': _antPersCtrl.text.trim(),
        'habitos_psicobiologicos': _habitosCtrl.text.trim(),
        'antecedentes_familiares': _antFamCtrl.text.trim(),
        'antecedentes_quirurgicos': _antQuirCtrl.text.trim(),
        'menarquia': _menarquiaCtrl.text.trim(),
        'ciclos_menstruales': _ciclosCtrl.text.trim(),
        'fur': _furCtrl.text.trim(),
        'papanicolaou': _papanicolaouCtrl.text.trim(),
        'activa_sexual': _activaSexual,
        'sexarquia': _sexarquiaCtrl.text.trim(),
        'num_parejas': _numParejasCtrl.text.trim(),
        'metodos_acos': _metodosAcosCtrl.text.trim(),
        'gt': _gtCtrl.text.trim(),
        'pa': _paCtrl.text.trim(),
        'ab': _abCtrl.text.trim(),
        'cs': _csCtrl.text.trim(),
        'motivo_consulta': _motivoCtrl.text.trim(),
        'tension_arterial': _tensionCtrl.text.trim(),
        'frecuencia_cardiaca': _fcCtrl.text.trim(),
        'examen_mamario': _exMamarioCtrl.text.trim(),
        'examen_pelvico': _exPelvicoCtrl.text.trim(),
        'diagnostico': _diagnosticoCtrl.text.trim(),
        'plan_medico': _planCtrl.text.trim(),
        'tratamiento': _tratamientoCtrl.text.trim(),
        'monto_consulta': montoUsd,
        'examenes': examenesPayload,
      },
      archivosExamenes: archivosPayload.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
    );

    if (!mounted) return;
    setState(() => _guardando = false);

    if (res is Map && res['status'] == 'success') {
      final historiaId = int.tryParse((res['historia_id'] ?? '0').toString()) ?? 0;
      final pdfUrl = (res['pdf_url'] ?? '').toString().trim();

      if (pdfUrl.isNotEmpty) {
        html.window.open(pdfUrl, '_blank');
      } else if (historiaId > 0) {
        final fallbackUrl =
            '${ApiService.baseUrl}/historias/pdf?id=$historiaId&color_primario=${Uri.encodeComponent(colorPrimarioHex)}&color_secundario=${Uri.encodeComponent(colorSecundarioHex)}';
        html.window.open(fallbackUrl, '_blank');
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['mensaje'] ?? 'Historia clínica guardada e informe PDF generado.'),
          backgroundColor: tema.primary,
        ),
      );
      widget.onGuardadoExitoso();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res is Map ? res['mensaje'] : null) ?? 'No se pudo guardar la historia médica'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esMovil = MediaQuery.of(context).size.width <= 768;
    final totalPasos = esMovil ? 13 : 6;
    if (_pasoActual > totalPasos) _pasoActual = totalPasos;

    final nombreCompleto = '${widget.paciente['nombre'] ?? ''} ${widget.paciente['apellido'] ?? ''}'.trim();

    return Container(
      padding: EdgeInsets.all(esMovil ? 14 : 24),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Text(
                '🩺 Historia Clínica Integral: $nombreCompleto',
                style: TextStyle(fontSize: esMovil ? 17 : 20, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
              OutlinedButton.icon(
                onPressed: widget.onVolver,
                icon: const Icon(Icons.arrow_back, size: 17),
                label: const Text('Volver al Archivo'),
              ),
            ],
          ),
          const SizedBox(height: 18),

          _construirIndicadorPasos(tema, esMovil, totalPasos),
          const SizedBox(height: 20),

          if (!esMovil)
            _construirPasoDesktop(tema, _pasoActual)
          else
            _construirPasoMovil(tema, _pasoActual),

          const SizedBox(height: 22),

          Row(
            children: [
              if (_pasoActual > 1)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => setState(() => _pasoActual--),
                  icon: const Icon(Icons.arrow_back, size: 17),
                  label: const Text('Anterior'),
                ),
              const Spacer(),
              if (_pasoActual < totalPasos)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => setState(() => _pasoActual++),
                  icon: const Icon(Icons.arrow_forward, size: 17),
                  label: const Text('Siguiente', style: TextStyle(fontWeight: FontWeight.bold)),
                )
              else
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: _guardando ? null : _mostrarModalConfirmacionFinal,
                  icon: _guardando
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: Text(
                    _guardando ? 'Guardando...' : 'Terminar Consulta y Generar Informe',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirIndicadorPasos(AppThemeController tema, bool esMovil, int totalPasos) {
    if (esMovil) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: tema.background,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(totalPasos, (idx) {
            final stepNum = idx + 1;
            final activo = stepNum == _pasoActual;
            return GestureDetector(
              onTap: () => setState(() => _pasoActual = stepNum),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: activo ? 14 : 10,
                height: activo ? 14 : 10,
                decoration: BoxDecoration(
                  color: activo ? tema.primary : Colors.grey.shade400,
                  shape: BoxShape.circle,
                ),
              ),
            );
          }),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: List.generate(totalPasos, (idx) {
          final stepNum = idx + 1;
          final activo = stepNum == _pasoActual;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _pasoActual = stepNum),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                decoration: BoxDecoration(
                  color: activo ? tema.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _nombresPasosDesktop[idx],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: activo ? Colors.white : tema.textSecondary,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _construirPasoDesktop(AppThemeController tema, int paso) {
    switch (paso) {
      case 1:
        return Column(children: [_subcardDatosYAntropometria(tema)]);
      case 2:
        return Column(
          children: [
            _subcardTextoSimple(tema, '📋 Antecedentes Personales', 'Antecedentes Personales', _antPersCtrl),
            _subcardTextoSimple(tema, '📋 Hábitos Psicobiológicos', 'Hábitos Psicobiológicos', _habitosCtrl),
            _subcardTextoSimple(tema, '📋 Antecedentes Familiares', 'Antecedentes Familiares', _antFamCtrl),
            _subcardTextoSimple(tema, '📋 Antecedentes Quirúrgicos', 'Antecedentes Quirúrgicos', _antQuirCtrl),
          ],
        );
      case 3:
        return Column(children: [_subcardGinecoYObstetricia(tema)]);
      case 4:
        return Column(
          children: [
            _subcardMotivoYSignos(tema),
            _subcardTextoSimple(tema, '🔍 Examen Físico Mamario', 'Examen Físico Mamario', _exMamarioCtrl),
            _subcardTextoSimple(tema, '🔍 Examen Físico Pélvico', 'Examen Físico Pélvico', _exPelvicoCtrl),
          ],
        );
      case 5:
        return _subcardExamenesComplementarios(tema);
      case 6:
      default:
        return Column(
          children: [
            _subcardTextoSimple(tema, '📝 Diagnóstico Definitivo', 'Diagnóstico Definitivo *', _diagnosticoCtrl,
                hint: 'Ingrese los diagnósticos...'),
            _subcardTextoSimple(tema, '📝 Plan de Trabajo / Indicaciones', 'Plan de Trabajo / Indicaciones Generales', _planCtrl,
                hint: 'Indicaciones o plan general...'),
            _subcardTratamientoYFinanzas(tema),
          ],
        );
    }
  }

  Widget _construirPasoMovil(AppThemeController tema, int paso) {
    switch (paso) {
      case 1:
        return _subcardDatosYAntropometria(tema);
      case 2:
        return _subcardTextoSimple(tema, '📋 Antecedentes Personales', 'Antecedentes Personales', _antPersCtrl);
      case 3:
        return _subcardTextoSimple(tema, '📋 Hábitos Psicobiológicos', 'Hábitos Psicobiológicos', _habitosCtrl);
      case 4:
        return _subcardTextoSimple(tema, '📋 Antecedentes Familiares', 'Antecedentes Familiares', _antFamCtrl);
      case 5:
        return _subcardTextoSimple(tema, '📋 Antecedentes Quirúrgicos', 'Antecedentes Quirúrgicos', _antQuirCtrl);
      case 6:
        return _subcardGinecoYObstetricia(tema);
      case 7:
        return _subcardMotivoYSignos(tema);
      case 8:
        return _subcardTextoSimple(tema, '🔍 Examen Físico Mamario', 'Examen Físico Mamario', _exMamarioCtrl);
      case 9:
        return _subcardTextoSimple(tema, '🔍 Examen Físico Pélvico', 'Examen Físico Pélvico', _exPelvicoCtrl);
      case 10:
        return _subcardExamenesComplementarios(tema);
      case 11:
        return _subcardTextoSimple(tema, '📝 Diagnóstico Definitivo', 'Diagnóstico Definitivo *', _diagnosticoCtrl,
            hint: 'Ingrese los diagnósticos...');
      case 12:
        return _subcardTextoSimple(tema, '📝 Plan de Trabajo / Indicaciones', 'Plan de Trabajo / Indicaciones Generales', _planCtrl,
            hint: 'Indicaciones o plan general...');
      case 13:
      default:
        return _subcardTratamientoYFinanzas(tema);
    }
  }

  Widget _subcardWrapper(AppThemeController tema, String titulo, Widget child) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.primary)),
          const Divider(height: 20),
          child,
        ],
      ),
    );
  }

  Widget _subcardDatosYAntropometria(AppThemeController tema) {
    final cedula = (widget.paciente['cedula'] ?? 'N/D').toString();
    final nombreFull = '${widget.paciente['nombre'] ?? ''} ${widget.paciente['apellido'] ?? ''}'.trim();
    final sexoEdad = '${widget.paciente['sexo'] ?? 'N/D'} / ${_calcularEdadTexto()}';
    final contacto = '${widget.paciente['whatsapp'] ?? widget.paciente['telefono'] ?? 'N/D'} | ${widget.paciente['email'] ?? 'N/D'}';

    return Column(
      children: [
        _subcardWrapper(
          tema,
          '👤 Ficha de Datos Personales (Solo Lectura)',
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _campoSoloLectura('Cédula de Identidad', cedula),
              _campoSoloLectura('Nombres y Apellidos', nombreFull),
              _campoSoloLectura('Sexo / Edad', sexoEdad),
              _campoSoloLectura('Teléfono / Correo', contacto),
            ],
          ),
        ),
        _subcardWrapper(
          tema,
          '⚖️ Control Antropométrico (Editable)',
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _pesoCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Peso Actual (kg) *',
                    hintText: 'Ej: 70.5',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _estaturaCtrl,
                  decoration: InputDecoration(
                    labelText: 'Estatura (cm / m) *',
                    hintText: 'Ej: 1.65 m',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _campoSoloLectura(String label, String valor) {
    return SizedBox(
      width: 270,
      child: TextFormField(
        initialValue: valor,
        readOnly: true,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: Colors.grey.shade200,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }

  Widget _subcardTextoSimple(
    AppThemeController tema,
    String tituloCard,
    String labelCampo,
    TextEditingController ctrl, {
    String? hint,
  }) {
    return _subcardWrapper(
      tema,
      tituloCard,
      TextField(
        controller: ctrl,
        maxLines: 3,
        decoration: InputDecoration(
          labelText: labelCampo,
          hintText: hint,
          filled: true,
          fillColor: tema.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }

  Widget _subcardGinecoYObstetricia(AppThemeController tema) {
    return Column(
      children: [
        _subcardWrapper(
          tema,
          '🌸 Control Ginecológico y Anticoncepción',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _inputPequeno(tema, 'Menarquia', _menarquiaCtrl, hint: 'Ej: 12 años'),
                  _inputPequeno(tema, 'Ciclos Menstruales', _ciclosCtrl, hint: 'Ej: 28x5'),
                  _inputPequeno(tema, 'FUR (AAAA-MM-DD)', _furCtrl, hint: '2026-11-01'),
                  _inputPequeno(tema, 'Última Citología (Papanicolaou)', _papanicolaouCtrl, hint: 'Fecha o resultado'),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<String>(
                      initialValue: _activaSexual,
                      decoration: InputDecoration(
                        labelText: 'Vida Sexual Activa',
                        filled: true,
                        fillColor: tema.surface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Sí', child: Text('Sí')),
                        DropdownMenuItem(value: 'No', child: Text('No')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _activaSexual = v);
                      },
                    ),
                  ),
                  _inputPequeno(tema, 'Sexarquía', _sexarquiaCtrl, hint: 'Edad de inicio'),
                  _inputPequeno(tema, 'N.º de Parejas', _numParejasCtrl, hint: '0'),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _metodosAcosCtrl,
                decoration: InputDecoration(
                  labelText: 'Métodos ACOS / Anticonceptivos',
                  hintText: 'Método anticonceptivo utilizado',
                  filled: true,
                  fillColor: tema.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ),
        _subcardWrapper(
          tema,
          '👶 Fórmula Obstétrica',
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _inputPequeno(tema, 'GT (Gestas)', _gtCtrl, hint: '0', ancho: 145),
              _inputPequeno(tema, 'PA (Partos)', _paCtrl, hint: '0', ancho: 145),
              _inputPequeno(tema, 'AB (Abortos)', _abCtrl, hint: '0', ancho: 145),
              _inputPequeno(tema, 'CS (Cesáreas)', _csCtrl, hint: '0', ancho: 145),
            ],
          ),
        ),
      ],
    );
  }

  Widget _inputPequeno(AppThemeController tema, String label, TextEditingController ctrl, {String? hint, double ancho = 220}) {
    return SizedBox(
      width: ancho,
      child: TextField(
        controller: ctrl,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          filled: true,
          fillColor: tema.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }

  Widget _subcardMotivoYSignos(AppThemeController tema) {
    return _subcardWrapper(
      tema,
      '🩺 Motivo de Consulta y Signos Vitales',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _motivoCtrl,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Motivo de la Consulta *',
              hintText: 'Describa el motivo principal...',
              filled: true,
              fillColor: tema.surface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _inputPequeno(tema, 'Tensión Arterial (mmHg) *', _tensionCtrl, hint: 'Ej: 120/80'),
              _inputPequeno(tema, 'Frecuencia Cardíaca (bpm) *', _fcCtrl, hint: 'Ej: 75 lpm'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _subcardExamenesComplementarios(AppThemeController tema) {
    return _subcardWrapper(
      tema,
      '🔬 Solicitud y Carga de Exámenes Complementarios',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...List.generate(_examenes.length, (i) {
            final ex = _examenes[i];
            final fechaTxt = '${ex.fecha.year}-${ex.fecha.month.toString().padLeft(2, '0')}-${ex.fecha.day.toString().padLeft(2, '0')}';

            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: tema.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 220,
                        child: DropdownButtonFormField<String>(
                          initialValue: ex.tipo,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'Tipo de Examen',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          items: _tiposExamenOpciones
                              .map((t) => DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => ex.tipo = v);
                          },
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: ex.fecha,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) setState(() => ex.fecha = picked);
                        },
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text('Fecha: $fechaTxt'),
                      ),
                      SizedBox(
                        width: 220,
                        child: DropdownButtonFormField<String>(
                          initialValue: ex.estatus,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'Estatus',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'Pendiente', child: Text('Pendiente')),
                            DropdownMenuItem(value: 'Realizado / Completado', child: Text('Realizado / Completado')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => ex.estatus = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: ex.observacionesCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Descripción / Observaciones',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _adjuntarArchivoExamen(i),
                            icon: const Icon(Icons.attach_file, size: 17),
                            label: Text(ex.archivoNombre ?? 'Adjuntar Archivo (Imagen / PDF)'),
                          ),
                          if (ex.archivoNombre != null)
                            IconButton(
                              tooltip: 'Quitar archivo',
                              onPressed: () => setState(() {
                                ex.archivoBytes = null;
                                ex.archivoNombre = null;
                              }),
                              icon: const Icon(Icons.close, size: 18),
                            ),
                        ],
                      ),
                      if (_examenes.length > 1)
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                          onPressed: () {
                            setState(() {
                              final removido = _examenes.removeAt(i);
                              removido.dispose();
                            });
                          },
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Eliminar'),
                        ),
                    ],
                  ),
                ],
              ),
            );
          }),
          OutlinedButton.icon(
            onPressed: () => setState(() => _examenes.add(_ExamenItemForm())),
            icon: const Icon(Icons.add),
            label: const Text('Agregar Otro Examen'),
          ),
        ],
      ),
    );
  }

  Widget _subcardTratamientoYFinanzas(AppThemeController tema) {
    final montoUsd = double.tryParse(_montoCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    final equivBs = (montoUsd * widget.tasaBcv).toStringAsFixed(2);

    return _subcardWrapper(
      tema,
      '📝 Tratamiento y Finanzas',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _tratamientoCtrl,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Tratamiento / Récipes Prescritos *',
              hintText: 'Medicamentos, dosis...',
              filled: true,
              fillColor: tema.surface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
          if (_resumenServiciosCita.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: tema.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Text(
                '🧾 Servicios seleccionados en la cita: $_resumenServiciosCita',
                style: TextStyle(fontSize: 12, color: tema.textSecondary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 14,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _montoCtrl,
                  onChanged: (_) {
                    _montoEditadoManualmente = true;
                    setState(() {});
                  },
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: '💳 Monto de la Consulta (USD) *',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: tema.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: tema.borderSoft),
                ),
                child: Text(
                  'Equivalente BCV: Bs. $equivBs',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.primary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}