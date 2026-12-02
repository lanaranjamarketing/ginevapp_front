import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../core/api_service.dart';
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
  bool _guardandoCita = false;
  bool _cargandoHorarios = false;
  bool _mostrarFormularioCita = false;

  DateTime? _diaEditando;
  bool _diaEditandoLabora = true;
  int _diaEditandoCuposMax = 8;
  final Set<String> _bloquesBloqueadosDia = <String>{};

  List _citas = [];
  List _pacientes = [];
  List _calendarios = [];
  List<String> _bloquesDisponibles = [];

  final Map<String, Set<String>> _bloqueosPorFecha = <String, Set<String>>{};
  final Map<String, bool> _laboraPorFecha = <String, bool>{};
  final Map<String, int> _cuposOverridePorFecha = <String, int>{};

  final _busquedaCtrl = TextEditingController();
  final _fechaFiltroCtrl = TextEditingController();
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

  @override
  void initState() {
    super.initState();
    _mostrarFormularioCita = widget.abrirAgendarInicial;
    _cargarDatosIniciales();
    if (_mostrarFormularioCita) {
      _cargarDisponibilidad(_fechaNuevaCita);
    }
  }

  @override
  void dispose() {
    _busquedaCtrl.dispose();
    _fechaFiltroCtrl.dispose();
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

  Future _cargarDatosIniciales() async {
    setState(() => _cargando = true);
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
    ]);

    if (!mounted) return;

    final resCitas = results[0];
    final resPac = results[1];
    final resCal = results[2];

    if (resCitas is Map && resCitas['status'] == 'success') {
      final rawData = resCitas['data'] ?? resCitas['citas'] ?? [];
      if (rawData is List) {
        _citas = List.from(rawData);
      }
    }

    if (resPac is Map && resPac['status'] == 'success' && resPac['data'] is List) {
      _pacientes = List.from(resPac['data']);
      if (_pacienteSeleccionadoId == null && _pacientes.isNotEmpty) {
        _pacienteSeleccionadoId = int.tryParse((_pacientes.first['user_id'] ?? _pacientes.first['id'] ?? '').toString());
      }
    }

    if (resCal is Map && resCal['status'] == 'success') {
      final rawCal = resCal['data'] ?? resCal['calendarios'] ?? [];
      if (rawCal is List) {
        _calendarios = List.from(rawCal);
      }
    }

    setState(() => _cargando = false);
  }

  Map? _configuracionDiaEnCalendario(DateTime fecha) {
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
            final conf = entry.value is Map ? Map.from(entry.value) : {};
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

  int _calcularSlotsBloques(String inicio, String fin, int duracionMin, int cuposPorBloque) {
    final pIni = inicio.split(':');
    final pFin = fin.split(':');
    if (pIni.length < 2 || pFin.length < 2 || duracionMin <= 0) return 8;
    final minIni = (int.tryParse(pIni[0]) ?? 8) * 60 + (int.tryParse(pIni[1]) ?? 0);
    final minFin = (int.tryParse(pFin[0]) ?? 12) * 60 + (int.tryParse(pFin[1]) ?? 0);
    if (minFin <= minIni) return 1;
    final cantidadBloques = (minFin - minIni) ~/ duracionMin;
    return (cantidadBloques > 0 ? cantidadBloques : 1) * (cuposPorBloque > 0 ? cuposPorBloque : 1);
  }

  int _cuposTotalesEnFecha(DateTime fecha) {
    if (!_medicoLaboraEnFecha(fecha)) return 0;

    final fechaIso = _formatearFechaIso(fecha);
    if (_cuposOverridePorFecha.containsKey(fechaIso)) {
      return _cuposOverridePorFecha[fechaIso]!;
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

    final bloqueos = _bloqueosPorFecha[fechaIso]?.length ?? 0;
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
    final Set<String> bloques = <String>{};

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

    if (bloques.isEmpty) {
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

    if (_bloqueosPorFecha.containsKey(fechaIso)) {
      bloques.addAll(_bloqueosPorFecha[fechaIso]!);
    }
    final lista = bloques.toList()..sort();
    return lista;
  }

  void _abrirEditorDia(DateTime fecha) {
    final fechaIso = _formatearFechaIso(fecha);
    final cuposActuales = _cuposTotalesEnFecha(fecha);
    setState(() {
      _diaEditando = fecha;
      _diaEditandoLabora = _medicoLaboraEnFecha(fecha);
      _diaEditandoCuposMax = cuposActuales > 0 ? cuposActuales : 8;
      _cuposDiaEditCtrl.text = _diaEditandoCuposMax.toString();
      _bloquesBloqueadosDia
        ..clear()
        ..addAll(_bloqueosPorFecha[fechaIso] ?? <String>{});
    });
  }

  Future _guardarEdicionDia() async {
    final dia = _diaEditando;
    if (dia == null) return;
    final fechaIso = _formatearFechaIso(dia);
    final esOrdenLlegada = _esOrdenLlegadaEnFecha(dia);
    final nuevosCupos = int.tryParse(_cuposDiaEditCtrl.text.trim()) ?? _diaEditandoCuposMax;

    setState(() {
      _laboraPorFecha[fechaIso] = _diaEditandoLabora;
      if (esOrdenLlegada) {
        _cuposOverridePorFecha[fechaIso] = nuevosCupos < 0 ? 0 : nuevosCupos;
      } else {
        _bloqueosPorFecha[fechaIso] = Set<String>.from(_bloquesBloqueadosDia);
      }
      _diaEditando = null;
    });

    await ApiService.actualizarDiaCalendarioMedico({
      'medico_id': _medicoId,
      'fecha': fechaIso,
      'labora': _diaEditandoLabora,
      'modalidad': esOrdenLlegada ? 'orden_llegada' : 'bloques',
      'cupos_dia': esOrdenLlegada ? (nuevosCupos < 0 ? 0 : nuevosCupos) : null,
      'bloques_bloqueados': esOrdenLlegada ? [] : _bloquesBloqueadosDia.toList(),
    });

    _notificar('Configuración del día $fechaIso actualizada');
    if (_formatearFechaIso(_fechaNuevaCita) == fechaIso) {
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

  Future _cargarDisponibilidad(DateTime fecha) async {
    setState(() {
      _cargandoHorarios = true;
      _bloquesDisponibles = [];
      _bloqueSeleccionado = null;
    });

    final fechaIso = _formatearFechaIso(fecha);
    final bloqueadosDia = _bloqueosPorFecha[fechaIso] ?? <String>{};

    if (!_medicoLaboraEnFecha(fecha)) {
      setState(() {
        _bloquesDisponibles = [];
        _cargandoHorarios = false;
      });
      return;
    }

    if (_esOrdenLlegadaEnFecha(fecha)) {
      final conf = _configuracionDiaEnCalendario(fecha);
      final horaIni = (conf?['hora_inicio'] ?? '08:00').toString();
      setState(() {
        _bloquesDisponibles = [horaIni];
        _bloqueSeleccionado = horaIni;
        _horaManualCtrl.text = horaIni;
        _cargandoHorarios = false;
      });
      return;
    }

    final res = await ApiService.obtenerDisponibilidadCalendario(
      medicoId: _medicoId,
      fecha: fechaIso,
    );

    if (!mounted) return;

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

    final filtrados = slots.where((h) => !bloqueadosDia.contains(h)).toList();

    setState(() {
      _bloquesDisponibles = filtrados;
      if (filtrados.isNotEmpty) {
        _bloqueSeleccionado = filtrados.first;
        _horaManualCtrl.text = filtrados.first;
      }
      _cargandoHorarios = false;
    });
  }

  Future _seleccionarFechaNuevaCita() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fechaNuevaCita,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() => _fechaNuevaCita = picked);
    await _cargarDisponibilidad(picked);
  }

  Future _guardarNuevaCita() async {
    if (_pacienteSeleccionadoId == null || _pacienteSeleccionadoId! <= 0) {
      _notificar('Selecciona o registra primero un paciente', esError: true);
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

    final hora = (_bloqueSeleccionado ?? _horaManualCtrl.text).trim();
    final bloqueadosDia = _bloqueosPorFecha[fechaIso] ?? <String>{};

    if (!_esOrdenLlegadaEnFecha(_fechaNuevaCita) && bloqueadosDia.contains(hora)) {
      _notificar('Ese bloque horario está bloqueado para el día seleccionado', esError: true);
      return;
    }

    if (hora.isEmpty) {
      _notificar('Indica o selecciona una hora para la cita', esError: true);
      return;
    }

    setState(() => _guardandoCita = true);
    final res = await ApiService.crearCitaMedico({
      'medico_id': _medicoId,
      'paciente_id': _pacienteSeleccionadoId,
      'fecha_cita': fechaIso,
      'hora_cita': hora,
      'procedimiento': _procedimientoCtrl.text.trim().isEmpty
          ? 'Consulta Ginecológica'
          : _procedimientoCtrl.text.trim(),
      'estado_cita': 'Reservada',
    });
    setState(() => _guardandoCita = false);

    if (res is Map && res['status'] == 'success') {
      _notificar(res['mensaje'] ?? 'Cita agendada correctamente');
      setState(() => _mostrarFormularioCita = false);
      await _cargarDatosIniciales();
    } else {
      _notificar((res is Map ? res['mensaje'] : null) ?? 'No se pudo agendar la cita', esError: true);
    }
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

  List get _citasFiltradas {
    final q = _busquedaCtrl.text.trim().toLowerCase();
    final fechaQ = _fechaFiltroCtrl.text.trim();

    return _citas.where((c) {
      if (c is! Map) return false;
      final estado = _normalizarEstado(c['estado_cita'] ?? c['estado']);
      final nombrePac = '${c['paciente_nombre'] ?? c['nombre'] ?? ''} ${c['paciente_apellido'] ?? c['apellido'] ?? ''}'
          .trim()
          .toLowerCase();
      final cedula = (c['cedula'] ?? '').toString().toLowerCase();
      final proc = (c['procedimiento'] ?? c['servicio_nombre'] ?? '').toString().toLowerCase();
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

  Widget _construirBadgeEstatusFijo(String estado, Color colorEst) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colorEst.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colorEst.withValues(alpha: 0.35)),
      ),
      child: Text(
        estado.toUpperCase(),
        textAlign: TextAlign.center,
        style: TextStyle(
          color: colorEst,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.3,
        ),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  void _abrirHistoriaDesdeCita(Map<String, dynamic> cita) {
    final montoUsd = _obtenerMontoNumericoUsd(cita);
    final citaConMonto = <String, dynamic>{
      ...cita,
      'total_usd': montoUsd,
      'monto_usd': montoUsd,
    };
    widget.onNavegarModulo?.call(4, cita: citaConMonto);
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final anchoPantalla = MediaQuery.of(context).size.width;
    final esEscritorio = anchoPantalla >= 950;
    final esMovil = anchoPantalla < 768;
    final visibles = _citasFiltradas;

    final opcionesEstado = const [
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
          // CABECERA: TÍTULO + BOTÓN AGENDAR CITA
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
              onPressed: () {
                final abrir = !_mostrarFormularioCita;
                setState(() => _mostrarFormularioCita = abrir);
                if (abrir) {
                  _cargarDisponibilidad(_fechaNuevaCita);
                }
              },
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
                  onPressed: () {
                    final abrir = !_mostrarFormularioCita;
                    setState(() => _mostrarFormularioCita = abrir);
                    if (abrir) {
                      _cargarDisponibilidad(_fechaNuevaCita);
                    }
                  },
                  icon: Icon(_mostrarFormularioCita ? Icons.close : Icons.add_circle_outline, size: 19),
                  label: Text(
                    _mostrarFormularioCita ? 'Cerrar Formulario' : 'Agendar Cita',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),

          // SLIDER DESLIZABLE DE DÍAS DEL CALENDARIO (CENTRADO EN HOY)
          _construirSliderDiasCalendario(tema),
          const SizedBox(height: 16),

          // PANEL DE EDICIÓN DE DÍA Y CUPOS / BLOQUES
          if (_diaEditando != null) ...[
            _construirPanelEdicionDiaYBloqueos(tema),
            const SizedBox(height: 18),
          ],

          // FORMULARIO AGENDAR CITA
          if (_mostrarFormularioCita) ...[
            _construirFormularioAgendarCita(tema, esEscritorio),
            const SizedBox(height: 20),
          ],

          // FILTROS DE BÚSQUEDA, FECHA Y ESTADO (UNIFORMADOS EN MÓVIL Y ESCRITORIO)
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

          // LISTADO DE CITAS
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
                                        valueColor: AlwaysStoppedAnimation<Color>(colorEstadoDia),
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

  Widget _construirFormularioAgendarCita(AppThemeController tema, bool esEscritorio) {
    final esOrdenLlegada = _esOrdenLlegadaEnFecha(_fechaNuevaCita);
    final cuposLibres = _cuposDisponiblesEnFecha(_fechaNuevaCita);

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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Agendar Nueva Cita',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.primaryDark),
              ),
              if (_pacientes.isEmpty)
                TextButton.icon(
                  onPressed: () => widget.onNavegarModulo?.call(3),
                  icon: const Icon(Icons.person_add_alt_1, size: 17),
                  label: const Text('Ir a Mis Pacientes'),
                ),
            ],
          ),
          const Divider(height: 22),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: esEscritorio ? 290 : double.infinity,
                child: DropdownButtonFormField<int>(
                  initialValue: _pacienteSeleccionadoId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Paciente *',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: _pacientes.map<DropdownMenuItem<int>>((p) {
                    final id = int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0;
                    final nombreFull = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.trim();
                    final ced = (p['cedula'] ?? '').toString();
                    return DropdownMenuItem<int>(
                      value: id,
                      child: Text(ced.isNotEmpty ? '$nombreFull ($ced)' : nombreFull, overflow: TextOverflow.ellipsis),
                    );
                  }).toList(),
                  onChanged: (val) => setState(() => _pacienteSeleccionadoId = val),
                ),
              ),
              SizedBox(
                width: esEscritorio ? 195 : double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: tema.surface,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _seleccionarFechaNuevaCita,
                  icon: const Icon(Icons.calendar_today, size: 17),
                  label: Text('Fecha: ${_formatearFechaIso(_fechaNuevaCita)}'),
                ),
              ),
              if (_cargandoHorarios)
                const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
              else if (esOrdenLlegada)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  decoration: BoxDecoration(
                    color: tema.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: tema.borderSoft),
                  ),
                  child: Text(
                    'Orden de llegada • $cuposLibres cupos disp.',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.primary),
                  ),
                )
              else if (_bloquesDisponibles.isNotEmpty)
                SizedBox(
                  width: esEscritorio ? 160 : double.infinity,
                  child: DropdownButtonFormField<String>(
                    initialValue: _bloqueSeleccionado,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Horario',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: _bloquesDisponibles
                        .map((b) => DropdownMenuItem<String>(value: b, child: Text(b)))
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
                SizedBox(
                  width: esEscritorio ? 165 : double.infinity,
                  child: TextField(
                    controller: _horaManualCtrl,
                    decoration: InputDecoration(
                      labelText: 'Hora (HH:MM)',
                      hintText: '09:00',
                      filled: true,
                      fillColor: tema.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              SizedBox(
                width: esEscritorio ? 250 : double.infinity,
                child: TextField(
                  controller: _procedimientoCtrl,
                  decoration: InputDecoration(
                    labelText: 'Consulta / Procedimiento',
                    filled: true,
                    fillColor: tema.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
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
                onPressed: _guardandoCita ? null : _guardarNuevaCita,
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

  Widget _construirTablaEscritorio(AppThemeController tema, List citas) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tema.borderSoft),
      ),
      clipBehavior: Clip.antiAlias,
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(1.1),
          1: FlexColumnWidth(0.75),
          2: FlexColumnWidth(1.75),
          3: FlexColumnWidth(1.25),
          4: FlexColumnWidth(1.55),
          5: FlexColumnWidth(0.95),
          6: FlexColumnWidth(1.45),
          7: FlexColumnWidth(1.15),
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
            final nombrePac = '${cita['paciente_nombre'] ?? cita['nombre'] ?? ''} ${cita['paciente_apellido'] ?? cita['apellido'] ?? ''}'.trim();
            final cedula = (cita['cedula'] ?? '').toString();
            final whatsapp = _obtenerWhatsappPaciente(cita);
            final monto = _formatearMontoUsd(cita);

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
                  child: Text((cita['procedimiento'] ?? cita['servicio_nombre'] ?? 'Consulta').toString(), style: const TextStyle(fontSize: 13)),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(monto, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.primary)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _construirBadgeEstatusFijo(estado, colorEst),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Ver Datos Personales',
                        style: IconButton.styleFrom(
                          backgroundColor: tema.background,
                          foregroundColor: tema.primary,
                          side: BorderSide(color: tema.borderSoft),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                        ),
                        icon: const Icon(Icons.visibility_outlined, size: 17),
                        onPressed: () => _mostrarModalDatosPaciente(cita),
                      ),
                      if (!esCompletada) ...[
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Abrir Historia Médica',
                          style: IconButton.styleFrom(
                            backgroundColor: tema.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                          ),
                          icon: const Icon(Icons.assignment_outlined, size: 17),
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

  Widget _construirTarjetasMovil(AppThemeController tema, List citas) {
    return Column(
      children: citas.map((raw) {
        final cita = Map<String, dynamic>.from(raw as Map);
        final estado = _normalizarEstado(cita['estado_cita'] ?? cita['estado']);
        final colorEst = _colorEstado(estado, tema);
        final esCompletada = estado.toLowerCase() == 'completada';
        final nombrePac = '${cita['paciente_nombre'] ?? cita['nombre'] ?? ''} ${cita['paciente_apellido'] ?? cita['apellido'] ?? ''}'.trim();
        final whatsapp = _obtenerWhatsappPaciente(cita);
        final monto = _formatearMontoUsd(cita);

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
                  _construirBadgeEstatusFijo(estado, colorEst),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${_formatearFechaVisible(cita['fecha_cita'])} • ${_formatearHoraSinSegundos(cita['hora_cita'])} • ${(cita['procedimiento'] ?? 'Consulta').toString()}',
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
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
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
                    const SizedBox(width: 8),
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