import 'dart:convert';
import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/theme_service.dart';
import 'agendar/agendar_helpers.dart';
import 'agendar/agendar_paso1_identificacion.dart';
import 'agendar/agendar_paso2_registro.dart';
import 'agendar/agendar_paso3_servicios.dart';
import 'agendar/agendar_paso4_calendario.dart';
import 'agendar/agendar_paso5_confirmacion.dart';

class BiolinkAgendarCitaWidget extends StatefulWidget {
  final int medicoId;
  final List sedes;
  final List servicios;
  final List calendarios;
  final int? sedeInicialId;
  final void Function(String mensaje, {bool esError}) onMostrarSnack;
  final VoidCallback? onCitaAgendada;

  const BiolinkAgendarCitaWidget({
    super.key,
    required this.medicoId,
    required this.sedes,
    required this.servicios,
    this.calendarios = const [],
    this.sedeInicialId,
    required this.onMostrarSnack,
    this.onCitaAgendada,
  });

  @override
  State<BiolinkAgendarCitaWidget> createState() => _BiolinkAgendarCitaWidgetState();
}

class _BiolinkAgendarCitaWidgetState extends State<BiolinkAgendarCitaWidget> {
  // Navegación del asistente de 5 pasos
  int _pasoActual = 1;

  // PASO 1: Identificación y WhatsApp
  String _tipoDocumento = 'V';
  final _cedulaCtrl = TextEditingController();
  String _codigoPaisWhatsapp = 'VE';
  final _whatsappCtrl = TextEditingController();
  bool _verificandoPaciente = false;
  bool _pacienteExistente = false;
  int? _pacienteId;

  // PASO 2: Registro de Paciente Nuevo
  final _primerNombreCtrl = TextEditingController();
  final _segundoNombreCtrl = TextEditingController();
  final _primerApellidoCtrl = TextEditingController();
  final _segundoApellidoCtrl = TextEditingController();
  final _fnacCtrl = TextEditingController();
  int? _edadExistente;
  String _sexo = 'Femenino';
  final _emailCtrl = TextEditingController();

  // PASO 3: Selección múltiple de servicios y modalidad Contado / Financiado
  String _filtroServicios = 'todos';
  final Map _serviciosSeleccionados = {};

  // PASO 4: Calendario mensual visual, Sede por día y Bloque horario / Orden de llegada
  List _calendariosActivos = [];
  DateTime _mesVisible = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime? _fechaSeleccionada;
  final Map _cuposPorFechaIso = {};
  final Map _sedePorFechaIso = {};
  final Map _configDiaPorFechaIso = {};
  bool _cargandoMes = false;

  int? _sedeActivaId;
  String _nombreSedeActiva = '';
  String _direccionSedeActiva = '';
  List _bloquesHorarios = [];
  String? _horaSeleccionada;
  bool _esOrdenLlegada = false;
  String _rangoOrdenLlegada = '';
  bool _cargandoHorasDia = false;

  // PASO 5: Confirmación
  bool _enviandoCita = false;
  bool _citaAgendadaExito = false;
  Map _respuestaCita = {};

  @override
  void initState() {
    super.initState();
    _calendariosActivos = List.from(widget.calendarios);
    _inicializarSedeDefault();
  }

  @override
  void dispose() {
    _cedulaCtrl.dispose();
    _whatsappCtrl.dispose();
    _primerNombreCtrl.dispose();
    _segundoNombreCtrl.dispose();
    _primerApellidoCtrl.dispose();
    _segundoApellidoCtrl.dispose();
    _fnacCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  int? _calcularEdadDesdeFecha(String fechaIso) {
    final texto = fechaIso.trim();
    if (texto.length < 10) return null;
    final nac = DateTime.tryParse(texto.substring(0, 10));
    if (nac == null) return null;
    final hoy = DateTime.now();
    int edad = hoy.year - nac.year;
    if (hoy.month < nac.month || (hoy.month == nac.month && hoy.day < nac.day)) {
      edad--;
    }
    return edad >= 0 ? edad : null;
  }

  Future _seleccionarFechaNacimiento() async {
    final ahora = DateTime.now();
    DateTime inicial = DateTime(ahora.year - 28, ahora.month, ahora.day);
    if (_fnacCtrl.text.trim().length >= 10) {
      final parsed = DateTime.tryParse(_fnacCtrl.text.trim().substring(0, 10));
      if (parsed != null) inicial = parsed;
    }

    final elegida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: DateTime(1920),
      lastDate: ahora,
    );
    if (elegida != null && mounted) {
      final iso =
          '${elegida.year.toString().padLeft(4, '0')}-${elegida.month.toString().padLeft(2, '0')}-${elegida.day.toString().padLeft(2, '0')}';
      setState(() {
        _fnacCtrl.text = iso;
        _edadExistente = _calcularEdadDesdeFecha(iso);
      });
    }
  }

  void _inicializarSedeDefault() {
    int? sedeId = widget.sedeInicialId;
    if (sedeId == null && widget.sedes.isNotEmpty && widget.sedes.first is Map) {
      sedeId = int.tryParse((widget.sedes.first['id'] ?? '').toString());
    }
    _asignarSedePorId(sedeId);
  }

