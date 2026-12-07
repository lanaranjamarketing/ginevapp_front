import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/local_file_storage_service.dart';
import '../../core/offline_database_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';
import 'modal_registrar_pago.dart';

class CitasPacienteTab extends StatefulWidget {
  final Map usuario;
  final VoidCallback? onSolicitarNuevaCita;

  const CitasPacienteTab({
    super.key,
    required this.usuario,
    this.onSolicitarNuevaCita,
  });

  @override
  State<CitasPacienteTab> createState() => _CitasPacienteTabState();
}

class _CitasPacienteTabState extends State<CitasPacienteTab> {
  final ScrollController _timelineScrollCtrl = ScrollController();

  bool _cargando = true;
  bool _modoOffline = false;
  String? _error;
  final List _todasLasCitas = [];

  late DateTime _diaSeleccionado;
  DateTime? _filtroDesde;
  DateTime? _filtroHasta;
  String _filtroEstatus = '';

  static const _diasCortosEs = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
  static const _mesesCortosEs = [
    'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
    'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic',
  ];

  @override
  void initState() {
    super.initState();
    final ahora = DateTime.now();
    _diaSeleccionado = DateTime(ahora.year, ahora.month, ahora.day);
    OfflineSyncService.instance.addListener(_onSyncUpdated);
    _cargarCitas();
  }

  @override
  void dispose() {
    OfflineSyncService.instance.removeListener(_onSyncUpdated);
    _timelineScrollCtrl.dispose();
    super.dispose();
  }

  void _onSyncUpdated() {
    if (mounted &&
        !OfflineSyncService.instance.sincronizando &&
        ConnectivityService.instance.isOnline) {
      _cargarCitas();
    }
  }

  int _resolverPacienteId() {
    final raw = widget.usuario['user_id'] ??
        widget.usuario['paciente_id'] ??
        widget.usuario['id'] ??
        0;
    return int.tryParse(raw.toString()) ?? 0;
  }

  String _claveCacheCitas(int pacienteId) => 'citas_paciente_$pacienteId';

  String _claveCacheHistorias(int pacienteId) => 'historias_paciente_$pacienteId';

  Map<String, dynamic> _normalizarMapaCitaParaCache(Map raw) {
    final map = Map<String, dynamic>.from(raw);
    final examenesRaw = map['examenes'];
    final examenesNorm = [];
    if (examenesRaw is List) {
      for (final ex in examenesRaw) {
        if (ex is Map) {
          examenesNorm.add(Map<String, dynamic>.from(ex));
        }
      }
    }
    map['examenes'] = examenesNorm;
    return map;
  }

