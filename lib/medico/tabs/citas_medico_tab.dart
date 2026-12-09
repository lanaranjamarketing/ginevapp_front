import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';
import 'citas/citas_agendar_y_modales.dart';
import 'citas/citas_calendario_slider.dart';
import 'citas/citas_helpers.dart';
import 'citas/citas_tabla_view.dart';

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
  State createState() => _CitasMedicoTabState();
}

class _CitasMedicoTabState extends State<CitasMedicoTab> {
  final TextEditingController _busquedaCtrl = TextEditingController();
  final TextEditingController _pacienteBusquedaFormCtrl =
      TextEditingController();
  final TextEditingController _procedimientoCtrl = TextEditingController();
  final TextEditingController _cuposDiaEditCtrl = TextEditingController();
  final TextEditingController _nuevoBloqueoHoraCtrl = TextEditingController();

  bool _cargando = true;
  bool _modoOffline = false;
  String? _ultimaActualizacion;
  int _pendientesSync = 0;

  List<Map<String, dynamic>> _citas = [];
  List<Map<String, dynamic>> _pacientes = [];
  List<Map<String, dynamic>> _servicios = [];
  List<Map<String, dynamic>> _calendarios = [];
  Map<String, dynamic> _ajustesMedico = {};

  RangoPeriodoCitas _rangoSeleccionado = RangoPeriodoCitas.proximoDiaLaboral;
  DateTime? _fechaEspecifica;
  String _filtroEstatus = 'proximas';

  bool _mostrarFormAgendar = false;
  int? _pacienteSeleccionadoId;
  DateTime _fechaNuevaCita = DateTime.now();
  bool _cargandoHorarios = false;
  bool _guardandoCita = false;
  List<String> _bloquesDisponibles = [];
  String? _bloqueSeleccionado;
  List<Map<String, dynamic>> _serviciosSeleccionados = [];

  DateTime? _diaEditando;
  bool _diaEditandoLabora = true;
  int _diaEditandoCuposMax = 10;
  Set<String> _bloquesBloqueadosDia = <String>{};

  int get _medicoId =>
      int.tryParse(
        (widget.usuario['medico_id'] ??
                widget.usuario['user_id'] ??
                widget.usuario['id'] ??
                0)
            .toString(),
      ) ??
      0;

  List<Map<String, dynamic>> _aListaMapas(List<dynamic> src) =>
      src.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  List<String> _aListaStrings(List<dynamic> src) =>
      src.map((e) => e.toString()).toList();

  String _nombreDeServicio(Map s) => (s['nombre_servicio'] ??
          s['nombre'] ??
          s['servicio_nombre'] ??
          s['titulo'] ??
          '')
      .toString()
      .trim();

  double _precioDeServicio(Map s) {
    final raw =
        s['precio_usd'] ?? s['precio'] ?? s['monto'] ?? s['tarifa'] ?? 0;
    return double.tryParse(raw.toString()) ?? 0.0;
  }

  Map<String, dynamic> _normalizarServicio(Map raw) {
    final s = Map<String, dynamic>.from(raw);
    final nom = _nombreDeServicio(s);
    final precio = _precioDeServicio(s);
    if (nom.isNotEmpty) {
      s['nombre'] = nom;
      s['nombre_servicio'] = nom;
      s['servicio_nombre'] = nom;
    }
    s['precio'] = precio;
    s['precio_usd'] = precio;
    return s;
  }

  String _resolverProcedimientoCita(
      Map<String, dynamic> cita, List<Map<String, dynamic>> servList) {
    final base =
        CitasHelpers.obtenerTextoProcedimientoCita(cita, servList).trim();
    final esGenerico = base.isEmpty ||
        base.toLowerCase() == 'servicio' ||
        base.toLowerCase() == 'servicios' ||
        base.toLowerCase() == 'consulta médica' ||
        base.toLowerCase() == 'consulta medica';

    if (!esGenerico) return base;

    // 1. Buscar en listas embebidas de la cita
    final embebidos =
        cita['servicios'] ?? cita['servicios_detalle'] ?? cita['items'];
    if (embebidos is List && embebidos.isNotEmpty) {
      final nombres = embebidos
          .map((e) => e is Map ? _nombreDeServicio(e) : e.toString().trim())
          .where((n) => n.isNotEmpty && n.toLowerCase() != 'servicio')
          .toList();
      if (nombres.isNotEmpty) return nombres.join(' + ');
    }

    // 2. Buscar por IDs (servicios_ids / servicio_id)
    final ids = <String>[];
    final rawIds = cita['servicios_ids'];
    if (rawIds is List) {
      ids.addAll(rawIds.map((e) => e.toString().trim()));
    } else if (rawIds is String && rawIds.trim().isNotEmpty) {
      final limpio =
          rawIds.replaceAll('[', '').replaceAll(']', '').replaceAll('"', '');
      ids.addAll(
          limpio.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty));
    }
    final singleId = (cita['servicio_id'] ?? '').toString().trim();
    if (singleId.isNotEmpty && singleId != '0' && !ids.contains(singleId)) {
      ids.add(singleId);
    }

    if (ids.isNotEmpty && servList.isNotEmpty) {
      final encontrados = <String>[];
      for (final id in ids) {
        for (final s in servList) {
          final sid = (s['id'] ?? s['servicio_id'] ?? '').toString().trim();
          if (sid == id) {
            final nom = _nombreDeServicio(s);
            if (nom.isNotEmpty) encontrados.add(nom);
            break;
          }
        }
      }
      if (encontrados.isNotEmpty) return encontrados.join(' + ');
    }

    // 3. Respaldo por coincidencia exacta de monto USD cuando el backend guardó "Servicio"
    final montoCita = double.tryParse(
            (cita['total_usd'] ?? cita['monto_usd'] ?? cita['monto'] ?? 0)
                .toString()) ??
        0.0;
    if (montoCita > 0 && servList.isNotEmpty) {
      final coincidencias = servList.where((s) {
        final p = _precioDeServicio(s);
        return p > 0 && (p - montoCita).abs() < 0.01;
      }).toList();
      if (coincidencias.length == 1) {
        final nom = _nombreDeServicio(coincidencias.first);
        if (nom.isNotEmpty) return nom;
      }
    }