  void _asignarSedePorId(int? sedeId) {
    _sedeActivaId = sedeId;
    String nombre = 'Consultorio Principal';
    String direccion = '';
    for (final s in widget.sedes) {
      if (s is Map) {
        final id = int.tryParse((s['id'] ?? '').toString());
        if (id != null && id == sedeId) {
          nombre = (s['nombre_sede'] ?? s['nombre'] ?? nombre).toString();
          direccion = (s['direccion'] ?? '').toString();
          break;
        }
      }
    }
    _nombreSedeActiva = nombre;
    _direccionSedeActiva = direccion;
  }

  List _serviciosActivos() {
    final activos = [];
    for (final s in widget.servicios) {
      if (s is Map) {
        final estado = (s['estado'] ?? s['estatus'] ?? 'activo').toString().toLowerCase();
        final activoBool = s['activo'];
        if (estado == 'inactivo' || estado == 'eliminado' || activoBool == false || activoBool == 0) {
          continue;
        }
        activos.add(s);
      }
    }
    return activos;
  }

  bool _medicoTieneServiciosFinanciados() {
    for (final s in _serviciosActivos()) {
      if (s is Map && AgendarHelpers.esServicioFinanciable(s)) return true;
    }
    return false;
  }

  int _maximoCuotasSeleccionadas() {
    int maxC = 1;
    _serviciosSeleccionados.forEach((_, item) {
      if (item is Map && item['modalidad'] == 'financiado') {
        final c = int.tryParse((item['cuotas'] ?? '1').toString()) ?? 1;
        if (c > maxC) maxC = c;
      }
    });
    return maxC;
  }

  DateTime _fechaMinimaAgendamiento() {
    final hoy = DateTime.now();
    final soloHoy = DateTime(hoy.year, hoy.month, hoy.day);
    final manana = soloHoy.add(const Duration(days: 1));
    final maxCuotas = _maximoCuotasSeleccionadas();

    if (maxCuotas > 1) {
      final minFinanciamiento = soloHoy.add(Duration(days: (maxCuotas - 1) * 7));
      return minFinanciamiento.isAfter(manana) ? minFinanciamiento : manana;
    }
    return manana;
  }

  double _totalContadoUsd() {
    double total = 0.0;
    _serviciosSeleccionados.forEach((_, item) {
      if (item is Map && item['modalidad'] == 'contado') {
        final srv = item['servicio'] as Map;
        total += double.tryParse((srv['precio_usd'] ?? srv['precio'] ?? '0').toString()) ?? 0.0;
      }
    });
    return total;
  }

  double _totalFinanciadoUsd() {
    double total = 0.0;
    _serviciosSeleccionados.forEach((_, item) {
      if (item is Map && item['modalidad'] == 'financiado') {
        final srv = item['servicio'] as Map;
        total += double.tryParse((srv['precio_usd'] ?? srv['precio'] ?? '0').toString()) ?? 0.0;
      }
    });
    return total;
  }

  double _montoPrimeraCuotaFinanciadaUsd() {
    double suma = 0.0;
    _serviciosSeleccionados.forEach((_, item) {
      if (item is Map && item['modalidad'] == 'financiado') {
        final srv = item['servicio'] as Map;
        final precio = double.tryParse((srv['precio_usd'] ?? srv['precio'] ?? '0').toString()) ?? 0.0;
        final cuotas = int.tryParse((item['cuotas'] ?? '2').toString()) ?? 2;
        if (cuotas > 0) {
          suma += (precio / cuotas);
        }
      }
    });
    return suma;
  }

