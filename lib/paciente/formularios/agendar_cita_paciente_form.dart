import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class AgendarCitaPacienteForm extends StatefulWidget {
  final Map usuario;
  final Map medico;
  final VoidCallback onVolver;
  final VoidCallback? onCitaAgendada;

  const AgendarCitaPacienteForm({
    super.key,
    required this.usuario,
    required this.medico,
    required this.onVolver,
    this.onCitaAgendada,
  });

  @override
  State<AgendarCitaPacienteForm> createState() => _AgendarCitaPacienteFormState();
}

class _AgendarCitaPacienteFormState extends State<AgendarCitaPacienteForm> {
  // 0: Servicios, 1: Fecha (Calendario), 2: Horario (bloques), 3: Confirmación
  int _pasoActual = 0;

  var _serviciosDisponibles = [];
  bool _cargandoServicios = true;
  bool _soloFinanciados = false;
  var _serviciosSeleccionadosIds = <String>{};
  var _serviciosModoFinanciadoIds = <String>{};

  DateTime _fechaSeleccionada = DateTime.now();
  DateTime _mesCalendario = DateTime(DateTime.now().year, DateTime.now().month, 1);
  bool _cargandoMes = false;
  var _disponibilidadMes = {};

  bool _cargandoDisponibilidad = false;
  int? _calendarioIdActivo;
  int? _sedeIdActiva;
  String _sedeActivaNombre = 'Consultorio Principal';
  String _horarioAtencionDia = '';
  String _modalidadDia = 'bloques';
  int _cuposDisponiblesDia = 0;
  var _bloquesHorarios = [];
  String? _bloqueSeleccionado;
  bool _enviandoReserva = false;

  static const _diasSemanaCortos = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
  static const _nombresMeses = [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
    'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
  ];

  @override
  void initState() {
    super.initState();
    _inicializarDatosMedico();
  }

  int _resolverPacienteId() {
    final raw = widget.usuario['user_id'] ??
        widget.usuario['paciente_id'] ??
        widget.usuario['id'] ??
        0;
    return int.tryParse(raw.toString()) ?? 0;
  }

  int _resolverMedicoId() {
    final raw = widget.medico['medico_id_norm'] ??
        widget.medico['medico_id'] ??
        widget.medico['user_id'] ??
        widget.medico['id'] ??
        0;
    return int.tryParse(raw.toString()) ?? 0;
  }

  String _resolverNombreMedico() {
    final yaFormateado = (widget.medico['nombre_completo'] ?? '').toString().trim();
    if (yaFormateado.isNotEmpty) return yaFormateado;

    final sexo = (widget.medico['sexo'] ?? '').toString().toLowerCase();
    final prefijo = sexo == 'femenino' ? 'Dra.' : (sexo == 'masculino' ? 'Dr.' : 'Dr(a).');
    final nom = (widget.medico['nombre'] ?? '').toString().trim();
    final segNom = (widget.medico['segundo_nombre'] ?? '').toString().trim();
    final ape = (widget.medico['apellido'] ?? '').toString().trim();
    final segApe = (widget.medico['segundo_apellido'] ?? '').toString().trim();
    final full = [nom, segNom, ape, segApe].where((e) => e.isNotEmpty).join(' ');
    return full.isNotEmpty ? '$prefijo $full' : 'Especialista Médico';
  }

  String _resolverEspecialidadMedico() {
    final esp = (widget.medico['especialidad_norm'] ??
            widget.medico['especialidad'] ??
            widget.medico['ocupacion'] ??
            'Especialista Médico')
        .toString()
        .trim();
    return esp.isNotEmpty ? esp : 'Especialista Médico';
  }

  String _resolverSedePorDefecto() {
    if (widget.medico['sedes'] is List && (widget.medico['sedes'] as List).isNotEmpty) {
      final primera = (widget.medico['sedes'] as List).first;
      if (primera is Map) {
        final nom = (primera['nombre'] ?? primera['nombre_sede'] ?? '').toString().trim();
        final ciudad = (primera['ciudad'] ?? '').toString().trim();
        final dir = (primera['direccion'] ?? '').toString().trim();
        final partes = [nom, ciudad, dir].where((e) => e.isNotEmpty).toList();
        if (partes.isNotEmpty) return partes.join(' · ');
      }
    }
    return 'Consultorio Principal';
  }

