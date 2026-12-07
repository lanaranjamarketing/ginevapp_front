import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/offline_database_service.dart';
import '../../core/theme_service.dart';
import 'cuentas_por_pagar_paciente.dart';
import 'modal_registrar_pago.dart';
import 'pagos_paciente.dart';

class FinanzasPacienteTab extends StatefulWidget {
  final Map usuario;

  const FinanzasPacienteTab({super.key, required this.usuario});

  @override
  State<FinanzasPacienteTab> createState() => _FinanzasPacienteTabState();
}

class _FinanzasPacienteTabState extends State<FinanzasPacienteTab> {
  bool _cargando = true;
  bool _cargandoInicial = true;
  bool _modoOffline = false;
  String _seccionActiva = 'cuentas_por_pagar';

  List _cuentasPorPagar = [];
  List _pagos = [];
  final Map _datosPagoPorMedico = {};
  double _tasaBcv = 1.0;

  String _filtroPeriodo = 'todos';
  DateTime _fechaDia = DateTime.now();
  String _mesSeleccionado =
      '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}';
  DateTime _fechaInicio = DateTime.now();
  DateTime _fechaFin = DateTime.now();
  final _buscadorCtrl = TextEditingController();

  int get _pacienteId {
    return int.tryParse(
            (widget.usuario['user_id'] ??
                    widget.usuario['id'] ??
                    widget.usuario['usuario_id'] ??
                    widget.usuario['paciente_id'] ??
                    '0')
                .toString()) ??
        0;
  }

  String get _claveCacheFinanzas => 'finanzas_paciente_$_pacienteId';

  @override
  void initState() {
    super.initState();
    _cargarTodo(esCargaInicial: true);
  }

  @override
  void dispose() {
    _buscadorCtrl.dispose();
    super.dispose();
  }