  // ---------------------------------------------------------------------------
  // CONSULTAS A API Y LÓGICA DE PASO 1 A PASO 5
  // ---------------------------------------------------------------------------
  Future _verificarPacientePaso1() async {
    final docLimpio = _cedulaCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
    final whatsappNorm = AgendarHelpers.normalizarWhatsapp(_codigoPaisWhatsapp, _whatsappCtrl.text);

    if (docLimpio.isEmpty) {
      widget.onMostrarSnack('Ingresa tu número de documento de identidad.', esError: true);
      return;
    }
    if (whatsappNorm.length < 10) {
      widget.onMostrarSnack('Ingresa un número de WhatsApp válido.', esError: true);
      return;
    }

    setState(() => _verificandoPaciente = true);
    final res = await ApiService.verificarPacienteWhatsappBiolink(
      medicoId: widget.medicoId,
      whatsappNormalizado: whatsappNorm,
    );
    if (!mounted) return;

    Map pac = {};
    if (res is Map && (res['status'] == 'success' || res['encontrado'] == true)) {
      pac = res['paciente'] is Map
          ? Map.from(res['paciente'] as Map)
          : (res['data'] is Map ? Map.from(res['data'] as Map) : {});
    }

    final docRegistrado = (pac['cedula'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
    final coincideMismoPaciente = pac.isNotEmpty && (docRegistrado.isEmpty || docRegistrado == docLimpio);

    setState(() {
      _verificandoPaciente = false;
      if (coincideMismoPaciente) {
        _pacienteExistente = true;
        _pacienteId = int.tryParse((pac['id'] ?? pac['user_id'] ?? '').toString());
        _primerNombreCtrl.text = (pac['nombre'] ?? '').toString();
        _segundoNombreCtrl.text = (pac['segundo_nombre'] ?? '').toString();
        _primerApellidoCtrl.text = (pac['apellido'] ?? '').toString();
        _segundoApellidoCtrl.text = (pac['segundo_apellido'] ?? '').toString();
        _emailCtrl.text = (pac['email'] ?? pac['correo'] ?? '').toString();
        final fnacRaw = (pac['fecha_nacimiento'] ?? '').toString().trim();
        _fnacCtrl.text = fnacRaw.length >= 10 ? fnacRaw.substring(0, 10) : fnacRaw;
        _edadExistente = _calcularEdadDesdeFecha(_fnacCtrl.text) ??
            int.tryParse((pac['edad'] ?? '').toString());
        final sx = (pac['sexo'] ?? 'Femenino').toString();
        if (sx == 'Femenino' || sx == 'Masculino') _sexo = sx;

        _pasoActual = 3;
      } else {
        _pacienteExistente = false;
        _pacienteId = null;
        _primerNombreCtrl.clear();
        _segundoNombreCtrl.clear();
        _primerApellidoCtrl.clear();
        _segundoApellidoCtrl.clear();
        _fnacCtrl.clear();
        _edadExistente = null;
        _emailCtrl.clear();
        _pasoActual = 2;
      }
    });

    if (coincideMismoPaciente) {
      widget.onMostrarSnack('¡Bienvenido de nuevo, ${_primerNombreCtrl.text.trim()}!');
    }
  }

  void _validarPaso2YContinuar() {
    if (_primerNombreCtrl.text.trim().isEmpty) {
      widget.onMostrarSnack('Ingresa tu primer nombre.', esError: true);
      return;
    }
    if (_primerApellidoCtrl.text.trim().isEmpty) {
      widget.onMostrarSnack('Ingresa tu primer apellido.', esError: true);
      return;
    }
    if (_fnacCtrl.text.trim().isEmpty) {
      widget.onMostrarSnack('Selecciona tu fecha de nacimiento.', esError: true);
      return;
    }
    final edadCalc = _calcularEdadDesdeFecha(_fnacCtrl.text.trim());
    if (edadCalc == null || edadCalc < 0 || edadCalc > 120) {
      widget.onMostrarSnack('Selecciona una fecha de nacimiento válida.', esError: true);
      return;
    }
    _edadExistente = edadCalc;
    setState(() => _pasoActual = 3);
  }

  void _alternarServicioSeleccionado(Map srv) {
    final id = int.tryParse((srv['id'] ?? '0').toString()) ?? 0;
    if (id <= 0) return;

    setState(() {
      if (_serviciosSeleccionados.containsKey(id)) {
        _serviciosSeleccionados.remove(id);
      } else {
        _serviciosSeleccionados[id] = {
          'servicio': srv,
          'modalidad': 'contado',
          'cuotas': 1,
        };
      }
    });
  }

  void _cambiarModalidadServicio(int servicioId, String modalidad) {
    final actual = _serviciosSeleccionados[servicioId];
    if (actual is! Map) return;
    final srv = actual['servicio'] as Map;
    final cuotasCfg = int.tryParse((srv['cantidad_cuotas'] ?? srv['cuotas'] ?? '2').toString()) ?? 2;

    setState(() {
      _serviciosSeleccionados[servicioId] = {
        'servicio': srv,
        'modalidad': modalidad,
        'cuotas': modalidad == 'financiado' ? (cuotasCfg > 1 ? cuotasCfg : 2) : 1,
      };
    });
  }

  Future _irAPaso4Calendario() async {
    if (_serviciosSeleccionados.isEmpty) {
      widget.onMostrarSnack('Selecciona al menos un servicio o consulta.', esError: true);
      return;
    }

    final minFecha = _fechaMinimaAgendamiento();
    setState(() {
      _pasoActual = 4;
      _mesVisible = DateTime(minFecha.year, minFecha.month, 1);
      if (_fechaSeleccionada != null && _fechaSeleccionada!.isBefore(minFecha)) {
        _fechaSeleccionada = null;
        _bloquesHorarios = [];
        _horaSeleccionada = null;
      }
    });

    await _cargarDisponibilidadMensual();
  }

  List _clavesPosiblesDia(int weekday) {
    const mapa = {
      1: ['monday', 'lunes', 'mon', 'lun', '1'],
      2: ['tuesday', 'martes', 'tue', 'mar', '2'],
      3: ['wednesday', 'miercoles', 'miércoles', 'wed', 'mie', 'mié', '3'],
      4: ['thursday', 'jueves', 'thu', 'jue', '4'],
      5: ['friday', 'viernes', 'fri', 'vie', '5'],
      6: ['saturday', 'sabado', 'sábado', 'sat', 'sab', 'sáb', '6'],
      7: ['sunday', 'domingo', 'sun', 'dom', '7'],
    };
    return mapa[weekday] ?? [];
  }

  Map? _decodificarMapa(dynamic raw) {
    if (raw is Map) return Map.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map.from(decoded);
      } catch (_) {}
    }
    return null;
  }