  DateTime get _hoySoloFecha {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  String _formatoFechaIso(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  String _formatoDiaMesAno(DateTime d) {
    final mesNombre = _nombresMeses[(d.month - 1).clamp(0, 11)];
    return '${d.day} $mesNombre ${d.year}';
  }

  DateTime? _parseFechaSoloDia(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.isEmpty) return null;
    final soloFecha = s.split(' ').first.split('T').first;
    final partes = soloFecha.split('-');
    if (partes.length == 3) {
      final y = int.tryParse(partes[0]);
      final m = int.tryParse(partes[1]);
      final d = int.tryParse(partes[2]);
      if (y != null && m != null && d != null) {
        return DateTime(y, m, d);
      }
    }
    return null;
  }

  int _diasPorFrecuencia(String frecuencia) {
    final f = frecuencia.trim().toLowerCase();
    if (f.contains('quincen') || f.contains('biweek')) return 15;
    if (f.contains('mensual') || f.contains('mes') || f.contains('month')) return 30;
    if (f.contains('diari') || f.contains('day')) return 1;
    return 7;
  }

  bool _esServicioElegidoFinanciado(Map item) {
    final id = (item['id_interno'] ?? '').toString();
    return item['es_financiado_flag'] == true &&
        _serviciosSeleccionadosIds.contains(id) &&
        _serviciosModoFinanciadoIds.contains(id);
  }

  int get _maxCuotasSeleccionadas {
    int maxCuotas = 0;
    for (final item in _serviciosDisponibles) {
      if (item is! Map || !_esServicioElegidoFinanciado(item)) continue;

      final cuotas = (item['cuotas_num'] as int? ?? 1).clamp(1, 520);
      if (cuotas > maxCuotas) {
        maxCuotas = cuotas;
      }
    }
    return maxCuotas;
  }

  /// Cuota 1 = hoy (día 0), cuotas intermedias cada frecuencia, última cuota N = día de la consulta.
  DateTime get _fechaMinimaUltimaCuota {
    final base = _hoySoloFecha;
    int mayorPlazoDias = 0;

    for (final item in _serviciosDisponibles) {
      if (item is! Map || !_esServicioElegidoFinanciado(item)) continue;

      final cuotas = (item['cuotas_num'] as int? ?? 1);
      if (cuotas > 1) {
        final diasTotales = (cuotas - 1) *
            _diasPorFrecuencia((item['frecuencia_str'] ?? 'semanal').toString());
        if (diasTotales > mayorPlazoDias) {
          mayorPlazoDias = diasTotales;
        }
      }
    }

    if (mayorPlazoDias <= 0) return base;
    return base.add(Duration(days: mayorPlazoDias));
  }

  bool get _requierePasoHorario =>
      _modalidadDia != 'orden_llegada' && _bloquesHorarios.isNotEmpty;

  List _extraerLista(dynamic fuente) {
    if (fuente is List) {
      return fuente;
    }
    if (fuente is Map) {
      for (final key in ['medicos', 'data', 'items', 'servicios', 'calendarios', 'sedes', 'dias']) {
        if (fuente[key] is List) {
          return fuente[key] as List;
        }
      }
    }
    return [];
  }

  List _normalizarListaServicios(List rawServ) {
    final limpios = [];
    for (int i = 0; i < rawServ.length; i++) {
      final s = rawServ[i];
      if (s is Map) {
        final estado = (s['estado'] ?? 'activo').toString().toLowerCase();
        if (estado == 'inactivo') continue;

        final copia = Map.from(s);
        copia['id_interno'] = (copia['id'] ?? copia['servicio_id'] ?? 'srv_$i').toString();
        copia['nombre_srv'] = (copia['nombre'] ??
                copia['nombre_servicio'] ??
                copia['titulo'] ??
                copia['procedimiento'] ??
                'Servicio médico')
            .toString();
        copia['precio_num'] = double.tryParse(
                (copia['precio_usd'] ?? copia['precio'] ?? copia['monto'] ?? 0).toString()) ??
            0.0;
        copia['es_combo_flag'] =
            (copia['tipo'] ?? '').toString().toLowerCase().contains('combo') ||
                copia['es_combo'] == true ||
                copia['es_combo'].toString() == '1';
        final finRaw = copia['permite_financiamiento'];
        copia['es_financiado_flag'] = finRaw == true ||
            finRaw.toString() == '1' ||
            finRaw.toString().toLowerCase() == 'true' ||
            (copia['nombre_srv'] ?? '').toString().toLowerCase().contains('cashea') ||
            (copia['nombre_srv'] ?? '').toString().toLowerCase().contains('financ');
        copia['cuotas_num'] = int.tryParse((copia['cantidad_cuotas'] ?? 1).toString()) ?? 1;
        copia['frecuencia_str'] = (copia['frecuencia_cuotas'] ?? 'semanal').toString();
        limpios.add(copia);
      }
    }
    return limpios;
  }

  Future _inicializarDatosMedico() async {
    final medIdInt = _resolverMedicoId();
    final fechaBase = _hoySoloFecha;
    final serviciosPrecargados = (widget.medico['servicios'] is List)
        ? _normalizarListaServicios(widget.medico['servicios'] as List)
        : [];

    setState(() {
      _pasoActual = 0;
      _serviciosDisponibles = serviciosPrecargados;
      _serviciosSeleccionadosIds = {};
      _serviciosModoFinanciadoIds = {};
      _soloFinanciados = false;
      _cargandoServicios = serviciosPrecargados.isEmpty && medIdInt > 0;
      _bloqueSeleccionado = null;
      _calendarioIdActivo = null;
      _sedeIdActiva = null;
      _sedeActivaNombre = _resolverSedePorDefecto();
      _horarioAtencionDia = '';
      _fechaSeleccionada = fechaBase;
      _mesCalendario = DateTime(fechaBase.year, fechaBase.month, 1);
      _disponibilidadMes = {};
    });

    if (medIdInt > 0) {
      final res = await ApiService.obtenerServiciosMedico(medIdInt);
      if (!mounted) return;
      final rawServ = (res is Map && (res['status'] == 'success' || res['ok'] == true))
          ? _extraerLista(res['data'] ?? res)
          : [];
      final limpios = _normalizarListaServicios(rawServ);

      setState(() {
        if (limpios.isNotEmpty) {
          _serviciosDisponibles = limpios;
        }
        _cargandoServicios = false;
      });
    } else {
      setState(() => _cargandoServicios = false);
    }

    await _cargarDisponibilidadMes(_mesCalendario);
    await _seleccionarPrimerDiaDisponibleEnMes();
  }

  Future _aplicarReglaFechaPorCuotas() async {
    final minima = _fechaMinimaUltimaCuota;
    if (_fechaSeleccionada.isBefore(minima)) {
      _fechaSeleccionada = minima;
      _mesCalendario = DateTime(minima.year, minima.month, 1);
    }
    await _cargarDisponibilidadMes(_mesCalendario);
    await _seleccionarPrimerDiaDisponibleEnMes();
  }

  Future _seleccionarPrimerDiaDisponibleEnMes() async {
    final minima = _fechaMinimaUltimaCuota;
    final hoy = _hoySoloFecha;
    final claveActual = _formatoFechaIso(_fechaSeleccionada);
    final infoActual = _disponibilidadMes[claveActual];

    if (infoActual is Map &&
        infoActual['disponible'] == true &&
        !_fechaSeleccionada.isBefore(hoy) &&
        !_fechaSeleccionada.isBefore(minima)) {
      await _cargarDisponibilidadDia(_fechaSeleccionada, avanzarPasoAutomatico: false);
      return;
    }

    final fechasOrdenadas = _disponibilidadMes.keys.map((e) => e.toString()).toList()..sort();
    for (final k in fechasOrdenadas) {
      final info = _disponibilidadMes[k];
      final f = _parseFechaSoloDia(k);
      if (info is Map &&
          info['disponible'] == true &&
          f != null &&
          !f.isBefore(hoy) &&
          !f.isBefore(minima)) {
        await _cargarDisponibilidadDia(f, avanzarPasoAutomatico: false);
        return;
      }
    }

    if (mounted) {
      setState(() {
        _bloquesHorarios = [];
        _bloqueSeleccionado = null;
        _cuposDisponiblesDia = 0;
        _calendarioIdActivo = null;
      });
    }
  }

  int? _normalizarDiaSemana(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) {
      if (raw >= 1 && raw <= 7) return raw;
      if (raw == 0) return 7;
    }
    final s = raw.toString().trim().toLowerCase();
    if (s == '1' || s.startsWith('lun') || s.startsWith('mon')) return 1;
    if (s == '2' || s.startsWith('mar') || s.startsWith('tue')) return 2;
    if (s == '3' || s.startsWith('mié') || s.startsWith('mie') || s.startsWith('wed')) return 3;
    if (s == '4' || s.startsWith('jue') || s.startsWith('thu')) return 4;
    if (s == '5' || s.startsWith('vie') || s.startsWith('fri')) return 5;
    if (s == '6' || s.startsWith('sáb') || s.startsWith('sab') || s.startsWith('sat')) return 6;
    if (s == '7' || s == '0' || s.startsWith('dom') || s.startsWith('sun')) return 7;
    return null;
  }