    return base.isNotEmpty ? base : 'Consulta Médica';
  }

  List<Map<String, dynamic>> get _citasEnriquecidas {
    final servNorm = _servicios.map(_normalizarServicio).toList();
    return _citas.map((raw) {
      final c = Map<String, dynamic>.from(raw);
      final procReal = _resolverProcedimientoCita(c, servNorm);
      c['procedimiento'] = procReal;
      c['servicio_nombre'] = procReal;
      return c;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    OfflineSyncService.instance.addListener(_onSyncCambio);
    _inicializarDatos().then((_) {
      if (!mounted) return;
      final proxima = _proximaFechaHabilitada(DateTime.now());
      setState(() {
        _fechaNuevaCita = proxima;
        if (widget.abrirAgendarInicial) _mostrarFormAgendar = true;
      });
      if (widget.abrirAgendarInicial) _cargarHorariosParaFecha(proxima);
    });
  }

  @override
  void dispose() {
    OfflineSyncService.instance.removeListener(_onSyncCambio);
    _busquedaCtrl.dispose();
    _pacienteBusquedaFormCtrl.dispose();
    _procedimientoCtrl.dispose();
    _cuposDiaEditCtrl.dispose();
    _nuevoBloqueoHoraCtrl.dispose();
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
    setState(
        () => _pendientesSync = OfflineSyncService.instance.pendientesCount);
  }

  void _notificar(String msg, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            esError ? Colors.red.shade700 : AppThemeController.instance.primary,
      ),
    );
  }

  Future<void> _inicializarDatos() async {
    setState(() => _cargando = true);
    if (_medicoId > 0) await _cargarDesdeCacheLocal();

    final online =
        kIsWeb || await ConnectivityService.instance.verificarConexionReal();
    if (online && _medicoId > 0) {
      await _sincronizarDesdeServidor();
    } else if (mounted) {
      setState(() {
        _modoOffline = !online;
        _cargando = false;
      });
    }
  }

  Future<void> _guardarCacheLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'cache_citas_tab_$_medicoId',
        jsonEncode({
          'citas': _citas,
          'pacientes': _pacientes,
          'servicios': _servicios,
          'calendarios': _calendarios,
          'ajustes': _ajustesMedico,
          'ultima_actualizacion': _ultimaActualizacion,
        }),
      );
    } catch (_) {}
  }

  Future<void> _cargarDesdeCacheLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('cache_citas_tab_$_medicoId');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map || !mounted) return;

      setState(() {
        if (decoded['citas'] is List) {
          _citas = _aListaMapas(decoded['citas'] as List);
        }
        if (decoded['pacientes'] is List) {
          _pacientes = _aListaMapas(decoded['pacientes'] as List);
        }
        if (decoded['servicios'] is List) {
          _servicios = _aListaMapas(decoded['servicios'] as List)
              .map(_normalizarServicio)
              .toList();
        }
        if (decoded['calendarios'] is List) {
          _calendarios = _aListaMapas(decoded['calendarios'] as List);
        }
        if (decoded['ajustes'] is Map) {
          _ajustesMedico = Map<String, dynamic>.from(decoded['ajustes'] as Map);
        }
        _ultimaActualizacion = decoded['ultima_actualizacion']?.toString();
        _pendientesSync =
            kIsWeb ? 0 : OfflineSyncService.instance.pendientesCount;
        if (_citas.isNotEmpty) _cargando = false;
      });
    } catch (_) {}
  }

  Future<void> _sincronizarDesdeServidor() async {
    try {
      final resultados = await Future.wait([
        ApiService.obtenerCitasMedico(medicoId: _medicoId),
        ApiService.obtenerPacientesMedico(medicoId: _medicoId),
        ApiService.obtenerServiciosMedico(_medicoId),
        ApiService.obtenerAjustesMedico(_medicoId),
        ApiService.obtenerCalendariosMedico(_medicoId),
      ]);

      final nuevasCitas = _extraerLista(resultados[0], ['citas', 'data']);
      final nuevosPacientes =
          _extraerLista(resultados[1], ['pacientes', 'data']);
      final nuevosServicios =
          _extraerLista(resultados[2], ['servicios', 'data'])
              .map(_normalizarServicio)
              .toList();
      final nuevosCalendarios =
          _extraerLista(resultados[4], ['calendarios', 'data']);

      Map<String, dynamic> nuevosAjustes =
          Map<String, dynamic>.from(_ajustesMedico);
      final resAjustes = resultados[3];
      if (resAjustes is Map) {
        nuevosAjustes = resAjustes['data'] is Map
            ? Map<String, dynamic>.from(resAjustes['data'] as Map)
            : Map<String, dynamic>.from(resAjustes);
      }

      if (nuevosCalendarios.isEmpty) {
        final embebidos = nuevosAjustes['calendarios'];
        if (embebidos is List) {
          nuevosCalendarios.addAll(_aListaMapas(embebidos));
        }
      }

      final ahoraStr = DateFormat('dd/MM/yyyy hh:mm a').format(DateTime.now());
      if (!mounted) return;
      setState(() {
        _citas = nuevasCitas;
        if (nuevosPacientes.isNotEmpty) _pacientes = nuevosPacientes;
        if (nuevosServicios.isNotEmpty) _servicios = nuevosServicios;
        _calendarios = nuevosCalendarios;
        _ajustesMedico = nuevosAjustes;
        _modoOffline = false;
        _ultimaActualizacion = ahoraStr;
        _pendientesSync =
            kIsWeb ? 0 : OfflineSyncService.instance.pendientesCount;
        _cargando = false;
      });
      await _guardarCacheLocal();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _modoOffline = true;
        _cargando = false;
      });
    }
  }

  List<Map<String, dynamic>> _extraerLista(dynamic res, List<String> keys) {
    if (res is List) {
      return res
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (res is Map) {
      for (final k in keys) {
        if (res[k] is List) {
          return (res[k] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
      if (res['data'] is Map) {
        final d = res['data'] as Map;
        for (final k in keys) {
          if (d[k] is List) {
            return (d[k] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
        }
      }
    }
    return [];
  }

  List<Map<String, dynamic>> get _serviciosActivosMedico {
    final activos = <Map<String, dynamic>>[];
    for (final raw in _servicios) {
      final s = _normalizarServicio(raw);
      final est = (s['activo'] ?? s['estado'] ?? 'activo')
          .toString()
          .trim()
          .toLowerCase();
      if (est == '0' || est == 'false' || est == 'inactivo') continue;
      if (_nombreDeServicio(s).isNotEmpty) {
        activos.add(s);
      }
    }
    return activos;
  }

  String _primerNombreYApellido(Map<String, dynamic> cita) {
    final datos =
        CitasHelpers.obtenerDatosPacienteDeCita(cita, _aListaMapas(_pacientes));
    final rawNom =
        (datos['paciente_nombre'] ?? datos['nombre'] ?? datos['nombres'] ?? '')
            .toString()
            .trim();
    final rawApe = (datos['paciente_apellido'] ??
            datos['apellido'] ??
            datos['apellidos'] ??
            '')
        .toString()
        .trim();

    if (rawNom.isNotEmpty && rawApe.isNotEmpty) {
      return '${rawNom.split(RegExp(r'\s+')).first} ${rawApe.split(RegExp(r'\s+')).first}'
          .trim();
    }
    if (rawNom.isNotEmpty) {
      final partes =
          rawNom.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
      return partes.length >= 2 ? '${partes[0]} ${partes[1]}' : partes.first;
    }
    return 'Paciente #${cita['paciente_id'] ?? ''}';
  }

  String _etiquetaPacienteAutocomplete(Map<String, dynamic> p) {
    final nom = (p['nombre'] ?? p['nombres'] ?? '')
        .toString()
        .trim()
        .split(RegExp(r'\s+'))
        .first;
    final ape = (p['apellido'] ?? p['apellidos'] ?? '')
        .toString()
        .trim()
        .split(RegExp(r'\s+'))
        .first;
    final completo = '$nom $ape'.trim();
    final tipo = (p['tipo_identificacion'] ?? 'V').toString().trim();
    final ced = (p['cedula'] ?? '').toString().trim();
    return ced.isNotEmpty
        ? '$completo ($tipo-$ced)'
        : (completo.isEmpty ? 'Paciente' : completo);
  }

  Map<String, dynamic>? _buscarPacientePorId(int id) {
    for (final raw in _pacientes) {
      final pid = int.tryParse(
              (raw['user_id'] ?? raw['paciente_id'] ?? raw['id'] ?? '0')
                  .toString()) ??
          0;
      if (pid == id) return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  List<Map<String, dynamic>> get _calendariosActivos {
    final activos = <Map<String, dynamic>>[];
    for (final raw in _calendarios) {
      final cal = Map<String, dynamic>.from(raw);
      final est = (cal['estado'] ?? 'activo').toString().toLowerCase();
      if (est != 'inactivo' && est != '0' && est != 'false') {
        activos.add(cal);
      }
    }
    return activos;
  }

  Map<String, dynamic>? _configuracionCalendarioParaFecha(DateTime fecha) {
    final cals = _calendariosActivos;
    if (cals.isEmpty) return null;

    final en = (CitasHelpers.diasInglesFull[fecha.weekday] ?? '').toLowerCase();
    final es = (CitasHelpers.diasEspCorto[fecha.weekday] ?? '')
        .toLowerCase()
        .replaceAll('é', 'e')
        .replaceAll('á', 'a');
    final numStr = fecha.weekday.toString();

    for (final cal in cals) {
      dynamic rawDias = cal['dias_config'] ??
          cal['dias_semana'] ??
          cal['horario_semanal'] ??
          cal['horarios'];
      if (rawDias is String && rawDias.trim().startsWith('{')) {
        try {
          rawDias = jsonDecode(rawDias);
        } catch (_) {}
      }
      if (rawDias is! Map) continue;

      for (final entry in rawDias.entries) {
        final k = entry.key
            .toString()
            .toLowerCase()
            .trim()
            .replaceAll('é', 'e')
            .replaceAll('á', 'a');
        if ((k == en || k.startsWith(es) || k == numStr) &&
            entry.value is Map) {
          final conf = Map<String, dynamic>.from(entry.value as Map);
          if (conf.containsKey('activo') &&
              (conf['activo'] == false ||
                  conf['activo'] == 0 ||
                  conf['activo'].toString().toLowerCase() == 'false')) {
            continue;
          }
          if (conf.containsKey('labora') &&
              (conf['labora'] == false ||
                  conf['labora'] == 0 ||
                  conf['labora'].toString().toLowerCase() == 'false')) {
            continue;
          }
          conf['duracion_bloque'] = conf['duracion_bloque'] ??
              conf['duracion_cita'] ??
              cal['duracion_bloque'] ??
              cal['duracion_cita'] ??
              30;
          conf['cupos_por_bloque'] =
              conf['cupos_por_bloque'] ?? cal['cupos_por_bloque'] ?? 1;
          conf['cupos_dia'] =
              conf['cupos_dia'] ?? conf['cupos_max'] ?? cal['cupos_dia'] ?? 10;
          conf['calendario_id'] = cal['id'] ?? cal['calendario_id'];
          return conf;
        }
      }
    }
    return null;
  }

  Map<String, dynamic> get _diasSemanaConfig {
    final raw = _ajustesMedico['dias_semana'] ??
        _ajustesMedico['horario_semanal'] ??
        _ajustesMedico['dias_config'] ??
        _ajustesMedico['horarios'];
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    if (raw is String && raw.trim().startsWith('{')) {
      try {
        final d = jsonDecode(raw);
        if (d is Map) return d.map((k, v) => MapEntry(k.toString(), v));
      } catch (_) {}
    }
    return {};
  }

  Map<String, dynamic> get _excepcionesFechas {
    final raw = _ajustesMedico['excepciones_fechas'] ??
        _ajustesMedico['dias_especiales'] ??
        _ajustesMedico['fechas_bloqueadas'];
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    if (raw is String && raw.trim().startsWith('{')) {
      try {
        final d = jsonDecode(raw);
        if (d is Map) return d.map((k, v) => MapEntry(k.toString(), v));
      } catch (_) {}
    }
    return {};
  }

  Map<String, dynamic>? _configDiaSemana(DateTime fecha) {
    final deCal = _configuracionCalendarioParaFecha(fecha);
    if (deCal != null) return deCal;

    final cfg = _diasSemanaConfig;
    if (cfg.isEmpty) return null;
    final en = (CitasHelpers.diasInglesFull[fecha.weekday] ?? '').toLowerCase();
    final es = (CitasHelpers.diasEspCorto[fecha.weekday] ?? '')
        .toLowerCase()
        .replaceAll('é', 'e')
        .replaceAll('á', 'a');
    final numStr = fecha.weekday.toString();

    for (final entry in cfg.entries) {
      final k = entry.key
          .toLowerCase()
          .trim()
          .replaceAll('é', 'e')
          .replaceAll('á', 'a');
      if ((k == en || k.startsWith(es) || k == numStr) && entry.value is Map) {
        return Map<String, dynamic>.from(entry.value as Map);
      }
    }
    return null;
  }

  Map<String, dynamic>? _excepcionParaFecha(DateTime fecha) {
    final iso = CitasHelpers.formatearFechaIso(fecha);
    final exc = _excepcionesFechas;
    return exc[iso] is Map ? Map<String, dynamic>.from(exc[iso] as Map) : null;
  }

  bool _medicoLaboraEnFecha(DateTime fecha) {
    final exc = _excepcionParaFecha(fecha);
    if (exc != null && exc.containsKey('labora')) {
      return exc['labora'] == true || exc['labora'] == 1;
    }
    if (exc != null && exc.containsKey('activo')) {
      return exc['activo'] == true || exc['activo'] == 1;
    }

    if (_calendariosActivos.isNotEmpty) {
      return _configuracionCalendarioParaFecha(fecha) != null;
    }

    final cfg = _configDiaSemana(fecha);
    if (cfg != null) {
      return cfg['activo'] == true ||
          cfg['activo'] == 1 ||
          cfg['labora'] == true;
    }
    return _diasSemanaConfig.isEmpty ? fecha.weekday != DateTime.sunday : false;
  }

  bool _esOrdenLlegadaEnFecha(DateTime fecha) {
    final exc = _excepcionParaFecha(fecha);
    if (exc != null && exc['modalidad'] != null) {
      return exc['modalidad'].toString().toLowerCase().contains('llegada');
    }
    final cfg = _configDiaSemana(fecha);
    final modCfg =
        (cfg?['modalidad'] ?? _ajustesMedico['modalidad_agenda'] ?? '')
            .toString()
            .toLowerCase();
    return modCfg.contains('llegada');
  }

  List<String> _bloquesBaseDelDia(DateTime fecha) {
    final cfg = _configDiaSemana(fecha);
    final inicioStr =
        (cfg?['hora_inicio'] ?? _ajustesMedico['hora_inicio'] ?? '08:00')
            .toString();
    final finStr =
        (cfg?['hora_fin'] ?? _ajustesMedico['hora_fin'] ?? '17:00').toString();
    final duracionMin = int.tryParse((cfg?['duracion_bloque'] ??
                cfg?['duracion_cita'] ??
                _ajustesMedico['duracion_cita'] ??
                '30')
            .toString()) ??
        30;

    int aMinutos(String hhmm) {
      final p = hhmm.split(':');
      return (int.tryParse(p[0]) ?? 8) * 60 +
          (p.length > 1 ? (int.tryParse(p[1]) ?? 0) : 0);
    }

    final ini = aMinutos(inicioStr);
    final fin = aMinutos(finStr);
    final paso = duracionMin > 0 ? duracionMin : 30;
    final bloques = <String>[];
    for (int t = ini; t < fin; t += paso) {
      bloques.add(
          '${(t ~/ 60).toString().padLeft(2, '0')}:${(t % 60).toString().padLeft(2, '0')}');
    }
    final exc = _excepcionParaFecha(fecha);
    if (exc != null && exc['bloques_bloqueados'] is List) {
      for (final b in (exc['bloques_bloqueados'] as List)) {
        final h = CitasHelpers.formatearHoraSinSegundos(b);
        if (h != '-' && !bloques.contains(h)) bloques.add(h);
      }
    }
    bloques.sort();
    return bloques;
  }

  int _citasRegistradasEnFecha(DateTime fecha) {
    final iso = CitasHelpers.formatearFechaIso(fecha);
    int total = 0;
    for (final raw in _citas) {
      final f = (raw['fecha_cita'] ?? '').toString().trim().split(' ').first;
      if (f != iso) continue;
      final est =
          CitasHelpers.normalizarEstado(raw['estado_cita'] ?? raw['estado'])
              .toLowerCase();
      if (est != 'cancelada' && est != 'no asistió' && est != 'no asistio') {
        total++;
      }
    }
    return total;
  }

  int _cuposTotalesEnFecha(DateTime fecha) {
    if (!_medicoLaboraEnFecha(fecha)) return 0;
    final exc = _excepcionParaFecha(fecha);
    final cfg = _configDiaSemana(fecha);

    if (_esOrdenLlegadaEnFecha(fecha)) {
      if (exc != null && exc['cupos_max'] != null) {
        return int.tryParse(exc['cupos_max'].toString()) ?? 10;
      }
      return int.tryParse((cfg?['cupos_dia'] ??
                  cfg?['cupos_max'] ??
                  _ajustesMedico['cupos_dia'] ??
                  '10')
              .toString()) ??
          10;
    }

    final base = _bloquesBaseDelDia(fecha);
    final bloqueados = <String>{};
    if (exc != null && exc['bloques_bloqueados'] is List) {
      for (final b in (exc['bloques_bloqueados'] as List)) {
        bloqueados.add(CitasHelpers.formatearHoraSinSegundos(b));
      }
    }
    final cuposPorBloque =
        int.tryParse((cfg?['cupos_por_bloque'] ?? '1').toString()) ?? 1;
    final libres = base.where((h) => !bloqueados.contains(h)).length;
    final total = libres * (cuposPorBloque > 0 ? cuposPorBloque : 1);
    return total > 0 ? total : 0;
  }

  int _cuposDisponiblesEnFecha(DateTime fecha) {
    final disp = _cuposTotalesEnFecha(fecha) - _citasRegistradasEnFecha(fecha);
    return disp > 0 ? disp : 0;
  }

  double _porcentajeOcupacionEnFecha(DateTime fecha) {
    final totales = _cuposTotalesEnFecha(fecha);
    return totales <= 0
        ? 0.0
        : (_citasRegistradasEnFecha(fecha) / totales).clamp(0.0, 1.0);
  }

  bool _fechaEsAgendable(DateTime fecha) {
    final solo = DateTime(fecha.year, fecha.month, fecha.day);
    final hoy =
        DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    return !solo.isBefore(hoy) &&
        _medicoLaboraEnFecha(solo) &&
        _cuposDisponiblesEnFecha(solo) > 0;
  }

  DateTime _proximaFechaHabilitada(DateTime desde) {
    final base = DateTime(desde.year, desde.month, desde.day);
    for (int i = 0; i < 90; i++) {
      final cand = base.add(Duration(days: i));
      if (_fechaEsAgendable(cand)) return cand;
    }
    return base;
  }

  DateTime _calcularProximoDiaLaboralConCitas() {
    final hoy =
        DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final candidatas = <DateTime>[];
    for (final raw in _citas) {
      final est =
          CitasHelpers.normalizarEstado(raw['estado_cita'] ?? raw['estado']);
      if (CitasHelpers.esCitaCerradaOFinalizada(est)) continue;
      final dt = DateTime.tryParse(
          (raw['fecha_cita'] ?? '').toString().trim().split(' ').first);
      if (dt != null) {
        final solo = DateTime(dt.year, dt.month, dt.day);
        if (!solo.isBefore(hoy)) candidatas.add(solo);
      }
    }
    if (candidatas.isNotEmpty) {
      candidatas.sort((a, b) => a.compareTo(b));
      return candidatas.first;
    }
    return _proximaFechaHabilitada(hoy);
  }

  Future<List<String>> _obtenerBloquesDisponibles(DateTime fecha,
      {int? excluirCitaId}) async {
    if (!_medicoLaboraEnFecha(fecha) || _esOrdenLlegadaEnFecha(fecha)) {
      return [];
    }
    final iso = CitasHelpers.formatearFechaIso(fecha);
    final base = _bloquesBaseDelDia(fecha);
    final exc = _excepcionParaFecha(fecha);
    final cfg = _configDiaSemana(fecha);
    final cuposPorBloque =
        int.tryParse((cfg?['cupos_por_bloque'] ?? '1').toString()) ?? 1;

    final bloqueados = <String>{};
    if (exc != null && exc['bloques_bloqueados'] is List) {
      for (final b in (exc['bloques_bloqueados'] as List)) {
        bloqueados.add(CitasHelpers.formatearHoraSinSegundos(b));
      }
    }

    final conteoOcupados = <String, int>{};
    for (final raw in _citas) {
      if ((raw['fecha_cita'] ?? '').toString().trim().split(' ').first != iso) {
        continue;
      }
      final cId =
          int.tryParse((raw['id'] ?? raw['cita_id'] ?? '0').toString()) ?? 0;
      if (excluirCitaId != null && cId == excluirCitaId) continue;
      final est =
          CitasHelpers.normalizarEstado(raw['estado_cita'] ?? raw['estado'])
              .toLowerCase();
      if (est != 'cancelada' && est != 'no asistió' && est != 'no asistio') {
        final h = CitasHelpers.formatearHoraSinSegundos(raw['hora_cita']);
        conteoOcupados[h] = (conteoOcupados[h] ?? 0) + 1;
      }
    }

    return base
        .where((h) =>
            !bloqueados.contains(h) &&
            (conteoOcupados[h] ?? 0) <
                (cuposPorBloque > 0 ? cuposPorBloque : 1))
        .toList();
  }

  Future<void> _cargarHorariosParaFecha(DateTime fecha) async {
    setState(() => _cargandoHorarios = true);
    final bloques = await _obtenerBloquesDisponibles(fecha);
    if (!mounted) return;
    setState(() {
      _bloquesDisponibles = bloques;
      _bloqueSeleccionado = bloques.isNotEmpty ? bloques.first : null;
      _cargandoHorarios = false;
    });
  }

  void _abrirEditorDia(DateTime fecha) {
    final solo = DateTime(fecha.year, fecha.month, fecha.day);
    final exc = _excepcionParaFecha(solo);
    final cuposMax = exc != null && exc['cupos_max'] != null
        ? (int.tryParse(exc['cupos_max'].toString()) ?? 10)
        : (_cuposTotalesEnFecha(solo) > 0 ? _cuposTotalesEnFecha(solo) : 10);

    final bloqueados = <String>{};
    if (exc != null && exc['bloques_bloqueados'] is List) {
      for (final b in (exc['bloques_bloqueados'] as List)) {
        bloqueados.add(CitasHelpers.formatearHoraSinSegundos(b));
      }
    }
    _cuposDiaEditCtrl.text = cuposMax.toString();
    _nuevoBloqueoHoraCtrl.clear();

    setState(() {
      _diaEditando = solo;
      _diaEditandoLabora = _medicoLaboraEnFecha(solo);
      _diaEditandoCuposMax = cuposMax;
      _bloquesBloqueadosDia = bloqueados;
      _fechaEspecifica = solo;
      _rangoSeleccionado = RangoPeriodoCitas.fechaEspecifica;
    });
  }

  Future<void> _guardarEdicionDia() async {
    if (_diaEditando == null) return;
    final iso = CitasHelpers.formatearFechaIso(_diaEditando!);
    final cupos =
        int.tryParse(_cuposDiaEditCtrl.text.trim()) ?? _diaEditandoCuposMax;
    final excepcionesActualizadas =
        Map<String, dynamic>.from(_excepcionesFechas);
    excepcionesActualizadas[iso] = {
      'labora': _diaEditandoLabora,
      'activo': _diaEditandoLabora,
      'cupos_max': cupos,
      'bloques_bloqueados': _bloquesBloqueadosDia.toList(),
    };

    final nuevosAjustes = Map<String, dynamic>.from(_ajustesMedico);
    nuevosAjustes['medico_id'] = _medicoId;
    nuevosAjustes['excepciones_fechas'] = excepcionesActualizadas;

    setState(() {
      _ajustesMedico = nuevosAjustes;
      _diaEditando = null;
    });
    await _guardarCacheLocal();

    final online =
        kIsWeb || await ConnectivityService.instance.verificarConexionReal();
    if (online) {
      final res = await ApiService.actualizarAjustesMedico(nuevosAjustes);
      _notificar(
        (res is Map && res['status'] == 'success')
            ? 'Disponibilidad del ${CitasHelpers.formatearFechaVisible(iso)} actualizada'
            : 'Cambios aplicados en tu agenda local',
      );
    } else {
      _notificar('Sin conexión: disponibilidad guardada localmente');
    }
  }

  List<Map<String, dynamic>> get _citasFiltradas {
    final hoy =
        DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final lunesSemana = hoy.subtract(Duration(days: hoy.weekday - 1));
    final domingoSemana = lunesSemana.add(const Duration(days: 6));
    final query = _busquedaCtrl.text.trim().toLowerCase();
    final proximoDia = _rangoSeleccionado == RangoPeriodoCitas.proximoDiaLaboral
        ? _calcularProximoDiaLaboralConCitas()
        : null;
    final pacList = _aListaMapas(_pacientes);
    final servList = _serviciosActivosMedico;

    final lista = _citasEnriquecidas.where((c) {
      final dt = DateTime.tryParse(
          (c['fecha_cita'] ?? '').toString().trim().split(' ').first);
      final fecha = dt != null ? DateTime(dt.year, dt.month, dt.day) : null;
      final estNorm =
          CitasHelpers.normalizarEstado(c['estado_cita'] ?? c['estado']);
      final esCerrada = CitasHelpers.esCitaCerradaOFinalizada(estNorm);

      if (fecha != null) {
        if (_rangoSeleccionado == RangoPeriodoCitas.proximoDiaLaboral &&
            proximoDia != null &&
            fecha != proximoDia) {
          return false;
        }
        if (_rangoSeleccionado == RangoPeriodoCitas.estaSemana &&
            (fecha.isBefore(lunesSemana) || fecha.isAfter(domingoSemana))) {
          return false;
        }
        if (_rangoSeleccionado == RangoPeriodoCitas.esteMes &&
            (fecha.year != hoy.year || fecha.month != hoy.month)) {
          return false;
        }
        if (_rangoSeleccionado == RangoPeriodoCitas.fechaEspecifica &&
            _fechaEspecifica != null &&
            fecha != _fechaEspecifica) {
          return false;
        }
      }

      if (_filtroEstatus == 'proximas' && esCerrada) return false;
      if (_filtroEstatus == 'historial' && !esCerrada) return false;
      if (_filtroEstatus != 'proximas' &&
          _filtroEstatus != 'historial' &&
          _filtroEstatus != 'todos' &&
          estNorm.toLowerCase() != _filtroEstatus.toLowerCase()) {
        return false;
      }

      if (query.isNotEmpty) {
        final nombre = _primerNombreYApellido(c).toLowerCase();
        final datos = CitasHelpers.obtenerDatosPacienteDeCita(c, pacList);
        final ced = (datos['cedula'] ?? datos['paciente_cedula'] ?? '')
            .toString()
            .toLowerCase();
        final wa =
            CitasHelpers.obtenerWhatsappPaciente(c, pacList).toLowerCase();
        final serv = _resolverProcedimientoCita(c, servList).toLowerCase();
        if (!nombre.contains(query) &&
            !ced.contains(query) &&
            !wa.contains(query) &&
            !serv.contains(query)) {
          return false;
        }
      }
      return true;
    }).toList();

    lista.sort((a, b) {
      final da = CitasHelpers.parsearFechaHoraCita(a);
      final db = CitasHelpers.parsearFechaHoraCita(b);
      return _filtroEstatus == 'historial'
          ? db.compareTo(da)
          : da.compareTo(db);
    });
    return lista;
  }

  Future<void> _confirmarNuevaCita() async {
    if (_pacienteSeleccionadoId == null || _pacienteSeleccionadoId == 0) {
      _notificar('Selecciona un paciente o regístralo con su C.I.',
          esError: true);
      return;
    }
    final esOrdenLlegada = _esOrdenLlegadaEnFecha(_fechaNuevaCita);
    if (!esOrdenLlegada &&
        (_bloqueSeleccionado == null || _bloqueSeleccionado!.isEmpty)) {
      _notificar('Selecciona un horario disponible.', esError: true);
      return;
    }

    final servSelList = _aListaMapas(_serviciosSeleccionados);
    final nombresServicios =
        servSelList.map(_nombreDeServicio).where((n) => n.isNotEmpty).toList();

    final procedimientoFinal = nombresServicios.isNotEmpty
        ? nombresServicios.join(' + ')
        : (_procedimientoCtrl.text.trim().isEmpty
            ? 'Consulta Médica'
            : _procedimientoCtrl.text.trim());

    final idsServicios = servSelList
        .map((s) => s['id'] ?? s['servicio_id'])
        .where((id) => id != null)
        .toList();

    final montoTotal = servSelList.fold(0.0, (acc, s) {
      return acc + _precioDeServicio(s);
    });

    final cfgFecha = _configDiaSemana(_fechaNuevaCita);
    final calId = cfgFecha?['calendario_id'];
    final horaInicioOrden =
        (cfgFecha?['hora_inicio'] ?? '08:00').toString().trim();

    final pac = _buscarPacientePorId(_pacienteSeleccionadoId!) ?? {};
    final payload = {
      'medico_id': _medicoId,
      if (calId != null) 'calendario_id': calId,
      'paciente_id': _pacienteSeleccionadoId,
      'paciente_nombre': pac['nombre'] ?? pac['nombres'] ?? '',
      'paciente_apellido': pac['apellido'] ?? pac['apellidos'] ?? '',
      'paciente_cedula': pac['cedula'] ?? '',
      'paciente_whatsapp': pac['whatsapp'] ?? pac['telefono'] ?? '',
      'fecha_cita': CitasHelpers.formatearFechaIso(_fechaNuevaCita),
      'hora_cita': esOrdenLlegada ? horaInicioOrden : _bloqueSeleccionado!,
      'procedimiento': procedimientoFinal,
      'servicio_nombre': procedimientoFinal,
      if (idsServicios.isNotEmpty) 'servicio_id': idsServicios.first,
      'servicios_ids': idsServicios,
      'servicios': servSelList,
      'total_usd': montoTotal,
      'monto_usd': montoTotal,
    };

    setState(() => _guardandoCita = true);
    final online =
        kIsWeb || await ConnectivityService.instance.verificarConexionReal();

    if (online) {
      final res = await ApiService.crearCitaMedico(payload);
      if (!mounted) return;
      setState(() => _guardandoCita = false);
      if (res is Map && res['status'] == 'success') {
        _notificar('Cita agendada correctamente');
        setState(() {
          _mostrarFormAgendar = false;
          _pacienteSeleccionadoId = null;
          _pacienteBusquedaFormCtrl.clear();
          _serviciosSeleccionados = [];
          _procedimientoCtrl.clear();
        });
        await _sincronizarDesdeServidor();
      } else {
        _notificar(
            ((res is Map ? res['mensaje'] : null) ?? 'No se pudo agendar')
                .toString(),
            esError: true);
      }
    } else if (!kIsWeb) {
      final tempId = -DateTime.now().millisecondsSinceEpoch;
      setState(() {
        _citas.insert(0, {
          ...payload,
          'id': tempId,
          'cita_id': tempId,
          'estado_cita': 'Reservada',
          'pendiente_sync': true,
        });
        _guardandoCita = false;
        _mostrarFormAgendar = false;
        _modoOffline = true;
      });
      await _guardarCacheLocal();
      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'crear_cita',
        endpoint: '/citas',
        metodo: 'POST',
        payload: payload,
      );
      _actualizarConteoPendientes();
      _notificar('Sin conexión: cita guardada en cola local');
    }
  }

  Future<void> _cambiarEstadoCita(
      Map<String, dynamic> cita, String nuevoEstado) async {
    final citaId =
        int.tryParse((cita['id'] ?? cita['cita_id'] ?? '0').toString()) ?? 0;
    final online =
        kIsWeb || await ConnectivityService.instance.verificarConexionReal();

    setState(() {
      final idx = _citas.indexWhere(
        (item) =>
            (item['id'] ?? item['cita_id']).toString() == citaId.toString(),
      );
      if (idx != -1) {
        final copia = Map<String, dynamic>.from(_citas[idx] as Map);
        copia['estado_cita'] = nuevoEstado;
        copia['estado'] = nuevoEstado;
        copia['pendiente_sync'] = !online;
        _citas[idx] = copia;
      }
    });
    await _guardarCacheLocal();

    if (online && citaId > 0) {
      final res = await ApiService.actualizarEstadoCitaMedico(
        citaId: citaId,
        medicoId: _medicoId,
        estadoCita: nuevoEstado,
      );
      if (!mounted) return;
      if (res is Map && res['status'] == 'success') {
        _notificar('Estado actualizado a "$nuevoEstado"');
        await _sincronizarDesdeServidor();
      }
    } else if (!kIsWeb) {
      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'actualizar_estado_cita',
        endpoint: '/citas/estado',
        metodo: 'POST',
        payload: {
          'cita_id': citaId,
          'medico_id': _medicoId,
          'estado_cita': nuevoEstado,
        },
      );
      _actualizarConteoPendientes();
      _notificar('Sin conexión: cambio guardado localmente');
    }
  }

  Future<void> _guardarEdicionCita({
    required Map<String, dynamic> citaOriginal,
    required String nuevaFechaIso,
    required String nuevaHora,
    required String nuevoProc,
    required double nuevoMonto,
    required String nuevoEstado,
  }) async {
    final citaId = int.tryParse(
            (citaOriginal['id'] ?? citaOriginal['cita_id'] ?? '0')
                .toString()) ??
        0;
    final res = await ApiService.actualizarCitaMedico(
      citaId: citaId,
      medicoId: _medicoId,
      fechaCita: nuevaFechaIso,
      horaCita: nuevaHora,
      procedimiento: nuevoProc,
      montoUsd: nuevoMonto,
      estadoCita: nuevoEstado,
    );
    if (!mounted) return;
    if (res is Map && res['status'] == 'success') {
      _notificar('Cita reprogramada correctamente');
      await _sincronizarDesdeServidor();
    } else {
      _notificar(
          ((res is Map ? res['mensaje'] : null) ?? 'No se pudo actualizar')
              .toString(),
          esError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final serviciosNorm = _servicios.map(_normalizarServicio).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final esEscritorio = constraints.maxWidth >= 900;

        return SingleChildScrollView(
          padding: EdgeInsets.all(esEscritorio ? 22 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_modoOffline || _pendientesSync > 0)
                _construirBannerOffline(),
              _construirCabecera(tema, esEscritorio),
              const SizedBox(height: 16),
              CitasCalendarioSlider(
                diaEditando: _diaEditando,
                diaEditandoLabora: _diaEditandoLabora,
                diaEditandoCuposMax: _diaEditandoCuposMax,
                bloquesBloqueadosDia: _bloquesBloqueadosDia,
                cuposDiaEditCtrl: _cuposDiaEditCtrl,
                nuevoBloqueoHoraCtrl: _nuevoBloqueoHoraCtrl,
                medicoLaboraEnFecha: _medicoLaboraEnFecha,
                esOrdenLlegadaEnFecha: _esOrdenLlegadaEnFecha,
                citasRegistradasEnFecha: _citasRegistradasEnFecha,
                cuposDisponiblesEnFecha: _cuposDisponiblesEnFecha,
                porcentajeOcupacionEnFecha: _porcentajeOcupacionEnFecha,
                bloquesBaseDelDia: _bloquesBaseDelDia,
                onAbrirEditorDia: _abrirEditorDia,
                onCerrarEditorDia: () => setState(() => _diaEditando = null),
                onCambiarLaboraDia: (val) =>
                    setState(() => _diaEditandoLabora = val),
                onCambiarCuposMaxDia: (nuevo) {
                  _cuposDiaEditCtrl.text = nuevo.toString();
                  setState(() => _diaEditandoCuposMax = nuevo);
                },
                onToggleBloqueHora: (hora, bloqueado) {
                  setState(() => bloqueado
                      ? _bloquesBloqueadosDia.add(hora)
                      : _bloquesBloqueadosDia.remove(hora));
                },
                onAgregarBloqueoManual: () {
                  final raw = CitasHelpers.formatearHoraSinSegundos(
                      _nuevoBloqueoHoraCtrl.text);
                  if (raw != '-' && raw.contains(':')) {
                    setState(() {
                      _bloquesBloqueadosDia.add(raw);
                      _nuevoBloqueoHoraCtrl.clear();
                    });
                  }
                },
                onGuardarEdicionDia: _guardarEdicionDia,
              ),
              const SizedBox(height: 16),
              if (_mostrarFormAgendar) ...[
                FormularioAgendarCitaMedico(
                  esEscritorio: esEscritorio,
                  pacientes: _aListaMapas(_pacientes),
                  pacienteSeleccionadoId: _pacienteSeleccionadoId,
                  pacienteBusquedaFormCtrl: _pacienteBusquedaFormCtrl,
                  fechaNuevaCita: _fechaNuevaCita,
                  cargandoHorarios: _cargandoHorarios,
                  guardandoCita: _guardandoCita,
                  bloquesDisponibles: _aListaStrings(_bloquesDisponibles),
                  bloqueSeleccionado: _bloqueSeleccionado,
                  serviciosActivos: _serviciosActivosMedico,
                  serviciosSeleccionados: _aListaMapas(_serviciosSeleccionados),
                  procedimientoCtrl: _procedimientoCtrl,
                  medicoLaboraEnFecha: _medicoLaboraEnFecha,
                  esOrdenLlegadaEnFecha: _esOrdenLlegadaEnFecha,
                  cuposDisponiblesEnFecha: _cuposDisponiblesEnFecha,
                  cuposTotalesEnFecha: _cuposTotalesEnFecha,
                  citasRegistradasEnFecha: _citasRegistradasEnFecha,
                  etiquetaPaciente: _etiquetaPacienteAutocomplete,
                  buscarPacientePorId: _buscarPacientePorId,
                  onSeleccionarPaciente: (id, texto) => setState(() {
                    _pacienteSeleccionadoId = id;
                    _pacienteBusquedaFormCtrl.text = texto;
                  }),
                  onAbrirRegistroRapido: () =>
                      CitasModales.mostrarRegistroRapidoPaciente(
                    context: context,
                    medicoId: _medicoId,
                    consultaInicial: _pacienteBusquedaFormCtrl.text,
                    onNotificar: _notificar,
                    onPacienteCreado: (nuevoPac) async {
                      final idNuevo = int.tryParse(
                              (nuevoPac['user_id'] ?? nuevoPac['id'] ?? '0')
                                  .toString()) ??
                          0;
                      setState(() {
                        _pacientes.insert(0, nuevoPac);
                        if (idNuevo > 0) {
                          _pacienteSeleccionadoId = idNuevo;
                          _pacienteBusquedaFormCtrl.text =
                              _etiquetaPacienteAutocomplete(nuevoPac);
                        }
                      });
                    },
                  ),
                  onIrAMisPacientes: widget.onNavegarModulo != null
                      ? () => widget.onNavegarModulo!(2)
                      : null,
                  onSeleccionarFecha: () async {
                    final hoy = DateTime(DateTime.now().year,
                        DateTime.now().month, DateTime.now().day);
                    final inicioPicker = _fechaEsAgendable(_fechaNuevaCita)
                        ? _fechaNuevaCita
                        : _proximaFechaHabilitada(hoy);
                    final hayAlgunaAgendable = _fechaEsAgendable(inicioPicker);

                    final picked = await showDatePicker(
                      context: context,
                      initialDate: inicioPicker,
                      firstDate: hoy,
                      lastDate: hoy.add(const Duration(days: 365)),
                      selectableDayPredicate:
                          hayAlgunaAgendable ? _fechaEsAgendable : null,
                    );
                    if (picked != null) {
                      setState(() => _fechaNuevaCita = picked);
                      await _cargarHorariosParaFecha(picked);
                    }
                  },
                  onCambiarBloque: (val) =>
                      setState(() => _bloqueSeleccionado = val),
                  onToggleServicio: (serv, sel) => setState(() {
                    final servNormItem = _normalizarServicio(serv);
                    if (sel) {
                      _serviciosSeleccionados.add(servNormItem);
                    } else {
                      _serviciosSeleccionados.removeWhere((e) =>
                          (e['id'] ?? e['servicio_id']) ==
                              (servNormItem['id'] ??
                                  servNormItem['servicio_id']) &&
                          _nombreDeServicio(e) ==
                              _nombreDeServicio(servNormItem));
                    }
                  }),
                  onConfirmarCita: _confirmarNuevaCita,
                  onCerrarFormulario: () =>
                      setState(() => _mostrarFormAgendar = false),
                ),
                const SizedBox(height: 16),
              ],
              CitasTablaView(
                esEscritorio: esEscritorio,
                cargando: _cargando,
                citasFiltradas: _citasFiltradas,
                pacientes: _pacientes,
                servicios: serviciosNorm,
                busquedaCtrl: _busquedaCtrl,
                rangoSeleccionado: _rangoSeleccionado,
                fechaEspecifica: _fechaEspecifica,
                proximoDiaLaboral: _calcularProximoDiaLaboralConCitas(),
                filtroEstatus: _filtroEstatus,
                primerNombreYApellido: _primerNombreYApellido,
                onCambioBusqueda: () => setState(() {}),
                onCambioRango: (nuevo) async {
                  if (nuevo == null) return;
                  if (nuevo == RangoPeriodoCitas.fechaEspecifica) {
                    final elegida = await showDatePicker(
                      context: context,
                      initialDate: _fechaEspecifica ??
                          _calcularProximoDiaLaboralConCitas(),
                      firstDate: DateTime(2022),
                      lastDate: DateTime(2035),
                    );
                    if (elegida != null) {
                      setState(() {
                        _fechaEspecifica =
                            DateTime(elegida.year, elegida.month, elegida.day);
                        _rangoSeleccionado = RangoPeriodoCitas.fechaEspecifica;
                      });
                    }
                  } else {
                    setState(() => _rangoSeleccionado = nuevo);
                  }
                },
                onSeleccionarFechaFiltro: () async {
                  final elegida = await showDatePicker(
                    context: context,
                    initialDate: _fechaEspecifica ??
                        _calcularProximoDiaLaboralConCitas(),
                    firstDate: DateTime(2022),
                    lastDate: DateTime(2035),
                  );
                  if (elegida != null) {
                    setState(() {
                      _fechaEspecifica =
                          DateTime(elegida.year, elegida.month, elegida.day);
                      _rangoSeleccionado = RangoPeriodoCitas.fechaEspecifica;
                    });
                  }
                },
                onLimpiarFechaFiltro: () => setState(() {
                  _fechaEspecifica = null;
                  _rangoSeleccionado = RangoPeriodoCitas.proximoDiaLaboral;
                }),
                onCambioEstatus: (val) {
                  if (val != null) setState(() => _filtroEstatus = val);
                },
                onRestablecerFiltros: () {
                  _busquedaCtrl.clear();
                  setState(() {
                    _rangoSeleccionado = RangoPeriodoCitas.proximoDiaLaboral;
                    _fechaEspecifica = null;
                    _filtroEstatus = 'proximas';
                  });
                },
                onAtenderCita: (c) => widget.onNavegarModulo?.call(4, cita: c),
                onEditarCita: (c) => CitasModales.mostrarEditarCita(
                  context: context,
                  cita: c,
                  serviciosActivos: _serviciosActivosMedico,
                  serviciosMedico: serviciosNorm,
                  medicoLaboraEnFecha: _medicoLaboraEnFecha,
                  esOrdenLlegadaEnFecha: _esOrdenLlegadaEnFecha,
                  fechaEsAgendable: _fechaEsAgendable,
                  proximaFechaHabilitada: _proximaFechaHabilitada,
                  obtenerBloquesDisponibles: _obtenerBloquesDisponibles,
                  onGuardarCambios: _guardarEdicionCita,
                ),
                onCambiarEstado: _cambiarEstadoCita,
                onEliminarCita: (c) async {
                  final ok = await CitasModales.confirmarEliminarCita(
                      context: context, cita: c);
                  if (ok) await _cambiarEstadoCita(c, 'Cancelada');
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _construirBannerOffline() {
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
                  color: Color(0xFF92400E)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirCabecera(AppThemeController tema, bool esEscritorio) {
    final titulo = Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: tema.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.event_available_rounded,
              color: tema.primary, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Gestión de Citas Médicas',
                style: TextStyle(
                    fontSize: esEscritorio ? 21 : 18,
                    fontWeight: FontWeight.bold,
                    color: tema.textPrimary),
              ),
              Text(
                'Administra tu agenda, disponibilidad del calendario y consultas del día',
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
          onPressed: () {
            final abrir = !_mostrarFormAgendar;
            if (abrir) {
              final fechaValidada = _fechaEsAgendable(_fechaNuevaCita)
                  ? _fechaNuevaCita
                  : _proximaFechaHabilitada(DateTime.now());
              setState(() {
                _fechaNuevaCita = fechaValidada;
                _mostrarFormAgendar = true;
              });
              _cargarHorariosParaFecha(fechaValidada);
            } else {
              setState(() => _mostrarFormAgendar = false);
            }
          },
          icon: Icon(_mostrarFormAgendar ? Icons.close : Icons.add_rounded,
              size: 19),
          label: Text(
            _mostrarFormAgendar ? 'Cerrar Formulario' : 'Agendar Cita',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );

    if (!esEscritorio) {
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [titulo, const SizedBox(height: 12), acciones]);
    }
    return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Expanded(child: titulo), acciones]);
  }
}
