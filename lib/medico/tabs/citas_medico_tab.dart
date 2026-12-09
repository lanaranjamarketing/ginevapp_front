import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/offline_database_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';

class CitasMedicoTab extends StatefulWidget {
  final Map usuario;
  final bool abrirAgendarInicial;
  final void Function(int tabIndex, {Map? paciente, Map? cita})? onNavegarModulo;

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
  bool _cargando = true;
  bool _modoOffline = false;
  bool _guardandoCita = false;
  bool _cargandoHorarios = false;
  bool _mostrarFormularioCita = false;

  DateTime? _diaEditando;
  bool _diaEditandoLabora = true;
  int _diaEditandoCuposMax = 8;
  final Set<String> _bloquesBloqueadosDia = {};

  List<dynamic> _citas = [];
  List<dynamic> _pacientes = [];
  List<dynamic> _calendarios = [];
  List<dynamic> _bloquesDisponibles = [];
  List<dynamic> _serviciosMedico = [];
  final List<dynamic> _serviciosSeleccionados = [];

  final Map<String, dynamic> _bloqueosPorFecha = {};
  final Map<String, dynamic> _laboraPorFecha = {};
  final Map<String, dynamic> _cuposOverridePorFecha = {};

  final _busquedaCtrl = TextEditingController();
  final _fechaFiltroCtrl = TextEditingController();
  final _pacienteBusquedaFormCtrl = TextEditingController();
  final _procedimientoCtrl = TextEditingController(text: 'Consulta Ginecológica');
  final _horaManualCtrl = TextEditingController(text: '09:00');
  final _nuevoBloqueoHoraCtrl = TextEditingController();
  final _cuposDiaEditCtrl = TextEditingController(text: '8');

  final ScrollController _calendarioScrollCtrl = ScrollController();
  bool _calendarioCentradoInicial = false;
  double _ultimoAnchoCalendario = 0;

  static const int _diasAnteriores = 15;
  static const int _diasPosteriores = 30;
  static const int _totalDiasCalendario = _diasAnteriores + 1 + _diasPosteriores;
  static const int _indiceHoy = _diasAnteriores;
  static const double _anchoTarjetaDia = 158.0;
  static const double _margenTarjetaDia = 10.0;

  String _filtroEstado = 'activas';
  int? _pacienteSeleccionadoId;
  DateTime _fechaNuevaCita = DateTime.now();
  String? _bloqueSeleccionado;
  int _ultimoPendientesSync = 0;

  static const Map<int, String> _diasEspCorto = {
    DateTime.monday: 'Lun',
    DateTime.tuesday: 'Mar',
    DateTime.wednesday: 'Mié',
    DateTime.thursday: 'Jue',
    DateTime.friday: 'Vie',
    DateTime.saturday: 'Sáb',
    DateTime.sunday: 'Dom',
  };

  static const Map<int, String> _diasInglesFull = {
    DateTime.monday: 'Monday',
    DateTime.tuesday: 'Tuesday',
    DateTime.wednesday: 'Wednesday',
    DateTime.thursday: 'Thursday',
    DateTime.friday: 'Friday',
    DateTime.saturday: 'Saturday',
    DateTime.sunday: 'Sunday',
  };