  /// Extrae la configuración detallada por weekday (1..7) desde dias_config
  Map<int, Map> _extraerConfigDiasDeCalendario(Map c) {
    final mapa = <int, Map>{};

    dynamic raw = c['dias_config'] ??
        c['dias'] ??
        c['dias_laborables'] ??
        c['dias_atencion'] ??
        c['dias_semana'];

    if (raw is String && raw.trim().isNotEmpty) {
      final trimmed = raw.trim();
      if (trimmed.startsWith('[') || trimmed.startsWith('{')) {
        try {
          raw = jsonDecode(trimmed);
        } catch (_) {
          for (final token in trimmed.split(',')) {
            final idx = _normalizarDiaSemana(token);
            if (idx != null) mapa[idx] = {};
          }
        }
      } else {
        for (final token in trimmed.split(',')) {
          final idx = _normalizarDiaSemana(token);
          if (idx != null) mapa[idx] = {};
        }
      }
    }

    if (raw is List) {
      for (final d in raw) {
        if (d is Map) {
          final activo =
              d['activo'] == null || d['activo'] == true || d['activo'].toString() == '1';
          if (!activo) continue;
          final idx =
              _normalizarDiaSemana(d['dia'] ?? d['dia_semana'] ?? d['nombre'] ?? d['weekday']);
          if (idx != null) mapa[idx] = Map.from(d);
        } else if (d != null) {
          final idx = _normalizarDiaSemana(d);
          if (idx != null) mapa[idx] = {};
        }
      }
    } else if (raw is Map) {
      raw.forEach((k, v) {
        if (v is Map) {
          final activo =
              v['activo'] == null || v['activo'] == true || v['activo'].toString() == '1';
          if (activo) {
            final idx = _normalizarDiaSemana(k);
            if (idx != null) mapa[idx] = Map.from(v);
          }
        } else {
          final activo = v == true || v.toString() == '1';
          if (activo) {
            final idx = _normalizarDiaSemana(k);
            if (idx != null) mapa[idx] = {};
          }
        }
      });
    }

    const columnasDias = {
      'lunes': 1,
      'martes': 2,
      'miercoles': 3,
      'miércoles': 3,
      'jueves': 4,
      'viernes': 5,
      'sabado': 6,
      'sábado': 6,
      'domingo': 7,
    };
    columnasDias.forEach((col, weekdayNum) {
      if (c.containsKey(col)) {
        final val = c[col];
        if (val == true || val.toString() == '1' || val.toString().toLowerCase() == 'true') {
          mapa.putIfAbsent(weekdayNum, () => {});
        }
      }
    });

    return mapa;
  }

  int _calcularCuposDesdeRespuesta(dynamic res, int fallback) {
    final data = (res is Map && res['data'] is Map)
        ? Map.from(res['data'] as Map)
        : (res is Map ? Map.from(res) : {});
    final cuposDiaResp = int.tryParse(
            (data['cupos_disponibles'] ?? data['cupos_libres'] ?? data['cupos_dia'] ?? 0)
                .toString()) ??
        0;
    if (cuposDiaResp > 0) return cuposDiaResp;

    final bloquesRaw = _extraerLista(data['bloques'] ?? data['horarios'] ?? data['slots']);
    int cuposBloques = 0;
    for (final b in bloquesRaw) {
      if (b is Map) {
        final cupos = int.tryParse(
                (b['cupos_disponibles'] ?? b['cupos_libres'] ?? b['disponibles'] ?? 1)
                    .toString()) ??
            1;
        final bloqueado = b['bloqueado'] == true ||
            b['bloqueado'].toString() == '1' ||
            b['disponible'] == false ||
            cupos <= 0;
        if (!bloqueado && cupos > 0) cuposBloques += cupos;
      } else if (b != null && b.toString().trim().isNotEmpty) {
        cuposBloques += 1;
      }
    }
    return cuposBloques > 0 ? cuposBloques : fallback;
  }

  int _estimarCuposDiaConfig(Map calMap, Map diaCfg) {
    final cuposDirectos = int.tryParse((diaCfg['cupos_dia'] ??
                diaCfg['cupos'] ??
                calMap['cupos_por_dia'] ??
                calMap['cupos_dia'] ??
                0)
            .toString()) ??
        0;
    if (cuposDirectos > 0) return cuposDirectos;

    final mod = (diaCfg['modalidad'] ?? diaCfg['tipo_atencion'] ?? '').toString().toLowerCase();
    final cuposBloque = int.tryParse((calMap['cupos_por_bloque'] ?? 1).toString()) ?? 1;
    if (mod.contains('llegada')) {
      return cuposBloque > 1 ? cuposBloque : 15;
    }

    final ini = (diaCfg['hora_inicio'] ?? '08:00').toString();
    final fin = (diaCfg['hora_fin'] ?? '16:00').toString();
    final dur = int.tryParse((calMap['duracion_bloque'] ?? 30).toString()) ?? 30;
    final pIni = ini.split(':');
    final pFin = fin.split(':');
    if (pIni.length >= 2 && pFin.length >= 2 && dur > 0) {
      final minIni = (int.tryParse(pIni[0]) ?? 8) * 60 + (int.tryParse(pIni[1]) ?? 0);
      final minFin = (int.tryParse(pFin[0]) ?? 16) * 60 + (int.tryParse(pFin[1]) ?? 0);
      if (minFin > minIni) {
        final bloquesCount = ((minFin - minIni) / dur).floor();
        if (bloquesCount > 0) return bloquesCount * (cuposBloque > 0 ? cuposBloque : 1);
      }
    }
    return 10;
  }

