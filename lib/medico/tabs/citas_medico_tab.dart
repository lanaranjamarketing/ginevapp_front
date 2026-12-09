import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';

enum RangoPeriodoCitas {
  proximoDiaLaboral,
  estaSemana,
  esteMes,
  fechaEspecifica,
  todasLasFechas,
}

class CitasMedicoTab extends StatefulWidget {
  final Map usuario;
  final bool abrirAgendarInicial;
  final Function? onNavegarModulo;

  const CitasMedicoTab({
    super.key,
    required this.usuario,
    this.abrirAgendarInicial = false,
    this.onNavegarModulo,
  });

  @override
  State<CitasMedicoTab> createState() => _CitasMedicoTabState();
}

class _CitasMedicoTabState extends State<CitasMedicoTab> {
  final TextEditingController _busquedaCtrl = TextEditingController();

  bool _cargando = true;
  bool _modoOffline = false;
  String? _ultimaActualizacion;
  int _pendientesSync = 0;

  List _citas = [];
  List _pacientes = [];
  List _servicios = [];
  List _calendarios = [];

  RangoPeriodoCitas _rangoSeleccionado = RangoPeriodoCitas.proximoDiaLaboral;
  DateTime? _fechaEspecifica;
  DateTime? _diaFocoCalendario;
  String _filtroEstatus = 'proximas';

  static const List _estatusActivos = [
    'reservada',
    'confirmada',
    'en_espera',
    'en_consulta',
  ];

  static const List _estatusCerrados = [
    'completada',
    'cancelada',
    'no_asistio',
  ];

  int get _medicoId =>
      int.tryParse(
        (widget.usuario['medico_id'] ??
                widget.usuario['user_id'] ??
                widget.usuario['id'] ??
                0)
            .toString(),
      ) ??
      0;