  Map? _buscarConfigDiaEnCalendarios(int weekday) {
    final claves = _clavesPosiblesDia(weekday);
    for (final cal in _calendariosActivos) {
      if (cal is Map) {
        final estadoCal = (cal['estado'] ?? 'activo').toString().toLowerCase();
        if (estadoCal == 'inactivo' || estadoCal == 'eliminado') continue;

        final rawDias = _decodificarMapa(cal['dias_config'] ?? cal['dias'] ?? cal['dias_laborables']);
        if (rawDias != null) {
          for (final entry in rawDias.entries) {
            final kNorm = entry.key.toString().trim().toLowerCase();
            final cfgVal = _decodificarMapa(entry.value);
            if (claves.contains(kNorm) && cfgVal != null) {
              final activo = cfgVal['activo'];
              final habilitado = cfgVal['habilitado'];
              if (activo == false || activo == 0 || habilitado == false || habilitado == 0) {
                continue;
              }
              cfgVal['duracion_bloque'] = cfgVal['duracion_bloque'] ?? cal['duracion_bloque'] ?? 30;
              cfgVal['cupos_por_bloque'] = cfgVal['cupos_por_bloque'] ?? cal['cupos_por_bloque'] ?? 1;
              cfgVal['calendario_id'] = cal['id'];
              return cfgVal;
            }
          }
        }
      }
    }
    return null;
  }

  int _calcularCuposTotalesConfigDia(Map cfgDia) {
    final mod = (cfgDia['modalidad'] ?? 'bloques').toString().toLowerCase();
    if (mod == 'orden_llegada') {
      return int.tryParse((cfgDia['cupos_dia'] ?? cfgDia['cupos'] ?? cfgDia['cupos_por_bloque'] ?? '8').toString()) ?? 8;
    }
    final hIni = (cfgDia['hora_inicio'] ?? '08:00').toString();
    final hFin = (cfgDia['hora_fin'] ?? '12:00').toString();
    final duracion = int.tryParse((cfgDia['duracion_bloque'] ?? '30').toString()) ?? 30;
    final cuposPorBloque = int.tryParse((cfgDia['cupos_por_bloque'] ?? '1').toString()) ?? 1;

    final minIni = _horaAMinutos(hIni);
    final minFin = _horaAMinutos(hFin);
    if (minFin > minIni && duracion > 0) {
      final cantBloques = (minFin - minIni) ~/ duracion;
      if (cantBloques > 0) {
        return cantBloques * cuposPorBloque;
      }
    }
    return int.tryParse((cfgDia['cupos_dia'] ?? cfgDia['cupos'] ?? '6').toString()) ?? 6;
  }

  int _horaAMinutos(String hhmm) {
    final partes = hhmm.split(':');
    if (partes.length < 2) return 0;
    final h = int.tryParse(partes[0].replaceAll(RegExp(r'\D'), '')) ?? 0;
    final m = int.tryParse(partes[1].replaceAll(RegExp(r'\D'), '')) ?? 0;
    return (h * 60) + m;
  }