  Future _cargarDisponibilidadMes(DateTime mes) async {
    final medIdInt = _resolverMedicoId();
    if (medIdInt <= 0) return;

    setState(() => _cargandoMes = true);

    final mapaDias = {};
    final fechasActivasAConsultar = [];

    try {
      final calRes = await ApiService.obtenerCalendariosMedico(medIdInt);
      final listaCalendarios = _extraerLista(calRes is Map ? (calRes['data'] ?? calRes) : calRes);

      final ultimoDia = DateTime(mes.year, mes.month + 1, 0).day;
      final hoy = _hoySoloFecha;
      final fechaMinUltima = _fechaMinimaUltimaCuota;

      for (int day = 1; day <= ultimoDia; day++) {
        final f = DateTime(mes.year, mes.month, day);
        final clave = _formatoFechaIso(f);
        final dentroVigenciaMinima = !f.isBefore(hoy) && !f.isBefore(fechaMinUltima);

        Map? calendarioMatch;
        Map diaCfgMatch = {};
        int cuposDia = 0;

        if (dentroVigenciaMinima) {
          for (final item in listaCalendarios) {
            if (item is! Map) continue;
            final calMap = Map.from(item);
            final estadoCal = (calMap['estado'] ?? 'activo').toString().toLowerCase();
            if (estadoCal == 'inactivo' || estadoCal == 'eliminado') continue;

            final fIni = _parseFechaSoloDia(calMap['fecha_inicio'] ?? calMap['desde']);
            final fFin = _parseFechaSoloDia(calMap['fecha_fin'] ?? calMap['hasta'] ?? calMap['prevent_after_date']);
            if (fIni != null && f.isBefore(fIni)) continue;
            if (fFin != null && f.isAfter(fFin)) continue;

            final configDias = _extraerConfigDiasDeCalendario(calMap);
            if (configDias.containsKey(f.weekday)) {
              calendarioMatch = calMap;
              diaCfgMatch = configDias[f.weekday] ?? {};
              cuposDia = _estimarCuposDiaConfig(calMap, diaCfgMatch);
              break;
            }
          }
        }

        final atiende = calendarioMatch != null;
        final calId = calendarioMatch != null
            ? int.tryParse(
                (calendarioMatch['id'] ?? calendarioMatch['calendario_id'] ?? 0).toString())
            : null;
        final sedeId = calendarioMatch != null
            ? int.tryParse((calendarioMatch['sede_id'] ?? 0).toString())
            : null;
        final sedeNombre = (diaCfgMatch['sede'] ??
                calendarioMatch?['sede'] ??
                _resolverSedePorDefecto())
            .toString()
            .trim();
        final hIni = (diaCfgMatch['hora_inicio'] ?? '').toString().trim();
        final hFin = (diaCfgMatch['hora_fin'] ?? '').toString().trim();
        final horarioTxt = (hIni.isNotEmpty && hFin.isNotEmpty) ? '$hIni - $hFin' : '';

        if (atiende) {
          fechasActivasAConsultar.add(clave);
        }

        mapaDias[clave] = {
          'fecha': clave,
          'atiende': atiende,
          'disponible': atiende,
          'cupos_libres': atiende ? cuposDia : 0,
          'calendario_id': calId,
          'sede_id': sedeId,
          'sede': sedeNombre.isNotEmpty ? sedeNombre : _resolverSedePorDefecto(),
          'horario': horarioTxt,
          'modalidad': (diaCfgMatch['modalidad'] ??
                  diaCfgMatch['tipo_atencion'] ??
                  calendarioMatch?['modalidad'] ??
                  calendarioMatch?['tipo_atencion'] ??
                  'bloques')
              .toString(),
        };
      }

      if (fechasActivasAConsultar.isNotEmpty) {
        final resultados = await Future.wait(
          fechasActivasAConsultar.map(
            (fechaIso) => ApiService.obtenerDisponibilidadFecha(medIdInt, fechaIso.toString()),
          ),
        );
        for (int i = 0; i < fechasActivasAConsultar.length; i++) {
          final fechaIso = fechasActivasAConsultar[i].toString();
          final resDia = resultados[i];
          final previoMap = mapaDias[fechaIso] is Map ? Map.from(mapaDias[fechaIso] as Map) : {};
          final cuposPrevios = int.tryParse((previoMap['cupos_libres'] ?? 0).toString()) ?? 0;
          final cuposReales = _calcularCuposDesdeRespuesta(resDia, cuposPrevios);
          final data = (resDia is Map && resDia['data'] is Map)
              ? Map.from(resDia['data'] as Map)
              : (resDia is Map ? Map.from(resDia) : {});
          final calIdReal =
              int.tryParse((data['calendario_id'] ?? data['id_calendario'] ?? 0).toString()) ?? 0;
          final sedeReal = (data['sede'] ?? '').toString().trim();
          final modReal = (data['modalidad'] ?? '').toString().trim();

          mapaDias[fechaIso] = {
            ...previoMap,
            'cupos_libres': cuposReales,
            'disponible': cuposReales > 0,
            'atiende': cuposReales > 0,
            if (calIdReal > 0) 'calendario_id': calIdReal,
            if (sedeReal.isNotEmpty) 'sede': sedeReal,
            if (modReal.isNotEmpty) 'modalidad': modReal,
          };
        }
      }

      if (mounted) {
        setState(() {
          _disponibilidadMes = mapaDias;
          _cargandoMes = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _cargandoMes = false);
      }
    }
  }

  Future _cargarDisponibilidadDia(
    DateTime fecha, {
    bool avanzarPasoAutomatico = false,
  }) async {
    final medIdInt = _resolverMedicoId();

    final fechaIso = _formatoFechaIso(fecha);
    final infoPrevia = _disponibilidadMes[fechaIso] is Map ? _disponibilidadMes[fechaIso] as Map : null;
    final calIdPrevio = infoPrevia != null
        ? int.tryParse((infoPrevia['calendario_id'] ?? 0).toString())
        : null;
    final sedeIdPrevia = infoPrevia != null
        ? int.tryParse((infoPrevia['sede_id'] ?? 0).toString())
        : null;

    setState(() {
      _fechaSeleccionada = fecha;
      _cargandoDisponibilidad = true;
      _bloquesHorarios = [];
      _bloqueSeleccionado = null;
      _calendarioIdActivo = (calIdPrevio != null && calIdPrevio > 0) ? calIdPrevio : null;
      _sedeIdActiva = (sedeIdPrevia != null && sedeIdPrevia > 0) ? sedeIdPrevia : null;
      _sedeActivaNombre = (infoPrevia?['sede'] ?? _resolverSedePorDefecto()).toString();
      _horarioAtencionDia = (infoPrevia?['horario'] ?? '').toString();
      _cuposDisponiblesDia = int.tryParse((infoPrevia?['cupos_libres'] ?? 0).toString()) ?? 0;
      _modalidadDia = (infoPrevia?['modalidad'] ?? 'bloques').toString();
    });

    if (medIdInt <= 0) {
      setState(() => _cargandoDisponibilidad = false);
      return;
    }

    final res = await ApiService.obtenerDisponibilidadFecha(medIdInt, fechaIso);
    if (!mounted) return;

    final data = (res is Map && res['data'] is Map)
        ? Map.from(res['data'] as Map)
        : (res is Map ? Map.from(res) : {});
    final calIdResp =
        int.tryParse((data['calendario_id'] ?? data['id_calendario'] ?? 0).toString()) ?? 0;
    final sedeIdResp = int.tryParse((data['sede_id'] ?? data['id_sede'] ?? 0).toString()) ?? 0;
    final sedeRespNombre = (data['sede'] ?? '').toString().trim();

    final hIniResp = (data['hora_inicio'] ?? '').toString().trim();
    final hFinResp = (data['hora_fin'] ?? '').toString().trim();
    final horarioResp =
        (hIniResp.isNotEmpty && hFinResp.isNotEmpty) ? '$hIniResp - $hFinResp' : _horarioAtencionDia;

    final modalidad =
        (data['modalidad'] ?? data['tipo_atencion'] ?? _modalidadDia).toString().toLowerCase();
    final bloquesRaw = _extraerLista(data['bloques'] ?? data['horarios'] ?? data['slots']);

    final bloquesList = [];
    int cuposLibresBloques = 0;
    int calIdDesdeBloque = 0;

    for (final b in bloquesRaw) {
      if (b is Map) {
        if (calIdDesdeBloque <= 0) {
          calIdDesdeBloque = int.tryParse((b['calendario_id'] ?? 0).toString()) ?? 0;
        }
        final modBloque = (b['modalidad'] ?? '').toString().toLowerCase();
        if (modBloque.contains('llegada')) {
          final cuposLlegada = int.tryParse(
                  (b['cupos_disponibles'] ?? b['cupos_libres'] ?? 0).toString()) ??
              0;
          if (cuposLlegada > 0) cuposLibresBloques = cuposLlegada;
          continue;
        }

        final hora = (b['hora'] ?? b['hora_inicio'] ?? b['bloque'] ?? '').toString().trim();
        final hora12 = (b['hora_formato_12'] ?? hora).toString().trim();
        final cupos = int.tryParse(
                (b['cupos_disponibles'] ?? b['cupos_libres'] ?? b['disponibles'] ?? 1)
                    .toString()) ??
            1;
        final bloqueado = b['bloqueado'] == true ||
            b['bloqueado'].toString() == '1' ||
            b['disponible'] == false ||
            cupos <= 0;
        if (!bloqueado && cupos > 0) cuposLibresBloques += cupos;
        if (hora.isNotEmpty) {
          bloquesList.add({
            'hora': hora,
            'hora_label': hora12,
            'sede': (b['sede'] ?? sedeRespNombre).toString(),
            'cupos': cupos,
            'bloqueado': bloqueado,
            'calendario_id': b['calendario_id'],
          });
        }
      } else if (b != null && b.toString().trim().isNotEmpty) {
        cuposLibresBloques += 1;
        bloquesList.add({
          'hora': b.toString().trim(),
          'hora_label': b.toString().trim(),
          'cupos': 1,
          'bloqueado': false,
        });
      }
    }

    final cuposDiaResp = int.tryParse(
            (data['cupos_disponibles'] ?? data['cupos_libres'] ?? data['cupos_dia'] ?? 0)
                .toString()) ??
        0;

    final esOrdenLlegada = modalidad.contains('llegada') || bloquesList.isEmpty;
    final cuposFinal = cuposDiaResp > 0
        ? cuposDiaResp
        : (cuposLibresBloques > 0 ? cuposLibresBloques : _cuposDisponiblesDia);

    final calIdFinal = calIdResp > 0
        ? calIdResp
        : (calIdDesdeBloque > 0 ? calIdDesdeBloque : _calendarioIdActivo);

    final sinAtencionReal = (calIdFinal == null || calIdFinal <= 0) &&
        !esOrdenLlegada &&
        bloquesList.isEmpty &&
        cuposDiaResp <= 0;

    int siguientePaso = _pasoActual;
    if (avanzarPasoAutomatico && !sinAtencionReal) {
      siguientePaso = esOrdenLlegada ? 3 : 2;
    }

    final actualDiaMap =
        _disponibilidadMes[fechaIso] is Map ? Map.from(_disponibilidadMes[fechaIso] as Map) : {};

    setState(() {
      _calendarioIdActivo = calIdFinal;
      if (sedeIdResp > 0) _sedeIdActiva = sedeIdResp;
      if (sedeRespNombre.isNotEmpty) _sedeActivaNombre = sedeRespNombre;
      if (horarioResp.isNotEmpty) _horarioAtencionDia = horarioResp;
      _modalidadDia = esOrdenLlegada ? 'orden_llegada' : 'bloques';
      _cuposDisponiblesDia = sinAtencionReal ? 0 : cuposFinal;
      _bloquesHorarios = bloquesList;
      _disponibilidadMes[fechaIso] = {
        ...actualDiaMap,
        'fecha': fechaIso,
        'atiende': !sinAtencionReal,
        'disponible': !sinAtencionReal,
        'cupos_libres': sinAtencionReal ? 0 : cuposFinal,
        'calendario_id': calIdFinal,
        'sede': _sedeActivaNombre,
        'horario': _horarioAtencionDia,
      };
      _cargandoDisponibilidad = false;
      _pasoActual = siguientePaso;
    });

    if (avanzarPasoAutomatico && !sinAtencionReal && esOrdenLlegada && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'El ${_formatoDiaMesAno(fecha)} atiende en $_sedeActivaNombre por orden de llegada (quedan ($cuposFinal) cupos). Revisa y confirma tu cita.',
          ),
        ),
      );
    }
  }

  double get _totalSeleccionadoUsd {
    double suma = 0.0;
    for (final s in _serviciosDisponibles) {
      if (s is Map) {
        final id = (s['id_interno'] ?? '').toString();
        if (_serviciosSeleccionadosIds.contains(id)) {
          suma += (s['precio_num'] as double? ?? 0.0);
        }
      }
    }
    return suma;
  }

  double get _totalFinanciadoUsd {
    double suma = 0.0;
    for (final s in _serviciosDisponibles) {
      if (s is Map && _esServicioElegidoFinanciado(s)) {
        suma += (s['precio_num'] as double? ?? 0.0);
      }
    }
    return suma;
  }

  double get _totalContadoUsd {
    final diff = _totalSeleccionadoUsd - _totalFinanciadoUsd;
    return diff > 0 ? diff : 0.0;
  }

  List _nombresServiciosSeleccionados() {
    final nombres = [];
    for (final s in _serviciosDisponibles) {
      if (s is Map && _serviciosSeleccionadosIds.contains((s['id_interno'] ?? '').toString())) {
        nombres.add((s['nombre_srv'] ?? '').toString());
      }
    }
    return nombres;
  }

  List _detalleFinanciamientoSeleccionado() {
    final detalle = [];
    for (final s in _serviciosDisponibles) {
      if (s is Map && _serviciosSeleccionadosIds.contains((s['id_interno'] ?? '').toString())) {
        final esFin = _esServicioElegidoFinanciado(s);
        final cuotas = esFin ? (s['cuotas_num'] as int? ?? 1).clamp(1, 520) : 0;
        detalle.add({
          'servicio_id': int.tryParse((s['id'] ?? s['servicio_id'] ?? 0).toString()) ?? 0,
          'nombre_servicio': (s['nombre_srv'] ?? 'Servicio').toString(),
          'precio_usd': (s['precio_num'] as double? ?? 0.0),
          'financiado': esFin,
          'modalidad_pago': esFin ? 'financiado' : 'contado',
          'cuotas_semanales': cuotas,
          'frecuencia_cuotas': (s['frecuencia_str'] ?? 'semanal').toString(),
        });
      }
    }
    return detalle;
  }

  Future _confirmarReserva() async {
    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) return;

    final fechaNorm =
        DateTime(_fechaSeleccionada.year, _fechaSeleccionada.month, _fechaSeleccionada.day);
    final fechaMinUltima = _fechaMinimaUltimaCuota;
    if (fechaNorm.isBefore(fechaMinUltima)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Por el plan de cuotas (1ra hoy y última el día de la consulta), la fecha mínima es ${_formatoDiaMesAno(fechaMinUltima)}.',
          ),
        ),
      );
      return;
    }

    final claveFecha = _formatoFechaIso(_fechaSeleccionada);
    final infoDia = _disponibilidadMes[claveFecha] is Map ? _disponibilidadMes[claveFecha] as Map : null;
    final calId =
        _calendarioIdActivo ?? int.tryParse((infoDia?['calendario_id'] ?? 0).toString());

    if (calId == null || calId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecciona un día habilitado en verde en el calendario del especialista.'),
        ),
      );
      return;
    }

    if (_requierePasoHorario && _bloqueSeleccionado == null) {
      setState(() => _pasoActual = 2);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona un bloque horario disponible antes de confirmar.')),
      );
      return;
    }

    final seleccionadosNombres = _nombresServiciosSeleccionados();
    final serviciosIdsInt = [];
    for (final id in _serviciosSeleccionadosIds) {
      final parsed = int.tryParse(id.toString());
      if (parsed != null) serviciosIdsInt.add(parsed);
    }

    final medIdInt = _resolverMedicoId();
    final montoFinanciado = _totalFinanciadoUsd;
    final montoContado = _totalContadoUsd;
    final cuotasSemanales = _maxCuotasSeleccionadas;
    final detalleFin = _detalleFinanciamientoSeleccionado();

    setState(() => _enviandoReserva = true);

    final payload = {
      'paciente_id': pacienteId,
      'medico_id': medIdInt,
      'calendario_id': calId,
      if (_sedeIdActiva != null && _sedeIdActiva! > 0) 'sede_id': _sedeIdActiva,
      'sede': _sedeActivaNombre,
      'fecha_cita': claveFecha,
      'hora_cita': _bloqueSeleccionado ?? '08:00:00',
      'modalidad': _modalidadDia,
      'tipo_cita': _modalidadDia == 'orden_llegada'
          ? 'Orden de Llegada'
          : 'Hora Programada',
      'procedimiento': seleccionadosNombres.isNotEmpty
          ? seleccionadosNombres.join(' + ')
          : 'Consulta médica',
      if (serviciosIdsInt.isNotEmpty) 'servicios_ids': serviciosIdsInt,
      if (detalleFin.isNotEmpty) 'detalle_financiamiento': detalleFin,
      'total_usd': _totalSeleccionadoUsd,
      'monto_contado_usd': montoContado,
      if (montoFinanciado > 0) 'es_financiado': 1,
      if (montoFinanciado > 0) 'monto_financiado_usd': montoFinanciado,
      if (montoFinanciado > 0) 'cuotas_semanales': cuotasSemanales > 0 ? cuotasSemanales : 1,
      if (montoFinanciado > 0) 'fecha_credito': _formatoFechaIso(_hoySoloFecha),
    };

    final res = await ApiService.agendarCitaPaciente(payload);
    if (!mounted) return;

    final ok = res is Map && (res['status'] == 'success' || res['ok'] == true);

    setState(() => _enviandoReserva = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          (res is Map ? res['mensaje']?.toString() : null) ??
              (ok ? 'Cita agendada correctamente.' : 'No se pudo completar la reserva.'),
        ),
      ),
    );

    if (ok) {
      widget.onVolver();
      if (widget.onCitaAgendada != null) {
        widget.onCitaAgendada!();
      }
    }
  }

  Widget _construirIndicadorPasos(AppThemeController tema) {
    const pasos = [
      '1. Servicios',
      '2. Fecha',
      '3. Horario',
      '4. Confirmación',
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Avance de reserva · Paso ${_pasoActual + 1} de ${pasos.length}',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.primary),
              ),
              Text(
                '${(((_pasoActual + 1) / pasos.length) * 100).round()}%',
                style:
                    TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (_pasoActual + 1) / pasos.length,
              minHeight: 7,
              backgroundColor: tema.borderSoft,
              valueColor: AlwaysStoppedAnimation(tema.primary),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(pasos.length, (i) {
              final completado = i < _pasoActual;
              final activo = i == _pasoActual;
              final esPasoHorarioOmitido = i == 2 && !_requierePasoHorario;

              return Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    if (i == 2 && !_requierePasoHorario) {
                      setState(() => _pasoActual = 3);
                      return;
                    }
                    setState(() => _pasoActual = i);
                  },
                  child: Container(
                    margin: EdgeInsets.only(right: i < pasos.length - 1 ? 8 : 0),
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                    decoration: BoxDecoration(
                      color: activo
                          ? tema.primary
                          : (completado ? const Color(0xFFD1FAE5) : tema.background),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: activo
                            ? tema.primary
                            : (completado ? const Color(0xFF10B981) : tema.borderSoft),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          completado ? Icons.check_circle : Icons.radio_button_checked,
                          size: 15,
                          color: activo
                              ? Colors.white
                              : (completado ? const Color(0xFF065F46) : tema.textSecondary),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            esPasoHorarioOmitido ? '3. Orden llegada' : pasos[i],
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: activo
                                  ? Colors.white
                                  : (completado ? const Color(0xFF065F46) : tema.textSecondary),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _construirCalendarioVisualMes(AppThemeController tema) {
    final hoy = _hoySoloFecha;
    final fechaMinUltima = _fechaMinimaUltimaCuota;
    final hayRestriccionCuotas = fechaMinUltima.isAfter(hoy);

    final primerDiaMes = DateTime(_mesCalendario.year, _mesCalendario.month, 1);
    final totalDiasMes = DateTime(_mesCalendario.year, _mesCalendario.month + 1, 0).day;
    final offsetInicial = primerDiaMes.weekday - 1;

    final claveSel = _formatoFechaIso(_fechaSeleccionada);
    final infoSel = _disponibilidadMes[claveSel] is Map ? _disponibilidadMes[claveSel] as Map : null;
    final hayDiaActivoSeleccionado = infoSel != null &&
        (infoSel['disponible'] == true || infoSel['atiende'] == true) &&
        !_fechaSeleccionada.isBefore(hoy) &&
        !_fechaSeleccionada.isBefore(fechaMinUltima);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hayRestriccionCuotas)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFF59E0B)),
              ),
              child: Text(
                'Plan de cuotas activo ($_maxCuotasSeleccionadas cuotas): 1ra cuota hoy y última cuota el día de la consulta. Puedes agendar a partir del ${_formatoDiaMesAno(fechaMinUltima)}.',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF92400E),
                ),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: 'Mes anterior',
                onPressed: () async {
                  final prev = DateTime(_mesCalendario.year, _mesCalendario.month - 1, 1);
                  setState(() => _mesCalendario = prev);
                  await _cargarDisponibilidadMes(prev);
                  await _seleccionarPrimerDiaDisponibleEnMes();
                },
                icon: const Icon(Icons.chevron_left),
              ),
              Text(
                '${_nombresMeses[(_mesCalendario.month - 1).clamp(0, 11)]} ${_mesCalendario.year}',
                style:
                    TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
              IconButton(
                tooltip: 'Mes siguiente',
                onPressed: () async {
                  final next = DateTime(_mesCalendario.year, _mesCalendario.month + 1, 1);
                  setState(() => _mesCalendario = next);
                  await _cargarDisponibilidadMes(next);
                  await _seleccionarPrimerDiaDisponibleEnMes();
                },
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1FAE5),
                      border: Border.all(color: const Color(0xFF10B981)),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Text('Atiende / Disponible', style: TextStyle(fontSize: 11.5)),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: tema.primary,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Text('Seleccionado', style: TextStyle(fontSize: 11.5)),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      border: Border.all(color: const Color(0xFFD1D5DB)),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Text('No disponible / No atiende', style: TextStyle(fontSize: 11.5)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: _diasSemanaCortos
                .map((d) => Expanded(
                      child: Center(
                        child: Text(
                          d,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: tema.textSecondary,
                          ),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),
          if (_cargandoMes)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: offsetInicial + totalDiasMes,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                childAspectRatio: 0.92,
              ),
              itemBuilder: (context, idx) {
                if (idx < offsetInicial) {
                  return const SizedBox.shrink();
                }
                final diaNum = idx - offsetInicial + 1;
                final fecha = DateTime(_mesCalendario.year, _mesCalendario.month, diaNum);
                final clave = _formatoFechaIso(fecha);
                final esPasado = fecha.isBefore(hoy);
                final bloqueadoPorCuotas = fecha.isBefore(fechaMinUltima);
                final infoDia = _disponibilidadMes[clave] is Map ? _disponibilidadMes[clave] as Map : null;

                final bool habilitado = !esPasado &&
                    !bloqueadoPorCuotas &&
                    infoDia != null &&
                    (infoDia['disponible'] == true || infoDia['atiende'] == true);

                final int cupos = habilitado
                    ? (int.tryParse((infoDia['cupos_libres'] ?? infoDia['cupos'] ?? 0).toString()) ??
                        0)
                    : 0;

                final estaSeleccionada = habilitado && clave == _formatoFechaIso(_fechaSeleccionada);

                Color bg;
                Color border;
                Color txtColor;

                if (estaSeleccionada) {
                  bg = tema.primary;
                  border = tema.primary;
                  txtColor = Colors.white;
                } else if (habilitado) {
                  bg = const Color(0xFFD1FAE5);
                  border = const Color(0xFF10B981);
                  txtColor = const Color(0xFF065F46);
                } else {
                  bg = const Color(0xFFF3F4F6);
                  border = const Color(0xFFE5E7EB);
                  txtColor = const Color(0xFF9CA3AF);
                }

                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: habilitado
                      ? () => _cargarDisponibilidadDia(fecha, avanzarPasoAutomatico: true)
                      : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: border, width: estaSeleccionada ? 1.8 : 1),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$diaNum',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: txtColor,
                          ),
                        ),
                        if (habilitado) ...[
                          const SizedBox(height: 2),
                          Text(
                            'quedan ($cupos) cupos disponibles',
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 8.5,
                              height: 1.1,
                              fontWeight: FontWeight.w600,
                              color: txtColor,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          if (hayDiaActivoSeleccionado) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF10B981)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Día seleccionado: ${_formatoDiaMesAno(_fechaSeleccionada)} · $_cuposDisponiblesDia cupo(s) disponible(s)',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF065F46),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Sede: $_sedeActivaNombre',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF047857)),
                  ),
                  Text(
                    _modalidadDia == 'orden_llegada'
                        ? 'Modalidad: Por orden de llegada${_horarioAtencionDia.isNotEmpty ? ' ($_horarioAtencionDia)' : ''}'
                        : 'Horario de atención: ${_horarioAtencionDia.isNotEmpty ? _horarioAtencionDia : 'Por bloques disponibles'}',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF047857)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final nombre = _resolverNombreMedico();
    final esp = _resolverEspecialidadMedico();

    final serviciosVisibles = _serviciosDisponibles.where((s) {
      if (s is! Map) return false;
      if (_soloFinanciados) {
        return s['es_financiado_flag'] == true;
      }
      return true;
    }).toList();

    final claveActual = _formatoFechaIso(_fechaSeleccionada);
    final infoActualMap =
        _disponibilidadMes[claveActual] is Map ? _disponibilidadMes[claveActual] as Map : null;
    final diaActualHabilitado = infoActualMap?['disponible'] == true &&
        !_fechaSeleccionada.isBefore(_hoySoloFecha) &&
        !_fechaSeleccionada.isBefore(_fechaMinimaUltimaCuota);

    final montoFin = _totalFinanciadoUsd;
    final montoCont = _totalContadoUsd;
    final cuotasMax = _maxCuotasSeleccionadas;
    final cuotaSemanalEst = (montoFin > 0 && cuotasMax > 0) ? (montoFin / cuotasMax) : 0.0;
    final nombresElegidos = _nombresServiciosSeleccionados();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _construirIndicadorPasos(tema),
        const SizedBox(height: 16),
        if (_pasoActual == 0)
          Container(
            padding: const EdgeInsets.all(16),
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
                        'Paso 1: Elige los servicios, combos o financiados',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
                      ),
                    ),
                    FilterChip(
                      label: const Text('Solo financiados', style: TextStyle(fontSize: 12)),
                      selected: _soloFinanciados,
                      onSelected: (v) => setState(() => _soloFinanciados = v),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_cargandoServicios)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (serviciosVisibles.isEmpty)
                  Text(
                    _soloFinanciados
                        ? 'Este especialista no tiene servicios financiados activos en este momento.'
                        : 'Este especialista no tiene servicios adicionales listados; puedes continuar con consulta general.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  )
                else
                  ...serviciosVisibles.map((rawS) {
                    final s = rawS as Map;
                    final id = (s['id_interno'] ?? '').toString();
                    final titulo = (s['nombre_srv'] ?? '').toString();
                    final precio = (s['precio_num'] as double? ?? 0.0);
                    final esCombo = s['es_combo_flag'] == true;
                    final admiteFinanciamiento = s['es_financiado_flag'] == true;
                    final cuotas = (s['cuotas_num'] as int? ?? 1);
                    final frecuencia = (s['frecuencia_str'] ?? 'semanal').toString();
                    final marcado = _serviciosSeleccionadosIds.contains(id);
                    final elegidoFinanciado = _esServicioElegidoFinanciado(s);
                    final cuotaUnitaria = cuotas > 0 ? (precio / cuotas) : precio;

                    final partesSub = [];
                    if (precio > 0) partesSub.add('\$${precio.toStringAsFixed(2)} USD');
                    if (admiteFinanciamiento) {
                      partesSub.add(
                        cuotas > 1
                            ? 'Admite financiamiento ($cuotas cuotas $frecuencia · \$${cuotaUnitaria.toStringAsFixed(2)} c/u)'
                            : 'Admite financiamiento',
                      );
                    } else {
                      partesSub.add('Solo contado');
                    }

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: marcado ? tema.primary.withValues(alpha: 0.05) : tema.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: marcado ? tema.primary : tema.borderSoft,
                        ),
                      ),
                      child: Column(
                        children: [
                          CheckboxListTile(
                            value: marcado,
                            activeColor: tema.primary,
                            title: Text(
                              esCombo ? '[Combo] $titulo' : titulo,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: partesSub.isNotEmpty
                                ? Text(
                                    partesSub.join(' · '),
                                    style: TextStyle(
                                      color: admiteFinanciamiento
                                          ? const Color(0xFF0D9488)
                                          : tema.textSecondary,
                                      fontWeight: admiteFinanciamiento
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  )
                                : null,
                            secondary: Text(
                              '\$${precio.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: tema.primary,
                              ),
                            ),
                            onChanged: (val) async {
                              setState(() {
                                if (val == true) {
                                  _serviciosSeleccionadosIds.add(id);
                                  if (admiteFinanciamiento) {
                                    _serviciosModoFinanciadoIds.add(id);
                                  }
                                } else {
                                  _serviciosSeleccionadosIds.remove(id);
                                  _serviciosModoFinanciadoIds.remove(id);
                                }
                              });
                              await _aplicarReglaFechaPorCuotas();
                            },
                          ),
                          if (marcado && admiteFinanciamiento)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              child: Row(
                                children: [
                                  const Text(
                                    'Modalidad de pago:',
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(width: 10),
                                  ChoiceChip(
                                    label: const Text('De Contado', style: TextStyle(fontSize: 12)),
                                    selected: !elegidoFinanciado,
                                    onSelected: (_) async {
                                      setState(() => _serviciosModoFinanciadoIds.remove(id));
                                      await _aplicarReglaFechaPorCuotas();
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  ChoiceChip(
                                    label: Text(
                                      'Financiado ($cuotas sem.)',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    selected: elegidoFinanciado,
                                    onSelected: (_) async {
                                      setState(() => _serviciosModoFinanciadoIds.add(id));
                                      await _aplicarReglaFechaPorCuotas();
                                    },
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total estimado: \$${_totalSeleccionadoUsd.toStringAsFixed(2)} USD',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.bold, color: tema.primary),
                        ),
                        if (montoFin > 0)
                          Text(
                            'Contado: \$${montoCont.toStringAsFixed(2)} · Financiado: \$${montoFin.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF0D9488),
                            ),
                          ),
                      ],
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tema.primary,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        await _aplicarReglaFechaPorCuotas();
                        if (mounted) setState(() => _pasoActual = 1);
                      },
                      icon: const Icon(Icons.arrow_forward, size: 16),
                      label: const Text('Siguiente: Fecha'),
                    ),
                  ],
                ),
              ],
            ),
          )
        else if (_pasoActual == 1)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Paso 2: Selecciona un día habilitado en el calendario',
                  style:
                      TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  'Al tocar un día en verde pasarás automáticamente a elegir el bloque horario o a la confirmación si es por orden de llegada.',
                  style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                ),
                const SizedBox(height: 10),
                _construirCalendarioVisualMes(tema),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _pasoActual = 0),
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text('Anterior: Servicios'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tema.primary,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: diaActualHabilitado
                          ? () => _cargarDisponibilidadDia(
                                _fechaSeleccionada,
                                avanzarPasoAutomatico: true,
                              )
                          : null,
                      icon: const Icon(Icons.arrow_forward, size: 16),
                      label: const Text('Continuar con fecha seleccionada'),
                    ),
                  ],
                ),
              ],
            ),
          )
        else if (_pasoActual == 2)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Paso 3: Selecciona el bloque u horario (${_formatoDiaMesAno(_fechaSeleccionada)})',
                  style:
                      TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
                const SizedBox(height: 6),
                Text(
                  'Sede de atención: $_sedeActivaNombre${_horarioAtencionDia.isNotEmpty ? ' · Turno: $_horarioAtencionDia' : ''}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: tema.primary,
                  ),
                ),
                const SizedBox(height: 12),
                if (_cargandoDisponibilidad)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (!_requierePasoHorario)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1FAE5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Este día se atiende por orden de llegada en $_sedeActivaNombre (quedan ($_cuposDisponiblesDia) cupos disponibles).',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF065F46),
                      ),
                    ),
                  )
                else
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: _bloquesHorarios.map((rawB) {
                      final mapB = rawB as Map;
                      final hora = (mapB['hora'] ?? '').toString();
                      final label = (mapB['hora_label'] ?? hora).toString();
                      final bloqueado = mapB['bloqueado'] == true;
                      final elegida = _bloqueSeleccionado == hora;

                      return ChoiceChip(
                        label: Text(bloqueado ? '$label (Ocupado)' : label),
                        selected: elegida,
                        onSelected: bloqueado
                            ? null
                            : (sel) {
                                setState(() {
                                  _bloqueSeleccionado = sel ? hora : null;
                                  final sedeBloque = (mapB['sede'] ?? '').toString().trim();
                                  if (sedeBloque.isNotEmpty) {
                                    _sedeActivaNombre = sedeBloque;
                                  }
                                });
                              },
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _pasoActual = 1),
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text('Anterior: Fecha'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tema.primary,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: (!_requierePasoHorario || _bloqueSeleccionado != null)
                          ? () => setState(() => _pasoActual = 3)
                          : null,
                      icon: const Icon(Icons.arrow_forward, size: 16),
                      label: const Text('Siguiente: Confirmación'),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Paso 4: Revisa y confirma tu cita',
                  style:
                      TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
                if (!_requierePasoHorario) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1FAE5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF10B981)),
                    ),
                    child: Text(
                      'Modalidad de atención: Por orden de llegada en $_sedeActivaNombre (quedan ($_cuposDisponiblesDia) cupos disponibles).',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF065F46),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text('Especialista: $nombre ($esp)', style: const TextStyle(fontSize: 13.5)),
                const SizedBox(height: 6),
                Text('Sede: $_sedeActivaNombre', style: const TextStyle(fontSize: 13.5)),
                const SizedBox(height: 6),
                Text(
                  'Servicios: ${nombresElegidos.isEmpty ? 'Consulta médica' : nombresElegidos.join(' + ')}',
                  style: const TextStyle(fontSize: 13.5),
                ),
                const SizedBox(height: 6),
                Text(
                  'Fecha de atención: ${_formatoDiaMesAno(_fechaSeleccionada)}',
                  style: const TextStyle(fontSize: 13.5),
                ),
                const SizedBox(height: 6),
                Text(
                  'Horario: ${_bloqueSeleccionado ?? (_horarioAtencionDia.isNotEmpty ? 'Por orden de llegada ($_horarioAtencionDia)' : 'Por orden de llegada')}',
                  style: const TextStyle(fontSize: 13.5),
                ),
                const Divider(height: 20),
                if (montoFin > 0) ...[
                  if (montoCont > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        'Monto de contado: \$${montoCont.toStringAsFixed(2)} USD',
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    ),
                  Text(
                    'Monto financiado: \$${montoFin.toStringAsFixed(2)} USD ($cuotasMax cuota(s) semanal(es) de ~\$${cuotaSemanalEst.toStringAsFixed(2)} USD)',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0D9488),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '• 1ra cuota (Hoy): \$${cuotaSemanalEst.toStringAsFixed(2)} USD · Última cuota: ${_formatoDiaMesAno(_fechaSeleccionada)}',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF0F766E)),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline, size: 16, color: Color(0xFFB91C1C)),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Importante: Las citas con servicios financiados no admiten cancelación ni reembolso. En caso de requerirlo, podrás reprogramar la fecha de tu consulta.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF991B1B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  'Total estimado: \$${_totalSeleccionadoUsd.toStringAsFixed(2)} USD',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.primary),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _pasoActual = _requierePasoHorario ? 2 : 1),
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text('Anterior'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: tema.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: _enviandoReserva ? null : _confirmarReserva,
                        icon: const Icon(Icons.check_circle_outline, size: 18),
                        label: Text(_enviandoReserva ? 'Confirmando cita...' : 'Confirmar Cita'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}