  int get _medicoId {
    final uid = int.tryParse((widget.usuario['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((widget.usuario['id'] ?? '0').toString()) ?? 0;
  }

  String get _claveCacheCitas => 'citas_medico_$_medicoId';
  String get _claveCachePacientes => 'pacientes_medico_$_medicoId';
  String get _claveCacheCalendarios => 'calendarios_medico_$_medicoId';
  String get _claveCacheServicios => 'servicios_medico_$_medicoId';

  List<dynamic> get _serviciosActivos {
    return _serviciosMedico
        .whereType<Map<String, dynamic>>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((s) {
          final estado = (s['estado'] ?? s['activo'] ?? 'activo').toString().toLowerCase().trim();
          return estado != 'inactivo' && estado != '0' && estado != 'false';
        })
        .toList();
  }

  double get _montoTotalServiciosSeleccionados {
    double total = 0.0;
    for (final s in _serviciosSeleccionados) {
      final raw = s['precio_usd'] ?? s['precio'] ?? s['monto'] ?? s['tarifa'] ?? 0;
      total += double.tryParse(raw.toString()) ?? 0.0;
    }
    return total;
  }

  String get _textoProcedimientosSeleccionados {
    if (_serviciosSeleccionados.isEmpty) {
      return _procedimientoCtrl.text.trim().isEmpty
          ? 'Consulta Médica'
          : _procedimientoCtrl.text.trim();
    }
    return _serviciosSeleccionados
        .map((s) => (s['nombre'] ?? s['servicio_nombre'] ?? s['titulo'] ?? 'Servicio').toString().trim())
        .where((n) => n.isNotEmpty)
        .join(' + ');
  }

  void _onEstadoSyncCambiado() {
    if (!mounted || kIsWeb) return;
    final sync = OfflineSyncService.instance;
    if (!sync.sincronizando && sync.pendientesCount < _ultimoPendientesSync) {
      _ultimoPendientesSync = sync.pendientesCount;
      unawaited(_cargarDatosIniciales());
    } else {
      _ultimoPendientesSync = sync.pendientesCount;
    }
  }

  @override
  void initState() {
    super.initState();
    _mostrarFormularioCita = widget.abrirAgendarInicial;
    if (!kIsWeb) {
      _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;
      OfflineSyncService.instance.addListener(_onEstadoSyncCambiado);
    }
    _cargarDatosIniciales();
  }

  @override
  void dispose() {
    if (!kIsWeb) {
      OfflineSyncService.instance.removeListener(_onEstadoSyncCambiado);
    }
    _busquedaCtrl.dispose();
    _fechaFiltroCtrl.dispose();
    _pacienteBusquedaFormCtrl.dispose();
    _procedimientoCtrl.dispose();
    _horaManualCtrl.dispose();
    _nuevoBloqueoHoraCtrl.dispose();
    _cuposDiaEditCtrl.dispose();
    _calendarioScrollCtrl.dispose();
    super.dispose();
  }

  void _centrarCalendarioEnHoy({bool animado = false}) {
    if (!_calendarioScrollCtrl.hasClients || _ultimoAnchoCalendario <= 0) return;
    const pasoItem = _anchoTarjetaDia + _margenTarjetaDia;
    final centroTarjetaHoy = (_indiceHoy * pasoItem) + (_anchoTarjetaDia / 2);
    final targetOffset = (centroTarjetaHoy - (_ultimoAnchoCalendario / 2))
        .clamp(0.0, _calendarioScrollCtrl.position.maxScrollExtent);

    if (animado) {
      _calendarioScrollCtrl.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } else {
      _calendarioScrollCtrl.jumpTo(targetOffset);
    }
  }

  void _desplazarCalendarioPor(double delta) {
    if (!_calendarioScrollCtrl.hasClients) return;
    final destino = (_calendarioScrollCtrl.offset + delta)
        .clamp(0.0, _calendarioScrollCtrl.position.maxScrollExtent);
    _calendarioScrollCtrl.animateTo(
      destino,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  String _etiquetaPaciente(Map<String, dynamic> p) {
    final nombreFull = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.trim();
    final tipoId = (p['tipo_identificacion'] ?? 'V').toString().trim();
    final ced = (p['cedula'] ?? '').toString().trim();
    if (ced.isNotEmpty) {
      return '$nombreFull ($tipoId-$ced)';
    }
    return nombreFull.isEmpty ? 'Paciente #${p['user_id'] ?? p['id'] ?? ''}' : nombreFull;
  }

  void _sincronizarTextoPacienteSeleccionado() {
    if (_pacienteSeleccionadoId == null) return;
    final pac = _buscarPacientePorId(_pacienteSeleccionadoId!);
    if (pac != null) {
      _pacienteBusquedaFormCtrl.text = _etiquetaPaciente(pac);
    }
  }

  Future<void> _cargarDesdeCacheLocal() async {
    if (kIsWeb || _medicoId <= 0) return;
    try {
      final snapCitas = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_citas',
        columnaClave: 'clave',
        valorClave: _claveCacheCitas,
      );
      final snapPac = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_citas',
        columnaClave: 'clave',
        valorClave: _claveCachePacientes,
      );
      final snapCal = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_citas',
        columnaClave: 'clave',
        valorClave: _claveCacheCalendarios,
      );
      final snapServ = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_citas',
        columnaClave: 'clave',
        valorClave: _claveCacheServicios,
      );
      if (!mounted) return;

      bool huboDatos = false;
      if (snapCitas != null && snapCitas['datos_json'] != null) {
        final decodedCitas = jsonDecode(snapCitas['datos_json'].toString());
        if (decodedCitas is List && decodedCitas.isNotEmpty) {
          _citas = List<dynamic>.from(decodedCitas);
          huboDatos = true;
        }
      }
      if (snapPac != null && snapPac['datos_json'] != null) {
        final decodedPac = jsonDecode(snapPac['datos_json'].toString());
        if (decodedPac is List && decodedPac.isNotEmpty) {
          _pacientes = List<dynamic>.from(decodedPac);
          if (_pacienteSeleccionadoId == null && _pacientes.isNotEmpty) {
            _pacienteSeleccionadoId = int.tryParse(
              (_pacientes.first['user_id'] ?? _pacientes.first['id'] ?? '').toString(),
            );
            _sincronizarTextoPacienteSeleccionado();
          }
          huboDatos = true;
        }
      }
      if (snapCal != null && snapCal['datos_json'] != null) {
        final decodedCal = jsonDecode(snapCal['datos_json'].toString());
        if (decodedCal is List && decodedCal.isNotEmpty) {
          _calendarios = List<dynamic>.from(decodedCal);
          huboDatos = true;
        }
      }
      if (snapServ != null && snapServ['datos_json'] != null) {
        final decodedServ = jsonDecode(snapServ['datos_json'].toString());
        if (decodedServ is List && decodedServ.isNotEmpty) {
          _serviciosMedico = List<dynamic>.from(decodedServ);
          _inicializarServicioPorDefectoSiVacio();
          huboDatos = true;
        }
      }

      if (huboDatos) {
        _enriquecerProcedimientosEnCitas();
        setState(() {
          _cargando = false;
        });
      }
    } catch (_) {}
  }

  void _inicializarServicioPorDefectoSiVacio() {
    final activos = _serviciosActivos;
    if (activos.isNotEmpty && _serviciosSeleccionados.isEmpty) {
      _serviciosSeleccionados.add(activos.first);
    }
  }

  Future<void> _persistirSnapshotCitasLocal() async {
    if (kIsWeb || _medicoId <= 0) return;
    try {
      final limpia = _citas
          .whereType()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_citas',
        registro: {
          'clave': _claveCacheCitas,
          'usuario_id': _medicoId,
          'rol': 'medico_citas',
          'datos_json': jsonEncode(limpia),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<void> _persistirSnapshotPacientesLocal() async {
    if (kIsWeb || _medicoId <= 0) return;
    try {
      final limpia = _pacientes
          .whereType()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_citas',
        registro: {
          'clave': _claveCachePacientes,
          'usuario_id': _medicoId,
          'rol': 'medico_pacientes',
          'datos_json': jsonEncode(limpia),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<void> _persistirSnapshotCalendariosLocal() async {
    if (kIsWeb || _medicoId <= 0) return;
    try {
      final limpia = _calendarios
          .whereType()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_citas',
        registro: {
          'clave': _claveCacheCalendarios,
          'usuario_id': _medicoId,
          'rol': 'medico_calendarios',
          'datos_json': jsonEncode(limpia),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<void> _persistirSnapshotServiciosLocal() async {
    if (kIsWeb || _medicoId <= 0) return;
    try {
      final limpia = _serviciosMedico
          .whereType()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_citas',
        registro: {
          'clave': _claveCacheServicios,
          'usuario_id': _medicoId,
          'rol': 'medico_servicios',
          'datos_json': jsonEncode(limpia),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<void> _cargarDatosIniciales() async {
    if (_citas.isEmpty) {
      setState(() => _cargando = true);
    }

    await _cargarDesdeCacheLocal();

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      if (!mounted) return;
      setState(() {
        _modoOffline = !kIsWeb;
        _cargando = false;
      });
      if (_mostrarFormularioCita) {
        _fechaNuevaCita = _proximaFechaHabilitada(_fechaNuevaCita);
        await _cargarDisponibilidad(_fechaNuevaCita);
      }
      return;
    }

    dynamic resCitas;
    dynamic resPac;
    dynamic resCal;
    dynamic resServ;
    bool falloRed = false;

    try {
      final results = await Future.wait([
        ApiService.obtenerCitasMedico(
          medicoId: _medicoId,
          fecha: _fechaFiltroCtrl.text.trim(),
          search: _busquedaCtrl.text.trim(),
        ),
        ApiService.obtenerPacientesMedico(
          medicoId: _medicoId,
          limit: 'todos',
        ),
        ApiService.obtenerCalendariosMedico(_medicoId),
        ApiService.obtenerServiciosMedico(_medicoId),
      ]);
      resCitas = results[0];
      resPac = results[1];
      resCal = results[2];
      resServ = results[3];
    } catch (_) {
      falloRed = true;
    }

    if (!mounted) return;

    final citasOk = resCitas is Map && resCitas['status'] == 'success';
    final pacOk = resPac is Map && resPac['status'] == 'success' && resPac['data'] is List;
    final calOk = resCal is Map && resCal['status'] == 'success';
    final servOk = resServ is Map && resServ['status'] == 'success';

    if (citasOk) {
      final rawData = resCitas['data'] ?? resCitas['citas'] ?? [];
      if (rawData is List) {
        _citas = List<dynamic>.from(rawData);
      }
    } else {
      falloRed = true;
    }

    if (pacOk) {
      _pacientes = List<dynamic>.from(resPac['data']);
      if (_pacienteSeleccionadoId == null && _pacientes.isNotEmpty) {
        _pacienteSeleccionadoId = int.tryParse(
          (_pacientes.first['user_id'] ?? _pacientes.first['id'] ?? '').toString(),
        );
        _sincronizarTextoPacienteSeleccionado();
      }
      await _persistirSnapshotPacientesLocal();
    }

    if (calOk) {
      final rawCal = resCal['data'] ?? resCal['calendarios'] ?? [];
      if (rawCal is List) {
        _calendarios = List<dynamic>.from(rawCal);
        await _persistirSnapshotCalendariosLocal();
      }
    }

    if (servOk) {
      final rawServ = resServ['data'] ?? resServ['servicios'] ?? [];
      if (rawServ is List) {
        _serviciosMedico = List<dynamic>.from(rawServ);
        _inicializarServicioPorDefectoSiVacio();
        await _persistirSnapshotServiciosLocal();
      }
    }

    _enriquecerProcedimientosEnCitas();
    if (citasOk) {
      await _persistirSnapshotCitasLocal();
    }

    setState(() {
      _modoOffline = !kIsWeb && falloRed;
      _cargando = false;
    });

    if (_mostrarFormularioCita) {
      final fechaValida = _proximaFechaHabilitada(_fechaNuevaCita);
      setState(() => _fechaNuevaCita = fechaValida);
      await _cargarDisponibilidad(fechaValida);
    }
  }

  Map<String, dynamic>? _configuracionDiaEnCalendario(DateTime fecha) {
    if (_calendarios.isEmpty) return null;
    final diaEn = _diasInglesFull[fecha.weekday] ?? '';
    final diaEs = (_diasEspCorto[fecha.weekday] ?? '').toLowerCase();

    for (final cal in _calendarios) {
      if (cal is! Map) continue;
      final estadoCal = (cal['estado'] ?? 'activo').toString().toLowerCase();
      if (estadoCal == 'inactivo') continue;

      final diasConf = cal['dias_config'];
      if (diasConf is Map) {
        for (final entry in diasConf.entries) {
          final k = entry.key.toString().toLowerCase();
          if (k == diaEn.toLowerCase() || k == diaEs) {
            final conf = entry.value is Map
                ? Map<String, dynamic>.from(entry.value as Map)
                : <String, dynamic>{};
            conf['duracion_bloque'] = cal['duracion_bloque'] ?? 30;
            conf['cupos_por_bloque'] = cal['cupos_por_bloque'] ?? 1;
            return conf;
          }
        }
      }
    }
    return null;
  }

  bool _esOrdenLlegadaEnFecha(DateTime fecha) {
    final conf = _configuracionDiaEnCalendario(fecha);
    if (conf == null) return false;
    final mod = (conf['modalidad'] ?? 'bloques').toString().toLowerCase();
    return mod == 'orden_llegada';
  }

  bool _medicoLaboraEnFecha(DateTime fecha) {
    final fechaIso = _formatearFechaIso(fecha);
    if (_laboraPorFecha.containsKey(fechaIso)) {
      return _laboraPorFecha[fechaIso] == true;
    }

    if (_calendarios.isEmpty) {
      return fecha.weekday >= DateTime.monday && fecha.weekday <= DateTime.friday;
    }

    return _configuracionDiaEnCalendario(fecha) != null;
  }

  bool _fechaEsAgendable(DateTime fecha) {
    final soloFecha = DateTime(fecha.year, fecha.month, fecha.day);
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    if (soloFecha.isBefore(hoy)) return false;
    if (!_medicoLaboraEnFecha(soloFecha)) return false;
    return _cuposDisponiblesEnFecha(soloFecha) > 0;
  }

  DateTime _proximaFechaHabilitada(DateTime desde) {
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    var candidato = DateTime(desde.year, desde.month, desde.day);
    if (candidato.isBefore(hoy)) candidato = hoy;

    for (int i = 0; i < 120; i++) {
      final probe = candidato.add(Duration(days: i));
      if (_fechaEsAgendable(probe)) {
        return probe;
      }
    }
    return candidato;
  }

  int _calcularSlotsBloques(String inicio, String fin, int duracionMin, int cuposPorBloque) {
    final pIni = inicio.split(':');
    final pFin = fin.split(':');
    if (pIni.length < 2 || pFin.length < 2 || duracionMin <= 0) return 0;
    final minIni = (int.tryParse(pIni[0]) ?? 8) * 60 + (int.tryParse(pIni[1]) ?? 0);
    final minFin = (int.tryParse(pFin[0]) ?? 12) * 60 + (int.tryParse(pFin[1]) ?? 0);
    if (minFin <= minIni) return 0;
    final cantidadBloques = (minFin - minIni) ~/ duracionMin;
    if (cantidadBloques <= 0) return 0;
    return cantidadBloques * (cuposPorBloque > 0 ? cuposPorBloque : 1);
  }

  int _cuposTotalesEnFecha(DateTime fecha) {
    if (!_medicoLaboraEnFecha(fecha)) return 0;

    final fechaIso = _formatearFechaIso(fecha);
    if (_cuposOverridePorFecha.containsKey(fechaIso)) {
      return _cuposOverridePorFecha[fechaIso] as int;
    }

    final conf = _configuracionDiaEnCalendario(fecha);
    if (conf == null) {
      return fecha.weekday >= DateTime.monday && fecha.weekday <= DateTime.friday ? 8 : 0;
    }

    final modalidad = (conf['modalidad'] ?? 'bloques').toString().toLowerCase();
    if (modalidad == 'orden_llegada') {
      final cuposDia = int.tryParse((conf['cupos_dia'] ?? '8').toString()) ?? 8;
      return cuposDia > 0 ? cuposDia : 8;
    }

    final inicio = (conf['hora_inicio'] ?? '08:00').toString();
    final fin = (conf['hora_fin'] ?? '12:00').toString();
    final duracion = int.tryParse((conf['duracion_bloque'] ?? '30').toString()) ?? 30;
    final cuposBloque = int.tryParse((conf['cupos_por_bloque'] ?? '1').toString()) ?? 1;
    return _calcularSlotsBloques(inicio, fin, duracion, cuposBloque);
  }

  int _citasRegistradasEnFecha(DateTime fecha) {
    final fechaIso = _formatearFechaIso(fecha);
    return _citas.where((c) {
      if (c is! Map) return false;
      final fc = (c['fecha_cita'] ?? '').toString().trim();
      final estado = _normalizarEstado(c['estado_cita'] ?? c['estado']).toLowerCase();
      return fc.startsWith(fechaIso) && estado != 'cancelada';
    }).length;
  }

  int _cuposDisponiblesEnFecha(DateTime fecha) {
    if (!_medicoLaboraEnFecha(fecha)) return 0;
    final fechaIso = _formatearFechaIso(fecha);
    final totales = _cuposTotalesEnFecha(fecha);
    final registradas = _citasRegistradasEnFecha(fecha);

    if (_esOrdenLlegadaEnFecha(fecha)) {
      final libres = totales - registradas;
      return libres < 0 ? 0 : libres;
    }

    final bloqueos = (_bloqueosPorFecha[fechaIso] as Set?)?.length ?? 0;
    final libres = totales - registradas - bloqueos;
    return libres < 0 ? 0 : libres;
  }

  double _porcentajeOcupacionEnFecha(DateTime fecha) {
    if (!_medicoLaboraEnFecha(fecha)) return 0.0;
    final totales = _cuposTotalesEnFecha(fecha);
    if (totales <= 0) return 0.0;
    final registradas = _citasRegistradasEnFecha(fecha);
    return (registradas / totales).clamp(0.0, 1.0);
  }

  List<String> _bloquesBaseDelDia(DateTime fecha) {
    final fechaIso = _formatearFechaIso(fecha);
    final conf = _configuracionDiaEnCalendario(fecha);
    final Set<String> bloques = {};

    if (conf != null && (conf['modalidad'] ?? 'bloques').toString() != 'orden_llegada') {
      final inicio = (conf['hora_inicio'] ?? '08:00').toString();
      final fin = (conf['hora_fin'] ?? '12:00').toString();
      final duracion = int.tryParse((conf['duracion_bloque'] ?? '30').toString()) ?? 30;
      final pIni = inicio.split(':');
      final pFin = fin.split(':');
      if (pIni.length >= 2 && pFin.length >= 2 && duracion > 0) {
        int actual = (int.tryParse(pIni[0]) ?? 8) * 60 + (int.tryParse(pIni[1]) ?? 0);
        final limite = (int.tryParse(pFin[0]) ?? 12) * 60 + (int.tryParse(pFin[1]) ?? 0);
        while (actual < limite) {
          final hh = (actual ~/ 60).toString().padLeft(2, '0');
          final mm = (actual % 60).toString().padLeft(2, '0');
          bloques.add('$hh:$mm');
          actual += duracion;
        }
      }
    }

    if (bloques.isEmpty && _calendarios.isEmpty) {
      bloques.addAll([
        '08:00',
        '08:30',
        '09:00',
        '09:30',
        '10:00',
        '10:30',
        '11:00',
        '11:30',
        '14:00',
        '14:30',
        '15:00',
        '15:30',
        '16:00',
      ]);
    }

    if (_bloqueosPorFecha[fechaIso] is Set) {
      bloques.addAll((_bloqueosPorFecha[fechaIso] as Set).map((e) => e.toString()));
    }
    final lista = bloques.toList()..sort();
    return lista;
  }

  void _abrirEditorDia(DateTime fecha) {
    final fechaIso = _formatearFechaIso(fecha);
    final cuposActuales = _cuposTotalesEnFecha(fecha);
    final Set<String> bloqueosActuales = _bloqueosPorFecha[fechaIso] is Set
        ? (_bloqueosPorFecha[fechaIso] as Set).map((e) => e.toString()).toSet()
        : <String>{};
    setState(() {
      _diaEditando = fecha;
      _diaEditandoLabora = _medicoLaboraEnFecha(fecha);
      _diaEditandoCuposMax = cuposActuales > 0 ? cuposActuales : 8;
      _cuposDiaEditCtrl.text = _diaEditandoCuposMax.toString();
      _bloquesBloqueadosDia
        ..clear()
        ..addAll(bloqueosActuales);
    });
  }

  Future<void> _guardarEdicionDia() async {
    final dia = _diaEditando;
    if (dia == null) return;
    final fechaIso = _formatearFechaIso(dia);
    final esOrdenLlegada = _esOrdenLlegadaEnFecha(dia);
    final nuevosCupos = int.tryParse(_cuposDiaEditCtrl.text.trim()) ?? _diaEditandoCuposMax;
    final bloqueadosCopia = Set<String>.from(_bloquesBloqueadosDia);

    setState(() {
      _laboraPorFecha[fechaIso] = _diaEditandoLabora;
      if (esOrdenLlegada) {
        _cuposOverridePorFecha[fechaIso] = nuevosCupos < 0 ? 0 : nuevosCupos;
      } else {
        _bloqueosPorFecha[fechaIso] = bloqueadosCopia;
      }
      _diaEditando = null;
    });

    final payload = <String, dynamic>{
      'medico_id': _medicoId,
      'fecha': fechaIso,
      'labora': _diaEditandoLabora,
      'modalidad': esOrdenLlegada ? 'orden_llegada' : 'bloques',
      'cupos_dia': esOrdenLlegada ? (nuevosCupos < 0 ? 0 : nuevosCupos) : null,
      'bloques_bloqueados': esOrdenLlegada ? <String>[] : bloqueadosCopia.toList(),
    };

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'actualizar_dia_calendario',
        endpoint: '/calendarios/dia',
        metodo: 'PUT',
        payload: payload,
      );
      _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;
      setState(() => _modoOffline = true);
      _notificar('Sin conexión: cambio del día $fechaIso guardado offline para sincronizar');
    } else {
      dynamic res;
      try {
        res = await ApiService.actualizarDiaCalendarioMedico(payload);
      } catch (_) {
        res = null;
      }

      if (res is Map && res['status'] == 'success') {
        _notificar('Configuración del día $fechaIso actualizada');
      } else if (!kIsWeb) {
        await OfflineSyncService.instance.encolarOperacion(
          tipoAccion: 'actualizar_dia_calendario',
          endpoint: '/calendarios/dia',
          metodo: 'PUT',
          payload: payload,
        );
        _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;
        setState(() => _modoOffline = true);
        _notificar('Sin conexión: cambio del día $fechaIso guardado offline para sincronizar');
      } else {
        _notificar('Configuración del día $fechaIso actualizada localmente');
      }
    }

    if (!_fechaEsAgendable(_fechaNuevaCita)) {
      final siguiente = _proximaFechaHabilitada(_fechaNuevaCita);
      setState(() => _fechaNuevaCita = siguiente);
      await _cargarDisponibilidad(siguiente);
    } else if (_formatearFechaIso(_fechaNuevaCita) == fechaIso) {
      await _cargarDisponibilidad(_fechaNuevaCita);
    }
  }

  void _agregarBloqueoManual() {
    final hora = _nuevoBloqueoHoraCtrl.text.trim();
    if (hora.isEmpty) return;
    setState(() {
      _bloquesBloqueadosDia.add(hora);
      _nuevoBloqueoHoraCtrl.clear();
    });
  }

  Future<List<String>> _obtenerBloquesDisponiblesParaFecha(DateTime fecha, {int? excluirCitaId}) async {
    final fechaIso = _formatearFechaIso(fecha);
    final Set<String> bloqueadosDia = _bloqueosPorFecha[fechaIso] is Set
        ? (_bloqueosPorFecha[fechaIso] as Set).map((e) => e.toString()).toSet()
        : <String>{};

    if (!_medicoLaboraEnFecha(fecha)) return <String>[];

    if (_esOrdenLlegadaEnFecha(fecha)) {
      final conf = _configuracionDiaEnCalendario(fecha);
      final horaIni = (conf?['hora_inicio'] ?? '08:00').toString();
      return <String>[horaIni];
    }

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    dynamic res;
    if (hayRed) {
      try {
        res = await ApiService.obtenerDisponibilidadCalendario(
          medicoId: _medicoId,
          fecha: fechaIso,
        );
      } catch (_) {
        res = null;
      }
    }

    final List<String> slots = [];
    if (res is Map && res['status'] == 'success') {
      final fuente = res['bloques'] ?? res['disponibles'] ?? res['horarios'] ?? res['data'] ?? [];
      if (fuente is List) {
        for (final item in fuente) {
          if (item is String && item.trim().isNotEmpty) {
            slots.add(item.trim());
          } else if (item is Map) {
            final disponible = item['disponible'] ?? true;
            final hora = (item['hora'] ?? item['hora_inicio'] ?? item['bloque'] ?? '').toString().trim();
            if (hora.isNotEmpty && disponible != false && disponible.toString() != '0') {
              slots.add(hora);
            }
          }
        }
      }
    }

    if (slots.isEmpty) {
      slots.addAll(_bloquesBaseDelDia(fecha));
    }

    final conf = _configuracionDiaEnCalendario(fecha);
    final cuposPorBloque = int.tryParse((conf?['cupos_por_bloque'] ?? '1').toString()) ?? 1;

    final Map<String, int> conteoPorHora = {};
    for (final c in _citas) {
      if (c is Map &&
          (c['fecha_cita'] ?? '').toString().startsWith(fechaIso) &&
          _normalizarEstado(c['estado_cita'] ?? c['estado']).toLowerCase() != 'cancelada') {
        final cid = int.tryParse((c['id'] ?? c['cita_id'] ?? '0').toString()) ?? 0;
        if (excluirCitaId != null && excluirCitaId > 0 && cid == excluirCitaId) continue;
        final h = _formatearHoraSinSegundos(c['hora_cita']);
        conteoPorHora[h] = (conteoPorHora[h] ?? 0) + 1;
      }
    }

    return slots.where((h) {
      if (bloqueadosDia.contains(h)) return false;
      final usados = conteoPorHora[h] ?? 0;
      return usados < (cuposPorBloque > 0 ? cuposPorBloque : 1);
    }).toList();
  }

  Future<void> _cargarDisponibilidad(DateTime fecha) async {
    setState(() {
      _cargandoHorarios = true;
      _bloquesDisponibles = [];
      _bloqueSeleccionado = null;
    });

    if (!_medicoLaboraEnFecha(fecha) || _cuposDisponiblesEnFecha(fecha) <= 0) {
      setState(() {
        _bloquesDisponibles = [];
        _cargandoHorarios = false;
      });
      return;
    }

    final filtrados = await _obtenerBloquesDisponiblesParaFecha(fecha);
    if (!mounted) return;

    setState(() {
      _bloquesDisponibles = filtrados;
      if (filtrados.isNotEmpty) {
        _bloqueSeleccionado = filtrados.first;
        _horaManualCtrl.text = filtrados.first;
      }
      _cargandoHorarios = false;
    });
  }

  Future<void> _seleccionarFechaNuevaCita() async {
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final inicial = _fechaEsAgendable(_fechaNuevaCita)
        ? _fechaNuevaCita
        : _proximaFechaHabilitada(hoy);

    final picked = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: hoy,
      lastDate: hoy.add(const Duration(days: 365)),
      selectableDayPredicate: (DateTime day) => _fechaEsAgendable(day),
    );
    if (picked == null) return;
    setState(() => _fechaNuevaCita = picked);
    await _cargarDisponibilidad(picked);
  }

  Future<void> _abrirModalRegistroRapidoPaciente({String consultaInicial = ''}) async {
    final tema = AppThemeController.instance;
    final soloDigitos = consultaInicial.replaceAll(RegExp(r'[^0-9]'), '');
    final soloTexto = consultaInicial.replaceAll(RegExp(r'[0-9\-]'), '').trim();

    String tipoId = 'V';
    final cedulaCtrl = TextEditingController(text: soloDigitos);
    final nombreCtrl = TextEditingController(
      text: soloTexto.isNotEmpty ? soloTexto.split(' ').first : '',
    );
    final apellidoCtrl = TextEditingController(
      text: soloTexto.split(' ').length > 1 ? soloTexto.split(' ').sublist(1).join(' ') : '',
    );
    final whatsappCtrl = TextEditingController();
    bool guardandoPac = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: tema.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            children: [
              Icon(Icons.person_add_alt_1, color: tema.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Registrar Paciente Rápido',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 80,
                      child: DropdownButtonFormField<String>(
                        initialValue: tipoId,
                        decoration: InputDecoration(
                          labelText: 'Tipo',
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: const ['V', 'E', 'J', 'P']
                            .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModalState(() => tipoId = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: cedulaCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Cédula de Identidad *',
                          hintText: 'Ej. 17146370',
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nombreCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Nombre *',
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: apellidoCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Apellido *',
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: whatsappCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'WhatsApp / Teléfono *',
                    hintText: 'Ej. +584121234567',
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardandoPac ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: guardandoPac
                  ? null
                  : () async {
                      final ced = cedulaCtrl.text.trim();
                      final nom = nombreCtrl.text.trim();
                      final ape = apellidoCtrl.text.trim();
                      final wa = whatsappCtrl.text.trim();
                      if (ced.isEmpty || nom.isEmpty || ape.isEmpty || wa.isEmpty) {
                        _notificar('Completa cédula, nombre, apellido y WhatsApp', esError: true);
                        return;
                      }

                      setModalState(() => guardandoPac = true);
                      final payloadPac = {
                        'medico_id': _medicoId,
                        'tipo_identificacion': tipoId,
                        'cedula': ced,
                        'nombre': nom,
                        'apellido': ape,
                        'whatsapp': wa,
                      };

                      dynamic res;
                      try {
                        res = await ApiService.crearPacienteMedico(payloadPac);
                      } catch (_) {
                        res = null;
                      }

                      if (!mounted) return;
                      setModalState(() => guardandoPac = false);

                      if (res is Map && res['status'] == 'success') {
                        final dataPac = res['data'] is Map
                            ? Map<String, dynamic>.from(res['data'])
                            : <String, dynamic>{
                                ...payloadPac,
                                'user_id': res['user_id'] ?? res['paciente_id'] ?? res['id'] ?? 0,
                              };
                        final nuevoId = int.tryParse(
                              (dataPac['user_id'] ?? dataPac['paciente_id'] ?? dataPac['id'] ?? '0').toString(),
                            ) ??
                            0;
                        setState(() {
                          _pacientes = [dataPac, ..._pacientes];
                          if (nuevoId > 0) {
                            _pacienteSeleccionadoId = nuevoId;
                            _pacienteBusquedaFormCtrl.text = _etiquetaPaciente(dataPac);
                          }
                        });
                        await _persistirSnapshotPacientesLocal();
                        if (ctx.mounted) Navigator.pop(ctx);
                        _notificar('Paciente registrado y seleccionado');
                      } else {
                        _notificar(
                          ((res is Map ? res['mensaje'] : null) ?? 'No se pudo registrar el paciente').toString(),
                          esError: true,
                        );
                      }
                    },
              icon: guardandoPac
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.check, size: 17),
              label: Text(guardandoPac ? 'Guardando...' : 'Guardar y Seleccionar'),
            ),
          ],
        ),
      ),
    );
  }

  Map<String, dynamic>? _buscarPacientePorId(int id) {
    for (final p in _pacientes) {
      if (p is Map) {
        final pid = int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0;
        if (pid == id) return Map<String, dynamic>.from(p);
      }
    }
    return null;
  }

  Future<void> _guardarCitaEnColaLocal(String uuidOp, Map<String, dynamic> payload) async {
    await OfflineSyncService.instance.encolarOperacion(
      tipoAccion: 'crear_cita',
      endpoint: '/citas',
      metodo: 'POST',
      payload: payload,
    );
    _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;

    final pac = _buscarPacientePorId(_pacienteSeleccionadoId!) ?? {};
    final citaOptimista = <String, dynamic>{
      'id': -DateTime.now().millisecondsSinceEpoch,
      'uuid_operacion': uuidOp,
      'medico_id': _medicoId,
      'paciente_id': _pacienteSeleccionadoId,
      'paciente_nombre': pac['nombre'] ?? 'Paciente',
      'paciente_apellido': pac['apellido'] ?? '',
      'cedula': pac['cedula'] ?? '',
      'whatsapp': pac['whatsapp'] ?? '',
      'fecha_cita': payload['fecha_cita'],
      'hora_cita': payload['hora_cita'],
      'procedimiento': payload['procedimiento'],
      if (payload['servicios_ids'] != null) 'servicios_ids': payload['servicios_ids'],
      'total_usd': payload['total_usd'] ?? 0.0,
      'monto_usd': payload['monto_usd'] ?? 0.0,
      'estado_cita': 'Reservada',
      'pendiente_sync': 1,
    };

    setState(() {
      _citas = [citaOptimista, ..._citas];
      _mostrarFormularioCita = false;
      _modoOffline = true;
    });
    await _persistirSnapshotCitasLocal();
    _notificar('Sin conexión: cita guardada offline y encolada para sincronizar');
  }

  Future<void> _guardarNuevaCita() async {
    if (_pacienteSeleccionadoId == null || _pacienteSeleccionadoId! <= 0) {
      _notificar('Busca y selecciona un paciente por C.I., nombre o regístralo', esError: true);
      return;
    }

    final fechaIso = _formatearFechaIso(_fechaNuevaCita);
    if (!_medicoLaboraEnFecha(_fechaNuevaCita)) {
      _notificar('El día seleccionado está marcado como no laboral.', esError: true);
      return;
    }

    if (_cuposDisponiblesEnFecha(_fechaNuevaCita) <= 0) {
      _notificar('No quedan cupos disponibles para esta fecha.', esError: true);
      return;
    }

    final esOrdenLlegada = _esOrdenLlegadaEnFecha(_fechaNuevaCita);
    final hora = (_bloqueSeleccionado ?? _horaManualCtrl.text).trim();
    final Set<String> bloqueadosDia = _bloqueosPorFecha[fechaIso] is Set
        ? (_bloqueosPorFecha[fechaIso] as Set).map((e) => e.toString()).toSet()
        : <String>{};

    if (!esOrdenLlegada) {
      if (_bloquesDisponibles.isEmpty || _bloqueSeleccionado == null || _bloqueSeleccionado!.isEmpty) {
        _notificar('Selecciona uno de los bloques horarios disponibles para este día.', esError: true);
        return;
      }
      if (bloqueadosDia.contains(hora)) {
        _notificar('Ese bloque horario está bloqueado para el día seleccionado', esError: true);
        return;
      }
    }

    if (hora.isEmpty) {
      _notificar('No hay un horario válido disponible para la cita', esError: true);
      return;
    }

    if (_serviciosActivos.isNotEmpty && _serviciosSeleccionados.isEmpty) {
      _notificar('Selecciona al menos un servicio activo para la cita', esError: true);
      return;
    }

    final proc = _textoProcedimientosSeleccionados;
    final montoServicios = _montoTotalServiciosSeleccionados;
    final serviciosIds = _serviciosSeleccionados
        .map((s) => s['id'] ?? s['servicio_id'])
        .where((id) => id != null)
        .toList();

    final uuidOp = 'cita_${_medicoId}_${_pacienteSeleccionadoId}_${DateTime.now().millisecondsSinceEpoch}';
    final payload = <String, dynamic>{
      'uuid_operacion': uuidOp,
      'medico_id': _medicoId,
      'paciente_id': _pacienteSeleccionadoId,
      'fecha_cita': fechaIso,
      'hora_cita': hora,
      'procedimiento': proc,
      if (serviciosIds.isNotEmpty) 'servicios_ids': serviciosIds,
      if (montoServicios > 0) 'total_usd': montoServicios,
      if (montoServicios > 0) 'monto_usd': montoServicios,
      'estado_cita': 'Reservada',
    };

    setState(() => _guardandoCita = true);

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      setState(() => _guardandoCita = false);
      await _guardarCitaEnColaLocal(uuidOp, payload);
      return;
    }

    dynamic res;
    try {
      res = await ApiService.crearCitaMedico(payload);
    } catch (_) {
      res = null;
    }
    if (!mounted) return;
    setState(() => _guardandoCita = false);

    if (res is Map && res['status'] == 'success') {
      _notificar((res['mensaje'] ?? 'Cita agendada correctamente').toString());
      setState(() {
        _mostrarFormularioCita = false;
        _modoOffline = false;
      });
      await _cargarDatosIniciales();
    } else if (!kIsWeb && (res == null || (res is Map && (res['mensaje'] ?? '').toString().contains('Error de conexión')))) {
      await _guardarCitaEnColaLocal(uuidOp, payload);
    } else {
      _notificar(((res is Map ? res['mensaje'] : null) ?? 'No se pudo agendar la cita').toString(), esError: true);
    }
  }

  Future<void> _cambiarEstadoCitaRapido(Map<String, dynamic> cita, String nuevoEstado) async {
    final citaId = int.tryParse((cita['id'] ?? cita['cita_id'] ?? '0').toString()) ?? 0;

    setState(() {
      for (int i = 0; i < _citas.length; i++) {
        final item = _citas[i];
        if (item is Map &&
            item['id'] == cita['id'] &&
            item['fecha_cita'] == cita['fecha_cita'] &&
            item['hora_cita'] == cita['hora_cita']) {
          final copia = Map<String, dynamic>.from(item);
          copia['estado_cita'] = nuevoEstado;
          copia['estado'] = nuevoEstado;
          if (!kIsWeb) copia['pendiente_sync'] = 1;
          _citas[i] = copia;
          break;
        }
      }
    });
    await _persistirSnapshotCitasLocal();

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (hayRed && citaId > 0) {
      dynamic res;
      try {
        res = await ApiService.actualizarEstadoCitaMedico(
          citaId: citaId,
          medicoId: _medicoId,
          estadoCita: nuevoEstado,
          fechaCita: cita['fecha_cita']?.toString(),
          horaCita: cita['hora_cita']?.toString(),
        );
      } catch (_) {
        res = null;
      }

      if (res is Map && res['status'] == 'success') {
        if (mounted) {
          setState(() {
            for (int i = 0; i < _citas.length; i++) {
              final item = _citas[i];
              if (item is Map && item['id'] == cita['id']) {
                final copia = Map<String, dynamic>.from(item);
                copia['pendiente_sync'] = 0;
                _citas[i] = copia;
                break;
              }
            }
          });
          await _persistirSnapshotCitasLocal();
        }
        _notificar(nuevoEstado == 'Cancelada'
            ? 'Cita eliminada / cancelada y cupo liberado'
            : 'Estatus actualizado a "$nuevoEstado"');
        return;
      }
    }

    if (!kIsWeb) {
      final uuidOp = 'cita_estado_${citaId}_${DateTime.now().millisecondsSinceEpoch}';
      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'actualizar_estado_cita',
        endpoint: '/citas',
        metodo: 'PUT',
        payload: {
          'uuid_operacion': uuidOp,
          'id': citaId,
          'cita_id': citaId,
          'medico_id': _medicoId,
          'paciente_id': cita['paciente_id'],
          'fecha_cita': cita['fecha_cita'],
          'hora_cita': cita['hora_cita'],
          'estado_cita': nuevoEstado,
          'estado': nuevoEstado,
        },
      );
      _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;
      _notificar('Estatus "$nuevoEstado" guardado offline para sincronizar');
    } else {
      _notificar('Estatus actualizado a "$nuevoEstado"');
    }
  }

  Future<void> _confirmarEliminarCita(Map<String, dynamic> cita) async {
    final tema = AppThemeController.instance;
    final nombrePac = '${cita['paciente_nombre'] ?? cita['nombre'] ?? ''} ${cita['paciente_apellido'] ?? cita['apellido'] ?? ''}'.trim();
    final fechaVis = _formatearFechaVisible(cita['fecha_cita']);
    final horaVis = _formatearHoraSinSegundos(cita['hora_cita']);

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.delete_outline, color: Colors.red.shade700),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Eliminar / Cancelar Cita',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
            ),
          ],
        ),
        content: Text(
          '¿Deseas eliminar y cancelar la cita de ${nombrePac.isEmpty ? 'este paciente' : nombrePac} programada para el $fechaVis a las $horaVis?\n\nEl cupo quedará libre nuevamente en tu calendario.',
          style: TextStyle(fontSize: 13.5, color: tema.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Volver'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.delete_forever, size: 17),
            label: const Text('Sí, Eliminar Cita', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      await _cambiarEstadoCitaRapido(cita, 'Cancelada');
    }
  }

  Future<void> _abrirModalEditarCita(Map<String, dynamic> cita) async {
    final tema = AppThemeController.instance;
    final citaId = int.tryParse((cita['id'] ?? cita['cita_id'] ?? '0').toString()) ?? 0;
    final nombrePac = '${cita['paciente_nombre'] ?? cita['nombre'] ?? ''} ${cita['paciente_apellido'] ?? cita['apellido'] ?? ''}'.trim();
    final estadoActual = _normalizarEstado(cita['estado_cita'] ?? cita['estado']);

    final rawFecha = (cita['fecha_cita'] ?? '').toString().trim().split(' ').first;
    DateTime fechaEdit = DateTime.tryParse(rawFecha) ?? _proximaFechaHabilitada(DateTime.now());
    fechaEdit = DateTime(fechaEdit.year, fechaEdit.month, fechaEdit.day);

    final horaOriginal = _formatearHoraSinSegundos(cita['hora_cita']);
    String? horaEdit = horaOriginal != '-' ? horaOriginal : null;

    final procOriginal = _obtenerTextoProcedimientoCita(cita);
    final procEditCtrl = TextEditingController(text: procOriginal);
    final montoOriginal = _obtenerMontoNumericoUsd(cita);
    final montoEditCtrl = TextEditingController(text: montoOriginal > 0 ? montoOriginal.toStringAsFixed(2) : '');

    final activos = _serviciosActivos;
    final List<Map<String, dynamic>> serviciosEditSeleccionados = [];
    if (activos.isNotEmpty) {
      final partesProc = procOriginal.split('+').map((e) => e.trim().toLowerCase()).toList();
      for (final s in activos) {
        final nom = (s['nombre'] ?? s['servicio_nombre'] ?? s['titulo'] ?? '').toString().trim().toLowerCase();
        if (nom.isNotEmpty && partesProc.contains(nom)) {
          serviciosEditSeleccionados.add(Map<String, dynamic>.from(s));
        }
      }
    }

    List<String> bloquesEdit = await _obtenerBloquesDisponiblesParaFecha(
      fechaEdit,
      excluirCitaId: citaId,
    );
    if (horaEdit != null && horaEdit.isNotEmpty && !bloquesEdit.contains(horaEdit) && !_esOrdenLlegadaEnFecha(fechaEdit)) {
      bloquesEdit = [horaEdit, ...bloquesEdit];
    }
    if ((horaEdit == null || !bloquesEdit.contains(horaEdit)) && bloquesEdit.isNotEmpty) {
      horaEdit = bloquesEdit.first;
    }

    bool cargandoBloquesModal = false;
    bool guardandoEdicion = false;

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final diaHabilitado = _medicoLaboraEnFecha(fechaEdit);
          final esOrdenLlegada = _esOrdenLlegadaEnFecha(fechaEdit);
          final totalServiciosEdit = serviciosEditSeleccionados.fold<double>(0.0, (acc, s) {
            final raw = s['precio_usd'] ?? s['precio'] ?? s['monto'] ?? s['tarifa'] ?? 0;
            return acc + (double.tryParse(raw.toString()) ?? 0.0);
          });

          return AlertDialog(
            backgroundColor: tema.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Row(
              children: [
                Icon(Icons.edit_calendar_outlined, color: tema.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Modificar / Reprogramar Cita',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
                      ),
                      Text(
                        nombrePac.isEmpty ? 'Paciente #${cita['paciente_id'] ?? ''}' : nombrePac,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: tema.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 460,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Fecha de la cita *',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: tema.background,
                          foregroundColor: tema.textPrimary,
                          side: BorderSide(color: tema.primary.withValues(alpha: 0.5)),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () async {
                          final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
                          final inicial = fechaEdit.isBefore(hoy) ? _proximaFechaHabilitada(hoy) : fechaEdit;
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: inicial,
                            firstDate: hoy,
                            lastDate: hoy.add(const Duration(days: 365)),
                            selectableDayPredicate: (DateTime day) {
                              if (_formatearFechaIso(day) == rawFecha) return true;
                              return _fechaEsAgendable(day);
                            },
                          );
                          if (picked == null) return;
                          setModalState(() {
                            fechaEdit = picked;
                            cargandoBloquesModal = true;
                          });
                          final nuevosBloques = await _obtenerBloquesDisponiblesParaFecha(
                            picked,
                            excluirCitaId: citaId,
                          );
                          if (_formatearFechaIso(picked) == rawFecha &&
                              horaOriginal != '-' &&
                              !nuevosBloques.contains(horaOriginal) &&
                              !_esOrdenLlegadaEnFecha(picked)) {
                            nuevosBloques.insert(0, horaOriginal);
                          }
                          if (!ctx.mounted) return;
                          setModalState(() {
                            bloquesEdit = nuevosBloques;
                            horaEdit = nuevosBloques.isNotEmpty ? nuevosBloques.first : null;
                            cargandoBloquesModal = false;
                          });
                        },
                        icon: Icon(Icons.calendar_today, size: 17, color: tema.primary),
                        label: Text(
                          'Fecha seleccionada: ${_formatearFechaIso(fechaEdit)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Horario / Turno *',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                    const SizedBox(height: 6),
                    if (cargandoBloquesModal)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    else if (!diaHabilitado)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.red.shade300),
                        ),
                        child: Text(
                          'Día no laboral · Elige otra fecha',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.red.shade800),
                        ),
                      )
                    else if (esOrdenLlegada)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: tema.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: tema.borderSoft),
                        ),
                        child: Text(
                          'Modalidad por orden de llegada (hora base: ${horaEdit ?? '08:00'})',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tema.primary),
                        ),
                      )
                    else if (bloquesEdit.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: bloquesEdit.contains(horaEdit) ? horaEdit : bloquesEdit.first,
                        isExpanded: true,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: bloquesEdit
                            .map((b) => DropdownMenuItem<String>(value: b, child: Text(b)))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setModalState(() => horaEdit = val);
                        },
                      )
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.orange.shade300),
                        ),
                        child: Text(
                          'Sin bloques disponibles en esta fecha',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.orange.shade900),
                        ),
                      ),
                    const SizedBox(height: 14),
                    if (activos.isNotEmpty) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Servicios / Procedimientos',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
                          ),
                          if (totalServiciosEdit > 0)
                            Text(
                              'Total: \$${totalServiciosEdit.toStringAsFixed(2)}',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.primary),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: activos.map((serv) {
                          final idServ = serv['id'] ?? serv['servicio_id'];
                          final nombreServ = (serv['nombre'] ?? serv['servicio_nombre'] ?? serv['titulo'] ?? 'Servicio').toString();
                          final precioRaw = serv['precio_usd'] ?? serv['precio'] ?? serv['monto'] ?? serv['tarifa'] ?? 0;
                          final precio = double.tryParse(precioRaw.toString()) ?? 0.0;
                          final sel = serviciosEditSeleccionados.any(
                            (item) =>
                                (item['id'] ?? item['servicio_id']) == idServ &&
                                (item['nombre'] ?? item['servicio_nombre'] ?? item['titulo'] ?? 'Servicio').toString() == nombreServ,
                          );

                          return FilterChip(
                            selected: sel,
                            selectedColor: tema.primary,
                            checkmarkColor: Colors.white,
                            backgroundColor: tema.background,
                            label: Text(
                              precio > 0 ? '$nombreServ (\$${precio.toStringAsFixed(2)})' : nombreServ,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: sel ? Colors.white : tema.textPrimary,
                              ),
                            ),
                            onSelected: (marcado) {
                              setModalState(() {
                                if (marcado) {
                                  serviciosEditSeleccionados.add(serv);
                                } else {
                                  serviciosEditSeleccionados.removeWhere(
                                    (item) =>
                                        (item['id'] ?? item['servicio_id']) == idServ &&
                                        (item['nombre'] ?? item['servicio_nombre'] ?? item['titulo'] ?? 'Servicio').toString() == nombreServ,
                                  );
                                }
                                if (serviciosEditSeleccionados.isNotEmpty) {
                                  procEditCtrl.text = serviciosEditSeleccionados
                                      .map((e) => (e['nombre'] ?? e['servicio_nombre'] ?? e['titulo'] ?? '').toString().trim())
                                      .where((n) => n.isNotEmpty)
                                      .join(' + ');
                                  final nuevoTot = serviciosEditSeleccionados.fold<double>(0.0, (acc, e) {
                                    final r = e['precio_usd'] ?? e['precio'] ?? e['monto'] ?? e['tarifa'] ?? 0;
                                    return acc + (double.tryParse(r.toString()) ?? 0.0);
                                  });
                                  montoEditCtrl.text = nuevoTot.toStringAsFixed(2);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: procEditCtrl,
                      decoration: InputDecoration(
                        labelText: 'Detalle de Procedimiento / Consulta',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: montoEditCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Monto Estimado (USD)',
                        prefixText: '\$ ',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: guardandoEdicion ? null : () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: (guardandoEdicion || !diaHabilitado || (!esOrdenLlegada && bloquesEdit.isEmpty))
                    ? null
                    : () async {
                        final nuevaFechaIso = _formatearFechaIso(fechaEdit);
                        final nuevaHora = (horaEdit ?? '08:00').trim();
                        final nuevoProc = procEditCtrl.text.trim().isEmpty ? 'Consulta Médica' : procEditCtrl.text.trim();
                        final nuevoMonto = double.tryParse(montoEditCtrl.text.trim()) ?? montoOriginal;
                        final nuevoEstado = estadoActual.toLowerCase() == 'cancelada' ? 'Reservada' : estadoActual;

                        setModalState(() => guardandoEdicion = true);

                        setState(() {
                          for (int i = 0; i < _citas.length; i++) {
                            final item = _citas[i];
                            if (item is Map && item['id'] == cita['id']) {
                              final copia = Map<String, dynamic>.from(item);
                              copia['fecha_cita'] = nuevaFechaIso;
                              copia['hora_cita'] = nuevaHora;
                              copia['procedimiento'] = nuevoProc;
                              copia['total_usd'] = nuevoMonto;
                              copia['monto_usd'] = nuevoMonto;
                              copia['estado_cita'] = nuevoEstado;
                              copia['estado'] = nuevoEstado;
                              if (!kIsWeb) copia['pendiente_sync'] = 1;
                              _citas[i] = copia;
                              break;
                            }
                          }
                        });
                        await _persistirSnapshotCitasLocal();

                        final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
                        if (hayRed && citaId > 0) {
                          dynamic res;
                          try {
                            res = await ApiService.actualizarEstadoCitaMedico(
                              citaId: citaId,
                              medicoId: _medicoId,
                              estadoCita: nuevoEstado,
                              fechaCita: nuevaFechaIso,
                              horaCita: nuevaHora,
                            );
                          } catch (_) {
                            res = null;
                          }

                          if (res is Map && res['status'] == 'success') {
                            if (mounted) {
                              setState(() {
                                for (int i = 0; i < _citas.length; i++) {
                                  final item = _citas[i];
                                  if (item is Map && item['id'] == cita['id']) {
                                    final copia = Map<String, dynamic>.from(item);
                                    copia['pendiente_sync'] = 0;
                                    _citas[i] = copia;
                                    break;
                                  }
                                }
                              });
                              await _persistirSnapshotCitasLocal();
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            _notificar('Cita actualizada correctamente');
                            return;
                          }
                        }

                        if (!kIsWeb) {
                          final uuidOp = 'cita_edit_${citaId}_${DateTime.now().millisecondsSinceEpoch}';
                          await OfflineSyncService.instance.encolarOperacion(
                            tipoAccion: 'actualizar_estado_cita',
                            endpoint: '/citas',
                            metodo: 'PUT',
                            payload: {
                              'uuid_operacion': uuidOp,
                              'id': citaId,
                              'cita_id': citaId,
                              'medico_id': _medicoId,
                              'paciente_id': cita['paciente_id'],
                              'fecha_cita': nuevaFechaIso,
                              'hora_cita': nuevaHora,
                              'procedimiento': nuevoProc,
                              'total_usd': nuevoMonto,
                              'monto_usd': nuevoMonto,
                              'estado_cita': nuevoEstado,
                              'estado': nuevoEstado,
                            },
                          );
                          _ultimoPendientesSync = OfflineSyncService.instance.pendientesCount;
                          if (ctx.mounted) Navigator.pop(ctx);
                          _notificar('Cambios de la cita guardados offline para sincronizar');
                        } else {
                          if (ctx.mounted) Navigator.pop(ctx);
                          _notificar('Cita actualizada correctamente');
                        }
                      },
                icon: guardandoEdicion
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined, size: 17),
                label: Text(guardandoEdicion ? 'Guardando...' : 'Guardar Cambios'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _notificar(String msg, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: esError ? Colors.red.shade700 : AppThemeController.instance.primary,
      ),
    );
  }

  String _formatearFechaIso(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatearFechaCorta(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m';
  }

  String _formatearFechaVisible(dynamic raw) {
    if (raw == null || raw.toString().trim().isEmpty) return '-';
    final dt = DateTime.tryParse(raw.toString().trim().replaceFirst(' ', 'T'));
    if (dt == null) return raw.toString();
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    return '$d/$m/$y';
  }

  String _formatearHoraSinSegundos(dynamic raw) {
    final limpio = (raw ?? '').toString().trim();
    if (limpio.isEmpty) return '-';
    final partes = limpio.split(':');
    if (partes.length >= 2) {
      return '${partes[0].padLeft(2, '0')}:${partes[1].padLeft(2, '0')}';
    }
    return limpio;
  }

  Map<String, dynamic> _obtenerDatosPacienteDeCita(Map<String, dynamic> cita) {
    final pacId = (cita['paciente_id'] ?? '').toString().trim();
    Map<String, dynamic> encontrado = {};
    if (pacId.isNotEmpty) {
      for (final p in _pacientes) {
        if (p is Map) {
          final idP = (p['user_id'] ?? p['paciente_id'] ?? p['id'] ?? '').toString().trim();
          if (idP == pacId) {
            encontrado = Map<String, dynamic>.from(p);
            break;
          }
        }
      }
    }
    return {...encontrado, ...cita};
  }

  String _obtenerWhatsappPaciente(Map<String, dynamic> cita) {
    final datos = _obtenerDatosPacienteDeCita(cita);
    final wa = (datos['whatsapp'] ??
            datos['paciente_whatsapp'] ??
            datos['telefono'] ??
            datos['paciente_telefono'] ??
            datos['celular'] ??
            '')
        .toString()
        .trim();
    return wa.isEmpty ? '-' : wa;
  }

  double _obtenerMontoNumericoUsd(Map<String, dynamic> cita) {
    final raw = cita['total_usd'] ?? cita['monto_usd'] ?? cita['monto'] ?? cita['precio'] ?? 0;
    return double.tryParse(raw.toString()) ?? 0.0;
  }

  String _formatearMontoUsd(Map<String, dynamic> cita) {
    final val = _obtenerMontoNumericoUsd(cita);
    return '\$${val.toStringAsFixed(2)}';
  }

  void _mostrarModalDatosPaciente(Map<String, dynamic> cita) {
    final tema = AppThemeController.instance;
    final datos = _obtenerDatosPacienteDeCita(cita);
    final nombre = '${datos['paciente_nombre'] ?? datos['nombre'] ?? ''} ${datos['paciente_apellido'] ?? datos['apellido'] ?? ''}'.trim();
    final tipoId = (datos['tipo_identificacion'] ?? 'V').toString().trim();
    final cedula = (datos['cedula'] ?? datos['paciente_cedula'] ?? '').toString().trim();
    final identificacion = cedula.isNotEmpty ? '$tipoId-$cedula' : 'No registrada';
    final whatsapp = _obtenerWhatsappPaciente(cita);
    final email = (datos['email'] ?? datos['correo'] ?? datos['paciente_email'] ?? 'No registrado').toString().trim();
    final sexo = (datos['sexo'] ?? 'No especificado').toString().trim();
    final fechaNac = _formatearFechaVisible(datos['fecha_nacimiento']);
    final direccion = (datos['direccion'] ?? 'No registrada').toString().trim();
    final alergias = (datos['alergias'] ?? datos['alergias_severas'] ?? 'Ninguna registrada').toString().trim();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.person_outline, color: tema.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Datos Personales del Paciente',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _filaDetallePaciente(tema, 'Nombre Completo:', nombre.isEmpty ? 'Paciente #${cita['paciente_id'] ?? ''}' : nombre),
              _filaDetallePaciente(tema, 'Identificación:', identificacion),
              _filaDetallePaciente(tema, 'WhatsApp:', whatsapp),
              _filaDetallePaciente(tema, 'Correo Electrónico:', email.isEmpty ? 'No registrado' : email),
              _filaDetallePaciente(tema, 'Sexo:', sexo.isEmpty ? 'No especificado' : sexo),
              _filaDetallePaciente(tema, 'Fecha de Nacimiento:', fechaNac),
              _filaDetallePaciente(tema, 'Dirección:', direccion.isEmpty ? 'No registrada' : direccion),
              _filaDetallePaciente(tema, 'Alergias:', alergias.isEmpty ? 'Ninguna registrada' : alergias),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: tema.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Widget _filaDetallePaciente(AppThemeController tema, String etiqueta, String valor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RichText(
        text: TextSpan(
          style: TextStyle(fontSize: 13.5, color: tema.textPrimary),
          children: [
            TextSpan(text: '$etiqueta ', style: const TextStyle(fontWeight: FontWeight.bold)),
            TextSpan(text: valor, style: TextStyle(color: tema.textSecondary)),
          ],
        ),
      ),
    );
  }

  String _normalizarEstado(dynamic raw) {
    final limpio = (raw ?? 'Reservada').toString().trim();
    if (limpio.isEmpty) return 'Reservada';
    final lower = limpio.toLowerCase();
    if (lower == 'cancelled' || lower == 'cancelada') return 'Cancelada';
    if (lower == 'completada' || lower == 'atendido' || lower == 'consulta terminada') return 'Completada';
    if (lower == 'reservada' || lower == 'pendiente') return 'Reservada';
    if (lower == 'confirmada') return 'Confirmada';
    if (lower == 'en espera' || lower == 'en_espera') return 'En Espera';
    if (lower == 'en consulta' || lower == 'en_consulta') return 'En Consulta';
    if (lower == 'no asistio' || lower == 'no asistió' || lower == 'no_asistio') return 'No Asistió';
    return limpio;
  }

  bool _esCitaCerradaOFinalizada(String estado) {
    final lower = estado.toLowerCase();
    return lower == 'completada' || lower == 'cancelada' || lower == 'no asistió' || lower == 'no asistio';
  }

  DateTime _parsearFechaHoraCita(Map<dynamic, dynamic> cita) {
    final rawFecha = (cita['fecha_cita'] ?? '').toString().trim().split(' ').first;
    final fecha = DateTime.tryParse(rawFecha) ?? DateTime(2099, 12, 31);
    final rawHora = _formatearHoraSinSegundos(cita['hora_cita']);
    final partes = rawHora.split(':');
    final hh = partes.length >= 2 ? (int.tryParse(partes[0]) ?? 0) : 0;
    final mm = partes.length >= 2 ? (int.tryParse(partes[1]) ?? 0) : 0;
    return DateTime(fecha.year, fecha.month, fecha.day, hh, mm);
  }

  String _obtenerTextoProcedimientoCita(Map<dynamic, dynamic> cita) {
    final procActual = (cita['procedimiento'] ?? cita['servicio_nombre'] ?? '').toString().trim();
    final esGenerico = procActual.isEmpty ||
        procActual.toLowerCase() == 'servicio' ||
        procActual.toLowerCase() == 'servicios';

    if (!esGenerico) {
      return procActual;
    }

    final listaDirecta = cita['servicios'] ?? cita['servicios_detalle'] ?? cita['servicios_nombres'];
    if (listaDirecta is List && listaDirecta.isNotEmpty) {
      final nombres = listaDirecta
          .map((item) {
            if (item is Map) {
              return (item['nombre'] ?? item['servicio_nombre'] ?? item['titulo'] ?? '').toString().trim();
            }
            return item.toString().trim();
          })
          .where((n) => n.isNotEmpty && n.toLowerCase() != 'servicio')
          .toList();
      if (nombres.isNotEmpty) return nombres.join(' + ');
    } else if (listaDirecta is String &&
        listaDirecta.trim().isNotEmpty &&
        listaDirecta.trim().toLowerCase() != 'servicio') {
      return listaDirecta.trim();
    }

    final List<String> idsBuscar = [];
    final rawIds = cita['servicios_ids'];
    if (rawIds is List) {
      idsBuscar.addAll(rawIds.map((e) => e.toString().trim()));
    } else if (rawIds is String && rawIds.trim().isNotEmpty) {
      final limpio = rawIds.replaceAll('[', '').replaceAll(']', '').replaceAll('"', '');
      idsBuscar.addAll(limpio.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty));
    }
    final singleId = (cita['servicio_id'] ?? '').toString().trim();
    if (singleId.isNotEmpty && singleId != '0' && !idsBuscar.contains(singleId)) {
      idsBuscar.add(singleId);
    }

    if (idsBuscar.isNotEmpty && _serviciosMedico.isNotEmpty) {
      final nombresMapeados = <String>[];
      for (final idBuscado in idsBuscar) {
        for (final s in _serviciosMedico) {
          if (s is Map) {
            final sId = (s['id'] ?? s['servicio_id'] ?? '').toString().trim();
            if (sId == idBuscado) {
              final nom = (s['nombre'] ?? s['servicio_nombre'] ?? s['titulo'] ?? '').toString().trim();
              if (nom.isNotEmpty) nombresMapeados.add(nom);
              break;
            }
          }
        }
      }
      if (nombresMapeados.isNotEmpty) {
        return nombresMapeados.join(' + ');
      }
    }

    return procActual.isNotEmpty ? procActual : 'Consulta Médica';
  }

  void _enriquecerProcedimientosEnCitas() {
    for (int i = 0; i < _citas.length; i++) {
      final item = _citas[i];
      if (item is Map) {
        final copia = Map<String, dynamic>.from(item);
        copia['procedimiento'] = _obtenerTextoProcedimientoCita(copia);
        _citas[i] = copia;
      }
    }
  }

  List<dynamic> get _citasFiltradas {
    final q = _busquedaCtrl.text.trim().toLowerCase();
    final fechaQ = _fechaFiltroCtrl.text.trim();

    final filtradas = _citas.where((c) {
      if (c is! Map) return false;
      final estado = _normalizarEstado(c['estado_cita'] ?? c['estado']);
      final nombrePac = '${c['paciente_nombre'] ?? c['nombre'] ?? ''} ${c['paciente_apellido'] ?? c['apellido'] ?? ''}'
          .trim()
          .toLowerCase();
      final cedula = (c['cedula'] ?? '').toString().toLowerCase();
      final proc = _obtenerTextoProcedimientoCita(c).toLowerCase();
      final fechaCita = (c['fecha_cita'] ?? '').toString();

      if (q.isNotEmpty && !nombrePac.contains(q) && !cedula.contains(q) && !proc.contains(q)) {
        return false;
      }

      if (fechaQ.isNotEmpty && !fechaCita.startsWith(fechaQ)) {
        return false;
      }

      if (_filtroEstado == 'activas') {
        return !_esCitaCerradaOFinalizada(estado);
      }
      if (_filtroEstado == 'historial') {
        return _esCitaCerradaOFinalizada(estado);
      }
      if (_filtroEstado != 'todas') {
        return estado.toLowerCase() == _filtroEstado.toLowerCase();
      }

      return true;
    }).toList();

    filtradas.sort((a, b) {
      final dtA = _parsearFechaHoraCita(a as Map);
      final dtB = _parsearFechaHoraCita(b as Map);
      return dtA.compareTo(dtB);
    });

    return filtradas;
  }

  Color _colorEstado(String estado, AppThemeController tema) {
    switch (estado.toLowerCase()) {
      case 'completada':
        return Colors.green.shade700;
      case 'confirmada':
        return Colors.teal.shade700;
      case 'en consulta':
        return Colors.blue.shade700;
      case 'en espera':
        return Colors.orange.shade800;
      case 'cancelada':
      case 'no asistió':
      case 'no asistio':
        return Colors.red.shade700;
      default:
        return tema.primary;
    }
  }

  Widget _construirSelectorEstatusCita(Map<String, dynamic> cita, String estado, Color colorEst) {
    final esPendienteSync = cita['pendiente_sync'] == 1 || cita['pendiente_sync'] == true;
    const estadosDisponibles = [
      'Reservada',
      'Confirmada',
      'En Espera',
      'En Consulta',
      'Completada',
      'Cancelada',
      'No Asistió',
    ];
    final valorActual = estadosDisponibles.contains(estado) ? estado : 'Reservada';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PopupMenuButton<String>(
          tooltip: 'Cambiar estatus de la cita',
          onSelected: (nuevoEst) {
            if (nuevoEst != valorActual) {
              _cambiarEstadoCitaRapido(cita, nuevoEst);
            }
          },
          itemBuilder: (_) => estadosDisponibles
              .map((est) => PopupMenuItem<String>(
                    value: est,
                    child: Text(
                      est,
                      style: TextStyle(
                        fontWeight: est == valorActual ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ))
              .toList(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: colorEst.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colorEst.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  valorActual.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colorEst,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.arrow_drop_down, size: 15, color: colorEst),
              ],
            ),
          ),
        ),
        if (esPendienteSync) ...[
          const SizedBox(width: 4),
          Tooltip(
            message: 'Pendiente por sincronizar al recuperar red',
            child: Icon(Icons.cloud_upload_outlined, size: 16, color: Colors.amber.shade800),
          ),
        ],
      ],
    );
  }

  void _abrirHistoriaDesdeCita(Map<String, dynamic> cita) {
    final montoUsd = _obtenerMontoNumericoUsd(cita);
    final citaConMonto = {
      ...cita,
      'procedimiento': _obtenerTextoProcedimientoCita(cita),
      'total_usd': montoUsd,
      'monto_usd': montoUsd,
    };
    widget.onNavegarModulo?.call(4, cita: citaConMonto);
  }

  void _alternarFormularioAgendar() {
    final abrir = !_mostrarFormularioCita;
    if (abrir) {
      final fechaValida = _proximaFechaHabilitada(_fechaNuevaCita);
      setState(() {
        _mostrarFormularioCita = true;
        _fechaNuevaCita = fechaValida;
      });
      _sincronizarTextoPacienteSeleccionado();
      _inicializarServicioPorDefectoSiVacio();
      _cargarDisponibilidad(fechaValida);
    } else {
      setState(() => _mostrarFormularioCita = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final anchoPantalla = MediaQuery.of(context).size.width;
    final esEscritorio = anchoPantalla >= 950;
    final esMovil = anchoPantalla < 768;
    final visibles = _citasFiltradas;

    const opcionesEstado = [
      DropdownMenuItem(value: 'activas', child: Text('Próximas / Activas', overflow: TextOverflow.ellipsis)),
      DropdownMenuItem(value: 'historial', child: Text('Historial / Cerradas', overflow: TextOverflow.ellipsis)),
      DropdownMenuItem(value: 'todas', child: Text('Todas las citas', overflow: TextOverflow.ellipsis)),
      DropdownMenuItem(value: 'Reservada', child: Text('Reservada', overflow: TextOverflow.ellipsis)),
      DropdownMenuItem(value: 'En Espera', child: Text('En Espera', overflow: TextOverflow.ellipsis)),
      DropdownMenuItem(value: 'En Consulta', child: Text('En Consulta', overflow: TextOverflow.ellipsis)),
      DropdownMenuItem(value: 'Completada', child: Text('Completada', overflow: TextOverflow.ellipsis)),
      DropdownMenuItem(value: 'Cancelada', child: Text('Cancelada', overflow: TextOverflow.ellipsis)),
    ];

    return Container(
      padding: EdgeInsets.all(esMovil ? 16 : 22),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
        boxShadow: [
          BoxShadow(color: tema.primaryDark.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!kIsWeb && _modoOffline) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                children: [
                  Icon(Icons.cloud_off_rounded, size: 18, color: Colors.amber.shade900),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Modo sin conexión · Mostrando citas guardadas hasta la última actualización.',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.amber.shade900),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (esMovil) ...[
            Row(
              children: [
                Icon(Icons.calendar_month_outlined, color: tema.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Mis Citas',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _alternarFormularioAgendar,
              icon: Icon(_mostrarFormularioCita ? Icons.close : Icons.add_circle_outline, size: 19),
              label: Text(
                _mostrarFormularioCita ? 'Cerrar Formulario' : 'Agendar Cita',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ] else
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.calendar_month_outlined, color: tema.primary, size: 24),
                    const SizedBox(width: 10),
                    Text(
                      'Mis Citas',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _alternarFormularioAgendar,
                  icon: Icon(_mostrarFormularioCita ? Icons.close : Icons.add_circle_outline, size: 19),
                  label: Text(
                    _mostrarFormularioCita ? 'Cerrar Formulario' : 'Agendar Cita',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),

          _construirSliderDiasCalendario(tema),
          const SizedBox(height: 16),

          if (_diaEditando != null) ...[
            _construirPanelEdicionDiaYBloqueos(tema),
            const SizedBox(height: 18),
          ],

          if (_mostrarFormularioCita) ...[
            _construirFormularioAgendarCita(tema, esEscritorio),
            const SizedBox(height: 20),
          ],

          if (esMovil) ...[
            TextField(
              controller: _busquedaCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Buscar paciente o cédula...',
                prefixIcon: const Icon(Icons.search, size: 19),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                isDense: true,
                filled: true,
                fillColor: tema.background,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _fechaFiltroCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'AAAA-MM-DD',
                      prefixIcon: const Icon(Icons.event, size: 18),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                      isDense: true,
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _filtroEstado,
                    isExpanded: true,
                    isDense: true,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: opcionesEstado,
                    onChanged: (val) {
                      if (val == null) return;
                      setState(() => _filtroEstado = val);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: tema.primary,
                side: BorderSide(color: tema.primary),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _cargarDatosIniciales,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Actualizar', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ] else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: esEscritorio ? 240 : 280,
                  child: TextField(
                    controller: _busquedaCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Buscar paciente o cédula...',
                      prefixIcon: const Icon(Icons.search, size: 19),
                      isDense: true,
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                SizedBox(
                  width: 175,
                  child: TextField(
                    controller: _fechaFiltroCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'AAAA-MM-DD',
                      prefixIcon: const Icon(Icons.event, size: 18),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    initialValue: _filtroEstado,
                    isExpanded: true,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: opcionesEstado,
                    onChanged: (val) {
                      if (val == null) return;
                      setState(() => _filtroEstado = val);
                    },
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tema.primary,
                    side: BorderSide(color: tema.primary),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _cargarDatosIniciales,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Actualizar'),
                ),
              ],
            ),
          const SizedBox(height: 20),

          if (_cargando)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(36),
                child: CircularProgressIndicator(color: tema.primary),
              ),
            )
          else if (visibles.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: tema.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Text(
                'No hay citas registradas para los filtros seleccionados.',
                textAlign: TextAlign.center,
                style: TextStyle(color: tema.textSecondary, fontStyle: FontStyle.italic),
              ),
            )
          else if (esEscritorio)
            _construirTablaEscritorio(tema, visibles)
          else
            _construirTarjetasMovil(tema, visibles),

          const SizedBox(height: 14),
          Text(
            'Citas mostradas: ${visibles.length} de ${_citas.length}',
            style: TextStyle(fontSize: 13, color: tema.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _construirSliderDiasCalendario(AppThemeController tema) {
    final baseHoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final inicioRango = baseHoy.subtract(const Duration(days: _diasAnteriores));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Desliza los días • Toca uno para gestionar disponibilidad y cupos',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _leyendaColor(Colors.green.shade600, 'Día laboral'),
                  _leyendaColor(Colors.red.shade600, '< 30% ocupación'),
                  _leyendaColor(Colors.grey.shade500, 'No laboral'),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: tema.primary,
                      backgroundColor: tema.primary.withValues(alpha: 0.1),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _centrarCalendarioEnHoy(animado: true),
                    icon: const Icon(Icons.my_location_rounded, size: 14),
                    label: const Text('Centrar Hoy', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              IconButton(
                tooltip: 'Días anteriores',
                style: IconButton.styleFrom(
                  backgroundColor: tema.surface,
                  foregroundColor: tema.primary,
                  side: BorderSide(color: tema.borderSoft),
                  padding: const EdgeInsets.all(6),
                  minimumSize: const Size(34, 34),
                ),
                onPressed: () => _desplazarCalendarioPor(-(_anchoTarjetaDia + _margenTarjetaDia) * 2),
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    _ultimoAnchoCalendario = constraints.maxWidth;
                    if (!_calendarioCentradoInicial && _ultimoAnchoCalendario > 0) {
                      _calendarioCentradoInicial = true;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) _centrarCalendarioEnHoy(animado: false);
                      });
                    }

                    return ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(
                        scrollbars: true,
                        dragDevices: {
                          PointerDeviceKind.touch,
                          PointerDeviceKind.mouse,
                          PointerDeviceKind.trackpad,
                          PointerDeviceKind.stylus,
                          PointerDeviceKind.unknown,
                        },
                      ),
                      child: SingleChildScrollView(
                        controller: _calendarioScrollCtrl,
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: Row(
                          children: List.generate(_totalDiasCalendario, (i) {
                            final fecha = inicioRango.add(Duration(days: i));
                            final fechaIso = _formatearFechaIso(fecha);
                            final esHoy = fecha == baseHoy;
                            final seleccionadoParaEditar =
                                _diaEditando != null && _formatearFechaIso(_diaEditando!) == fechaIso;
                            final labora = _medicoLaboraEnFecha(fecha);
                            final esOrdenLlegada = _esOrdenLlegadaEnFecha(fecha);
                            final registradas = _citasRegistradasEnFecha(fecha);
                            final disponibles = _cuposDisponiblesEnFecha(fecha);
                            final ocupacion = _porcentajeOcupacionEnFecha(fecha);
                            final ocupacionPct = (ocupacion * 100).round();
                            final nombreDia = _diasEspCorto[fecha.weekday] ?? '';

                            Color colorEstadoDia;
                            Color fondoPill;
                            String etiquetaIndicador;

                            if (!labora) {
                              colorEstadoDia = Colors.grey.shade600;
                              fondoPill = Colors.grey.shade200;
                              etiquetaIndicador = 'Pausa';
                            } else if (ocupacion < 0.30) {
                              colorEstadoDia = Colors.red.shade700;
                              fondoPill = Colors.red.shade50;
                              etiquetaIndicador = '$ocupacionPct% ocup.';
                            } else if (ocupacion < 0.80) {
                              colorEstadoDia = Colors.green.shade700;
                              fondoPill = Colors.green.shade50;
                              etiquetaIndicador = '$ocupacionPct% ocup.';
                            } else {
                              colorEstadoDia = tema.primaryDark;
                              fondoPill = tema.primary.withValues(alpha: 0.12);
                              etiquetaIndicador = '$ocupacionPct% lleno';
                            }

                            return InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => _abrirEditorDia(fecha),
                              child: Container(
                                width: _anchoTarjetaDia,
                                margin: const EdgeInsets.only(right: _margenTarjetaDia),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: esHoy
                                      ? tema.primary.withValues(alpha: 0.06)
                                      : (!labora ? Colors.grey.shade100 : tema.surface),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: seleccionadoParaEditar || esHoy
                                        ? tema.primary
                                        : colorEstadoDia.withValues(alpha: 0.45),
                                    width: seleccionadoParaEditar || esHoy ? 2.2 : 1.2,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '$nombreDia ${_formatearFechaCorta(fecha)}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: esHoy ? tema.primaryDark : tema.textPrimary,
                                              ),
                                            ),
                                            if (esHoy) ...[
                                              const SizedBox(width: 5),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                decoration: BoxDecoration(
                                                  color: tema.primary,
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: const Text(
                                                  'HOY',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        Icon(Icons.edit_calendar_outlined, size: 15, color: colorEstadoDia),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: fondoPill,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            etiquetaIndicador,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: colorEstadoDia,
                                            ),
                                          ),
                                        ),
                                        if (labora && esOrdenLlegada) ...[
                                          const SizedBox(width: 4),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: tema.primary.withValues(alpha: 0.1),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              'Llegada',
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                                color: tema.primary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      '$registradas citas reg.',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: tema.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      labora ? '$disponibles cupos disp.' : '0 cupos disp.',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: labora && disponibles > 0
                                            ? Colors.green.shade700
                                            : tema.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: labora ? ocupacion : 0.0,
                                        minHeight: 5,
                                        backgroundColor: Colors.grey.shade200,
                                        valueColor: AlwaysStoppedAnimation(colorEstadoDia),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Días siguientes',
                style: IconButton.styleFrom(
                  backgroundColor: tema.surface,
                  foregroundColor: tema.primary,
                  side: BorderSide(color: tema.borderSoft),
                  padding: const EdgeInsets.all(6),
                  minimumSize: const Size(34, 34),
                ),
                onPressed: () => _desplazarCalendarioPor((_anchoTarjetaDia + _margenTarjetaDia) * 2),
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _leyendaColor(Color color, String texto) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(texto, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _construirPanelEdicionDiaYBloqueos(AppThemeController tema) {
    final dia = _diaEditando!;
    final esOrdenLlegada = _esOrdenLlegadaEnFecha(dia);
    final registradas = _citasRegistradasEnFecha(dia);
    final bloques = _bloquesBaseDelDia(dia);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.primary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Editar Día: ${_formatearFechaVisible(_formatearFechaIso(dia))}',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.primaryDark),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: tema.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        esOrdenLlegada ? 'Modalidad: Orden de Llegada' : 'Modalidad: Por Bloques',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: tema.primary),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => setState(() => _diaEditando = null),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Día laboral habilitado', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(_diaEditandoLabora
                ? (esOrdenLlegada
                    ? 'Disponible para recibir pacientes por orden de llegada.'
                    : 'Disponible para agendar citas en los bloques no bloqueados.')
                : 'Día bloqueado; no se admitirán nuevas citas en esta fecha.'),
            value: _diaEditandoLabora,
            activeTrackColor: tema.primary,
            onChanged: (val) => setState(() => _diaEditandoLabora = val),
          ),
          if (_diaEditandoLabora) ...[
            const SizedBox(height: 8),
            if (esOrdenLlegada) ...[
              Text(
                'Ajustar cantidad máxima de cupos para este día (Citas ya agendadas: $registradas):',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tema.textPrimary),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  IconButton.outlined(
                    onPressed: () {
                      final actual = int.tryParse(_cuposDiaEditCtrl.text.trim()) ?? _diaEditandoCuposMax;
                      if (actual > registradas) {
                        setState(() {
                          _diaEditandoCuposMax = actual - 1;
                          _cuposDiaEditCtrl.text = _diaEditandoCuposMax.toString();
                        });
                      }
                    },
                    icon: const Icon(Icons.remove),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: _cuposDiaEditCtrl,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Cupos día',
                        isDense: true,
                        filled: true,
                        fillColor: tema.surface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    onPressed: () {
                      final actual = int.tryParse(_cuposDiaEditCtrl.text.trim()) ?? _diaEditandoCuposMax;
                      setState(() {
                        _diaEditandoCuposMax = actual + 1;
                        _cuposDiaEditCtrl.text = _diaEditandoCuposMax.toString();
                      });
                    },
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ] else ...[
              Text(
                'Bloquear / desbloquear bloques del día (para que no agenden más):',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tema.textPrimary),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: bloques.map((hora) {
                  final bloqueado = _bloquesBloqueadosDia.contains(hora);
                  return FilterChip(
                    selected: bloqueado,
                    selectedColor: Colors.red.shade100,
                    checkmarkColor: Colors.red.shade800,
                    avatar: Icon(
                      bloqueado ? Icons.block : Icons.schedule,
                      size: 16,
                      color: bloqueado ? Colors.red.shade800 : tema.primary,
                    ),
                    label: Text(
                      bloqueado ? '$hora (Bloqueado)' : hora,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: bloqueado ? Colors.red.shade900 : tema.textPrimary,
                      ),
                    ),
                    onSelected: (sel) {
                      setState(() {
                        if (sel) {
                          _bloquesBloqueadosDia.add(hora);
                        } else {
                          _bloquesBloqueadosDia.remove(hora);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 170,
                    child: TextField(
                      controller: _nuevoBloqueoHoraCtrl,
                      decoration: InputDecoration(
                        hintText: 'Ej. 12:00',
                        labelText: 'Bloquear otra hora',
                        isDense: true,
                        filled: true,
                        fillColor: tema.surface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _agregarBloqueoManual,
                    icon: const Icon(Icons.add_circle_outline, size: 17),
                    label: const Text('Bloquear hora'),
                  ),
                ],
              ),
            ],
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _guardarEdicionDia,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('Guardar Cambios del Día', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              OutlinedButton(
                onPressed: () => setState(() => _diaEditando = null),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirBuscadorPacienteFormulario(AppThemeController tema, bool esEscritorio) {
    final listaPacientes = _pacientes
        .whereType<Map<String, dynamic>>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return SizedBox(
      width: esEscritorio ? 360 : double.infinity,
      child: Autocomplete<Map<String, dynamic>>(
        initialValue: TextEditingValue(text: _pacienteBusquedaFormCtrl.text),
        displayStringForOption: (p) => _etiquetaPaciente(p),
        optionsBuilder: (TextEditingValue textEditingValue) {
          final raw = textEditingValue.text.trim().toLowerCase();
          final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
          if (raw.isEmpty) {
            return listaPacientes.take(20);
          }
          return listaPacientes.where((p) {
            final nombre = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.toLowerCase();
            final ced = (p['cedula'] ?? '').toString().toLowerCase();
            final cedDigits = ced.replaceAll(RegExp(r'[^0-9]'), '');
            final wa = (p['whatsapp'] ?? p['telefono'] ?? '').toString().toLowerCase();
            return nombre.contains(raw) ||
                ced.contains(raw) ||
                wa.contains(raw) ||
                (digitsOnly.isNotEmpty && cedDigits.contains(digitsOnly));
          });
        },
        onSelected: (Map<String, dynamic> seleccionado) {
          final id = int.tryParse((seleccionado['user_id'] ?? seleccionado['id'] ?? '0').toString()) ?? 0;
          setState(() {
            _pacienteSeleccionadoId = id > 0 ? id : null;
            _pacienteBusquedaFormCtrl.text = _etiquetaPaciente(seleccionado);
          });
        },
        optionsViewBuilder: (context, onSelected, options) {
          return Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(10),
              color: tema.surface,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: 230,
                  maxWidth: esEscritorio ? 360 : MediaQuery.of(context).size.width - 72,
                ),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  shrinkWrap: true,
                  itemCount: options.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: tema.borderSoft),
                  itemBuilder: (ctx, index) {
                    final opt = options.elementAt(index);
                    final nombre = '${opt['nombre'] ?? ''} ${opt['apellido'] ?? ''}'.trim();
                    final tipoId = (opt['tipo_identificacion'] ?? 'V').toString().trim();
                    final ced = (opt['cedula'] ?? '').toString().trim();
                    final wa = (opt['whatsapp'] ?? opt['telefono'] ?? '').toString().trim();
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: tema.primary.withValues(alpha: 0.12),
                        child: Text(
                          (nombre.isNotEmpty ? nombre[0] : 'P').toUpperCase(),
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.primary),
                        ),
                      ),
                      title: Text(
                        nombre.isEmpty ? 'Paciente' : nombre,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: tema.textPrimary),
                      ),
                      subtitle: Text(
                        '${ced.isNotEmpty ? 'CI: $tipoId-$ced' : 'Sin CI'}${wa.isNotEmpty ? ' • WA: $wa' : ''}',
                        style: TextStyle(fontSize: 11.5, color: tema.textSecondary),
                      ),
                      onTap: () => onSelected(opt),
                    );
                  },
                ),
              ),
            ),
          );
        },
        fieldViewBuilder: (context, textController, focusNode, onFieldSubmitted) {
          if (_pacienteBusquedaFormCtrl.text.isNotEmpty && textController.text.isEmpty) {
            textController.text = _pacienteBusquedaFormCtrl.text;
          }
          return TextField(
            controller: textController,
            focusNode: focusNode,
            onChanged: (val) {
              _pacienteBusquedaFormCtrl.text = val;
              if (_pacienteSeleccionadoId != null) {
                final actual = _buscarPacientePorId(_pacienteSeleccionadoId!);
                if (actual != null && _etiquetaPaciente(actual) != val.trim()) {
                  setState(() => _pacienteSeleccionadoId = null);
                }
              }
            },
            decoration: InputDecoration(
              labelText: 'Paciente (Buscar por C.I., Nombre o WhatsApp) *',
              hintText: 'Escribe C.I. o nombre...',
              prefixIcon: Icon(Icons.badge_outlined, color: tema.primary, size: 20),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (textController.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Limpiar búsqueda',
                      icon: const Icon(Icons.clear, size: 17),
                      onPressed: () {
                        textController.clear();
                        _pacienteBusquedaFormCtrl.clear();
                        setState(() => _pacienteSeleccionadoId = null);
                      },
                    ),
                  IconButton(
                    tooltip: 'Registrar paciente nuevo por C.I.',
                    icon: Icon(Icons.person_add_alt_1, color: tema.primary, size: 20),
                    onPressed: () => _abrirModalRegistroRapidoPaciente(
                      consultaInicial: textController.text.trim(),
                    ),
                  ),
                ],
              ),
              filled: true,
              fillColor: tema.surface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        },
      ),
    );
  }

  Widget _construirSelectorServiciosActivos(AppThemeController tema, bool esEscritorio) {
    final activos = _serviciosActivos;
    if (activos.isEmpty) {
      return SizedBox(
        width: esEscritorio ? 270 : double.infinity,
        child: TextField(
          controller: _procedimientoCtrl,
          decoration: InputDecoration(
            labelText: 'Consulta / Procedimiento',
            filled: true,
            fillColor: tema.surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );
    }

    final totalUsd = _montoTotalServiciosSeleccionados;

    return Container(
      width: double.infinity,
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
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.medical_services_outlined, size: 17, color: tema.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Servicios / Procedimientos Activos (selecciona uno o varios) *',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: tema.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Total estimado: \$${totalUsd.toStringAsFixed(2)}',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: activos.map((serv) {
              final idServ = serv['id'] ?? serv['servicio_id'];
              final nombreServ = (serv['nombre'] ?? serv['servicio_nombre'] ?? serv['titulo'] ?? 'Servicio').toString();
              final precioRaw = serv['precio_usd'] ?? serv['precio'] ?? serv['monto'] ?? serv['tarifa'] ?? 0;
              final precio = double.tryParse(precioRaw.toString()) ?? 0.0;
              final estaSeleccionado = _serviciosSeleccionados.any(
                (item) => (item['id'] ?? item['servicio_id']) == idServ && nombreServ == (item['nombre'] ?? item['servicio_nombre'] ?? item['titulo'] ?? 'Servicio').toString(),
              );

              return FilterChip(
                selected: estaSeleccionado,
                selectedColor: tema.primary,
                checkmarkColor: Colors.white,
                backgroundColor: tema.background,
                side: BorderSide(
                  color: estaSeleccionado ? tema.primary : tema.borderSoft,
                ),
                label: Text(
                  precio > 0 ? '$nombreServ (\$${precio.toStringAsFixed(2)})' : nombreServ,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: estaSeleccionado ? Colors.white : tema.textPrimary,
                  ),
                ),
                onSelected: (sel) {
                  setState(() {
                    if (sel) {
                      _serviciosSeleccionados.add(serv);
                    } else {
                      _serviciosSeleccionados.removeWhere(
                        (item) =>
                            (item['id'] ?? item['servicio_id']) == idServ &&
                            (item['nombre'] ?? item['servicio_nombre'] ?? item['titulo'] ?? 'Servicio').toString() == nombreServ,
                      );
                    }
                  });
                },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _construirFormularioAgendarCita(AppThemeController tema, bool esEscritorio) {
    final diaHabilitado = _medicoLaboraEnFecha(_fechaNuevaCita);
    final esOrdenLlegada = _esOrdenLlegadaEnFecha(_fechaNuevaCita);
    final cuposLibres = _cuposDisponiblesEnFecha(_fechaNuevaCita);
    final cuposTotales = _cuposTotalesEnFecha(_fechaNuevaCita);
    final registradasHoy = _citasRegistradasEnFecha(_fechaNuevaCita);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.primary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Text(
                'Agendar Nueva Cita',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.primaryDark),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tema.primary,
                      side: BorderSide(color: tema.borderSoft),
                      backgroundColor: tema.surface,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _abrirModalRegistroRapidoPaciente(
                      consultaInicial: _pacienteBusquedaFormCtrl.text.trim(),
                    ),
                    icon: const Icon(Icons.person_add_alt_1, size: 16),
                    label: const Text('Nuevo Paciente (C.I.)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  ),
                  if (_pacientes.isEmpty)
                    TextButton.icon(
                      onPressed: () => widget.onNavegarModulo?.call(3),
                      icon: const Icon(Icons.groups_outlined, size: 17),
                      label: const Text('Ir a Mis Pacientes'),
                    ),
                ],
              ),
            ],
          ),
          const Divider(height: 22),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _construirBuscadorPacienteFormulario(tema, esEscritorio),
              SizedBox(
                width: esEscritorio ? 210 : double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: tema.surface,
                    foregroundColor: tema.textPrimary,
                    side: BorderSide(color: tema.primary.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _seleccionarFechaNuevaCita,
                  icon: Icon(Icons.calendar_today, size: 17, color: tema.primary),
                  label: Text(
                    'Fecha: ${_formatearFechaIso(_fechaNuevaCita)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              if (_cargandoHorarios)
                const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
              else if (!diaHabilitado)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.red.shade300),
                  ),
                  child: Text(
                    'Día no laboral · Selecciona otra fecha',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.red.shade800),
                  ),
                )
              else if (esOrdenLlegada)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: cuposLibres > 0 ? tema.surface : Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: cuposLibres > 0 ? tema.borderSoft : Colors.red.shade300),
                  ),
                  child: Text(
                    cuposLibres > 0
                        ? 'Orden de llegada • Turno #${registradasHoy + 1} ($cuposLibres de $cuposTotales disp.)'
                        : 'Cupos agotados ($cuposTotales/$cuposTotales)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: cuposLibres > 0 ? tema.primary : Colors.red.shade800,
                    ),
                  ),
                )
              else if (_bloquesDisponibles.isNotEmpty)
                SizedBox(
                  width: esEscritorio ? 195 : double.infinity,
                  child: DropdownButtonFormField<String>(
                    initialValue: _bloqueSeleccionado,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Horario (${_bloquesDisponibles.length} disp.) *',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: _bloquesDisponibles
                        .map((b) => DropdownMenuItem<String>(value: b.toString(), child: Text(b.toString())))
                        .toList(),
                    onChanged: (val) {
                      setState(() {
                        _bloqueSeleccionado = val;
                        if (val != null) _horaManualCtrl.text = val;
                      });
                    },
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.orange.shade300),
                  ),
                  child: Text(
                    'Sin horarios disponibles en este día',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.orange.shade900),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          _construirSelectorServiciosActivos(tema, esEscritorio),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: (_guardandoCita || !diaHabilitado || cuposLibres <= 0 || (!esOrdenLlegada && _bloquesDisponibles.isEmpty))
                    ? null
                    : _guardarNuevaCita,
                icon: _guardandoCita
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.check_circle_outline, size: 18),
                label: Text(_guardandoCita ? 'Guardando...' : 'Confirmar Cita', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => setState(() => _mostrarFormularioCita = false),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirTablaEscritorio(AppThemeController tema, List<dynamic> citas) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tema.borderSoft),
      ),
      clipBehavior: Clip.antiAlias,
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(1.05),
          1: FlexColumnWidth(0.75),
          2: FlexColumnWidth(1.65),
          3: FlexColumnWidth(1.2),
          4: FlexColumnWidth(1.5),
          5: FlexColumnWidth(0.9),
          6: FlexColumnWidth(1.45),
          7: FlexColumnWidth(1.55),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: BoxDecoration(color: tema.background),
            children: const [
              Padding(padding: EdgeInsets.all(12), child: Text('Fecha', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Hora', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Paciente', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Whatsapp', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Procedimiento', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Monto (\$)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Estatus', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              Padding(padding: EdgeInsets.all(12), child: Text('Acción', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
            ],
          ),
          ...citas.map((raw) {
            final cita = Map<String, dynamic>.from(raw as Map);
            final estado = _normalizarEstado(cita['estado_cita'] ?? cita['estado']);
            final colorEst = _colorEstado(estado, tema);
            final esCompletada = estado.toLowerCase() == 'completada';
            final esCancelada = estado.toLowerCase() == 'cancelada';
            final nombrePac = '${cita['paciente_nombre'] ?? cita['nombre'] ?? ''} ${cita['paciente_apellido'] ?? cita['apellido'] ?? ''}'.trim();
            final cedula = (cita['cedula'] ?? '').toString();
            final whatsapp = _obtenerWhatsappPaciente(cita);
            final monto = _formatearMontoUsd(cita);
            final procedimientoTexto = _obtenerTextoProcedimientoCita(cita);

            return TableRow(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: tema.borderSoft))),
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_formatearFechaVisible(cita['fecha_cita']), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_formatearHoraSinSegundos(cita['hora_cita']), style: const TextStyle(fontSize: 13)),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(nombrePac.isEmpty ? 'Paciente #${cita['paciente_id'] ?? ''}' : nombrePac, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      if (cedula.isNotEmpty) Text('CI: $cedula', style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(whatsapp, style: const TextStyle(fontSize: 13)),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(procedimientoTexto, style: const TextStyle(fontSize: 13)),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(monto, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.primary)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _construirSelectorEstatusCita(cita, estado, colorEst),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      IconButton(
                        tooltip: 'Ver Datos Personales',
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        padding: const EdgeInsets.all(6),
                        style: IconButton.styleFrom(
                          backgroundColor: tema.background,
                          foregroundColor: tema.primary,
                          side: BorderSide(color: tema.borderSoft),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                        ),
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        onPressed: () => _mostrarModalDatosPaciente(cita),
                      ),
                      if (!esCompletada) ...[
                        IconButton(
                          tooltip: 'Modificar / Reprogramar Cita',
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          padding: const EdgeInsets.all(6),
                          style: IconButton.styleFrom(
                            backgroundColor: tema.background,
                            foregroundColor: Colors.amber.shade900,
                            side: BorderSide(color: Colors.amber.shade300),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          onPressed: () => _abrirModalEditarCita(cita),
                        ),
                        if (!esCancelada)
                          IconButton(
                            tooltip: 'Eliminar / Cancelar Cita',
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            padding: const EdgeInsets.all(6),
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.red.shade50,
                              foregroundColor: Colors.red.shade700,
                              side: BorderSide(color: Colors.red.shade200),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                            ),
                            icon: const Icon(Icons.delete_outline, size: 16),
                            onPressed: () => _confirmarEliminarCita(cita),
                          ),
                        if (!esCancelada)
                          IconButton(
                            tooltip: 'Abrir Historia Médica',
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            padding: const EdgeInsets.all(6),
                            style: IconButton.styleFrom(
                              backgroundColor: tema.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                            ),
                            icon: const Icon(Icons.assignment_outlined, size: 16),
                            onPressed: () => _abrirHistoriaDesdeCita(cita),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _construirTarjetasMovil(AppThemeController tema, List<dynamic> citas) {
    return Column(
      children: citas.map((raw) {
        final cita = Map<String, dynamic>.from(raw as Map);
        final estado = _normalizarEstado(cita['estado_cita'] ?? cita['estado']);
        final colorEst = _colorEstado(estado, tema);
        final esCompletada = estado.toLowerCase() == 'completada';
        final esCancelada = estado.toLowerCase() == 'cancelada';
        final nombrePac = '${cita['paciente_nombre'] ?? cita['nombre'] ?? ''} ${cita['paciente_apellido'] ?? cita['apellido'] ?? ''}'.trim();
        final whatsapp = _obtenerWhatsappPaciente(cita);
        final monto = _formatearMontoUsd(cita);
        final procedimientoTexto = _obtenerTextoProcedimientoCita(cita);

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tema.background,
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
                      nombrePac.isEmpty ? 'Paciente #${cita['paciente_id'] ?? ''}' : nombrePac,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _construirSelectorEstatusCita(cita, estado, colorEst),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${_formatearFechaVisible(cita['fecha_cita'])} • ${_formatearHoraSinSegundos(cita['hora_cita'])} • $procedimientoTexto',
                style: TextStyle(fontSize: 13, color: tema.textSecondary),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('WhatsApp: $whatsapp', style: TextStyle(fontSize: 12.5, color: tema.textSecondary)),
                  Text('Monto: $monto', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.primary)),
                ],
              ),
              const Divider(height: 18),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tema.primary,
                      side: BorderSide(color: tema.borderSoft),
                      backgroundColor: tema.surface,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _mostrarModalDatosPaciente(cita),
                    icon: const Icon(Icons.visibility_outlined, size: 17),
                    label: const Text('Datos', style: TextStyle(fontSize: 12.5)),
                  ),
                  if (!esCompletada) ...[
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.amber.shade900,
                        side: BorderSide(color: Colors.amber.shade300),
                        backgroundColor: tema.surface,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _abrirModalEditarCita(cita),
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('Modificar', style: TextStyle(fontSize: 12.5)),
                    ),
                    if (!esCancelada)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade700,
                          side: BorderSide(color: Colors.red.shade200),
                          backgroundColor: Colors.red.shade50,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () => _confirmarEliminarCita(cita),
                        icon: const Icon(Icons.delete_outline, size: 17),
                        label: const Text('Eliminar', style: TextStyle(fontSize: 12.5)),
                      ),
                    if (!esCancelada)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: tema.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () => _abrirHistoriaDesdeCita(cita),
                        icon: const Icon(Icons.assignment_outlined, size: 17),
                        label: const Text('Historia Médica', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                      ),
                  ],
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}