  Future _cargarDisponibilidadMensual() async {
    if (widget.medicoId <= 0) return;
    setState(() => _cargandoMes = true);

    if (_calendariosActivos.isEmpty) {
      final resCal = await ApiService.obtenerCalendariosMedico(widget.medicoId);
      if (!mounted) return;
      if (resCal is Map && (resCal['status'] == 'success' || resCal['ok'] == true)) {
        final rawList = resCal['data'] ?? resCal['calendarios'] ?? [];
        if (rawList is List) {
          _calendariosActivos = List.from(rawList);
        }
      }
    }

    final totalDias = DateTime(_mesVisible.year, _mesVisible.month + 1, 0).day;
    final minFecha = _fechaMinimaAgendamiento();

    final mapaLocalCupos = {};
    final mapaLocalSede = {};
    final mapaLocalCfg = {};

    for (int d = 1; d <= totalDias; d++) {
      final fecha = DateTime(_mesVisible.year, _mesVisible.month, d);
      if (fecha.isBefore(minFecha)) continue;

      final cfgDia = _buscarConfigDiaEnCalendarios(fecha.weekday);
      if (cfgDia != null) {
        final iso = AgendarHelpers.formatearIso(fecha);
        mapaLocalCfg[iso] = cfgDia;
        mapaLocalCupos[iso] = _calcularCuposTotalesConfigDia(cfgDia);

        final sedeNombre = (cfgDia['sede'] ?? _nombreSedeActiva).toString();
        int? sedeId;
        String sedeDir = '';
        for (final s in widget.sedes) {
          if (s is Map && (s['nombre_sede'] == sedeNombre || s['nombre'] == sedeNombre || s['direccion'] == sedeNombre)) {
            sedeId = int.tryParse((s['id'] ?? '').toString());
            sedeDir = (s['direccion'] ?? '').toString();
            break;
          }
        }
        mapaLocalSede[iso] = {
          'id': sedeId ?? _sedeActivaId,
          'nombre': sedeNombre,
          'direccion': sedeDir.isNotEmpty ? sedeDir : _direccionSedeActiva,
        };
      }
    }

    final consultas = [];
    for (int d = 1; d <= totalDias; d++) {
      final fecha = DateTime(_mesVisible.year, _mesVisible.month, d);
      if (fecha.isBefore(minFecha)) continue;
      final iso = AgendarHelpers.formatearIso(fecha);

      if (_calendariosActivos.isNotEmpty && !mapaLocalCupos.containsKey(iso)) {
        continue;
      }

      consultas.add(
        ApiService.obtenerDisponibilidadFecha(widget.medicoId, iso).then((res) {
          return {'iso': iso, 'res': res};
        }),
      );
    }

    final resultados = await Future.wait(consultas.cast<Future>());
    if (!mounted) return;

    final nuevosCupos = Map.from(mapaLocalCupos);
    final nuevasSedes = Map.from(mapaLocalSede);
    final nuevosCfg = Map.from(mapaLocalCfg);

    for (final item in resultados) {
      if (item is Map) {
        final iso = item['iso'].toString();
        final res = item['res'];
        if (res is Map) {
          final data = res['data'] is Map ? res['data'] as Map : res;
          final estadoDia = (data['estado'] ?? res['estado'] ?? '').toString().toLowerCase();
          final bloqueadoFlag = data['bloqueado'] == true ||
              res['bloqueado'] == true ||
              data['disponible'] == false ||
              res['disponible'] == false;

          if (bloqueadoFlag ||
              estadoDia == 'bloqueado' ||
              estadoDia == 'agotado' ||
              estadoDia == 'no_laboral') {
            nuevosCupos.remove(iso);
            nuevosCfg.remove(iso);
            continue;
          }

          if (res['status'] == 'success' || res['ok'] == true || res['disponible'] == true) {
            int cupos = 0;
            if (data['cupos_disponibles'] != null) {
              cupos = int.tryParse(data['cupos_disponibles'].toString()) ?? 0;
            } else {
              final lista = data['bloques'] ?? data['horarios'] ?? data['horas'] ?? data['slots'] ?? data['disponibles'] ?? [];
              if (lista is List) {
                for (final slot in lista) {
                  if (slot is Map) {
                    final ocupado = slot['ocupado'] == true ||
                        slot['bloqueado'] == true ||
                        slot['disponible'] == false;
                    if (!ocupado) {
                      cupos += int.tryParse((slot['cupos_disponibles'] ?? '1').toString()) ?? 1;
                    }
                  } else {
                    cupos += 1;
                  }
                }
              }
            }

            if (cupos > 0) {
              nuevosCupos[iso] = cupos;
            } else {
              nuevosCupos.remove(iso);
              nuevosCfg.remove(iso);
              continue;
            }

            final sedeNombre = (data['sede'] ?? data['nombre_sede'] ?? nuevasSedes[iso]?['nombre'] ?? _nombreSedeActiva).toString();
            final sedeDir = (data['direccion_sede'] ?? data['direccion'] ?? nuevasSedes[iso]?['direccion'] ?? _direccionSedeActiva).toString();
            final sedeId = int.tryParse((data['sede_id'] ?? nuevasSedes[iso]?['id'] ?? '').toString());
            nuevasSedes[iso] = {
              'id': sedeId ?? _sedeActivaId,
              'nombre': sedeNombre,
              'direccion': sedeDir,
            };
          }
        }
      }
    }

    setState(() {
      _configDiaPorFechaIso
        ..clear()
        ..addAll(nuevosCfg);
      _cuposPorFechaIso
        ..clear()
        ..addAll(nuevosCupos);
      _sedePorFechaIso
        ..clear()
        ..addAll(nuevasSedes);
      if (_fechaSeleccionada != null) {
        final selIso = AgendarHelpers.formatearIso(_fechaSeleccionada!);
        if (!nuevosCupos.containsKey(selIso)) {
          _fechaSeleccionada = null;
          _bloquesHorarios = [];
          _horaSeleccionada = null;
        }
      }
      _cargandoMes = false;
    });
  }