  Future<void> _guardarCacheCitasLocal(int pacienteId, List citas) async {
    if (kIsWeb || pacienteId <= 0) return;
    try {
      final normalizadas = citas
          .whereType()
          .map((item) => _normalizarMapaCitaParaCache(item))
          .toList();
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_citas',
        registro: {
          'clave': _claveCacheCitas(pacienteId),
          'usuario_id': pacienteId,
          'rol': 'paciente',
          'datos_json': jsonEncode(normalizadas),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<List?> _leerCacheCitasLocal(int pacienteId) async {
    if (kIsWeb || pacienteId <= 0) return null;
    try {
      final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_citas',
        columnaClave: 'clave',
        valorClave: _claveCacheCitas(pacienteId),
      );
      if (snap is Map && snap['datos_json'] != null) {
        final decoded = jsonDecode(snap['datos_json'].toString());
        if (decoded is List) {
          return decoded
              .whereType()
              .map((item) => _normalizarMapaCitaParaCache(item))
              .toList();
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _guardarCacheHistoriasLocal(int pacienteId, List historias) async {
    if (kIsWeb || pacienteId <= 0) return;
    try {
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_paciente_datos',
        registro: {
          'clave': _claveCacheHistorias(pacienteId),
          'paciente_id': pacienteId,
          'categoria': 'historias',
          'datos_json': jsonEncode(historias),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<List?> _leerCacheHistoriasLocal(int pacienteId) async {
    if (kIsWeb || pacienteId <= 0) return null;
    try {
      final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_paciente_datos',
        columnaClave: 'clave',
        valorClave: _claveCacheHistorias(pacienteId),
      );
      if (snap is Map && snap['datos_json'] != null) {
        final decoded = jsonDecode(snap['datos_json'].toString());
        if (decoded is List) {
          return decoded
              .whereType()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (_) {}
    return null;
  }

  String _claveFecha(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  DateTime? _parseFecha(dynamic raw) {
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
    return DateTime.tryParse(s);
  }

  String _formatearFechaDDMMYYYY(dynamic raw) {
    final f = _parseFecha(raw);
    if (f != null) {
      final d = f.day.toString().padLeft(2, '0');
      final m = f.month.toString().padLeft(2, '0');
      final y = f.year.toString().padLeft(4, '0');
      return '$d/$m/$y';
    }
    final s = (raw ?? '').toString().trim();
    return s.isEmpty ? '--/--/----' : s;
  }

  String _capitalizarPalabra(String texto) {
    final t = texto.trim();
    if (t.isEmpty) return '';
    return t[0].toUpperCase() + t.substring(1);
  }

  List<String> _extraerListaServicios(Map cita) {
    final raw = (cita['procedimiento'] ?? cita['servicio'] ?? '').toString().trim();
    if (raw.isEmpty) return ['Consulta Médica'];
    final separador = raw.contains('+') ? '+' : ',';
    final items = raw
        .split(separador)
        .map((s) => _capitalizarPalabra(s))
        .where((s) => s.isNotEmpty)
        .toList();
    return items.isEmpty ? ['Consulta Médica'] : items;
  }

  String _formatearServiciosTexto(Map cita) {
    return _extraerListaServicios(cita).join(' + ');
  }

  bool _esCitaFinanciada(Map cita) {
    if (cita['es_financiada'] == 1 ||
        cita['es_financiada'] == true ||
        cita['es_financiada']?.toString() == '1') {
      return true;
    }
    if (cita['es_financiado'] == 1 ||
        cita['es_financiado'] == true ||
        cita['es_financiado']?.toString() == '1') {
      return true;
    }
    if (cita['permite_cancelar'] == false ||
        cita['permite_cancelar']?.toString() == '0' ||
        cita['permite_cancelar']?.toString().toLowerCase() == 'false') {
      return true;
    }
    final montoFin = double.tryParse((cita['monto_financiado_usd'] ?? 0).toString()) ?? 0.0;
    if (montoFin > 0.009) return true;
    final cuotas = int.tryParse((cita['cuotas_semanales'] ?? 0).toString()) ?? 0;
    if (cuotas > 0) return true;
    if (cita['cuotas'] is List && (cita['cuotas'] as List).isNotEmpty) return true;
    return false;
  }

  String _resolverEstatusPagoCita(Map cita) {
    final raw = (cita['estatus_pago'] ?? cita['estado_pago'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (raw == 'pagado' || raw == 'pagada' || raw == 'aprobado') return 'pagado';
    if (raw == 'por_verificar' ||
        raw == 'en_verificacion' ||
        raw == 'verificando') {
      return 'por_verificar';
    }
    if (raw == 'rechazado' || raw == 'rechazada') return 'rechazado';
    return 'pendiente';
  }

  bool _puedePrepagarCita(Map cita, double montoTotalUsd, bool esFinanciada) {
    final estatusPago = _resolverEstatusPagoCita(cita);
    if (estatusPago == 'pagado' || estatusPago == 'por_verificar') {
      return false;
    }
    if (cita.containsKey('puede_prepagar') && cita['puede_prepagar'] != null) {
      final flag = cita['puede_prepagar'];
      if (flag == true ||
          flag == 1 ||
          flag.toString() == '1' ||
          flag.toString().toLowerCase() == 'true') {
        return true;
      }
      if (flag == false ||
          flag == 0 ||
          flag.toString() == '0' ||
          flag.toString().toLowerCase() == 'false') {
        return false;
      }
    }
    if (esFinanciada) return false;
    return montoTotalUsd > 0.009;
  }

  Widget? _construirBadgePagoCita(Map cita, double montoTotalUsd, bool esFinanciada) {
    final estatus = _resolverEstatusPagoCita(cita);
    if (estatus == 'pendiente' &&
        !_puedePrepagarCita(cita, montoTotalUsd, esFinanciada)) {
      return null;
    }

    late Color bg;
    late Color fg;
    late IconData icono;
    late String etiqueta;

    switch (estatus) {
      case 'pagado':
        bg = const Color(0xFFD1FAE5);
        fg = const Color(0xFF065F46);
        icono = Icons.check_circle_outline_rounded;
        etiqueta = 'Pagado';
        break;
      case 'por_verificar':
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFF92400E);
        icono = Icons.hourglass_top_rounded;
        etiqueta = 'Pago en verificación';
        break;
      case 'rechazado':
        bg = const Color(0xFFFEE2E2);
        fg = const Color(0xFF991B1B);
        icono = Icons.error_outline_rounded;
        etiqueta = 'Pago rechazado';
        break;
      default:
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF475569);
        icono = Icons.schedule_rounded;
        etiqueta = 'Pago pendiente';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            etiqueta,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _abrirModalPrepagoCita(Map cita) async {
    if (_modoOffline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Necesitas conexión a internet para reportar el prepago de una cita.'),
        ),
      );
      return;
    }

    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) return;

    final citaId = int.tryParse((cita['id'] ?? cita['cita_id'] ?? 0).toString()) ?? 0;
    final cuentaCobrarId = int.tryParse(
          (cita['cuenta_cobrar_id'] ?? cita['cuenta_id'] ?? 0).toString(),
        ) ??
        0;
    final montoTotal = double.tryParse(
          (cita['total_usd'] ?? cita['precio'] ?? cita['monto_usd'] ?? 0).toString(),
        ) ??
        0.0;
    final tasaBcv = double.tryParse((cita['tasa_bcv'] ?? 0).toString()) ?? 0.0;
    final fechaFmt = _formatearFechaDDMMYYYY(cita['fecha_cita'] ?? cita['fecha']);
    final serviciosTxt = _formatearServiciosTexto(cita);

    final cuentaPrepago = <String, dynamic>{
      'id': cuentaCobrarId,
      'cuenta_id': cuentaCobrarId,
      'cita_id': citaId,
      'es_prepago_cita': true,
      'medico_nombre': _nombreMedico(cita),
      'descripcion': 'Prepago de cita ($fechaFmt) · $serviciosTxt',
      'cantidad_cuotas': 1,
      'cuotas_semanales': 1,
      'monto_total_usd': montoTotal,
      'monto_cuota_usd': montoTotal,
      'saldo_pendiente_usd': montoTotal,
      'tasa_bcv': tasaBcv,
      if (cita['metodos_cobro_medico'] != null)
        'metodos_cobro_medico': cita['metodos_cobro_medico'],
    };

    await ModalRegistrarPago.mostrar(
      context,
      cuenta: cuentaPrepago,
      pacienteId: pacienteId,
      tasaBcvFallback: tasaBcv > 1.0 ? tasaBcv : 1.0,
      cuotaPreseleccionada: 1,
      fmtFechaDdMmYyyy: (raw) => _formatearFechaDDMMYYYY(raw),
      fmtFechaIso: (dt) => _claveFecha(dt),
      onPagoEnviado: () {
        _cargarCitas();
      },
    );
  }

  DateTime _fechaMinimaReprogramacion(Map cita) {
    final ahora = DateTime.now();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    if (!_esCitaFinanciada(cita)) return hoy;

    final cuotas = int.tryParse((cita['cuotas_semanales'] ?? 0).toString()) ?? 0;
    if (cuotas <= 1) return hoy;

    final fechaBase = _parseFecha(
          cita['fecha_creacion'] ?? cita['created_at'] ?? cita['fecha_credito'],
        ) ??
        hoy;
    final minPorCuotas = fechaBase.add(Duration(days: (cuotas - 1) * 7));
    return minPorCuotas.isBefore(hoy) ? hoy : minPorCuotas;
  }

  String _nombreMedico(Map cita) {
    final sexo = (cita['medico_sexo'] ?? '').toString().trim().toLowerCase();
    final prefijo = sexo == 'femenino' || sexo == 'f'
        ? 'Dra.'
        : (sexo == 'masculino' || sexo == 'm' ? 'Dr.' : 'Dr(a).');

    final completoBackend = (cita['medico_nombre_completo'] ?? '').toString().trim();
    if (completoBackend.isNotEmpty) {
      return completoBackend.toLowerCase().startsWith('dr')
          ? completoBackend
          : '$prefijo $completoBackend';
    }

    final nomRaw = (cita['medico_nombre'] ?? cita['m_nom'] ?? '').toString().trim();
    final apeRaw = (cita['medico_apellido'] ?? cita['m_ape'] ?? '').toString().trim();

    if (nomRaw.isNotEmpty && apeRaw.isNotEmpty) {
      final primerNom = nomRaw.split(RegExp(r'\s+')).first;
      final primerApe = apeRaw.split(RegExp(r'\s+')).first;
      final nombreConApellido = '$primerNom $primerApe'.trim();
      return nombreConApellido.toLowerCase().startsWith('dr')
          ? nombreConApellido
          : '$prefijo $nombreConApellido';
    }

    if (nomRaw.isNotEmpty) {
      return nomRaw.toLowerCase().startsWith('dr') ? nomRaw : '$prefijo $nomRaw';
    }

    if (apeRaw.isNotEmpty) {
      return '$prefijo $apeRaw';
    }

    return 'Especialista asignado';
  }

  void _aplicarListaCitasEnEstado(List lista, {required bool offline}) {
    DateTime fechaFoco = _diaSeleccionado;
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final futurasOrdenadas = lista.where((c) {
      final mapC = c as Map;
      final estado = (mapC['estado_cita'] ?? mapC['estado'] ?? '').toString().toLowerCase();
      final f = _parseFecha(mapC['fecha_cita'] ?? mapC['fecha']);
      return f != null && !f.isBefore(hoy) && estado != 'cancelada' && estado != 'cancelled';
    }).toList();

    futurasOrdenadas.sort((a, b) {
      final fa = _parseFecha((a as Map)['fecha_cita'] ?? (a)['fecha']) ?? hoy;
      final fb = _parseFecha((b as Map)['fecha_cita'] ?? (b)['fecha']) ?? hoy;
      return fa.compareTo(fb);
    });

    if (futurasOrdenadas.isNotEmpty) {
      final primeraMap = futurasOrdenadas.first as Map;
      final primera = _parseFecha(primeraMap['fecha_cita'] ?? primeraMap['fecha']);
      if (primera != null) fechaFoco = primera;
    }

    setState(() {
      _todasLasCitas.clear();
      _todasLasCitas.addAll(lista);
      _diaSeleccionado = fechaFoco;
      _modoOffline = offline;
      _error = null;
      _cargando = false;
    });
  }

  Future<void> _cargarCitas() async {
    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) {
      setState(() {
        _cargando = false;
        _error = 'No se pudo identificar el paciente.';
      });
      return;
    }

    setState(() {
      _cargando = true;
      _error = null;
    });

    final cachePrevio = await _leerCacheCitasLocal(pacienteId);
    if (!mounted) return;
    if (cachePrevio != null && _todasLasCitas.isEmpty) {
      _aplicarListaCitasEnEstado(cachePrevio, offline: !ConnectivityService.instance.isOnline);
    }

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      if (!mounted) return;
      if (cachePrevio != null) {
        _aplicarListaCitasEnEstado(cachePrevio, offline: true);
      } else {
        setState(() {
          _modoOffline = true;
          _cargando = false;
          _error = null;
        });
      }
      return;
    }

    final res = await ApiService.obtenerCitasPaciente(pacienteId);
    if (!mounted) return;

    if (res is Map && res['status'] == 'success') {
      final rawList = res['data'] ?? res['citas'];
      final lista = [];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map) {
            lista.add(_normalizarMapaCitaParaCache(item));
          }
        }
      }
      await _guardarCacheCitasLocal(pacienteId, lista);
      if (!mounted) return;
      _aplicarListaCitasEnEstado(lista, offline: false);
    } else if (cachePrevio != null) {
      _aplicarListaCitasEnEstado(cachePrevio, offline: true);
    } else {
      setState(() {
        _cargando = false;
        _error = (res is Map ? res['mensaje']?.toString() : null) ??
            'No se pudieron cargar las citas.';
      });
    }
  }

  Map _conteoCitasPorDia() {
    final mapa = {};
    for (final item in _todasLasCitas) {
      final c = item as Map;
      final estado = (c['estado_cita'] ?? c['estado'] ?? '').toString().toLowerCase();
      if (estado == 'cancelada' || estado == 'cancelled') continue;
      final f = _parseFecha(c['fecha_cita'] ?? c['fecha']);
      if (f != null) {
        final key = _claveFecha(f);
        final actual = int.tryParse((mapa[key] ?? 0).toString()) ?? 0;
        mapa[key] = actual + 1;
      }
    }
    return mapa;
  }

  List get _citasFuturas {
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final lista = _todasLasCitas.where((item) {
      final c = item as Map;
      final estado = (c['estado_cita'] ?? c['estado'] ?? '').toString().toLowerCase();
      final f = _parseFecha(c['fecha_cita'] ?? c['fecha']);
      if (f == null) return false;
      return !f.isBefore(hoy) && estado != 'cancelada' && estado != 'cancelled';
    }).toList();

    lista.sort((a, b) {
      final ma = a as Map;
      final mb = b as Map;
      final fa = _parseFecha(ma['fecha_cita'] ?? ma['fecha']) ?? hoy;
      final fb = _parseFecha(mb['fecha_cita'] ?? mb['fecha']) ?? hoy;
      final cmp = fa.compareTo(fb);
      if (cmp != 0) return cmp;
      return (ma['hora_cita'] ?? '').toString().compareTo((mb['hora_cita'] ?? '').toString());
    });
    return lista;
  }

  List get _citasPasadasFiltradas {
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final lista = _todasLasCitas.where((item) {
      final c = item as Map;
      final estado = (c['estado_cita'] ?? c['estado'] ?? '').toString().toLowerCase();
      final f = _parseFecha(c['fecha_cita'] ?? c['fecha']);
      if (f == null) return false;

      final esPasadaOFinalizada = f.isBefore(hoy) ||
          estado == 'completada' ||
          estado == 'cancelada' ||
          estado == 'cancelled' ||
          estado == 'no_asistio';
      if (!esPasadaOFinalizada) return false;

      if (_filtroDesde != null && f.isBefore(_filtroDesde!)) return false;
      if (_filtroHasta != null && f.isAfter(_filtroHasta!)) return false;
      if (_filtroEstatus.isNotEmpty) {
        final normEstado = estado == 'cancelled' ? 'cancelada' : estado;
        if (normEstado != _filtroEstatus.toLowerCase()) return false;
      }
      return true;
    }).toList();

    lista.sort((a, b) {
      final ma = a as Map;
      final mb = b as Map;
      final fa = _parseFecha(ma['fecha_cita'] ?? ma['fecha']) ?? hoy;
      final fb = _parseFecha(mb['fecha_cita'] ?? mb['fecha']) ?? hoy;
      return fb.compareTo(fa);
    });
    return lista;
  }

  Future<void> _mostrarModalModificar(Map cita) async {
    final esFinanciada = _esCitaFinanciada(cita);
    final fechaMinima = _fechaMinimaReprogramacion(cita);
    final fechaInicial = _parseFecha(cita['fecha_cita'] ?? cita['fecha']) ?? fechaMinima;
    DateTime nuevaFecha = fechaInicial.isBefore(fechaMinima) ? fechaMinima : fechaInicial;

    final horaActual = (cita['hora_cita'] ?? '09:00').toString();
    final partesHora = horaActual.split(':');
    TimeOfDay nuevaHora = TimeOfDay(
      hour: int.tryParse(partesHora.isNotEmpty ? partesHora[0] : '9') ?? 9,
      minute: int.tryParse(partesHora.length > 1 ? partesHora[1] : '0') ?? 0,
    );

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(esFinanciada ? 'Reprogramar Cita Financiada' : 'Modificar Fecha y Hora'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Especialista: ${_nombreMedico(cita)}'),
              if (esFinanciada) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: Text(
                    'Cita con financiamiento activo: puedes reprogramar a partir del ${_formatearFechaDDMMYYYY(fechaMinima)} para cubrir tu plan de cuotas.',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today, size: 16),
                label: Text('Fecha: ${_formatearFechaDDMMYYYY(nuevaFecha)}'),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: nuevaFecha.isBefore(fechaMinima) ? fechaMinima : nuevaFecha,
                    firstDate: fechaMinima,
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked != null) {
                    setModalState(() => nuevaFecha = picked);
                  }
                },
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.access_time, size: 16),
                label: Text(
                  'Hora: ${nuevaHora.hour.toString().padLeft(2, '0')}:${nuevaHora.minute.toString().padLeft(2, '0')}',
                ),
                onPressed: () async {
                  final picked = await showTimePicker(context: ctx, initialTime: nuevaHora);
                  if (picked != null) {
                    setModalState(() => nuevaHora = picked);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cerrar')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar Cambios')),
          ],
        ),
      ),
    );

    if (confirmado != true) return;

    final citaId = int.tryParse((cita['id'] ?? cita['cita_id'] ?? 0).toString()) ?? 0;
    final pacienteId = _resolverPacienteId();
    final fechaStr = _claveFecha(nuevaFecha);
    final horaStr =
        '${nuevaHora.hour.toString().padLeft(2, '0')}:${nuevaHora.minute.toString().padLeft(2, '0')}:00';
    final payload = {
      'cita_id': citaId,
      'id': citaId,
      'paciente_id': pacienteId,
      'fecha_cita': fechaStr,
      'hora_cita': horaStr,
    };

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'modificar_cita_paciente',
        payload: payload,
        endpoint: '/citas/paciente/modificar',
      );
      final actualizadas = _todasLasCitas.map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        final idItem = int.tryParse((m['id'] ?? m['cita_id'] ?? 0).toString()) ?? 0;
        if (idItem == citaId) {
          m['fecha_cita'] = fechaStr;
          m['hora_cita'] = horaStr;
          m['pendiente_sync'] = true;
        }
        return m;
      }).toList();
      await _guardarCacheCitasLocal(pacienteId, actualizadas);
      if (!mounted) return;
      _aplicarListaCitasEnEstado(actualizadas, offline: true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sin conexión: cambio guardado localmente y se sincronizará al volver internet.'),
        ),
      );
      return;
    }

    final res = await ApiService.modificarCitaPaciente(payload);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text((res is Map ? res['mensaje']?.toString() : null) ?? 'Cita actualizada')),
    );
    _cargarCitas();
  }

  Future<void> _confirmarCancelarCita(Map cita) async {
    if (_esCitaFinanciada(cita)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Las citas con servicios financiados no admiten cancelación ni reembolso. Puedes reprogramar la fecha.',
          ),
        ),
      );
      return;
    }

    final seguro = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar Cita'),
        content: const Text('¿Estás segura de que deseas cancelar esta cita médica?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No, mantener')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );

    if (seguro != true) return;

    final citaId = int.tryParse((cita['id'] ?? cita['cita_id'] ?? 0).toString()) ?? 0;
    final pacienteId = _resolverPacienteId();

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      await OfflineSyncService.instance.encolarOperacion(
        tipoAccion: 'cancelar_cita_paciente',
        payload: {
          'cita_id': citaId,
          'id': citaId,
          'paciente_id': pacienteId,
        },
        endpoint: '/citas/paciente/cancelar',
      );
      final actualizadas = _todasLasCitas.map((raw) {
        final m = Map<String, dynamic>.from(raw as Map);
        final idItem = int.tryParse((m['id'] ?? m['cita_id'] ?? 0).toString()) ?? 0;
        if (idItem == citaId) {
          m['estado_cita'] = 'cancelada';
          m['estado'] = 'cancelada';
          m['pendiente_sync'] = true;
        }
        return m;
      }).toList();
      await _guardarCacheCitasLocal(pacienteId, actualizadas);
      if (!mounted) return;
      _aplicarListaCitasEnEstado(actualizadas, offline: true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sin conexión: cancelación registrada localmente y pendiente de sincronizar.'),
        ),
      );
      return;
    }

    final res = await ApiService.cancelarCitaPaciente(citaId, pacienteId);
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text((res is Map ? res['mensaje']?.toString() : null) ?? 'Cita cancelada')),
    );
    _cargarCitas();
  }

  /// Extrae y normaliza la lista real de URLs/rutas de un examen (soporta cadena simple o JSON array).
  List<String> _extraerUrlsArchivosExamen(Map examen) {
    final urls = <String>[];

    void agregar(dynamic val) {
      if (val == null) return;
      if (val is List) {
        for (final item in val) {
          agregar(item);
        }
        return;
      }
      if (val is Map) {
        agregar(val['url'] ?? val['ruta'] ?? val['path'] ?? val['archivo_url']);
        return;
      }
      final s = val.toString().trim();
      if (s.isEmpty || s.toLowerCase() == 'null') return;
      if (s.startsWith('[')) {
        try {
          final decoded = jsonDecode(s);
          if (decoded is List) {
            for (final item in decoded) {
              agregar(item);
            }
            return;
          }
        } catch (_) {}
      }
      if (!urls.contains(s)) {
        urls.add(s);
      }
    }

    agregar(examen['archivos']);
    agregar(examen['archivos_adjuntos']);
    agregar(examen['archivo_adjunto_url']);
    agregar(examen['archivo_url']);

    return urls;
  }

  String _resolverUrlAbsoluta(String rawUrl) {
    var limpio = rawUrl.trim();
    if (limpio.isEmpty) return '';

    if (limpio.startsWith('http://api.ginevapp.com')) {
      limpio = limpio.replaceFirst('http://', 'https://');
    }
    if (limpio.startsWith('http://') || limpio.startsWith('https://')) {
      return limpio;
    }

    final base = ApiService.baseUrl.replaceAll(RegExp(r'/$'), '');
    final baseSinApi = base.endsWith('/api')
        ? base.substring(0, base.length - 4)
        : base;

    // Los archivos estáticos (/uploads/...) viven en la raíz pública, fuera de /api
    if (limpio.startsWith('/uploads/') || limpio.startsWith('uploads/')) {
      final ruta = limpio.startsWith('/') ? limpio : '/$limpio';
      return '$baseSinApi$ruta';
    }

    if (limpio.startsWith('/api/') && base.endsWith('/api')) {
      return '$baseSinApi$limpio';
    }

    if (limpio.startsWith('/')) {
      return '$base$limpio';
    }
    return '$base/$limpio';
  }

  Future<void> _abrirRecursoExternoOLocal({
    required String rawUrl,
    required String claveCache,
    required String nombreArchivoFallback,
    required String mensajeErrorVacio,
  }) async {
    final url = _resolverUrlAbsoluta(rawUrl);
    if (url.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mensajeErrorVacio)),
      );
      return;
    }

    if (!kIsWeb) {
      final hayRed = await ConnectivityService.instance.verificarConexionReal();
      if (!hayRed) {
        final rutaLocal = await LocalFileStorageService.instance
            .obtenerRutaLocalSiExiste(url);
        if (rutaLocal != null) {
          await LocalFileStorageService.instance.abrirArchivoLocal(rutaLocal);
          return;
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sin conexión: este documento aún no ha sido descargado en el teléfono.'),
          ),
        );
        return;
      }

      await LocalFileStorageService.instance.descargarYGuardarArchivo(
        pacienteId: _resolverPacienteId(),
        urlRemota: url,
        tipoDocumento: claveCache.startsWith('examen_') ? 'examen' : 'archivo',
        referenciaId: claveCache,
      );
    }

    final uri = Uri.tryParse(url);
    if (uri != null) {
      final lanzado = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!lanzado && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el documento en el navegador.')),
        );
      }
    }
  }

  Future<void> _verInformeGenerado(Map cita) async {
    final historiaId = int.tryParse((cita['historia_id'] ?? 0).toString()) ?? 0;
    final urlPdfRaw = (cita['url_informe_pdf'] ?? cita['pdf_url'] ?? '').toString().trim();

    if (historiaId > 0 || urlPdfRaw.isNotEmpty) {
      final urlFinal = urlPdfRaw.isNotEmpty ? urlPdfRaw : '/api/historias/pdf?id=$historiaId';
      final idClave = historiaId > 0 ? historiaId : (cita['id'] ?? 0);
      await _abrirRecursoExternoOLocal(
        rawUrl: urlFinal,
        claveCache: 'informe_historia_$idClave',
        nombreArchivoFallback: 'informe_consulta_$idClave.pdf',
        mensajeErrorVacio: 'El informe médico PDF aún no está disponible.',
      );
      return;
    }

    // Fallback: consultar historias si no venía vinculada directamente en la cita
    final pacienteId = _resolverPacienteId();
    List? listaHistorias;

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (hayRed) {
      final res = await ApiService.obtenerHistoriasPaciente(pacienteId);
      final rawHist = (res is Map) ? res['data'] : null;
      if (res is Map && res['status'] == 'success' && rawHist is List) {
        listaHistorias = rawHist
            .whereType()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        await _guardarCacheHistoriasLocal(pacienteId, listaHistorias);
      }
    }
    listaHistorias ??= await _leerCacheHistoriasLocal(pacienteId);

    if (!mounted) return;

    Map? historiaMatch;
    if (listaHistorias != null) {
      final citaIdStr = (cita['id'] ?? '').toString();
      final medicoIdCita = (cita['medico_id'] ?? '').toString();
      final fechaCita = (cita['fecha_cita'] ?? cita['fecha'] ?? '').toString();
      for (final h in listaHistorias) {
        final byCita = citaIdStr.isNotEmpty && (h['cita_id'] ?? '').toString() == citaIdStr;
        final mMatch = medicoIdCita.isEmpty || (h['medico_id'] ?? '').toString() == medicoIdCita;
        final fMatch = fechaCita.isEmpty ||
            (h['fecha_registro'] ?? h['fecha'] ?? '').toString().startsWith(fechaCita);
        if (byCita || (mMatch && fMatch)) {
          historiaMatch = Map.from(h);
          break;
        }
      }
    }

    if (historiaMatch != null) {
      final hidMatch = int.tryParse((historiaMatch['id'] ?? 0).toString()) ?? 0;
      final pdfMatch =
          (historiaMatch['url_informe_pdf'] ?? historiaMatch['pdf_path'] ?? '').toString().trim();
      if (hidMatch > 0 || pdfMatch.isNotEmpty) {
        final urlFinal = pdfMatch.isNotEmpty ? pdfMatch : '/api/historias/pdf?id=$hidMatch';
        await _abrirRecursoExternoOLocal(
          rawUrl: urlFinal,
          claveCache: 'informe_historia_$hidMatch',
          nombreArchivoFallback: 'informe_consulta_$hidMatch.pdf',
          mensajeErrorVacio: 'El informe médico PDF aún no está disponible.',
        );
        return;
      }
    }

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Informe de Consulta'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Fecha: ${_formatearFechaDDMMYYYY(cita['fecha_cita'] ?? cita['fecha'])} · ${(cita['hora_cita'] ?? '')}',
              ),
              const SizedBox(height: 6),
              Text('Especialista: ${_nombreMedico(cita)}'),
              const SizedBox(height: 6),
              Text('Servicios: ${_formatearServiciosTexto(cita)}'),
              const Divider(height: 20),
              if (historiaMatch != null) ...[
                const Text('Diagnóstico:', style: TextStyle(fontWeight: FontWeight.bold)),
                Text((historiaMatch['diagnostico'] ?? 'No especificado').toString()),
                const SizedBox(height: 10),
                const Text('Tratamiento / Récipes:', style: TextStyle(fontWeight: FontWeight.bold)),
                Text((historiaMatch['tratamiento'] ?? 'No especificado').toString()),
                const SizedBox(height: 10),
                const Text('Observaciones:', style: TextStyle(fontWeight: FontWeight.bold)),
                Text((historiaMatch['notas'] ?? 'Sin notas adicionales').toString()),
              ] else
                const Text(
                  'Aún no se ha generado un informe médico para esta consulta.',
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  Future<void> _verExamenAsociado(Map examen) async {
    final archivosUrls = _extraerUrlsArchivosExamen(examen);
    final resultado = (examen['resultado'] ?? '').toString().trim();
    final descripcion = (examen['descripcion_solicitud'] ?? '').toString().trim();
    final nombreEx = (examen['nombre'] ?? examen['tipo_examen'] ?? 'Examen médico').toString();
    final estatusEx = (examen['estatus'] ?? examen['estado_examen'] ?? 'Pendiente').toString();
    final exId = examen['id'] ?? nombreEx.hashCode;

    // Si hay exactamente 1 archivo adjunto, abrirlo directamente
    if (archivosUrls.length == 1) {
      await _abrirRecursoExternoOLocal(
        rawUrl: archivosUrls.first,
        claveCache: 'examen_resultado_$exId',
        nombreArchivoFallback: 'resultado_examen_$exId.pdf',
        mensajeErrorVacio: 'El archivo del examen no está disponible.',
      );
      return;
    }

    // Si hay múltiples archivos adjuntos (2 o más) o solo resultado en texto, mostrar diálogo limpio
    if (!mounted) return;
    final tema = AppThemeController.instance;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.biotech_outlined, color: tema.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _capitalizarPalabra(nombreEx),
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                  color: tema.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Estatus: $estatusEx',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: tema.textSecondary,
                  ),
                ),
                if (descripcion.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('Indicaciones / Solicitud:',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                  const SizedBox(height: 3),
                  Text(descripcion, style: const TextStyle(fontSize: 12.5)),
                ],
                if (resultado.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('Resultado / Observación:',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                  const SizedBox(height: 3),
                  Text(resultado, style: const TextStyle(fontSize: 12.5)),
                ],
                if (archivosUrls.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Archivos Adjuntos (${archivosUrls.length})',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: tema.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...List<Widget>.generate(archivosUrls.length, (idx) {
                    final rawRuta = archivosUrls[idx];
                    final nombreArchivo = rawRuta.split('/').last.split('?').first;
                    final esPdf = nombreArchivo.toLowerCase().endsWith('.pdf');
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: tema.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tema.borderSoft),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            esPdf
                                ? Icons.picture_as_pdf_outlined
                                : Icons.image_outlined,
                            color: esPdf
                                ? const Color(0xFFDC2626)
                                : const Color(0xFF0284C7),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Archivo ${idx + 1}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                    color: tema.textPrimary,
                                  ),
                                ),
                                if (nombreArchivo.isNotEmpty)
                                  Text(
                                    nombreArchivo,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: tema.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: tema.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => _abrirRecursoExternoOLocal(
                              rawUrl: rawRuta,
                              claveCache: 'examen_resultado_${exId}_$idx',
                              nombreArchivoFallback: nombreArchivo.isNotEmpty
                                  ? nombreArchivo
                                  : 'resultado_examen_${exId}_${idx + 1}.pdf',
                              mensajeErrorVacio:
                                  'El archivo del examen no está disponible.',
                            ),
                            icon: const Icon(Icons.open_in_new, size: 14),
                            label: const Text('Abrir', style: TextStyle(fontSize: 11.5)),
                          ),
                        ],
                      ),
                    );
                  }),
                ] else if (resultado.isEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Este examen aún no tiene un archivo o resultado cargado.',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  Widget _construirBotonesCabecera(AppThemeController tema) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _cargarCitas,
          icon: const Icon(Icons.refresh, size: 17),
          label: const Text('Actualizar'),
        ),
        if (widget.onSolicitarNuevaCita != null)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: tema.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: widget.onSolicitarNuevaCita,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Reservar Nueva Cita'),
          ),
      ],
    );
  }

  Widget _construirResumenCuotasCita(Map cita) {
    final montoFin = double.tryParse((cita['monto_financiado_usd'] ?? 0).toString()) ?? 0.0;
    final cuotasTotal = int.tryParse((cita['cuotas_semanales'] ?? 0).toString()) ?? 0;
    final cuotasLista = cita['cuotas'] is List ? cita['cuotas'] as List : [];

    int pagadas = 0;
    for (final q in cuotasLista) {
      if (q is Map && (q['estado'] ?? '').toString().toLowerCase() == 'pagada') {
        pagadas++;
      }
    }

    final totalMostrar = cuotasLista.isNotEmpty ? cuotasLista.length : cuotasTotal;
    final textoPlan = totalMostrar > 0
        ? 'Plan financiado: \$${montoFin.toStringAsFixed(2)} USD · $totalMostrar cuota(s)${cuotasLista.isNotEmpty ? ' ($pagadas pagadas)' : ''}'
        : 'Servicio financiado · No admite cancelación';

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFCCFBF1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              textoPlan,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0F766E),
              ),
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            'Cita financiada: no admite cancelación ni reembolso (solo reprogramación).',
            style: TextStyle(fontSize: 11, color: Color(0xFF92400E)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    if (_cargando) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          _error!,
          style: const TextStyle(color: Color(0xFF991B1B), fontWeight: FontWeight.w600),
        ),
      );
    }

    final conteoPorDia = _conteoCitasPorDia();
    final citasDiaSeleccionado = _todasLasCitas.where((item) {
      final c = item as Map;
      final estado = (c['estado_cita'] ?? c['estado'] ?? '').toString().toLowerCase();
      if (estado == 'cancelada' || estado == 'cancelled') return false;
      final f = _parseFecha(c['fecha_cita'] ?? c['fecha']);
      return f != null && _claveFecha(f) == _claveFecha(_diaSeleccionado);
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final esMovil = constraints.maxWidth < 780;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_modoOffline) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 18, color: Color(0xFF92400E)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Modo sin conexión: mostrando tus citas guardadas localmente.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (esMovil) ...[
              Row(
                children: [
                  Icon(Icons.calendar_month_rounded, color: tema.primary, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Panel de Citas Médicas',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _construirBotonesCabecera(tema),
            ] else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.calendar_month_rounded, color: tema.primary, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        'Panel de Citas Médicas',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: tema.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  _construirBotonesCabecera(tema),
                ],
              ),
            const SizedBox(height: 18),
            _construirCalendarioInteractivoSuperior(tema, conteoPorDia, citasDiaSeleccionado),
            const SizedBox(height: 24),
            Text(
              'Próximas Citas Programadas (${_citasFuturas.length})',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.primary),
            ),
            const SizedBox(height: 10),
            _construirListaCitasFuturas(tema, esMovil),
            const SizedBox(height: 28),
            Text(
              'Historial de Citas Pasadas (${_citasPasadasFiltradas.length})',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textSecondary),
            ),
            const SizedBox(height: 10),
            _construirFiltrosHistorial(tema),
            const SizedBox(height: 12),
            _construirListaCitasPasadas(tema, esMovil),
          ],
        );
      },
    );
  }

  Widget _construirCalendarioInteractivoSuperior(
    AppThemeController tema,
    Map conteoPorDia,
    List citasDiaSeleccionado,
  ) {
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final inicioVentana = hoy.subtract(const Duration(days: 7));
    const totalDias = 45;

    return Container(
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
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Calendario Interactivo de Citas',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Desliza los días y toca una fecha marcada para ver tus citas',
                      style: TextStyle(fontSize: 12, color: tema.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Deslizar izquierda',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      final nuevoOffset = (_timelineScrollCtrl.offset - 260)
                          .clamp(0.0, _timelineScrollCtrl.position.maxScrollExtent);
                      _timelineScrollCtrl.animateTo(
                        nuevoOffset,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      );
                    },
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    tooltip: 'Deslizar derecha',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      final nuevoOffset = (_timelineScrollCtrl.offset + 260)
                          .clamp(0.0, _timelineScrollCtrl.position.maxScrollExtent);
                      _timelineScrollCtrl.animateTo(
                        nuevoOffset,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      );
                    },
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 104,
            child: ListView.separated(
              controller: _timelineScrollCtrl,
              scrollDirection: Axis.horizontal,
              itemCount: totalDias,
              separatorBuilder: (context, index) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final fecha = inicioVentana.add(Duration(days: index));
                final clave = _claveFecha(fecha);
                final cantidad = int.tryParse((conteoPorDia[clave] ?? 0).toString()) ?? 0;
                final tieneCitas = cantidad > 0;
                final estaSeleccionado = clave == _claveFecha(_diaSeleccionado);
                final esHoy = clave == _claveFecha(hoy);

                Color fondo;
                Color borde;
                Color textoPrincipal;
                Color badgeBg;
                Color badgeTexto;

                if (estaSeleccionado) {
                  fondo = tema.primary;
                  borde = tema.primary;
                  textoPrincipal = Colors.white;
                  badgeBg = Colors.white.withValues(alpha: 0.22);
                  badgeTexto = Colors.white;
                } else if (tieneCitas) {
                  fondo = const Color(0xFFD1FAE5);
                  borde = const Color(0xFF10B981);
                  textoPrincipal = const Color(0xFF065F46);
                  badgeBg = const Color(0xFF059669);
                  badgeTexto = Colors.white;
                } else {
                  fondo = tema.surface;
                  borde = esHoy ? tema.primary.withValues(alpha: 0.5) : tema.borderSoft;
                  textoPrincipal = tema.textPrimary;
                  badgeBg = tema.background;
                  badgeTexto = tema.textSecondary;
                }

                final nombreDia = _diasCortosEs[(fecha.weekday - 1).clamp(0, 6)];
                final nombreMes = _mesesCortosEs[(fecha.month - 1).clamp(0, 11)];

                return InkWell(
                  onTap: () => setState(() => _diaSeleccionado = fecha),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 96,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    decoration: BoxDecoration(
                      color: fondo,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: borde,
                        width: estaSeleccionado || tieneCitas ? 1.8 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          esHoy ? '$nombreDia · Hoy' : nombreDia,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: textoPrincipal.withValues(alpha: 0.85),
                          ),
                        ),
                        Text(
                          '${fecha.day} $nombreMes',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: textoPrincipal,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            tieneCitas
                                ? (cantidad == 1 ? '1 cita' : '$cantidad citas')
                                : 'Sin citas',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: badgeTexto,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tema.borderSoft),
            ),
            child: citasDiaSeleccionado.isEmpty
                ? Text(
                    'Día seleccionado (${_formatearFechaDDMMYYYY(_diaSeleccionado)}): no tienes citas programadas.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Citas del ${_formatearFechaDDMMYYYY(_diaSeleccionado)} (${citasDiaSeleccionado.length}):',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: tema.primary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...List<Widget>.from(
                        citasDiaSeleccionado.map((item) {
                          final mapCita = item as Map;
                          final hora = (mapCita['hora_cita'] ?? '').toString();
                          final doc = _nombreMedico(mapCita);
                          final proc = _formatearServiciosTexto(mapCita);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '• ${hora.length >= 5 ? hora.substring(0, 5) : hora} — $doc ($proc)',
                              style: TextStyle(fontSize: 13, color: tema.textPrimary),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _construirListaCitasFuturas(AppThemeController tema, bool esMovil) {
    final futuras = _citasFuturas;
    if (futuras.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: tema.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Text(
          'No tienes citas futuras programadas.',
          textAlign: TextAlign.center,
          style: TextStyle(color: tema.textSecondary),
        ),
      );
    }

    return Column(
      children: List<Widget>.from(
        futuras.map((item) {
          final c = item as Map;
          final fechaStr = _formatearFechaDDMMYYYY(c['fecha_cita'] ?? c['fecha']);
          final horaStr = (c['hora_cita'] ?? '').toString();
          final horaCorta = horaStr.length >= 5 ? horaStr.substring(0, 5) : horaStr;
          final medico = _nombreMedico(c);
          final esp = (c['medico_especialidad'] ?? c['especialidad'] ?? '').toString();
          final proc = _formatearServiciosTexto(c);
          final monto =
              double.tryParse((c['total_usd'] ?? c['precio'] ?? c['monto_usd'] ?? 0).toString()) ??
                  0.0;
          final esFinanciada = _esCitaFinanciada(c);
          final puedePrepagar = _puedePrepagarCita(c, monto, esFinanciada);
          final badgePago = _construirBadgePagoCita(c, monto, esFinanciada);
          final estatusPago = _resolverEstatusPagoCita(c);

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: esFinanciada
                    ? const Color(0xFF0D9488)
                    : (estatusPago == 'pagado'
                        ? const Color(0xFF10B981)
                        : tema.borderSoft),
              ),
            ),
            child: esMovil
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$fechaStr · $horaCorta',
                            style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                          ),
                          if (monto > 0)
                            Text(
                              '\$${monto.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: tema.primary,
                              ),
                            ),
                        ],
                      ),
                      if (badgePago != null) ...[
                        const SizedBox(height: 6),
                        badgePago,
                      ],
                      const SizedBox(height: 6),
                      Text(medico, style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary)),
                      if (esp.isNotEmpty)
                        Text(esp, style: TextStyle(fontSize: 12, color: tema.textSecondary)),
                      const SizedBox(height: 4),
                      Text(proc, style: TextStyle(fontSize: 13, color: tema.textPrimary)),
                      if (esFinanciada) _construirResumenCuotasCita(c),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (puedePrepagar)
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () => _abrirModalPrepagoCita(c),
                              icon: const Icon(Icons.payments_outlined, size: 15),
                              label: Text(
                                estatusPago == 'rechazado' ? 'Reintentar Pago' : 'Prepagar',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                          OutlinedButton(
                            onPressed: () => _mostrarModalModificar(c),
                            child: Text(
                              esFinanciada ? 'Reprogramar' : 'Modificar',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          if (!esFinanciada)
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFDC2626),
                              ),
                              onPressed: () => _confirmarCancelarCita(c),
                              child: const Text('Cancelar', style: TextStyle(fontSize: 12)),
                            ),
                        ],
                      ),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fechaStr,
                              style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                            ),
                            Text(
                              horaCorta,
                              style: TextStyle(fontSize: 13, color: tema.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              medico,
                              style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                            ),
                            if (esp.isNotEmpty)
                              Text(esp, style: TextStyle(fontSize: 12, color: tema.textSecondary)),
                            const SizedBox(height: 4),
                            Text(proc, style: TextStyle(fontSize: 13, color: tema.textPrimary)),
                            if (esFinanciada) _construirResumenCuotasCita(c),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (badgePago != null) ...[
                                badgePago,
                                const SizedBox(width: 8),
                              ],
                              if (monto > 0)
                                Text(
                                  '\$${monto.toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: tema.primary,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            children: [
                              if (puedePrepagar)
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF059669),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () => _abrirModalPrepagoCita(c),
                                  icon: const Icon(Icons.payments_outlined, size: 15),
                                  label: Text(
                                    estatusPago == 'rechazado' ? 'Reintentar Pago' : 'Prepagar',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              OutlinedButton(
                                onPressed: () => _mostrarModalModificar(c),
                                child: Text(
                                  esFinanciada ? 'Reprogramar' : 'Modificar',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              if (!esFinanciada)
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFFDC2626),
                                  ),
                                  onPressed: () => _confirmarCancelarCita(c),
                                  child: const Text('Cancelar', style: TextStyle(fontSize: 12)),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
          );
        }),
      ),
    );
  }

  Widget _construirFiltrosHistorial(AppThemeController tema) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.date_range, size: 16),
            label: Text(
              _filtroDesde == null
                  ? 'Desde'
                  : 'Desde: ${_formatearFechaDDMMYYYY(_filtroDesde!)}',
            ),
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _filtroDesde ?? DateTime.now().subtract(const Duration(days: 30)),
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => _filtroDesde = d);
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.date_range, size: 16),
            label: Text(
              _filtroHasta == null
                  ? 'Hasta'
                  : 'Hasta: ${_formatearFechaDDMMYYYY(_filtroHasta!)}',
            ),
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _filtroHasta ?? DateTime.now(),
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => _filtroHasta = d);
            },
          ),
          DropdownButton<String>(
            value: _filtroEstatus.isEmpty ? null : _filtroEstatus,
            hint: const Text('Estatus: Todos'),
            items: const [
              DropdownMenuItem(value: 'completada', child: Text('Completada')),
              DropdownMenuItem(value: 'cancelada', child: Text('Cancelada')),
              DropdownMenuItem(value: 'no_asistio', child: Text('No asistió')),
            ],
            onChanged: (v) => setState(() => _filtroEstatus = v ?? ''),
          ),
          TextButton(
            onPressed: () => setState(() {
              _filtroDesde = null;
              _filtroHasta = null;
              _filtroEstatus = '';
            }),
            child: const Text('Limpiar'),
          ),
        ],
      ),
    );
  }

  Widget _construirBadgeEstatusCita(AppThemeController tema, String estadoRaw) {
    final norm = estadoRaw.trim().toLowerCase();
    Color bg = tema.primary.withValues(alpha: 0.12);
    Color fg = tema.primary;

    if (norm.contains('complet')) {
      bg = const Color(0xFFD1FAE5);
      fg = const Color(0xFF065F46);
    } else if (norm.contains('cancel')) {
      bg = const Color(0xFFFEE2E2);
      fg = const Color(0xFF991B1B);
    } else if (norm.contains('asist')) {
      bg = const Color(0xFFFEF3C7);
      fg = const Color(0xFF92400E);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        _capitalizarPalabra(estadoRaw),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  Widget _construirBloqueExamenes(AppThemeController tema, Map cita) {
    final rawExamenes = cita['examenes'];
    final listaExamenes = [];
    if (rawExamenes is List) {
      for (final item in rawExamenes) {
        if (item is Map) {
          listaExamenes.add(item);
        }
      }
    }

    if (listaExamenes.isEmpty) {
      return Text(
        'Sin exámenes asociados',
        style: TextStyle(fontSize: 12, color: tema.textSecondary, fontStyle: FontStyle.italic),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List<Widget>.from(
        listaExamenes.map((ex) {
          final nombre = (ex['nombre'] ?? ex['tipo_examen'] ?? 'Examen').toString().trim();
          final estatusRaw = (ex['estatus'] ?? ex['estado_examen'] ?? 'Pendiente').toString().trim();
          final esCompletado = estatusRaw.toLowerCase().contains('complet') ||
              estatusRaw.toLowerCase().contains('realizad') ||
              estatusRaw.toLowerCase().contains('procesad');

          final archivosUrls = _extraerUrlsArchivosExamen(ex);
          final resultadoTxt = (ex['resultado'] ?? '').toString().trim();
          final tieneResultado =
              archivosUrls.isNotEmpty || resultadoTxt.isNotEmpty || esCompletado;

          final badgeBg = esCompletado ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7);
          final badgeFg = esCompletado ? const Color(0xFF065F46) : const Color(0xFF92400E);
          final estatusLabel = esCompletado ? 'Completado' : 'Pendiente';
          final textoBotonVer =
              archivosUrls.length > 1 ? 'Ver (${archivosUrls.length})' : 'Ver';

          return Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _capitalizarPalabra(nombre),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: tema.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          estatusLabel,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: badgeFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 28,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                      foregroundColor: tieneResultado ? tema.primary : tema.textSecondary,
                      side: BorderSide(
                        color: tieneResultado ? tema.primary : tema.borderSoft,
                      ),
                    ),
                    onPressed: tieneResultado ? () => _verExamenAsociado(ex) : null,
                    icon: const Icon(Icons.visibility_outlined, size: 14),
                    label: Text(textoBotonVer, style: const TextStyle(fontSize: 11.5)),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _construirListaCitasPasadas(AppThemeController tema, bool esMovil) {
    final pasadas = _citasPasadasFiltradas;
    if (pasadas.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: tema.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Text(
          'No hay historial de citas pasadas registradas.',
          textAlign: TextAlign.center,
          style: TextStyle(color: tema.textSecondary),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!esMovil)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    'Fecha y Hora',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.textSecondary),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'Especialista y Servicios',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.textSecondary),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'Resumen (Diagnóstico)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.textSecondary),
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Text(
                    'Exámenes Asociados',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.textSecondary),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Informe',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tema.textSecondary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ...List<Widget>.from(
          pasadas.map((item) {
            final c = item as Map;
            final fechaStr = _formatearFechaDDMMYYYY(c['fecha_cita'] ?? c['fecha']);
            final horaStr = (c['hora_cita'] ?? '').toString();
            final horaCorta = horaStr.length >= 5 ? horaStr.substring(0, 5) : horaStr;
            final medico = _nombreMedico(c);
            final serviciosLista = _extraerListaServicios(c);
            final estado =
                (c['estado_nombre'] ?? c['estado_cita'] ?? c['estado'] ?? 'completada').toString();
            final diagnostico = (c['diagnostico'] ?? '').toString().trim();
            final historiaId = int.tryParse((c['historia_id'] ?? 0).toString()) ?? 0;
            final urlInforme = (c['url_informe_pdf'] ?? c['pdf_url'] ?? '').toString().trim();
            final tieneInforme = historiaId > 0 || urlInforme.isNotEmpty;

            if (esMovil) {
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
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fechaStr,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: tema.textPrimary,
                              ),
                            ),
                            Text(
                              horaCorta,
                              style: TextStyle(fontSize: 12, color: tema.textSecondary),
                            ),
                          ],
                        ),
                        _construirBadgeEstatusCita(tema, estado),
                      ],
                    ),
                    const Divider(height: 18),
                    Text(
                      medico,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...List<Widget>.from(
                      serviciosLista.map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '• $s',
                            style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Resumen de la Consulta (Diagnóstico)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: tema.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: tema.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: tema.borderSoft),
                      ),
                      child: Text(
                        diagnostico.isNotEmpty
                            ? diagnostico
                            : 'Sin diagnóstico registrado para esta consulta.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: diagnostico.isNotEmpty ? tema.textPrimary : tema.textSecondary,
                          fontStyle: diagnostico.isNotEmpty ? FontStyle.normal : FontStyle.italic,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Exámenes Asociados',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: tema.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _construirBloqueExamenes(tema, c),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: tieneInforme ? tema.primary : tema.surface,
                          foregroundColor: tieneInforme ? Colors.white : tema.textPrimary,
                          elevation: 0,
                          side: BorderSide(color: tema.borderSoft),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () => _verInformeGenerado(c),
                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                        label: const Text(
                          'Ver Informe Generado',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tema.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Columna 1: Fecha DD/MM/YYYY y hora debajo
                  Expanded(
                    flex: 2,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fechaStr,
                            style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            horaCorta,
                            style: TextStyle(fontSize: 12, color: tema.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Columna 2: Nombre y Apellido del especialista + Servicios
                  Expanded(
                    flex: 3,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            medico,
                            style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                          ),
                          const SizedBox(height: 4),
                          ...List<Widget>.from(
                            serviciosLista.map(
                              (s) => Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(
                                  '• $s',
                                  style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Columna 3: Resumen de la Consulta (Diagnóstico)
                  Expanded(
                    flex: 3,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        diagnostico.isNotEmpty
                            ? diagnostico
                            : 'Sin diagnóstico registrado',
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: diagnostico.isNotEmpty ? tema.textPrimary : tema.textSecondary,
                          fontStyle: diagnostico.isNotEmpty ? FontStyle.normal : FontStyle.italic,
                        ),
                      ),
                    ),
                  ),
                  // Columna 4: Exámenes Asociados con estatus y botón Ver
                  Expanded(
                    flex: 4,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: _construirBloqueExamenes(tema, c),
                    ),
                  ),
                  // Columna 5: Estatus y Ver Informe Generado
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _construirBadgeEstatusCita(tema, estado),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            foregroundColor: tema.primary,
                            side: BorderSide(color: tema.primary),
                          ),
                          onPressed: () => _verInformeGenerado(c),
                          icon: const Icon(Icons.picture_as_pdf_outlined, size: 15),
                          label: const Text(
                            'Ver Informe',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ),
      ],
    );
  }
}