  Future<void> _guardarSnapshotFinanzasPaciente() async {
    if (kIsWeb || _pacienteId <= 0) return;
    try {
      final Map datosPagoSerializables = {};
      _datosPagoPorMedico.forEach((k, v) {
        datosPagoSerializables[k.toString()] = v;
      });
      await OfflineDatabaseService.instance.guardarSnapshotGenerico(
        tabla: 'cache_paciente_datos',
        registro: {
          'clave': _claveCacheFinanzas,
          'paciente_id': _pacienteId,
          'categoria': 'finanzas',
          'datos_json': jsonEncode({
            'tasa_bcv': _tasaBcv,
            'cuentas_por_pagar': _cuentasPorPagar,
            'pagos': _pagos,
            'datos_pago_medico': datosPagoSerializables,
          }),
          'ultima_actualizacion': DateTime.now().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  Future<bool> _restaurarSnapshotFinanzasPaciente() async {
    if (kIsWeb || _pacienteId <= 0) return false;
    try {
      final snap = await OfflineDatabaseService.instance.obtenerSnapshotPorClave(
        tabla: 'cache_paciente_datos',
        columnaClave: 'clave',
        valorClave: _claveCacheFinanzas,
      );
      if (snap is Map && snap['datos_json'] != null) {
        final decoded = jsonDecode(snap['datos_json'].toString());
        if (decoded is Map) {
          final tasa = double.tryParse((decoded['tasa_bcv'] ?? '1').toString()) ?? 1.0;
          if (tasa > 0) _tasaBcv = tasa;
          final cxcRaw = decoded['cuentas_por_pagar'];
          if (cxcRaw is Iterable) {
            _cuentasPorPagar = List.from(cxcRaw);
          }
          final pagosRaw = decoded['pagos'];
          if (pagosRaw is Iterable) {
            _pagos = List.from(pagosRaw);
          }
          final datosMedicoRaw = decoded['datos_pago_medico'];
          if (datosMedicoRaw is Map) {
            datosMedicoRaw.forEach((k, v) {
              final mid = int.tryParse(k.toString()) ?? 0;
              if (mid > 0 && v is Map) {
                _datosPagoPorMedico[mid] = Map<String, dynamic>.from(v);
              }
            });
          }
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  Future _cargarCuentasPaciente() async {
    try {
      final uri = Uri.parse('${ApiService.baseUrl}/finanzas/cuentas-por-cobrar')
          .replace(queryParameters: {'paciente_id': _pacienteId.toString()});
      final resp = await http.get(uri);
      if (resp.statusCode == 200) return jsonDecode(resp.body);
    } catch (_) {}
    return {'status': 'fallback', 'data': []};
  }

  Future _cargarMovimientosPaciente() async {
    try {
      final uri = Uri.parse('${ApiService.baseUrl}/finanzas')
          .replace(queryParameters: {'paciente_id': _pacienteId.toString()});
      final resp = await http.get(uri);
      if (resp.statusCode == 200) return jsonDecode(resp.body);
    } catch (_) {}
    return {'status': 'fallback', 'data': []};
  }

  Future<void> _cargarDatosPagoMedico(int medicoId) async {
    if (medicoId <= 0) return;

    final endpoints = [
      Uri.parse('${ApiService.baseUrl}/medico/datos-pago').replace(
        queryParameters: {'medico_id': medicoId.toString()},
      ),
      Uri.parse('${ApiService.baseUrl}/medico/perfil').replace(
        queryParameters: {'medico_id': medicoId.toString()},
      ),
    ];

    for (final uri in endpoints) {
      try {
        final resp = await http.get(uri);
        if (resp.statusCode == 200) {
          final body = jsonDecode(resp.body);
          if (body is Map && body['status'] == 'success' && body['data'] is Map) {
            final data = Map<String, dynamic>.from(body['data']);
            final Map actual =
                _datosPagoPorMedico[medicoId] is Map ? _datosPagoPorMedico[medicoId] : {};
            _datosPagoPorMedico[medicoId] = {...actual, ...data};
          }
        }
      } catch (_) {}
    }
  }

  Map _enriquecerPagoConCuenta(Map pago) {
    final enriquecido = Map<String, dynamic>.from(pago);
    final cuentaIdStr =
        (enriquecido['cuenta_id'] ?? enriquecido['cuenta_por_cobrar_id'] ?? '')
            .toString()
            .trim();
    final citaIdStr = (enriquecido['cita_id'] ?? '').toString().trim();

    Map? cuentaMatch;
    for (final rawC in _cuentasPorPagar) {
      if (rawC is! Map) continue;
      final cid = (rawC['id'] ?? rawC['cuenta_id'] ?? '').toString().trim();
      final citid = (rawC['cita_id'] ?? '').toString().trim();
      if ((cuentaIdStr.isNotEmpty && cid == cuentaIdStr) ||
          (citaIdStr.isNotEmpty && citid == citaIdStr)) {
        cuentaMatch = rawC;
        break;
      }
    }

    if (cuentaMatch != null) {
      enriquecido['medico_nombre'] ??=
          cuentaMatch['medico_nombre'] ?? cuentaMatch['especialista'];
      enriquecido['plan_descripcion'] ??=
          cuentaMatch['descripcion'] ?? cuentaMatch['concepto'];
      enriquecido['factura_url'] ??= cuentaMatch['factura_url'] ??
          cuentaMatch['factura_pdf'] ??
          cuentaMatch['url_factura'];
      enriquecido['numero_factura'] ??=
          cuentaMatch['numero_factura'] ?? cuentaMatch['factura_numero'];
      enriquecido['factura_id'] ??= cuentaMatch['factura_id'];

      final reportes = cuentaMatch['reportes_pagos'];
      if (reportes is Iterable) {
        final conceptoLower = (enriquecido['concepto'] ?? '').toString().toLowerCase();
        Map? repMatch;
        for (final r in reportes) {
          if (r is! Map) continue;
          final ref = (r['referencia'] ?? '').toString().trim();
          if (ref.isNotEmpty && conceptoLower.contains(ref.toLowerCase())) {
            repMatch = r;
            break;
          }
        }
        repMatch ??= reportes.whereType().cast().firstWhere(
              (r) => (r?['estatus'] ?? '').toString() == 'aprobado',
              orElse: () => null,
            );

        if (repMatch != null) {
          enriquecido['comprobante_url'] ??= repMatch['comprobante_url'];
          enriquecido['comprobante_base64'] ??= repMatch['comprobante_base64'];
          enriquecido['referencia'] ??= repMatch['referencia'];
          enriquecido['metodo_pago'] ??= repMatch['metodo_pago'];
          enriquecido['banco_destino'] ??= repMatch['banco_destino'];
          enriquecido['cuota_numero'] ??= repMatch['cuota_numero'];
          enriquecido['total_cuotas'] ??=
              repMatch['total_cuotas'] ?? cuentaMatch['cantidad_cuotas'];
          enriquecido['factura_url'] ??= repMatch['factura_url'];
          enriquecido['numero_factura'] ??= repMatch['numero_factura'];
        }
      }
    }

    return enriquecido;
  }

  Future _cargarTodo({bool esCargaInicial = false}) async {
    if (!mounted) return;
    setState(() {
      _cargando = true;
      if (esCargaInicial) _cargandoInicial = true;
    });

    final tieneCache = await _restaurarSnapshotFinanzasPaciente();
    if (!mounted) return;
    if (tieneCache && esCargaInicial) {
      setState(() {
        _modoOffline = !ConnectivityService.instance.isOnline;
        _cargandoInicial = false;
      });
    }

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      if (!mounted) return;
      setState(() {
        _modoOffline = true;
        _cargando = false;
        _cargandoInicial = false;
      });
      return;
    }

    final results = await Future.wait([
      ApiService.obtenerTasaBcvActual(),
      _cargarCuentasPaciente(),
      _cargarMovimientosPaciente(),
    ]);

    if (!mounted) return;

    final resTasa = results[0];
    final resCxc = results[1];
    final resMov = results[2];

    if (resTasa is Map && resTasa['status'] == 'success' && resTasa['data'] is Map) {
      final val = double.tryParse((resTasa['data']['tasa_usd'] ?? '1').toString()) ?? 1.0;
      if (val > 0) _tasaBcv = val;
    }

    if (resCxc is Map && resCxc['status'] == 'success') {
      final valTasaCxc = double.tryParse((resCxc['tasa_bcv'] ?? '0').toString()) ?? 0.0;
      if (valTasaCxc > 0 && _tasaBcv <= 1.0) {
        _tasaBcv = valTasaCxc;
      }
      final fuente = resCxc['data'] is Iterable
          ? resCxc['data']
          : (resCxc['data'] is Map && resCxc['data']['cuentas'] is Iterable
              ? resCxc['data']['cuentas']
              : []);
      _cuentasPorPagar = List.from(fuente as Iterable);
    }

    if (resMov is Map && resMov['status'] == 'success' && resMov['data'] is Iterable) {
      final todos = List.from(resMov['data'] as Iterable);
      _pagos = todos.where((raw) {
        if (raw is! Map) return false;
        final concepto = (raw['concepto'] ?? '').toString().toLowerCase();
        if (concepto.contains('1ra cuota semanal') && concepto.contains('financiamiento')) {
          return false;
        }
        final mUsd = double.tryParse((raw['debe'] ?? raw['haber'] ?? '0').toString()) ?? 0.0;
        return mUsd > 0;
      }).map((raw) => _enriquecerPagoConCuenta(raw as Map)).toList();
    }

    final Set<int> medicoIds = {};
    for (final raw in _cuentasPorPagar) {
      if (raw is Map) {
        final mid = int.tryParse((raw['medico_id'] ?? '0').toString()) ?? 0;
        if (mid > 0) medicoIds.add(mid);
      }
    }
    if (medicoIds.isNotEmpty) {
      await Future.wait(medicoIds.map((mid) => _cargarDatosPagoMedico(mid)));
    }

    await _guardarSnapshotFinanzasPaciente();

    if (!mounted) return;
    setState(() {
      _modoOffline = false;
      _cargando = false;
      _cargandoInicial = false;
    });
  }

  Map _extraerValoresCuenta(Map item) {
    final cuotas = (int.tryParse(
                (item['cantidad_cuotas'] ?? item['cuotas_semanales'] ?? '1').toString()) ??
            1)
        .clamp(1, 520);
    double montoCuotaUsd = double.tryParse(
            (item['monto_cuota_usd'] ?? item['monto_cuota'] ?? '0').toString()) ??
        0.0;

    double totalUsd = double.tryParse(
            (item['monto_total_usd'] ??
                    item['monto_total'] ??
                    item['debe'] ??
                    item['debe_usd'] ??
                    '0')
                .toString()) ??
        0.0;
    if (totalUsd <= 0 && montoCuotaUsd > 0) {
      totalUsd = montoCuotaUsd * cuotas;
    }
    if (montoCuotaUsd <= 0 && totalUsd > 0) {
      montoCuotaUsd = totalUsd / cuotas;
    }

    double abonosUsd = double.tryParse(
            (item['total_abonos_usd'] ??
                    item['abonado_usd'] ??
                    item['haber'] ??
                    item['haber_usd'] ??
                    '0')
                .toString()) ??
        0.0;

    final rawSaldo = item['saldo_pendiente_usd'] ?? item['saldo'] ?? item['saldo_usd'];
    final tieneSaldoExplicito = rawSaldo != null && rawSaldo.toString().trim().isNotEmpty;
    final double saldoExplicito =
        tieneSaldoExplicito ? (double.tryParse(rawSaldo.toString()) ?? 0.0) : 0.0;

    final pagosCuenta = _obtenerPagosDeCuenta(item);
    if (abonosUsd <= 0 && pagosCuenta.isNotEmpty) {
      double suma = 0.0;
      for (final p in pagosCuenta) {
        if (p is Map && (p['estatus'] ?? 'aprobado') == 'aprobado') {
          suma += double.tryParse((p['monto_usd'] ?? '0').toString()) ?? 0.0;
        }
      }
      if (suma > 0) abonosUsd = suma;
    }

    double saldoUsd;
    if (tieneSaldoExplicito &&
        saldoExplicito >= 0 &&
        (saldoExplicito > 0 || abonosUsd >= totalUsd)) {
      saldoUsd = saldoExplicito;
      if (abonosUsd <= 0 && totalUsd > saldoUsd) {
        abonosUsd = totalUsd - saldoUsd;
      }
    } else {
      saldoUsd = (totalUsd - abonosUsd).clamp(0.0, double.infinity);
    }

    final pagadasExplicito = int.tryParse((item['cuotas_pagadas'] ?? '').toString());
    int cuotasPagadasCalc = 0;
    if (pagadasExplicito != null && pagadasExplicito > 0) {
      cuotasPagadasCalc = pagadasExplicito.clamp(0, cuotas);
    } else if (saldoUsd <= 0.009 && totalUsd > 0) {
      cuotasPagadasCalc = cuotas;
    } else if (montoCuotaUsd > 0 && abonosUsd > 0) {
      cuotasPagadasCalc = ((abonosUsd + 0.01) / montoCuotaUsd).floor().clamp(0, cuotas);
    }

    return {
      'total_usd': totalUsd,
      'abonos_usd': abonosUsd,
      'saldo_usd': saldoUsd,
      'monto_cuota_usd': montoCuotaUsd,
      'cuotas_total': cuotas,
      'cuotas_pagadas': cuotasPagadasCalc,
    };
  }

  Iterable _obtenerPagosDeCuenta(Map cuenta) {
    final List lista = [];

    final reportes = cuenta['reportes_pagos'];
    if (reportes is Iterable) {
      for (final r in reportes) {
        if (r is Map) {
          final mUsd = double.tryParse((r['monto_usd'] ?? '0').toString()) ?? 0.0;
          final mBs = double.tryParse((r['monto_bs'] ?? '0').toString()) ?? (mUsd * _tasaBcv);
          final cuotaNum = r['cuota_numero'] ?? 1;
          final totalCuotas = r['total_cuotas'] ?? 1;
          final metodo = (r['metodo_pago'] ?? 'Pago').toString();
          final ref = (r['referencia'] ?? '').toString();
          final estatus = (r['estatus'] ?? 'por_verificar').toString();
          lista.add({
            'fecha': (r['fecha_pago'] ?? r['fecha_creacion'] ?? '').toString(),
            'concepto':
                'Cuota $cuotaNum/$totalCuotas · $metodo${ref.isNotEmpty ? ' (Ref: $ref)' : ''}',
            'monto_usd': mUsd,
            'monto_bs': mBs,
            'estatus': estatus,
            'motivo_rechazo': (r['motivo_rechazo'] ?? '').toString(),
            'comprobante_url': (r['comprobante_url'] ?? '').toString(),
          });
        }
      }
    }

    final embebidos = cuenta['pagos'] ?? cuenta['abonos'] ?? cuenta['historial_pagos'];
    if (embebidos is Iterable) {
      for (final p in embebidos) {
        if (p is Map) {
          final mUsd = double.tryParse(
                  (p['monto_usd'] ?? p['haber_usd'] ?? p['debe'] ?? p['monto'] ?? '0')
                      .toString()) ??
              0.0;
          final mBs = double.tryParse(
                  (p['monto_bs'] ?? p['haber_bs'] ?? p['debe_bs'] ?? '0').toString()) ??
              (mUsd * _tasaBcv);
          lista.add({
            'fecha': (p['fecha'] ?? p['fecha_pago'] ?? p['created_at'] ?? '').toString(),
            'concepto':
                (p['concepto'] ?? p['descripcion'] ?? p['referencia'] ?? 'Abono registrado')
                    .toString(),
            'monto_usd': mUsd,
            'monto_bs': mBs,
            'estatus': 'aprobado',
          });
        }
      }
    }

    if (lista.isEmpty) {
      final cuentaIdStr = (cuenta['id'] ?? cuenta['cuenta_id'] ?? '').toString().trim();
      final citaIdStr = (cuenta['cita_id'] ?? '').toString().trim();
      for (final raw in _pagos) {
        if (raw is! Map) continue;
        final ref = (raw['cuenta_id'] ?? raw['cuenta_por_cobrar_id'] ?? '').toString().trim();
        final citaRef = (raw['cita_id'] ?? '').toString().trim();
        final con = (raw['concepto'] ?? '').toString();
        final conLower = con.toLowerCase();

        final esAbonoCxc = conLower.contains('abono cxc') ||
            conLower.contains('[abono cxc]') ||
            conLower.contains('abono cuenta por cobrar') ||
            conLower.contains('cuota semanal');

        final coincide = (cuentaIdStr.isNotEmpty && ref.isNotEmpty && ref == cuentaIdStr) ||
            (esAbonoCxc && citaIdStr.isNotEmpty && citaRef.isNotEmpty && citaRef == citaIdStr) ||
            (esAbonoCxc && _cuentasPorPagar.length == 1);

        if (coincide) {
          final mUsd = double.tryParse((raw['debe'] ?? raw['haber'] ?? '0').toString()) ?? 0.0;
          final mBs = double.tryParse((raw['debe_bs'] ?? raw['haber_bs'] ?? '0').toString()) ??
              (mUsd * _tasaBcv);
          if (mUsd > 0) {
            lista.add({
              'fecha': (raw['fecha'] ?? '').toString(),
              'concepto': con,
              'monto_usd': mUsd,
              'monto_bs': mBs,
              'estatus': 'aprobado',
            });
          }
        }
      }
    }

    return lista;
  }

  String _fmtFechaIso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtFechaDdMmYyyy(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '-';
    final soloFecha = s.split(' ').first.split('T').first;
    final partes = soloFecha.split('-');
    if (partes.length == 3) {
      return '${partes[2].padLeft(2, '0')}/${partes[1].padLeft(2, '0')}/${partes[0]}';
    }
    return soloFecha;
  }

  bool _cumpleFiltro(Map m) {
    final q = _buscadorCtrl.text.trim().toLowerCase();
    final diaStr = _fmtFechaIso(_fechaDia);
    final iniStr = _fmtFechaIso(_fechaInicio);
    final finStr = _fmtFechaIso(_fechaFin);

    final fecha = (m['fecha_credito'] ?? m['fecha'] ?? m['created_at'] ?? '').toString().trim();
    final soloDia = fecha.split(' ').first.split('T').first;

    if (_filtroPeriodo == 'dia' && soloDia.isNotEmpty && soloDia != diaStr) return false;
    if (_filtroPeriodo == 'mes' && soloDia.isNotEmpty && !soloDia.startsWith(_mesSeleccionado)) {
      return false;
    }
    if (_filtroPeriodo == 'custom' && soloDia.isNotEmpty) {
      if (soloDia.compareTo(iniStr) < 0 || soloDia.compareTo(finStr) > 0) return false;
    }

    if (q.isNotEmpty) {
      final desc = (m['descripcion'] ?? m['concepto'] ?? '').toString().toLowerCase();
      final med = (m['medico_nombre'] ?? m['especialista'] ?? '').toString().toLowerCase();
      if (!desc.contains(q) && !med.contains(q)) return false;
    }
    return true;
  }

  Future<void> _abrirModalReportarPago(Map cuenta, {int? cuotaPreseleccionada}) async {
    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (!mounted) return;
    if (!hayRed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Necesitas conexión a internet para adjuntar y enviar un reporte de pago.',
          ),
        ),
      );
      return;
    }

    final medicoId = int.tryParse((cuenta['medico_id'] ?? '0').toString()) ?? 0;
    if (medicoId > 0 && !_datosPagoPorMedico.containsKey(medicoId)) {
      await _cargarDatosPagoMedico(medicoId);
      if (!mounted) return;
    }

    final Map? extraMed =
        _datosPagoPorMedico[medicoId] is Map ? _datosPagoPorMedico[medicoId] : null;

    await ModalRegistrarPago.mostrar(
      context,
      cuenta: cuenta,
      pacienteId: _pacienteId,
      tasaBcvFallback: _tasaBcv,
      datosPagoMedicoExtra: extraMed,
      cuotaPreseleccionada: cuotaPreseleccionada,
      fmtFechaDdMmYyyy: _fmtFechaDdMmYyyy,
      fmtFechaIso: _fmtFechaIso,
      onPagoEnviado: () => _cargarTodo(esCargaInicial: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    // Solo mostramos en Cuentas por Pagar aquellas que aún tienen saldo pendiente (> $0.00)
    final cxpFiltradas = _cuentasPorPagar.where((raw) {
      if (raw is! Map) return false;
      final mapa = Map.from(raw);
      if (!_cumpleFiltro(mapa)) return false;
      final vals = _extraerValoresCuenta(mapa);
      final saldoUsd = (vals['saldo_usd'] as num?)?.toDouble() ?? 0.0;
      return saldoUsd > 0.009;
    }).toList();

    final pagosFiltrados = _pagos.where((raw) {
      if (raw is! Map) return false;
      return _cumpleFiltro(Map.from(raw));
    }).toList();

    double totFinanciadoUsd = 0, totAbonadoUsd = 0, totPorPagarUsd = 0;
    for (final raw in cxpFiltradas) {
      final vals = _extraerValoresCuenta(Map.from(raw as Map));
      totFinanciadoUsd += (vals['total_usd'] as num?)?.toDouble() ?? 0.0;
      totAbonadoUsd += (vals['abonos_usd'] as num?)?.toDouble() ?? 0.0;
      totPorPagarUsd += (vals['saldo_usd'] as num?)?.toDouble() ?? 0.0;
    }

    double totPagosHistoricoUsd = 0;
    double totPagosHistoricoBs = 0;
    for (final raw in pagosFiltrados) {
      final m = Map.from(raw as Map);
      final usd = double.tryParse((m['debe'] ?? m['haber'] ?? '0').toString()) ?? 0.0;
      final bs = double.tryParse((m['debe_bs'] ?? '0').toString()) ?? (usd * _tasaBcv);
      totPagosHistoricoUsd += usd;
      totPagosHistoricoBs += bs;
    }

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
                    'Modo sin conexión: mostrando tu estado de cuenta guardado localmente.',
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
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.primary.withValues(alpha: 0.18)),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Mis Finanzas y Financiamientos',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Consulta tus cuentas por pagar, reporta el pago de tus cuotas y revisa tus comprobantes.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: tema.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tema.primary.withValues(alpha: 0.2)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Tasa BCV Referencial: ',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    Text(
                      'Bs. ${_tasaBcv.toStringAsFixed(4)} / USD',
                      style: TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.bold, color: tema.primary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            ChoiceChip(
              avatar: const Icon(Icons.account_balance_wallet_outlined, size: 16),
              label: Text('Cuentas por Pagar (${cxpFiltradas.length})'),
              selected: _seccionActiva == 'cuentas_por_pagar',
              selectedColor: tema.primary.withValues(alpha: 0.16),
              onSelected: (_) => setState(() => _seccionActiva = 'cuentas_por_pagar'),
            ),
            ChoiceChip(
              avatar: const Icon(Icons.payments_outlined, size: 16),
              label: Text('Pagos (${pagosFiltrados.length})'),
              selected: _seccionActiva == 'pagos',
              selectedColor: tema.primary.withValues(alpha: 0.16),
              onSelected: (_) => setState(() => _seccionActiva = 'pagos'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Filtrar por:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              SizedBox(
                width: 245,
                child: DropdownButtonFormField<String>(
                  initialValue: _filtroPeriodo,
                  isExpanded: true,
                  isDense: true,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'todos',
                      child: Text('Todo el Histórico', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'dia',
                      child: Text('Día Específico', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'mes',
                      child: Text('Mes Actual / Elegir Mes', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'custom',
                      child: Text('Rango Personalizado', overflow: TextOverflow.ellipsis),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _filtroPeriodo = v);
                  },
                ),
              ),
              if (_filtroPeriodo == 'dia')
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _fechaDia,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) setState(() => _fechaDia = picked);
                  },
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text('Fecha: ${_fmtFechaDdMmYyyy(_fmtFechaIso(_fechaDia))}'),
                ),
              if (_filtroPeriodo == 'mes')
                SizedBox(
                  width: 150,
                  child: TextFormField(
                    initialValue: _mesSeleccionado,
                    decoration: InputDecoration(
                      labelText: 'Mes (AAAA-MM)',
                      isDense: true,
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onChanged: (v) {
                      if (v.trim().length >= 7) {
                        setState(() => _mesSeleccionado = v.trim().substring(0, 7));
                      }
                    },
                  ),
                ),
              if (_filtroPeriodo == 'custom') ...[
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _fechaInicio,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) setState(() => _fechaInicio = picked);
                  },
                  icon: const Icon(Icons.date_range, size: 16),
                  label: Text('Desde: ${_fmtFechaDdMmYyyy(_fmtFechaIso(_fechaInicio))}'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _fechaFin,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) setState(() => _fechaFin = picked);
                  },
                  icon: const Icon(Icons.date_range, size: 16),
                  label: Text('Hasta: ${_fmtFechaDdMmYyyy(_fmtFechaIso(_fechaFin))}'),
                ),
              ],
              SizedBox(
                width: 245,
                child: TextField(
                  controller: _buscadorCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Buscar servicio o especialista...',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _cargando ? null : () => _cargarTodo(esCargaInicial: false),
                icon: const Icon(Icons.refresh, size: 17),
                label: const Text('Actualizar'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (_cargando && _cargandoInicial)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: CircularProgressIndicator(color: tema.primary),
            ),
          )
        else if (_seccionActiva == 'cuentas_por_pagar')
          CuentasPorPagarPaciente(
            cuentas: cxpFiltradas,
            tasaBcv: _tasaBcv,
            totFinanciadoUsd: totFinanciadoUsd,
            totAbonadoUsd: totAbonadoUsd,
            totPorPagarUsd: totPorPagarUsd,
            extraerValoresCuenta: _extraerValoresCuenta,
            obtenerPagosDeCuenta: _obtenerPagosDeCuenta,
            fmtFechaDdMmYyyy: _fmtFechaDdMmYyyy,
            onReportarPago: (cuenta, {cuotaPreseleccionada}) =>
                _abrirModalReportarPago(cuenta, cuotaPreseleccionada: cuotaPreseleccionada),
            onRefresh: () => _cargarTodo(esCargaInicial: false),
          )
        else
          PagosPaciente(
            pagos: pagosFiltrados,
            tasaBcv: _tasaBcv,
            totPagosHistoricoUsd: totPagosHistoricoUsd,
            totPagosHistoricoBs: totPagosHistoricoBs,
            totPorPagarUsd: totPorPagarUsd,
            fmtFechaDdMmYyyy: _fmtFechaDdMmYyyy,
          ),
      ],
    );
  }
}