  Future _seleccionarDiaCalendario(DateTime fecha) async {
    final iso = AgendarHelpers.formatearIso(fecha);
    final cfgLocal = _configDiaPorFechaIso[iso] is Map
        ? Map.from(_configDiaPorFechaIso[iso] as Map)
        : (_buscarConfigDiaEnCalendarios(fecha.weekday) ?? {});

    setState(() {
      _fechaSeleccionada = fecha;
      _cargandoHorasDia = true;
      _bloquesHorarios = [];
      _horaSeleccionada = null;
      _esOrdenLlegada = false;
      _rangoOrdenLlegada = '';

      final infoSede = _sedePorFechaIso[iso];
      if (infoSede is Map) {
        _sedeActivaId = infoSede['id'] as int?;
        _nombreSedeActiva = (infoSede['nombre'] ?? _nombreSedeActiva).toString();
        _direccionSedeActiva = (infoSede['direccion'] ?? _direccionSedeActiva).toString();
      }
    });

    final res = await ApiService.obtenerDisponibilidadFecha(widget.medicoId, iso);
    if (!mounted) return;

    final modLocal = (cfgLocal['modalidad'] ?? '').toString().toLowerCase();
    bool ordenLlegada = modLocal == 'orden_llegada';
    String rango = '';
    String? horaAuto;
    final bloques = [];
    bool diaNoDisponible = false;
    String mensajeBloqueo = '';

    String hIni = (cfgLocal['hora_inicio'] ?? '').toString();
    String hFin = (cfgLocal['hora_fin'] ?? '').toString();

    if (res is Map) {
      final data = res['data'] is Map ? res['data'] as Map : res;
      final estadoDia = (data['estado'] ?? res['estado'] ?? '').toString().toLowerCase();

      if (data['bloqueado'] == true ||
          res['bloqueado'] == true ||
          data['disponible'] == false ||
          res['disponible'] == false ||
          estadoDia == 'bloqueado' ||
          estadoDia == 'agotado' ||
          estadoDia == 'no_laboral') {
        diaNoDisponible = true;
        mensajeBloqueo = (data['mensaje'] ?? res['mensaje'] ?? 'Este día ya no tiene cupos o fue bloqueado por el médico.').toString();
      }

      final modApi = (data['modalidad'] ?? res['modalidad'] ?? '').toString().toLowerCase();
      if (modApi == 'orden_llegada' || data['orden_llegada'] == true) {
        ordenLlegada = true;
      } else if (modApi == 'horario_especifico' || modApi == 'bloques') {
        ordenLlegada = false;
      }

      if (data['sede'] != null || data['nombre_sede'] != null) {
        _nombreSedeActiva = (data['nombre_sede'] ?? data['sede']).toString();
      }
      if (data['direccion_sede'] != null || data['direccion'] != null) {
        _direccionSedeActiva = (data['direccion_sede'] ?? data['direccion']).toString();
      }
      if (data['sede_id'] != null) {
        _sedeActivaId = int.tryParse(data['sede_id'].toString()) ?? _sedeActivaId;
      }

      if ((data['hora_inicio'] ?? '').toString().isNotEmpty) {
        hIni = data['hora_inicio'].toString();
      }
      if ((data['hora_fin'] ?? '').toString().isNotEmpty) {
        hFin = data['hora_fin'].toString();
      }

      if (!diaNoDisponible) {
        final lista = data['bloques'] ?? data['horarios'] ?? data['horas'] ?? data['slots'] ?? data['disponibles'] ?? [];
        if (lista is List) {
          for (final slot in lista) {
            if (slot is Map) {
              final ocupado = slot['ocupado'] == true ||
                  slot['bloqueado'] == true ||
                  slot['disponible'] == false;
              if (ocupado) continue;

              final modSlot = (slot['modalidad'] ?? '').toString().toLowerCase();
              final horaStr = (slot['hora'] ?? slot['hora_inicio'] ?? slot['label'] ?? '').toString();
              if (modSlot == 'orden_llegada') {
                ordenLlegada = true;
                if (horaStr.isNotEmpty) horaAuto = horaStr;
              } else if (horaStr.isNotEmpty) {
                bloques.add(horaStr.length >= 5 ? horaStr.substring(0, 5) : horaStr);
              }
            } else {
              final s = slot.toString();
              if (s.isNotEmpty) {
                bloques.add(s.length >= 5 ? s.substring(0, 5) : s);
              }
            }
          }
        }
      }
    }

    if (diaNoDisponible || (!ordenLlegada && bloques.isEmpty)) {
      setState(() {
        _cuposPorFechaIso.remove(iso);
        _configDiaPorFechaIso.remove(iso);
        _fechaSeleccionada = null;
        _bloquesHorarios = [];
        _horaSeleccionada = null;
        _esOrdenLlegada = false;
        _rangoOrdenLlegada = '';
        _cargandoHorasDia = false;
      });
      widget.onMostrarSnack(
        mensajeBloqueo.isNotEmpty
            ? mensajeBloqueo
            : 'No hay horarios disponibles para esta fecha.',
        esError: true,
      );
      return;
    }

    if (hIni.isNotEmpty && hFin.isNotEmpty) {
      rango = '${hIni.substring(0, hIni.length >= 5 ? 5 : hIni.length)} a ${hFin.substring(0, hFin.length >= 5 ? 5 : hFin.length)}';
    }

    if (ordenLlegada && horaAuto == null) {
      horaAuto = hIni.isNotEmpty ? (hIni.length >= 5 ? hIni.substring(0, 5) : hIni) : '08:00';
    }

    setState(() {
      _esOrdenLlegada = ordenLlegada;
      _rangoOrdenLlegada = rango;
      _bloquesHorarios = bloques;
      _horaSeleccionada = ordenLlegada ? horaAuto : null;
      _cargandoHorasDia = false;
    });

    if (ordenLlegada) {
      setState(() => _pasoActual = 5);
    }
  }

  void _avanzarAPaso5Confirmacion() {
    if (_fechaSeleccionada == null) {
      widget.onMostrarSnack('Selecciona un día disponible en el calendario.', esError: true);
      return;
    }
    if (!_esOrdenLlegada && (_horaSeleccionada == null || _horaSeleccionada!.isEmpty)) {
      widget.onMostrarSnack('Selecciona un bloque horario para continuar.', esError: true);
      return;
    }
    setState(() => _pasoActual = 5);
  }