  @override
  void initState() {
    super.initState();
    OfflineSyncService.instance.addListener(_onSyncCambio);
    _inicializarDatos().then((_) {
      if (mounted && widget.abrirAgendarInicial) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _abrirModalNuevaCita();
        });
      }
    });
  }

  @override
  void dispose() {
    OfflineSyncService.instance.removeListener(_onSyncCambio);
    _busquedaCtrl.dispose();
    super.dispose();
  }

  void _onSyncCambio() {
    if (!mounted) return;
    _actualizarConteoPendientes();
    if (!OfflineSyncService.instance.sincronizando &&
        OfflineSyncService.instance.pendientesCount == 0) {
      _sincronizarDesdeServidor();
    }
  }

  void _actualizarConteoPendientes() {
    if (kIsWeb || !mounted) return;
    setState(() {
      _pendientesSync = OfflineSyncService.instance.pendientesCount;
    });
  }

  Future _inicializarDatos() async {
    setState(() => _cargando = true);

    if (_medicoId > 0) {
      await _cargarDesdeCacheLocal();
    }

    final online =
        kIsWeb || await ConnectivityService.instance.verificarConexionReal();
    if (online && _medicoId > 0) {
      await _sincronizarDesdeServidor();
    } else {
      if (mounted) {
        setState(() {
          _modoOffline = !online;
          _cargando = false;
        });
      }
    }

    if (mounted) {
      _recalcularDiaFocoInicial();
    }
  }

  List _normalizarListaMapas(dynamic origen) {
    if (origen is! List) return [];
    final resultado = [];
    for (final item in origen) {
      if (item is Map) {
        resultado.add(Map<String, dynamic>.from(item));
      }
    }
    return resultado;
  }

  Future _guardarCacheLocal({
    required List citas,
    required List pacientes,
    required List servicios,
    required List calendarios,
    required String ultimaActualizacion,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'cache_citas_tab_$_medicoId',
        jsonEncode({
          'citas': citas,
          'pacientes': pacientes,
          'servicios': servicios,
          'calendarios': calendarios,
          'ultima_actualizacion': ultimaActualizacion,
        }),
      );
    } catch (_) {}
  }

  Future _cargarDesdeCacheLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('cache_citas_tab_$_medicoId');
      if (raw == null || raw.isEmpty) return;

      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;

      if (!mounted) return;
      setState(() {
        if (decoded['citas'] is List) {
          _citas = _normalizarListaMapas(decoded['citas']);
        }
        if (decoded['pacientes'] is List) {
          _pacientes = _normalizarListaMapas(decoded['pacientes']);
        }
        if (decoded['servicios'] is List) {
          _servicios = _normalizarListaMapas(decoded['servicios']);
        }
        if (decoded['calendarios'] is List) {
          _calendarios = _normalizarListaMapas(decoded['calendarios']);
        }
        _ultimaActualizacion = decoded['ultima_actualizacion']?.toString();
        _pendientesSync =
            kIsWeb ? 0 : OfflineSyncService.instance.pendientesCount;
        if (_citas.isNotEmpty) _cargando = false;
      });
    } catch (_) {}
  }

  Future _sincronizarDesdeServidor() async {
    try {
      final resultados = await Future.wait([
        ApiService.obtenerCitasMedico(medicoId: _medicoId),
        ApiService.obtenerPacientesMedico(medicoId: _medicoId),
        ApiService.obtenerServiciosMedico(_medicoId),
        ApiService.obtenerAjustesMedico(_medicoId),
      ]);

      final nuevasCitas = _extraerLista(resultados[0], ['citas', 'data']);
      final nuevosPacientes =
          _extraerLista(resultados[1], ['pacientes', 'data']);
      final nuevosServicios =
          _extraerLista(resultados[2], ['servicios', 'data']);
      final resAjustes = resultados[3];
      final nuevosCalendarios =
          (resAjustes is Map && resAjustes['calendarios'] is List)
              ? _normalizarListaMapas(resAjustes['calendarios'])
              : _calendarios;

      final ahoraStr = DateFormat('dd/MM/yyyy hh:mm a').format(DateTime.now());

      await _guardarCacheLocal(
        citas: nuevasCitas,
        pacientes: nuevosPacientes.isNotEmpty ? nuevosPacientes : _pacientes,
        servicios: nuevosServicios.isNotEmpty ? nuevosServicios : _servicios,
        calendarios: nuevosCalendarios,
        ultimaActualizacion: ahoraStr,
      );

      if (!mounted) return;
      setState(() {
        _citas = nuevasCitas;
        if (nuevosPacientes.isNotEmpty) _pacientes = nuevosPacientes;
        if (nuevosServicios.isNotEmpty) _servicios = nuevosServicios;
        _calendarios = nuevosCalendarios;
        _modoOffline = false;
        _ultimaActualizacion = ahoraStr;
        _pendientesSync =
            kIsWeb ? 0 : OfflineSyncService.instance.pendientesCount;
        _cargando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _modoOffline = true;
        _cargando = false;
      });
    }
  }

  List _extraerLista(dynamic res, List keys) {
    if (res is List) {
      return _normalizarListaMapas(res);
    }
    if (res is Map) {
      for (final k in keys) {
        if (res[k] is List) {
          return _normalizarListaMapas(res[k]);
        }
      }
      if (res['data'] is Map) {
        final dataMap = res['data'] as Map;
        for (final k in keys) {
          if (dataMap[k] is List) {
            return _normalizarListaMapas(dataMap[k]);
          }
        }
      }
    }
    return [];
  }

  // ===========================================================================
  // FORMATEO DE FECHAS EN ESPAÑOL SIN DEPENDENCIA DE LOCALE DATA EXTERNO
  // ===========================================================================

  String _diaCortoEs(DateTime d) {
    const dias = ['LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB', 'DOM'];
    return dias[(d.weekday - 1).clamp(0, 6)];
  }

  String _diaLargoEs(DateTime d) {
    const dias = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo'
    ];
    return dias[(d.weekday - 1).clamp(0, 6)];
  }

  String _mesLargoEs(DateTime d) {
    const meses = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre'
    ];
    return meses[(d.month - 1).clamp(0, 11)];
  }

  // ===========================================================================
  // CÁLCULO DE RANGOS Y FILTRADO
  // ===========================================================================

  DateTime? _parseFecha(dynamic raw) {
    if (raw == null) return null;
    final limpio = raw.toString().trim().split(' ').first.split('T').first;
    final p = limpio.split('-');
    if (p.length == 3) {
      final y = int.tryParse(p[0]);
      final m = int.tryParse(p[1]);
      final d = int.tryParse(p[2]);
      if (y != null && m != null && d != null) return DateTime(y, m, d);
    }
    return DateTime.tryParse(limpio);
  }

  DateTime _soloFecha(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime _calcularProximoDiaLaboralConCitas() {
    final hoy = _soloFecha(DateTime.now());
    final fechasCandidatas = <DateTime>[];

    for (final item in _citas) {
      if (item is! Map) continue;
      final c = Map<String, dynamic>.from(item);
      final est = _normalizarEstatus(c);
      if (est == 'cancelada' || est == 'no_asistio') continue;
      final f = _parseFecha(c['fecha_cita'] ?? c['fecha']);
      if (f != null && !f.isBefore(hoy)) {
        fechasCandidatas.add(f);
      }
    }

    if (fechasCandidatas.isNotEmpty) {
      fechasCandidatas.sort((a, b) => a.compareTo(b));
      return fechasCandidatas.first;
    }

    final diasActivos = _diasLaboralesConfigurados();
    if (diasActivos.isNotEmpty) {
      for (int i = 0; i < 14; i++) {
        final candidato = hoy.add(Duration(days: i));
        if (diasActivos.contains(candidato.weekday)) {
          return candidato;
        }
      }
    }

    return hoy;
  }

  Set _diasLaboralesConfigurados() {
    const mapaDias = {
      'lunes': 1,
      'lun': 1,
      'monday': 1,
      '1': 1,
      'martes': 2,
      'mar': 2,
      'tuesday': 2,
      '2': 2,
      'miercoles': 3,
      'miércoles': 3,
      'mie': 3,
      'wednesday': 3,
      '3': 3,
      'jueves': 4,
      'jue': 4,
      'thursday': 4,
      '4': 4,
      'viernes': 5,
      'vie': 5,
      'friday': 5,
      '5': 5,
      'sabado': 6,
      'sábado': 6,
      'sab': 6,
      'saturday': 6,
      '6': 6,
      'domingo': 7,
      'dom': 7,
      'sunday': 7,
      '7': 7,
    };
    final activos = <int>{};
    for (final cal in _calendarios) {
      if (cal is! Map) continue;
      final config = cal['dias_config'] ?? cal['horarios'] ?? cal['dias'];
      if (config is Map) {
        config.forEach((k, v) {
          final activo =
              v is Map ? (v['activo'] == true || v['activo'] == 1) : true;
          final numDia = mapaDias[k.toString().toLowerCase().trim()];
          if (activo && numDia != null) activos.add(numDia);
        });
      }
    }
    return activos;
  }

  void _recalcularDiaFocoInicial() {
    final proximo = _calcularProximoDiaLaboralConCitas();
    setState(() {
      _diaFocoCalendario = proximo;
      if (_rangoSeleccionado == RangoPeriodoCitas.fechaEspecifica &&
          _fechaEspecifica == null) {
        _fechaEspecifica = proximo;
      }
    });
  }

  String _normalizarEstatus(Map cita) {
    final raw =
        (cita['estado_cita'] ?? cita['estado'] ?? cita['estatus'] ?? 'reservada')
            .toString()
            .toLowerCase()
            .trim()
            .replaceAll(' ', '_');
    if (raw == 'cancelled') return 'cancelada';
    if (raw == 'completed' || raw == 'completado') return 'completada';
    return raw;
  }

  List get _citasFiltradas {
    final hoy = _soloFecha(DateTime.now());
    final query = _busquedaCtrl.text.trim().toLowerCase();

    final lunesSemana = hoy.subtract(Duration(days: hoy.weekday - 1));
    final domingoSemana = lunesSemana.add(const Duration(days: 6));

    final diaLaboralObjetivo =
        _rangoSeleccionado == RangoPeriodoCitas.proximoDiaLaboral
            ? _calcularProximoDiaLaboralConCitas()
            : null;

    final filtradas = _citas.where((rawItem) {
      if (rawItem is! Map) return false;
      final c = Map<String, dynamic>.from(rawItem);
      final fecha = _parseFecha(c['fecha_cita'] ?? c['fecha']);
      final estatus = _normalizarEstatus(c);

      if (fecha != null) {
        switch (_rangoSeleccionado) {
          case RangoPeriodoCitas.proximoDiaLaboral:
            if (diaLaboralObjetivo != null && fecha != diaLaboralObjetivo) {
              return false;
            }
            break;
          case RangoPeriodoCitas.estaSemana:
            if (fecha.isBefore(lunesSemana) || fecha.isAfter(domingoSemana)) {
              return false;
            }
            break;
          case RangoPeriodoCitas.esteMes:
            if (fecha.year != hoy.year || fecha.month != hoy.month) return false;
            break;
          case RangoPeriodoCitas.fechaEspecifica:
            if (_fechaEspecifica != null &&
                fecha != _soloFecha(_fechaEspecifica!)) {
              return false;
            }
            break;
          case RangoPeriodoCitas.todasLasFechas:
            break;
        }
      }

      if (_filtroEstatus == 'proximas') {
        if (!_estatusActivos.contains(estatus)) return false;
      } else if (_filtroEstatus == 'historial') {
        if (!_estatusCerrados.contains(estatus)) return false;
      } else if (_filtroEstatus != 'todos') {
        if (estatus != _filtroEstatus) return false;
      }

      if (query.isNotEmpty) {
        final pac =
            '${c['paciente_nombre'] ?? ''} ${c['p_nom'] ?? ''} ${c['p_ape'] ?? ''}'
                .toLowerCase();
        final ced =
            (c['paciente_cedula'] ?? c['cedula'] ?? '').toString().toLowerCase();
        final tel = (c['paciente_whatsapp'] ?? c['telefono'] ?? '')
            .toString()
            .toLowerCase();
        final proc = (c['procedimiento'] ?? c['motivo'] ?? c['servicio'] ?? '')
            .toString()
            .toLowerCase();
        if (!pac.contains(query) &&
            !ced.contains(query) &&
            !tel.contains(query) &&
            !proc.contains(query)) {
          return false;
        }
      }

      return true;
    }).toList();

    filtradas.sort((a, b) {
      final fa = _parseFecha((a as Map)['fecha_cita'] ?? a['fecha']) ?? hoy;
      final fb = _parseFecha((b as Map)['fecha_cita'] ?? b['fecha']) ?? hoy;
      final cmp =
          _filtroEstatus == 'historial' ? fb.compareTo(fa) : fa.compareTo(fb);
      if (cmp != 0) return cmp;
      return (a['hora_cita'] ?? '')
          .toString()
          .compareTo((b['hora_cita'] ?? '').toString());
    });

    return filtradas;
  }

  // ===========================================================================
  // ACCIONES: CAMBIO DE ESTATUS Y AGENDAMIENTO
  // ===========================================================================

  Future _cambiarEstatusCita(Map cita, String nuevoEstatus) async {
    final citaId =
        int.tryParse((cita['id'] ?? cita['cita_id'] ?? 0).toString()) ?? 0;
    final online =
        kIsWeb || await ConnectivityService.instance.verificarConexionReal();

    setState(() {
      final idx = _citas.indexWhere(
        (item) =>
            (item is Map ? (item['id'] ?? item['cita_id']) : '').toString() ==
            citaId.toString(),
      );
      if (idx != -1) {
        final actual = Map<String, dynamic>.from(_citas[idx] as Map);
        actual['estado_cita'] = nuevoEstatus;
        actual['estado'] = nuevoEstatus;
        actual['pendiente_sync'] = !online;
        _citas[idx] = actual;
      }
    });

    await _guardarCacheLocal(
      citas: _citas,
      pacientes: _pacientes,
      servicios: _servicios,
      calendarios: _calendarios,
      ultimaActualizacion: _ultimaActualizacion ??
          DateFormat('dd/MM/yyyy hh:mm a').format(DateTime.now()),
    );

    if (online && citaId > 0) {
      final res = await ApiService.actualizarEstadoCitaMedico(
        citaId: citaId,
        medicoId: _medicoId,
        estadoCita: nuevoEstatus,
      );
      if (!mounted) return;
      if (res is Map && res['status'] == 'success') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'Estatus actualizado a "${_etiquetaEstatus(nuevoEstatus)}"')),
        );
        _sincronizarDesdeServidor();
      }
    } else if (!kIsWeb) {
      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'actualizar_estado_cita',
        endpoint: '/citas/estado',
        metodo: 'POST',
        payload: {
          'cita_id': citaId,
          'medico_id': _medicoId,
          'estado_cita': nuevoEstatus,
        },
      );
      _actualizarConteoPendientes();
      if (!mounted) return;
      setState(() => _modoOffline = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Sin conexión: cambio guardado localmente. Se sincronizará al volver la red.'),
        ),
      );
    }
  }

  Future _abrirModalNuevaCita({DateTime? fechaPreseleccionada}) async {
    final tema = AppThemeController.instance;
    DateTime fechaElegida = fechaPreseleccionada ??
        _fechaEspecifica ??
        _calcularProximoDiaLaboralConCitas();
    int? pacienteIdSel;
    String pacienteNombreSel = '';
    String pacienteCedulaSel = '';
    String pacienteTelefonoSel = '';
    String horaSel = '09:00';
    final motivoCtrl = TextEditingController();
    final notasCtrl = TextEditingController();

    final pacientesLista = _normalizarListaMapas(_pacientes);
    final serviciosLista = _normalizarListaMapas(_servicios);

    final resultado = await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.event_available_rounded, color: tema.primary),
                  const SizedBox(width: 8),
                  const Text('Agendar Nueva Cita'),
                ],
              ),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<int>(
                        value: pacienteIdSel,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Paciente *',
                          prefixIcon: Icon(Icons.person_search_rounded),
                          border: OutlineInputBorder(),
                        ),
                        items: pacientesLista.map((item) {
                          final p = Map<String, dynamic>.from(item as Map);
                          final id =
                              int.tryParse((p['id'] ?? 0).toString()) ?? 0;
                          final nom =
                              '${p['nombre'] ?? p['nombres'] ?? ''} ${p['apellido'] ?? p['apellidos'] ?? ''}'
                                  .trim();
                          final ced = (p['cedula'] ?? '').toString();
                          return DropdownMenuItem<int>(
                            value: id,
                            child: Text(
                              ced.isNotEmpty ? '$nom ($ced)' : nom,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          setModalState(() {
                            pacienteIdSel = val;
                            Map<String, dynamic> found = {};
                            for (final item in pacientesLista) {
                              final p = Map<String, dynamic>.from(item as Map);
                              if ((int.tryParse((p['id'] ?? 0).toString()) ??
                                      0) ==
                                  val) {
                                found = p;
                                break;
                              }
                            }
                            pacienteNombreSel =
                                '${found['nombre'] ?? found['nombres'] ?? ''} ${found['apellido'] ?? found['apellidos'] ?? ''}'
                                    .trim();
                            pacienteCedulaSel =
                                (found['cedula'] ?? '').toString();
                            pacienteTelefonoSel =
                                (found['telefono'] ?? found['whatsapp'] ?? '')
                                    .toString();
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () async {
                                final d = await showDatePicker(
                                  context: ctx,
                                  initialDate: fechaElegida,
                                  firstDate: DateTime(2022),
                                  lastDate: DateTime(2035),
                                );
                                if (d != null) {
                                  setModalState(() => fechaElegida = d);
                                }
                              },
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Fecha (dd/MM/yyyy)',
                                  prefixIcon:
                                      Icon(Icons.calendar_today_rounded),
                                  border: OutlineInputBorder(),
                                ),
                                child: Text(DateFormat('dd/MM/yyyy')
                                    .format(fechaElegida)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: horaSel,
                              decoration: const InputDecoration(
                                labelText: 'Hora',
                                prefixIcon: Icon(Icons.access_time_rounded),
                                border: OutlineInputBorder(),
                              ),
                              items: const [
                                DropdownMenuItem(
                                    value: '08:00', child: Text('08:00 AM')),
                                DropdownMenuItem(
                                    value: '08:30', child: Text('08:30 AM')),
                                DropdownMenuItem(
                                    value: '09:00', child: Text('09:00 AM')),
                                DropdownMenuItem(
                                    value: '09:30', child: Text('09:30 AM')),
                                DropdownMenuItem(
                                    value: '10:00', child: Text('10:00 AM')),
                                DropdownMenuItem(
                                    value: '10:30', child: Text('10:30 AM')),
                                DropdownMenuItem(
                                    value: '11:00', child: Text('11:00 AM')),
                                DropdownMenuItem(
                                    value: '11:30', child: Text('11:30 AM')),
                                DropdownMenuItem(
                                    value: '14:00', child: Text('02:00 PM')),
                                DropdownMenuItem(
                                    value: '14:30', child: Text('02:30 PM')),
                                DropdownMenuItem(
                                    value: '15:00', child: Text('03:00 PM')),
                                DropdownMenuItem(
                                    value: '15:30', child: Text('03:30 PM')),
                                DropdownMenuItem(
                                    value: '16:00', child: Text('04:00 PM')),
                                DropdownMenuItem(
                                    value: '16:30', child: Text('04:30 PM')),
                              ],
                              onChanged: (v) {
                                if (v != null) setModalState(() => horaSel = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (serviciosLista.isNotEmpty)
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Servicio / Procedimiento',
                            prefixIcon: Icon(Icons.medical_services_outlined),
                            border: OutlineInputBorder(),
                          ),
                          items: serviciosLista.map((item) {
                            final s = Map<String, dynamic>.from(item as Map);
                            final nom = (s['nombre'] ??
                                    s['titulo'] ??
                                    'Consulta General')
                                .toString();
                            return DropdownMenuItem<String>(
                              value: nom,
                              child:
                                  Text(nom, overflow: TextOverflow.ellipsis),
                            );
                          }).toList(),
                          onChanged: (v) {
                            if (v != null) motivoCtrl.text = v;
                          },
                        ),
                      if (serviciosLista.isNotEmpty) const SizedBox(height: 12),
                      TextField(
                        controller: motivoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Motivo de consulta',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: notasCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Notas adicionales (opcional)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    if (pacienteIdSel == null || pacienteIdSel == 0) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                            content: Text('Selecciona un paciente primero.')),
                      );
                      return;
                    }
                    Navigator.pop(ctx, {
                      'paciente_id': pacienteIdSel,
                      'paciente_nombre': pacienteNombreSel,
                      'paciente_cedula': pacienteCedulaSel,
                      'paciente_whatsapp': pacienteTelefonoSel,
                      'fecha_cita':
                          DateFormat('yyyy-MM-dd').format(fechaElegida),
                      'hora_cita': horaSel,
                      'procedimiento': motivoCtrl.text.trim().isEmpty
                          ? 'Consulta Médica'
                          : motivoCtrl.text.trim(),
                      'notas': notasCtrl.text.trim(),
                    });
                  },
                  child: const Text('Guardar Cita'),
                ),
              ],
            );
          },
        );
      },
    );

    if (resultado == null || resultado is! Map) return;

    final online =
        kIsWeb || await ConnectivityService.instance.verificarConexionReal();
    final payload = Map<String, dynamic>.from(resultado);
    payload['medico_id'] = _medicoId;

    if (online) {
      final res = await ApiService.crearCitaMedico(payload);
      if (!mounted) return;
      if (res is Map && res['status'] == 'success') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cita agendada correctamente.')),
        );
        await _sincronizarDesdeServidor();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFDC2626),
            content: Text((res is Map ? res['mensaje']?.toString() : null) ??
                'No se pudo agendar la cita.'),
          ),
        );
      }
    } else if (!kIsWeb) {
      final tempId = -DateTime.now().millisecondsSinceEpoch;
      final citaOffline = Map<String, dynamic>.from(payload);
      citaOffline['id'] = tempId;
      citaOffline['cita_id'] = tempId;
      citaOffline['estado_cita'] = 'reservada';
      citaOffline['pendiente_sync'] = true;

      setState(() {
        _citas.insert(0, citaOffline);
        _modoOffline = true;
      });

      await _guardarCacheLocal(
        citas: _citas,
        pacientes: _pacientes,
        servicios: _servicios,
        calendarios: _calendarios,
        ultimaActualizacion: _ultimaActualizacion ??
            DateFormat('dd/MM/yyyy hh:mm a').format(DateTime.now()),
      );

      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'crear_cita',
        endpoint: '/citas',
        metodo: 'POST',
        payload: payload,
      );

      _actualizarConteoPendientes();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Sin conexión: cita guardada en cola local para sincronizar automáticamente.'),
        ),
      );
    }
  }

  Future _seleccionarFechaEspecifica() async {
    final inicial = _fechaEspecifica ?? _calcularProximoDiaLaboralConCitas();
    final elegida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: DateTime(2022),
      lastDate: DateTime(2035),
      helpText: 'Seleccionar fecha de consulta',
      cancelText: 'Cancelar',
      confirmText: 'Aplicar',
    );

    if (elegida != null) {
      setState(() {
        _fechaEspecifica = _soloFecha(elegida);
        _rangoSeleccionado = RangoPeriodoCitas.fechaEspecifica;
        _diaFocoCalendario = _soloFecha(elegida);
      });
    }
  }

  String _etiquetaEstatus(String codigo) {
    switch (codigo) {
      case 'reservada':
        return 'Reservada';
      case 'confirmada':
        return 'Confirmada';
      case 'en_espera':
        return 'En Espera';
      case 'en_consulta':
        return 'En Consulta';
      case 'completada':
        return 'Completada';
      case 'cancelada':
        return 'Cancelada';
      case 'no_asistio':
        return 'No Asistió';
      default:
        return codigo;
    }
  }

  Color _colorEstatus(String estatus) {
    switch (estatus) {
      case 'confirmada':
        return const Color(0xFF0284C7);
      case 'en_espera':
        return const Color(0xFFD97706);
      case 'en_consulta':
        return const Color(0xFF7C3AED);
      case 'completada':
        return const Color(0xFF16A34A);
      case 'cancelada':
      case 'no_asistio':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF475569);
    }
  }

  // ===========================================================================
  // UI PRINCIPAL, TIRA DE DÍAS Y BARRA DE FILTROS
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final listaVisible = _citasFiltradas;

    return LayoutBuilder(
      builder: (context, constraints) {
        final esMovil = constraints.maxWidth < 768;

        return SingleChildScrollView(
          padding: EdgeInsets.all(esMovil ? 14 : 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_modoOffline || _pendientesSync > 0)
                _construirBannerOffline(tema),
              _construirCabecera(tema, esMovil),
              const SizedBox(height: 16),
              _construirTiraCalendario(tema),
              const SizedBox(height: 18),
              _construirBarraFiltros(tema, esMovil),
              const SizedBox(height: 16),
              _construirSubcabeceraResultados(tema, listaVisible.length),
              const SizedBox(height: 12),
              if (_cargando)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (listaVisible.isEmpty)
                _construirEstadoVacio(tema)
              else if (esMovil)
                _construirTarjetasMoviles(tema, listaVisible)
              else
                _construirTablaEscritorio(tema, listaVisible),
            ],
          ),
        );
      },
    );
  }

  Widget _construirTiraCalendario(AppThemeController tema) {
    final base = _soloFecha(DateTime.now());
    final foco = _diaFocoCalendario ?? _calcularProximoDiaLaboralConCitas();
    final dias = List.generate(14, (i) => base.add(Duration(days: i)));

    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: dias.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final dia = dias[index];
          final seleccionado = dia == foco &&
              (_rangoSeleccionado == RangoPeriodoCitas.proximoDiaLaboral ||
                  _rangoSeleccionado == RangoPeriodoCitas.fechaEspecifica);

          final conteoDia = _citas.where((raw) {
            if (raw is! Map) return false;
            final f = _parseFecha(raw['fecha_cita'] ?? raw['fecha']);
            final est = _normalizarEstatus(raw);
            return f == dia && est != 'cancelada' && est != 'no_asistio';
          }).length;

          return InkWell(
            onTap: () {
              setState(() {
                _diaFocoCalendario = dia;
                _fechaEspecifica = dia;
                _rangoSeleccionado = RangoPeriodoCitas.fechaEspecifica;
              });
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 72,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              decoration: BoxDecoration(
                color: seleccionado ? tema.primary : tema.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: seleccionado ? tema.primary : tema.borderSoft,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _diaCortoEs(dia),
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: seleccionado ? Colors.white70 : tema.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('dd/MM').format(dia),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: seleccionado ? Colors.white : tema.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: seleccionado
                          ? Colors.white24
                          : (conteoDia > 0
                              ? tema.primary.withValues(alpha: 0.12)
                              : Colors.transparent),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      conteoDia > 0 ? '$conteoDia cita(s)' : 'Libre',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: seleccionado
                            ? Colors.white
                            : (conteoDia > 0
                                ? tema.primary
                                : tema.textSecondary),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _construirBannerOffline(AppThemeController tema) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFF59E0B)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded,
              color: Color(0xFFB45309), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _modoOffline
                  ? 'Sin conexión • Última actualización: ${_ultimaActualizacion ?? "Caché local"}${_pendientesSync > 0 ? " ($_pendientesSync pendiente/s)" : ""}'
                  : 'Sincronizando $_pendientesSync cambio(s) guardado(s) sin conexión...',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF92400E),
              ),
            ),
          ),
          if (!_modoOffline && _pendientesSync > 0)
            TextButton(
              onPressed: () async {
                await OfflineSyncService.instance.sincronizarTodoPendiente();
                await _sincronizarDesdeServidor();
              },
              child: const Text('Sincronizar ya'),
            ),
        ],
      ),
    );
  }

  Widget _construirCabecera(AppThemeController tema, bool esMovil) {
    final titulo = Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: tema.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child:
              Icon(Icons.event_available_rounded, color: tema.primary, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Gestión de Citas Médicas',
                style: TextStyle(
                  fontSize: esMovil ? 18 : 21,
                  fontWeight: FontWeight.bold,
                  color: tema.textPrimary,
                ),
              ),
              Text(
                'Administra tu agenda, sala de espera y consultas del día',
                style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );

    final acciones = Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _inicializarDatos,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Actualizar'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: tema.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: () => _abrirModalNuevaCita(),
          icon: const Icon(Icons.add_rounded, size: 19),
          label: const Text('Agendar Cita',
              style: TextStyle(fontWeight: FontWeight.w600)),
        ),
      ],
    );

    if (esMovil) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          titulo,
          const SizedBox(height: 12),
          acciones,
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: titulo),
        acciones,
      ],
    );
  }

  Widget _construirBarraFiltros(AppThemeController tema, bool esMovil) {
    final proximoDia = _calcularProximoDiaLaboralConCitas();
    final etiquetaProximo =
        'Próximo día laboral (${DateFormat('dd/MM').format(proximoDia)})';

    final buscador = TextField(
      controller: _busquedaCtrl,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Buscar por paciente, cédula, teléfono o motivo...',
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: _busquedaCtrl.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  _busquedaCtrl.clear();
                  setState(() {});
                },
              )
            : null,
        isDense: true,
        filled: true,
        fillColor: tema.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: tema.borderSoft),
        ),
      ),
    );

    final selectorRango = DropdownButtonFormField<RangoPeriodoCitas>(
      value: _rangoSeleccionado,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Período / Rango',
        prefixIcon: const Icon(Icons.date_range_rounded, size: 19),
        isDense: true,
        filled: true,
        fillColor: tema.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      items: [
        DropdownMenuItem(
          value: RangoPeriodoCitas.proximoDiaLaboral,
          child: Text(etiquetaProximo, overflow: TextOverflow.ellipsis),
        ),
        const DropdownMenuItem(
          value: RangoPeriodoCitas.estaSemana,
          child: Text('Esta semana (Lun - Dom)'),
        ),
        const DropdownMenuItem(
          value: RangoPeriodoCitas.esteMes,
          child: Text('Este mes'),
        ),
        const DropdownMenuItem(
          value: RangoPeriodoCitas.fechaEspecifica,
          child: Text('Fecha específica...'),
        ),
        const DropdownMenuItem(
          value: RangoPeriodoCitas.todasLasFechas,
          child: Text('Todas las fechas'),
        ),
      ],
      onChanged: (nuevo) async {
        if (nuevo == null) return;
        if (nuevo == RangoPeriodoCitas.fechaEspecifica) {
          await _seleccionarFechaEspecifica();
        } else {
          setState(() {
            _rangoSeleccionado = nuevo;
            if (nuevo == RangoPeriodoCitas.proximoDiaLaboral) {
              _diaFocoCalendario = proximoDia;
            }
          });
        }
      },
    );

    final campoFechaEspecifica = InkWell(
      onTap: _seleccionarFechaEspecifica,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Fecha (dd/MM/yyyy)',
          prefixIcon: const Icon(Icons.calendar_today_rounded, size: 17),
          suffixIcon: _fechaEspecifica != null
              ? IconButton(
                  tooltip: 'Limpiar fecha específica',
                  icon: const Icon(Icons.clear_rounded, size: 18),
                  onPressed: () {
                    setState(() {
                      _fechaEspecifica = null;
                      _rangoSeleccionado = RangoPeriodoCitas.proximoDiaLaboral;
                      _diaFocoCalendario = proximoDia;
                    });
                  },
                )
              : null,
          isDense: true,
          filled: true,
          fillColor: tema.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
        child: Text(
          _fechaEspecifica != null
              ? DateFormat('dd/MM/yyyy').format(_fechaEspecifica!)
              : 'Elegir fecha',
          style: TextStyle(
            fontSize: 13.5,
            color:
                _fechaEspecifica != null ? tema.textPrimary : tema.textSecondary,
          ),
        ),
      ),
    );

    final selectorEstatus = DropdownButtonFormField<String>(
      value: _filtroEstatus,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Estatus',
        prefixIcon: const Icon(Icons.filter_list_rounded, size: 19),
        isDense: true,
        filled: true,
        fillColor: tema.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      items: const [
        DropdownMenuItem(value: 'proximas', child: Text('Próximas / Activas')),
        DropdownMenuItem(
            value: 'historial', child: Text('Historial / Cerradas')),
        DropdownMenuItem(value: 'todos', child: Text('Todos los estatus')),
        DropdownMenuItem(value: 'reservada', child: Text('Reservada')),
        DropdownMenuItem(value: 'confirmada', child: Text('Confirmada')),
        DropdownMenuItem(value: 'en_espera', child: Text('En Espera')),
        DropdownMenuItem(value: 'en_consulta', child: Text('En Consulta')),
        DropdownMenuItem(value: 'completada', child: Text('Completada')),
        DropdownMenuItem(value: 'cancelada', child: Text('Cancelada')),
        DropdownMenuItem(value: 'no_asistio', child: Text('No Asistió')),
      ],
      onChanged: (val) {
        if (val != null) setState(() => _filtroEstatus = val);
      },
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: esMovil
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                buscador,
                const SizedBox(height: 10),
                selectorRango,
                if (_rangoSeleccionado == RangoPeriodoCitas.fechaEspecifica ||
                    _fechaEspecifica != null) ...[
                  const SizedBox(height: 10),
                  campoFechaEspecifica,
                ],
                const SizedBox(height: 10),
                selectorEstatus,
              ],
            )
          : Row(
              children: [
                Expanded(flex: 3, child: buscador),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: selectorRango),
                if (_rangoSeleccionado == RangoPeriodoCitas.fechaEspecifica ||
                    _fechaEspecifica != null) ...[
                  const SizedBox(width: 12),
                  Expanded(flex: 2, child: campoFechaEspecifica),
                ],
                const SizedBox(width: 12),
                Expanded(flex: 2, child: selectorEstatus),
              ],
            ),
    );
  }

  Widget _construirSubcabeceraResultados(AppThemeController tema, int total) {
    String descripcionRango;
    switch (_rangoSeleccionado) {
      case RangoPeriodoCitas.proximoDiaLaboral:
        final d = _calcularProximoDiaLaboralConCitas();
        descripcionRango =
            'Día laboral: ${_diaLargoEs(d)} ${DateFormat('dd/MM/yyyy').format(d)}';
        break;
      case RangoPeriodoCitas.estaSemana:
        descripcionRango = 'Semana en curso (Lunes a Domingo)';
        break;
      case RangoPeriodoCitas.esteMes:
        final ahora = DateTime.now();
        descripcionRango = '${_mesLargoEs(ahora)} ${ahora.year}';
        break;
      case RangoPeriodoCitas.fechaEspecifica:
        descripcionRango = _fechaEspecifica != null
            ? 'Fecha: ${DateFormat('dd/MM/yyyy').format(_fechaEspecifica!)}'
            : 'Fecha específica';
        break;
      case RangoPeriodoCitas.todasLasFechas:
        descripcionRango = 'Todas las fechas registradas';
        break;
    }

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(
          '$total ${total == 1 ? "cita encontrada" : "citas encontradas"} • $descripcionRango',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: tema.textSecondary,
          ),
        ),
        if (_rangoSeleccionado != RangoPeriodoCitas.proximoDiaLaboral ||
            _filtroEstatus != 'proximas' ||
            _busquedaCtrl.text.isNotEmpty)
          TextButton.icon(
            onPressed: () {
              _busquedaCtrl.clear();
              final proximo = _calcularProximoDiaLaboralConCitas();
              setState(() {
                _rangoSeleccionado = RangoPeriodoCitas.proximoDiaLaboral;
                _fechaEspecifica = null;
                _diaFocoCalendario = proximo;
                _filtroEstatus = 'proximas';
              });
            },
            icon: const Icon(Icons.restart_alt_rounded, size: 16),
            label: const Text('Restablecer filtros'),
          ),
      ],
    );
  }

  Widget _construirTablaEscritorio(AppThemeController tema, List citas) {
    return Container(
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(tema.background),
          dataRowMinHeight: 58,
          dataRowMaxHeight: 74,
          columns: const [
            DataColumn(label: Text('Fecha / Hora')),
            DataColumn(label: Text('Paciente')),
            DataColumn(label: Text('Motivo / Servicio')),
            DataColumn(label: Text('Estatus')),
            DataColumn(label: Text('Acciones')),
          ],
          rows: citas.map((raw) {
            final c = Map<String, dynamic>.from(raw as Map);
            final est = _normalizarEstatus(c);
            final color = _colorEstatus(est);
            final nombre = (c['paciente_nombre'] ??
                    '${c['p_nom'] ?? ''} ${c['p_ape'] ?? ''}')
                .toString()
                .trim();
            final fechaTxt = (c['fecha_cita'] ?? c['fecha'] ?? '').toString();
            final horaRaw = (c['hora_cita'] ?? '').toString();
            final horaTxt =
                horaRaw.length >= 5 ? horaRaw.substring(0, 5) : horaRaw;
            final proc =
                (c['procedimiento'] ?? c['motivo'] ?? c['servicio'] ?? 'Consulta')
                    .toString();
            final pendiente = c['pendiente_sync'] == true;

            return DataRow(
              cells: [
                DataCell(Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(fechaTxt,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(horaTxt,
                        style: TextStyle(
                            fontSize: 12, color: tema.textSecondary)),
                  ],
                )),
                DataCell(Row(
                  children: [
                    Text(nombre.isEmpty ? 'Paciente' : nombre,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (pendiente) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.cloud_upload_rounded,
                          size: 15, color: Color(0xFFD97706)),
                    ],
                  ],
                )),
                DataCell(Text(proc)),
                DataCell(Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _etiquetaEstatus(est),
                    style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w700),
                  ),
                )),
                DataCell(Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (est != 'completada')
                      IconButton(
                        tooltip: 'Atender en Historia Clínica',
                        icon: Icon(Icons.medical_services_rounded,
                            color: tema.primary, size: 20),
                        onPressed: () {
                          if (widget.onNavegarModulo != null) {
                            widget.onNavegarModulo!(4, cita: c);
                          }
                        },
                      ),
                    PopupMenuButton<String>(
                      tooltip: 'Cambiar estatus',
                      icon: const Icon(Icons.more_vert_rounded, size: 20),
                      onSelected: (nuevo) => _cambiarEstatusCita(c, nuevo),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                            value: 'confirmada', child: Text('Confirmada')),
                        PopupMenuItem(
                            value: 'en_espera', child: Text('En Espera')),
                        PopupMenuItem(
                            value: 'en_consulta', child: Text('En Consulta')),
                        PopupMenuItem(
                            value: 'completada', child: Text('Completada')),
                        PopupMenuItem(
                            value: 'cancelada', child: Text('Cancelada')),
                        PopupMenuItem(
                            value: 'no_asistio', child: Text('No Asistió')),
                      ],
                    ),
                  ],
                )),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _construirTarjetasMoviles(AppThemeController tema, List citas) {
    return Column(
      children: citas.map((raw) {
        final c = Map<String, dynamic>.from(raw as Map);
        final est = _normalizarEstatus(c);
        final color = _colorEstatus(est);
        final nombre = (c['paciente_nombre'] ??
                '${c['p_nom'] ?? ''} ${c['p_ape'] ?? ''}')
            .toString()
            .trim();
        final fechaTxt = (c['fecha_cita'] ?? c['fecha'] ?? '').toString();
        final horaRaw = (c['hora_cita'] ?? '').toString();
        final horaTxt =
            horaRaw.length >= 5 ? horaRaw.substring(0, 5) : horaRaw;
        final proc =
            (c['procedimiento'] ?? c['motivo'] ?? c['servicio'] ?? 'Consulta')
                .toString();

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      nombre.isEmpty ? 'Paciente' : nombre,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: tema.textPrimary),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      _etiquetaEstatus(est),
                      style: TextStyle(
                          color: color,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text('$fechaTxt • $horaTxt',
                  style: TextStyle(fontSize: 12.5, color: tema.textSecondary)),
              const SizedBox(height: 4),
              Text(proc,
                  style: TextStyle(fontSize: 13, color: tema.textPrimary)),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (est != 'completada')
                    TextButton.icon(
                      onPressed: () {
                        if (widget.onNavegarModulo != null) {
                          widget.onNavegarModulo!(4, cita: c);
                        }
                      },
                      icon: const Icon(Icons.medical_services_rounded, size: 17),
                      label: const Text('Atender'),
                    ),
                  PopupMenuButton<String>(
                    onSelected: (nuevo) => _cambiarEstatusCita(c, nuevo),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                          value: 'confirmada', child: Text('Confirmada')),
                      PopupMenuItem(
                          value: 'en_espera', child: Text('En Espera')),
                      PopupMenuItem(
                          value: 'en_consulta', child: Text('En Consulta')),
                      PopupMenuItem(
                          value: 'completada', child: Text('Completada')),
                      PopupMenuItem(
                          value: 'cancelada', child: Text('Cancelada')),
                      PopupMenuItem(
                          value: 'no_asistio', child: Text('No Asistió')),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _construirEstadoVacio(AppThemeController tema) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        children: [
          Icon(Icons.event_busy_rounded,
              size: 42, color: tema.textSecondary.withValues(alpha: 0.6)),
          const SizedBox(height: 10),
          Text(
            'No hay citas que coincidan con los filtros seleccionados',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: tema.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            'Prueba cambiando el período, seleccionando "Todas las fechas" o agendando una nueva consulta.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: tema.textSecondary),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => setState(() {
              _rangoSeleccionado = RangoPeriodoCitas.todasLasFechas;
              _filtroEstatus = 'todos';
            }),
            icon: const Icon(Icons.visibility_rounded, size: 17),
            label: const Text('Ver todas las citas'),
          ),
        ],
      ),
    );
  }
}