  Future _confirmarYAgendarCita() async {
    if (_fechaSeleccionada == null) return;
    setState(() => _enviandoCita = true);

    final serviciosPayload = [];
    final detalleFinanciamiento = [];

    _serviciosSeleccionados.forEach((id, item) {
      if (item is Map) {
        final srv = item['servicio'] as Map;
        final mod = item['modalidad'].toString();
        final cuotas = int.tryParse((item['cuotas'] ?? '1').toString()) ?? 1;
        final precio = double.tryParse((srv['precio_usd'] ?? srv['precio'] ?? '0').toString()) ?? 0.0;
        final nombreSrv = (srv['nombre'] ?? srv['nombre_servicio'] ?? '').toString();
        final montoCuota = cuotas > 0 ? double.parse((precio / cuotas).toStringAsFixed(2)) : precio;

        serviciosPayload.add({
          'servicio_id': id,
          'nombre': nombreSrv,
          'precio_usd': precio,
          'modalidad_pago': mod,
          'cantidad_cuotas': cuotas,
          'monto_cuota_usd': montoCuota,
        });

        if (mod == 'financiado' && cuotas > 1) {
          detalleFinanciamiento.add({
            'servicio_id': id,
            'nombre': nombreSrv,
            'total_usd': precio,
            'cuotas': cuotas,
            'monto_cuota_usd': montoCuota,
          });
        }
      }
    });

    final cedulaLimpia = _cedulaCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
    final whatsappNorm = AgendarHelpers.normalizarWhatsapp(_codigoPaisWhatsapp, _whatsappCtrl.text);
    final primerServicioId = serviciosPayload.isNotEmpty ? serviciosPayload.first['servicio_id'] : null;
    final iso = AgendarHelpers.formatearIso(_fechaSeleccionada!);
    final cfgDia = _configDiaPorFechaIso[iso] is Map ? _configDiaPorFechaIso[iso] as Map : {};
    final totalContado = double.parse(_totalContadoUsd().toStringAsFixed(2));
    final totalFinanciado = double.parse(_totalFinanciadoUsd().toStringAsFixed(2));
    final tieneFinanciamiento = totalFinanciado > 0;
    final maxCuotas = _maximoCuotasSeleccionadas();

    final fnacLimpia = _fnacCtrl.text.trim();
    final edadCalculadaFinal = _calcularEdadDesdeFecha(fnacLimpia) ?? _edadExistente;

    final payload = {
      'medico_id': widget.medicoId,
      'calendario_id': cfgDia['calendario_id'],
      'paciente_id': _pacienteId,
      'sede_id': _sedeActivaId,
      'sede': _nombreSedeActiva,
      'servicio_id': primerServicioId,
      'servicios': serviciosPayload,
      'total_usd': double.parse((totalContado + totalFinanciado).toStringAsFixed(2)),
      'monto_contado_usd': totalContado,
      'total_contado_usd': totalContado,
      'monto_financiado_usd': totalFinanciado,
      'total_financiado_usd': totalFinanciado,
      'es_financiado': tieneFinanciamiento ? 1 : 0,
      'tiene_financiamiento': tieneFinanciamiento,
      'cuotas_semanales': tieneFinanciamiento ? maxCuotas : 1,
      'max_cuotas': tieneFinanciamiento ? maxCuotas : 1,
      'detalle_financiamiento': detalleFinanciamiento,
      'modalidad': _esOrdenLlegada ? 'orden_llegada' : 'bloques',
      'tipo_cita': _esOrdenLlegada ? 'Orden de Llegada' : 'Hora Programada',
      'tipo_identificacion': _tipoDocumento,
      'cedula': cedulaLimpia,
      'whatsapp': whatsappNorm,
      'pais_codigo': _codigoPaisWhatsapp,
      'nombre': _primerNombreCtrl.text.trim(),
      'segundo_nombre': _segundoNombreCtrl.text.trim(),
      'apellido': _primerApellidoCtrl.text.trim(),
      'segundo_apellido': _segundoApellidoCtrl.text.trim(),
      'fecha_nacimiento': fnacLimpia,
      'edad': edadCalculadaFinal,
      'sexo': _sexo,
      'email': _emailCtrl.text.trim(),
      'fecha_cita': iso,
      'hora_cita': _horaSeleccionada ?? '08:00',
    };

    final res = await ApiService.agendarCitaBiolink(payload);
    if (!mounted) return;
    setState(() => _enviandoCita = false);

    if (res is Map && (res['status'] == 'success' || res['ok'] == true)) {
      final dataRes = res['data'] is Map ? Map.from(res['data'] as Map) : Map.from(res);
      setState(() {
        _citaAgendadaExito = true;
        _respuestaCita = dataRes;
      });
      widget.onMostrarSnack(
        (res['mensaje'] ?? '¡Cita agendada y cuotas registradas correctamente!').toString(),
      );
    } else {
      final msgError = (res is Map ? (res['mensaje'] ?? res['message'] ?? res['error']) : null)?.toString() ??
          'No se pudo completar el agendamiento.';
      widget.onMostrarSnack(msgError, esError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    if (_citaAgendadaExito) {
      return AgendarComprobanteExito(
        tema: tema,
        respuestaCita: _respuestaCita,
        fechaSeleccionada: _fechaSeleccionada,
        nombreSedeActiva: _nombreSedeActiva,
        onFinalizar: () {
          setState(() {
            _citaAgendadaExito = false;
            _pasoActual = 1;
            _serviciosSeleccionados.clear();
            _fechaSeleccionada = null;
            _horaSeleccionada = null;
          });
          widget.onCitaAgendada?.call();
        },
      );
    }

    final nombreCompleto =
        '${_primerNombreCtrl.text.trim()} ${_segundoNombreCtrl.text.trim()} ${_primerApellidoCtrl.text.trim()} ${_segundoApellidoCtrl.text.trim()}'
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
    final cedulaLimpia = _cedulaCtrl.text.trim().replaceAll(RegExp(r'\D'), '');

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AgendarHelpers.construirBarraProgreso(tema, _pasoActual),
          const SizedBox(height: 18),
          if (_pasoActual == 1)
            AgendarPaso1Identificacion(
              tema: tema,
              tipoDocumento: _tipoDocumento,
              onTipoDocumentoChanged: (v) => setState(() => _tipoDocumento = v),
              cedulaCtrl: _cedulaCtrl,
              codigoPaisWhatsapp: _codigoPaisWhatsapp,
              onCodigoPaisChanged: (v) => setState(() => _codigoPaisWhatsapp = v),
              whatsappCtrl: _whatsappCtrl,
              onWhatsappChanged: () => setState(() {}),
              verificandoPaciente: _verificandoPaciente,
              onVerificarYContinuar: _verificarPacientePaso1,
            ),
          if (_pasoActual == 2)
            AgendarPaso2Registro(
              tema: tema,
              primerNombreCtrl: _primerNombreCtrl,
              segundoNombreCtrl: _segundoNombreCtrl,
              primerApellidoCtrl: _primerApellidoCtrl,
              segundoApellidoCtrl: _segundoApellidoCtrl,
              fnacCtrl: _fnacCtrl,
              onSeleccionarFechaNacimiento: _seleccionarFechaNacimiento,
              edadCalculada: _calcularEdadDesdeFecha(_fnacCtrl.text),
              sexo: _sexo,
              onSexoChanged: (v) => setState(() => _sexo = v),
              emailCtrl: _emailCtrl,
              onAtras: () => setState(() => _pasoActual = 1),
              onContinuar: _validarPaso2YContinuar,
            ),
          if (_pasoActual == 3)
            AgendarPaso3Servicios(
              tema: tema,
              serviciosActivos: _serviciosActivos(),
              tieneServiciosFinanciados: _medicoTieneServiciosFinanciados(),
              filtroServicios: _filtroServicios,
              onFiltroChanged: (v) => setState(() => _filtroServicios = v),
              serviciosSeleccionados: _serviciosSeleccionados,
              onAlternarServicio: (srv) => _alternarServicioSeleccionado(srv),
              onCambiarModalidad: _cambiarModalidadServicio,
              totalContadoUsd: _totalContadoUsd(),
              totalFinanciadoUsd: _totalFinanciadoUsd(),
              onAtras: () => setState(() => _pasoActual = _pacienteExistente ? 1 : 2),
              onContinuar: _irAPaso4Calendario,
            ),
          if (_pasoActual == 4)
            AgendarPaso4Calendario(
              tema: tema,
              tieneFinanciamiento: _totalFinanciadoUsd() > 0,
              fechaMinima: _fechaMinimaAgendamiento(),
              mesVisible: _mesVisible,
              onMesAnterior: () {
                setState(() {
                  _mesVisible = DateTime(_mesVisible.year, _mesVisible.month - 1, 1);
                });
                _cargarDisponibilidadMensual();
              },
              onMesSiguiente: () {
                setState(() {
                  _mesVisible = DateTime(_mesVisible.year, _mesVisible.month + 1, 1);
                });
                _cargarDisponibilidadMensual();
              },
              cargandoMes: _cargandoMes,
              cuposPorFechaIso: _cuposPorFechaIso,
              fechaSeleccionada: _fechaSeleccionada,
              onSeleccionarDia: _seleccionarDiaCalendario,
              nombreSedeActiva: _nombreSedeActiva,
              direccionSedeActiva: _direccionSedeActiva,
              cargandoHorasDia: _cargandoHorasDia,
              esOrdenLlegada: _esOrdenLlegada,
              rangoOrdenLlegada: _rangoOrdenLlegada,
              bloquesHorarios: _bloquesHorarios,
              horaSeleccionada: _horaSeleccionada,
              onSeleccionarHora: (h) => setState(() => _horaSeleccionada = h),
              onAtras: () => setState(() => _pasoActual = 3),
              onContinuar: _avanzarAPaso5Confirmacion,
            ),
          if (_pasoActual == 5)
            AgendarPaso5Confirmacion(
              tema: tema,
              nombreCompletoPaciente: nombreCompleto,
              documentoFormateado: '$_tipoDocumento-$cedulaLimpia',
              whatsappNormalizado:
                  AgendarHelpers.normalizarWhatsapp(_codigoPaisWhatsapp, _whatsappCtrl.text),
              serviciosSeleccionados: _serviciosSeleccionados,
              totalContadoUsd: _totalContadoUsd(),
              totalFinanciadoUsd: _totalFinanciadoUsd(),
              montoPrimeraCuotaUsd: _montoPrimeraCuotaFinanciadaUsd(),
              maximoCuotasSemanales: _maximoCuotasSeleccionadas(),
              fechaSeleccionada: _fechaSeleccionada,
              nombreSedeActiva: _nombreSedeActiva,
              direccionSedeActiva: _direccionSedeActiva,
              esOrdenLlegada: _esOrdenLlegada,
              rangoOrdenLlegada: _rangoOrdenLlegada,
              horaSeleccionada: _horaSeleccionada,
              enviandoReserva: _enviandoCita,
              onAtras: () => setState(() => _pasoActual = 4),
              onConfirmarCita: _confirmarYAgendarCita,
            ),
        ],
      ),
    );
  }
}