import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

const List _kBancosVenezuela = [
  {'codigo': '0102', 'nombre': 'Banco de Venezuela'},
  {'codigo': '0104', 'nombre': 'Banco Venezolano de Crédito'},
  {'codigo': '0105', 'nombre': 'Banco Mercantil'},
  {'codigo': '0108', 'nombre': 'Banco Provincial'},
  {'codigo': '0114', 'nombre': 'Bancaribe'},
  {'codigo': '0115', 'nombre': 'Banco Exterior'},
  {'codigo': '0128', 'nombre': 'Banco Caroní'},
  {'codigo': '0134', 'nombre': 'Banesco'},
  {'codigo': '0137', 'nombre': 'Banco Sofitasa'},
  {'codigo': '0138', 'nombre': 'Banco Plaza'},
  {'codigo': '0151', 'nombre': 'BFC Banco Fondo Común'},
  {'codigo': '0156', 'nombre': '100% Banco'},
  {'codigo': '0157', 'nombre': 'DelSur Banco Universal'},
  {'codigo': '0163', 'nombre': 'Banco del Tesoro'},
  {'codigo': '0166', 'nombre': 'Banco Agrícola de Venezuela'},
  {'codigo': '0168', 'nombre': 'Bancrecer'},
  {'codigo': '0169', 'nombre': 'Mi Banco'},
  {'codigo': '0171', 'nombre': 'Banco Activo'},
  {'codigo': '0172', 'nombre': 'Bancamiga'},
  {'codigo': '0174', 'nombre': 'Banplus'},
  {'codigo': '0175', 'nombre': 'Banco Bicentenario del Pueblo'},
  {'codigo': '0177', 'nombre': 'Banfanb'},
  {'codigo': '0191', 'nombre': 'Banco Nacional de Crédito (BNC)'},
];

class ModalRegistrarPago extends StatefulWidget {
  final Map cuenta;
  final int pacienteId;
  final double tasaBcvFallback;
  final Map? datosPagoMedicoExtra;
  final int? cuotaPreseleccionada;
  final int? citaId;
  final bool esPrepagoCita;
  final String Function(String)? fmtFechaDdMmYyyy;
  final String Function(DateTime)? fmtFechaIso;
  final VoidCallback onPagoEnviado;

  const ModalRegistrarPago({
    super.key,
    required this.cuenta,
    required this.pacienteId,
    this.tasaBcvFallback = 0.0,
    this.datosPagoMedicoExtra,
    this.cuotaPreseleccionada,
    this.citaId,
    this.esPrepagoCita = false,
    this.fmtFechaDdMmYyyy,
    this.fmtFechaIso,
    required this.onPagoEnviado,
  });

  static String _defaultFmtFechaDdMmYyyy(String raw) {
    final limpio = raw.trim();
    if (limpio.isEmpty) return '';
    final soloFecha = limpio.split(' ').first.split('T').first;
    final partes = soloFecha.split('-');
    if (partes.length == 3 && partes[0].length == 4) {
      return '${partes[2].padLeft(2, '0')}/${partes[1].padLeft(2, '0')}/${partes[0]}';
    }
    return soloFecha;
  }

  static String _defaultFmtFechaIso(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static Future mostrar(
    BuildContext context, {
    required Map cuenta,
    required int pacienteId,
    double tasaBcvFallback = 0.0,
    Map? datosPagoMedicoExtra,
    int? cuotaPreseleccionada,
    int? citaId,
    bool esPrepagoCita = false,
    String Function(String)? fmtFechaDdMmYyyy,
    String Function(DateTime)? fmtFechaIso,
    required VoidCallback onPagoEnviado,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => ModalRegistrarPago(
        cuenta: cuenta,
        pacienteId: pacienteId,
        tasaBcvFallback: tasaBcvFallback,
        datosPagoMedicoExtra: datosPagoMedicoExtra,
        cuotaPreseleccionada: cuotaPreseleccionada,
        citaId: citaId,
        esPrepagoCita: esPrepagoCita,
        fmtFechaDdMmYyyy: fmtFechaDdMmYyyy,
        fmtFechaIso: fmtFechaIso,
        onPagoEnviado: onPagoEnviado,
      ),
    );
  }

  /// Helper directo para prepagar el 100% de una cita médica de contado (1 cuota).
  static Future mostrarPrepagoCita(
    BuildContext context, {
    required Map cita,
    required int pacienteId,
    double tasaBcvFallback = 0.0,
    Map? datosPagoMedicoExtra,
    String Function(String)? fmtFechaDdMmYyyy,
    String Function(DateTime)? fmtFechaIso,
    required VoidCallback onPagoEnviado,
  }) {
    final cId = int.tryParse((cita['id'] ?? cita['cita_id'] ?? '0').toString()) ?? 0;
    final cuentaCobrarId =
        int.tryParse((cita['cuenta_cobrar_id'] ?? cita['cuenta_id'] ?? '0').toString()) ?? 0;

    final nomMed =
        (cita['medico_nombre_completo'] ?? '').toString().trim().isNotEmpty
            ? cita['medico_nombre_completo'].toString().trim()
            : 'Dr(a). ${(cita['medico_nombre'] ?? cita['m_nom'] ?? '')} ${(cita['medico_apellido'] ?? cita['m_ape'] ?? '')}'
                .trim();

    final procedimiento =
        (cita['procedimiento'] ?? cita['servicio'] ?? 'Consulta Médica').toString().trim();
    final fechaCita = (cita['fecha_cita'] ?? cita['fecha'] ?? '').toString().trim();
    final fechaFmt = (fmtFechaDdMmYyyy ?? _defaultFmtFechaDdMmYyyy)(fechaCita);

    final totalUsd = double.tryParse(
          (cita['total_usd'] ??
                  cita['monto_total_usd'] ??
                  cita['precio'] ??
                  cita['monto_usd'] ??
                  '0')
              .toString(),
        ) ??
        0.0;

    final tasaCita = double.tryParse((cita['tasa_bcv'] ?? '0').toString()) ?? 0.0;

    final Map cuentaAdaptada = {
      if (cuentaCobrarId > 0) 'id': cuentaCobrarId,
      if (cuentaCobrarId > 0) 'cuenta_id': cuentaCobrarId,
      'cita_id': cId,
      'es_prepago_cita': true,
      'medico_nombre': nomMed.isNotEmpty ? nomMed : 'Consultorio Médico',
      'descripcion': fechaFmt.isNotEmpty
          ? 'Prepago de cita ($fechaFmt) · $procedimiento'
          : 'Prepago de cita · $procedimiento',
      'cantidad_cuotas': 1,
      'cuotas_semanales': 1,
      'monto_total_usd': totalUsd,
      'monto_cuota_usd': totalUsd,
      'saldo_pendiente_usd': totalUsd,
      if (tasaCita > 1.0) 'tasa_bcv': tasaCita,
      if (cita['metodos_cobro_medico'] != null)
        'metodos_cobro_medico': cita['metodos_cobro_medico'],
    };

    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => ModalRegistrarPago(
        cuenta: cuentaAdaptada,
        pacienteId: pacienteId,
        tasaBcvFallback: tasaCita > 1.0 ? tasaCita : tasaBcvFallback,
        datosPagoMedicoExtra: datosPagoMedicoExtra,
        cuotaPreseleccionada: 1,
        citaId: cId,
        esPrepagoCita: true,
        fmtFechaDdMmYyyy: fmtFechaDdMmYyyy,
        fmtFechaIso: fmtFechaIso,
        onPagoEnviado: onPagoEnviado,
      ),
    );
  }

  @override
  State<ModalRegistrarPago> createState() => _ModalRegistrarPagoState();
}

class _ModalRegistrarPagoState extends State<ModalRegistrarPago> {
  late final int _cuentaId;
  late final int _citaId;
  late final bool _esPrepagoCita;
  late final String _medicoNombre;
  late final String _descripcion;
  late final int _cuotasTotal;
  late final double _montoCuotaBase;
  late final double _saldoUsd;
  late final double _tasaAplicar;

  late final List _cuotasReportables;
  late final List _metodosMedico;

  late int _cuotaElegida;
  late int _indiceMetodo;
  String _monedaPagada = 'BS';
  DateTime _fechaOperacion = DateTime.now();
  late String _bancoSeleccionado;

  late final TextEditingController _montoCtrl;
  final _referenciaCtrl = TextEditingController();
  final _obsCtrl = TextEditingController();

  String? _comprobanteBase64;
  String? _comprobanteNombre;
  bool _enviando = false;

  String _fmtDdMmYyyy(String raw) =>
      (widget.fmtFechaDdMmYyyy ?? ModalRegistrarPago._defaultFmtFechaDdMmYyyy)(raw);

  String _fmtIso(DateTime d) =>
      (widget.fmtFechaIso ?? ModalRegistrarPago._defaultFmtFechaIso)(d);

  @override
  void initState() {
    super.initState();
    final c = widget.cuenta;
    _cuentaId = int.tryParse((c['id'] ?? c['cuenta_id'] ?? '0').toString()) ?? 0;
    _citaId = widget.citaId ??
        (int.tryParse((c['cita_id'] ?? '0').toString()) ?? 0);

    _esPrepagoCita = widget.esPrepagoCita ||
        c['es_prepago_cita'] == true ||
        c['es_prepago_cita']?.toString() == '1' ||
        (_citaId > 0 && _cuentaId <= 0);

    _medicoNombre =
        (c['medico_nombre'] ?? c['especialista'] ?? 'Consultorio Médico').toString();
    _descripcion = (c['descripcion'] ??
            c['concepto'] ??
            (_esPrepagoCita ? 'Prepago de cita médica' : 'Servicio financiado'))
        .toString();

    _cuotasTotal = _esPrepagoCita
        ? 1
        : (int.tryParse(
                  (c['cantidad_cuotas'] ?? c['cuotas_semanales'] ?? '1').toString(),
                ) ??
                1)
            .clamp(1, 520);

    final cuotaRaw =
        double.tryParse((c['monto_cuota_usd'] ?? c['monto_cuota'] ?? '0').toString()) ??
            0.0;
    final totalRaw = double.tryParse(
          (c['monto_total_usd'] ??
                  c['monto_total'] ??
                  c['total_usd'] ??
                  c['debe'] ??
                  c['debe_usd'] ??
                  '0')
              .toString(),
        ) ??
        0.0;

    _montoCuotaBase = _esPrepagoCita
        ? (totalRaw > 0 ? totalRaw : cuotaRaw)
        : (cuotaRaw > 0
            ? cuotaRaw
            : (totalRaw > 0 ? totalRaw / _cuotasTotal : 0.0));

    final rawSaldo = c['saldo_pendiente_usd'] ?? c['saldo'] ?? c['saldo_usd'];
    _saldoUsd = _esPrepagoCita
        ? (totalRaw > 0 ? totalRaw : _montoCuotaBase)
        : (rawSaldo != null && rawSaldo.toString().trim().isNotEmpty
            ? (double.tryParse(rawSaldo.toString()) ?? 0.0)
            : (totalRaw > 0 ? totalRaw : (_montoCuotaBase * _cuotasTotal)));

    final tasaCuenta = double.tryParse((c['tasa_bcv'] ?? '0').toString()) ?? 0.0;
    _tasaAplicar = tasaCuenta > 1.0
        ? tasaCuenta
        : (widget.tasaBcvFallback > 0 ? widget.tasaBcvFallback : 1.0);

    _cuotasReportables = _esPrepagoCita
        ? [
            {
              'cuota_numero': 1,
              'monto_usd': _saldoUsd,
              'fecha_vencimiento': '',
              'estatus': 'pendiente',
            }
          ]
        : _construirCuotasReportables(c);

    _cuotaElegida = _esPrepagoCita
        ? 1
        : (widget.cuotaPreseleccionada ??
            (_cuotasReportables.isNotEmpty
                ? (int.tryParse(_cuotasReportables.first['cuota_numero'].toString()) ?? 1)
                : 1));

    _metodosMedico = _normalizarMetodosCobroMedico(c, widget.datosPagoMedicoExtra);
    _indiceMetodo = 0;
    _bancoSeleccionado =
        _buscarBancoCoincidente((_metodosMedico.first['banco'] ?? '').toString());

    final montoInicialUsd = _obtenerMontoUsdDeCuota(_cuotaElegida);
    _montoCtrl = TextEditingController(
      text: (montoInicialUsd * _tasaAplicar).toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _montoCtrl.dispose();
    _referenciaCtrl.dispose();
    _obsCtrl.dispose();
    super.dispose();
  }

  List _construirCuotasReportables(Map cuenta) {
    final Map mapaCronograma = {};
    if (cuenta['cronograma_cuotas'] is List) {
      for (final raw in cuenta['cronograma_cuotas']) {
        if (raw is Map) {
          final numC = int.tryParse((raw['cuota_numero'] ?? '0').toString()) ?? 0;
          if (numC > 0) mapaCronograma[numC] = Map.from(raw);
        }
      }
    }

    final Set cuotasNoDisponibles = {};
    if (cuenta['reportes_pagos'] is Iterable) {
      for (final r in cuenta['reportes_pagos']) {
        if (r is Map) {
          final numC = int.tryParse((r['cuota_numero'] ?? '0').toString()) ?? 0;
          final est = (r['estatus'] ?? '').toString();
          if (numC > 0 && (est == 'aprobado' || est == 'por_verificar')) {
            cuotasNoDisponibles.add(numC);
          }
        }
      }
    }

    final List salida = [];
    for (int i = 1; i <= _cuotasTotal; i++) {
      final Map baseItem = mapaCronograma[i] is Map ? mapaCronograma[i] : {};
      final est = (baseItem['estatus'] ??
              (cuotasNoDisponibles.contains(i) ? 'por_verificar' : 'pendiente'))
          .toString();
      if (est == 'pagada' || est == 'aprobado' || est == 'por_verificar') {
        continue;
      }
      final mUsd = double.tryParse((baseItem['monto_usd'] ?? '0').toString()) ?? 0.0;
      salida.add({
        'cuota_numero': i,
        'monto_usd': mUsd > 0 ? mUsd : _montoCuotaBase,
        'fecha_vencimiento': (baseItem['fecha_vencimiento'] ?? '').toString(),
        'estatus': est,
      });
    }
    return salida;
  }

  double _obtenerMontoUsdDeCuota(int numCuota) {
    if (_esPrepagoCita) {
      return _saldoUsd > 0 ? _saldoUsd : _montoCuotaBase;
    }
    for (final c in _cuotasReportables) {
      if ((int.tryParse((c['cuota_numero'] ?? 0).toString()) ?? 0) == numCuota) {
        final m = double.tryParse((c['monto_usd'] ?? '0').toString()) ?? 0.0;
        if (m > 0) return m;
      }
    }
    return _montoCuotaBase > 0 ? _montoCuotaBase : _saldoUsd;
  }

  void _recalcularMonto(int numCuota, String mon) {
    final usd = _obtenerMontoUsdDeCuota(numCuota);
    _montoCtrl.text =
        mon == 'BS' ? (usd * _tasaAplicar).toStringAsFixed(2) : usd.toStringAsFixed(2);
  }

  List _normalizarMetodosCobroMedico(Map cuenta, Map? cfgExtra) {
    final List salida = [];

    dynamic decodificarSiJson(dynamic val) {
      if (val is String) {
        final t = val.trim();
        if ((t.startsWith('[') && t.endsWith(']')) ||
            (t.startsWith('{') && t.endsWith('}'))) {
          try {
            return jsonDecode(t);
          } catch (_) {}
        }
      }
      return val;
    }

    String formatearTipoMetodo(String rawTipo) {
      final lower = rawTipo.trim().toLowerCase();
      if (lower == 'pago_movil' || lower == 'pagomovil') return 'Pago Móvil';
      if (lower == 'transferencia' || lower == 'transferencia_bancaria') {
        return 'Transferencia Bancaria';
      }
      if (lower == 'zelle') return 'Zelle';
      if (lower == 'efectivo') return 'Efectivo USD / Bs';
      if (lower == 'binance' || lower == 'usdt') return 'Binance / USDT';
      return rawTipo.trim();
    }

    bool estaHabilitado(dynamic item) {
      if (item is Map) {
        if (item.containsKey('activo') &&
            (item['activo'] == false ||
                item['activo']?.toString() == '0' ||
                item['activo']?.toString().toLowerCase() == 'false')) {
          return false;
        }
        if (item.containsKey('habilitado') &&
            (item['habilitado'] == false ||
                item['habilitado']?.toString() == '0' ||
                item['habilitado']?.toString().toLowerCase() == 'false')) {
          return false;
        }
      }
      return true;
    }

    void agregarItem(String titulo, String detalle, String banco) {
      final t = titulo.trim();
      final d = detalle.trim();
      if (t.isEmpty) return;
      final duplicado = salida.any(
        (e) =>
            (e['titulo'] ?? '').toString().toLowerCase() == t.toLowerCase() &&
            (e['detalle'] ?? '').toString().toLowerCase() == d.toLowerCase(),
      );
      if (!duplicado) {
        salida.add({
          'titulo': t,
          'detalle': d,
          'banco': banco.trim(),
        });
      }
    }

    dynamic buscarListaMetodos(dynamic contenedor) {
      final dec = decodificarSiJson(contenedor);
      if (dec is List && dec.isNotEmpty) return dec;
      if (dec is Map) {
        for (final k in ['metodos_cobro', 'metodos_cobro_medico', 'metodos_pago']) {
          if (dec.containsKey(k) && dec[k] != null) {
            final sub = decodificarSiJson(dec[k]);
            if (sub is List && sub.isNotEmpty) return sub;
            if (sub is Map && sub.isNotEmpty) return sub;
          }
        }
        for (final subKey in ['meta', 'perfil', 'medico', 'datos_pago']) {
          if (dec[subKey] != null) {
            final hallado = buscarListaMetodos(dec[subKey]);
            if (hallado != null) return hallado;
          }
        }
      }
      return null;
    }

    final raw = buscarListaMetodos(cuenta) ?? buscarListaMetodos(cfgExtra);

    if (raw is List) {
      for (final item in raw) {
        if (!estaHabilitado(item)) continue;
        if (item is Map) {
          final tipoRaw = (item['tipo'] ??
                  item['metodo'] ??
                  item['nombre'] ??
                  'Método de pago')
              .toString();
          final tipo = formatearTipoMetodo(tipoRaw);
          final banco = (item['banco'] ?? item['entidad'] ?? '').toString().trim();
          final docTipo =
              (item['doc_tipo'] ?? item['tipo_documento'] ?? '').toString().trim();
          final List lineas = [];
          if (banco.isNotEmpty) lineas.add('Banco: $banco');

          const Map etiquetas = {
            'telefono': 'Teléfono',
            'pago_movil_telefono': 'Teléfono',
            'cuenta': 'Cuenta',
            'cuenta_bancaria': 'Cuenta',
            'numero_cuenta': 'Cuenta',
            'numero': 'Número',
            'cedula': 'Cédula',
            'rif': 'RIF',
            'documento': 'CI/RIF',
            'correo': 'Correo',
            'email': 'Correo',
            'zelle_correo': 'Correo Zelle',
            'zelle_email': 'Correo Zelle',
            'zelle': 'Zelle',
            'titular': 'Titular',
            'nombre_titular': 'Titular',
            'datos': 'Datos',
          };

          etiquetas.forEach((clave, etiqueta) {
            if (clave == 'banco' || clave == 'banco_nombre') return;
            final val = (item[clave] ?? '').toString().trim();
            if (val.isNotEmpty) {
              if ((clave == 'cedula' || clave == 'rif' || clave == 'documento') &&
                  docTipo.isNotEmpty &&
                  !val.toUpperCase().startsWith(docTipo.toUpperCase())) {
                lineas.add('$etiqueta: $docTipo-$val');
              } else {
                lineas.add('$etiqueta: $val');
              }
            }
          });

          agregarItem(
            banco.isNotEmpty && !tipo.toLowerCase().contains(banco.toLowerCase())
                ? '$tipo ($banco)'
                : tipo,
            lineas.join('\n'),
            banco,
          );
        } else if (item != null && item.toString().trim().isNotEmpty) {
          agregarItem(formatearTipoMetodo(item.toString()), '', '');
        }
      }
    } else if (raw is Map) {
      raw.forEach((k, v) {
        if (v == null || v == false) return;
        final claveStr = k.toString().toLowerCase();
        if (claveStr == 'metodos_pago' ||
            claveStr == 'metodos_cobro' ||
            claveStr == 'medico_id' ||
            claveStr == 'id') {
          return;
        }

        if (v is Map) {
          if (!estaHabilitado(v)) return;
          final banco = (v['banco'] ?? v['banco_nombre'] ?? '').toString();
          final List lineas = [];
          if (banco.trim().isNotEmpty) lineas.add('Banco: ${banco.trim()}');
          v.forEach((subK, subV) {
            final sk = subK.toString();
            if (sk == 'activo' ||
                sk == 'habilitado' ||
                sk == 'banco' ||
                sk == 'banco_nombre') {
              return;
            }
            final valStr = (subV ?? '').toString().trim();
            if (valStr.isNotEmpty) {
              final label = sk.replaceAll('_', ' ');
              lineas.add('${label[0].toUpperCase()}${label.substring(1)}: $valStr');
            }
          });
          agregarItem(formatearTipoMetodo(k.toString()), lineas.join('\n'), banco);
        } else {
          final valStr = v.toString().trim();
          if (valStr.isNotEmpty &&
              valStr != '0' &&
              valStr.toLowerCase() != 'false') {
            agregarItem(formatearTipoMetodo(k.toString()), valStr, '');
          }
        }
      });
    }

    if (salida.isEmpty && cfgExtra != null && cfgExtra.isNotEmpty) {
      final titular =
          (cfgExtra['titular'] ?? cfgExtra['nombre_titular'] ?? '').toString().trim();
      final rifCi = (cfgExtra['rif'] ??
              cfgExtra['cedula'] ??
              cfgExtra['documento'] ??
              '')
          .toString()
          .trim();
      final banco =
          (cfgExtra['banco'] ?? cfgExtra['banco_nombre'] ?? '').toString().trim();
      final tel = (cfgExtra['pago_movil_telefono'] ??
              cfgExtra['telefono'] ??
              cfgExtra['pago_movil'] ??
              '')
          .toString()
          .trim();
      final cuentaBanc = (cfgExtra['cuenta_bancaria'] ??
              cfgExtra['numero_cuenta'] ??
              cfgExtra['cuenta'] ??
              '')
          .toString()
          .trim();
      final zelle = (cfgExtra['zelle_correo'] ??
              cfgExtra['zelle_email'] ??
              cfgExtra['zelle'] ??
              '')
          .toString()
          .trim();

      final pagoMovilHabilitado = cfgExtra['pago_movil_activo'] == true ||
          cfgExtra['pago_movil_habilitado'] == true ||
          tel.isNotEmpty;
      if (pagoMovilHabilitado) {
        agregarItem(
          'Pago Móvil',
          [
            if (banco.isNotEmpty) 'Banco: $banco',
            if (tel.isNotEmpty) 'Teléfono: $tel',
            if (rifCi.isNotEmpty) 'CI/RIF: $rifCi',
            if (titular.isNotEmpty) 'Titular: $titular',
          ].join('\n'),
          banco,
        );
      }

      final transfHabilitada = cfgExtra['transferencia_activa'] == true ||
          cfgExtra['transferencia_habilitada'] == true ||
          cuentaBanc.isNotEmpty;
      if (transfHabilitada) {
        agregarItem(
          'Transferencia Bancaria',
          [
            if (banco.isNotEmpty) 'Banco: $banco',
            if (cuentaBanc.isNotEmpty) 'Cuenta: $cuentaBanc',
            if (rifCi.isNotEmpty) 'CI/RIF: $rifCi',
            if (titular.isNotEmpty) 'Titular: $titular',
          ].join('\n'),
          banco,
        );
      }

      final zelleHabilitado = cfgExtra['zelle_activo'] == true ||
          cfgExtra['zelle_habilitado'] == true ||
          zelle.isNotEmpty;
      if (zelleHabilitado) {
        agregarItem(
          'Zelle',
          [
            if (zelle.isNotEmpty) 'Correo Zelle: $zelle',
            if (titular.isNotEmpty) 'Titular: $titular',
          ].join('\n'),
          '',
        );
      }

      final efectivoHabilitado = cfgExtra['efectivo_activo'] == true ||
          cfgExtra['efectivo_habilitado'] == true;
      if (efectivoHabilitado) {
        agregarItem(
          'Efectivo USD / Bs',
          [
            'Entrega directa en consultorio',
            if (titular.isNotEmpty) 'Titular / Consultorio: $titular',
          ].join('\n'),
          '',
        );
      }
    }

    if (salida.isEmpty) {
      salida.add({
        'titulo': 'Consultar datos con el especialista',
        'detalle':
            'El especialista aún no ha publicado detalles de pago en su perfil. Coordina los datos destino directamente con el consultorio.',
        'banco': '',
      });
    }

    return salida;
  }

  String _buscarBancoCoincidente(String textoBanco) {
    final lower = textoBanco.trim().toLowerCase();
    if (lower.isNotEmpty) {
      for (final b in _kBancosVenezuela) {
        final cod = (b['codigo'] ?? '').toString();
        final nom = (b['nombre'] ?? '').toString();
        final full = '$cod - $nom';
        if (lower == full.toLowerCase() ||
            lower.contains(cod) ||
            lower.contains(nom.toLowerCase()) ||
            nom.toLowerCase().contains(lower)) {
          return full;
        }
      }
    }
    return '${_kBancosVenezuela.first['codigo']} - ${_kBancosVenezuela.first['nombre']}';
  }

  Future<void> _seleccionarComprobante() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
      withData: true,
    );
    if (result == null || result.files.isEmpty || !mounted) return;

    final archivo = result.files.first;
    final bytes = archivo.bytes;
    if (bytes == null || bytes.isEmpty || !mounted) return;

    final ext = (archivo.extension ?? 'jpg').toLowerCase();
    final mime = ext == 'pdf'
        ? 'application/pdf'
        : (ext == 'png'
            ? 'image/png'
            : (ext == 'webp' ? 'image/webp' : 'image/jpeg'));
    final b64 = base64Encode(bytes);

    setState(() {
      _comprobanteNombre = archivo.name;
      _comprobanteBase64 = 'data:$mime;base64,$b64';
    });
  }

  Future<void> _enviarReporte(
    int valorCuotaDropdown,
    String bancoFinal,
    bool requiereBanco,
  ) async {
    final ref = _referenciaCtrl.text.trim();
    final montoIngresado =
        double.tryParse(_montoCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;

    if (_cuentaId <= 0 && _citaId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se identificó la cuenta ni la cita asociada al pago.'),
        ),
      );
      return;
    }

    if (ref.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor ingresa el número de referencia del pago.')),
      );
      return;
    }
    if (montoIngresado <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa un monto válido mayor a 0.')),
      );
      return;
    }

    setState(() => _enviando = true);

    try {
      final metodoActual =
          _metodosMedico[_indiceMetodo.clamp(0, _metodosMedico.length - 1)];

      final Map payload = {
        if (_cuentaId > 0) 'cuenta_id': _cuentaId,
        if (_citaId > 0) 'cita_id': _citaId,
        if (_esPrepagoCita) 'es_prepago_cita': true,
        'paciente_id': widget.pacienteId,
        'cuota_numero': _esPrepagoCita ? 1 : valorCuotaDropdown,
        'fecha_pago': _fmtIso(_fechaOperacion),
        'metodo_pago': metodoActual['titulo'] ?? 'Pago Móvil',
        'banco_destino': requiereBanco ? bancoFinal : '',
        'referencia': ref,
        'moneda_pagada': _monedaPagada,
        if (_monedaPagada == 'USD') 'monto_usd': montoIngresado,
        if (_monedaPagada == 'BS') 'monto_bs': montoIngresado,
        'tasa_bcv': _tasaAplicar,
        'observaciones': _obsCtrl.text.trim(),
        if (_comprobanteBase64 != null) 'comprobante_base64': _comprobanteBase64,
        if (_comprobanteNombre != null) 'comprobante_nombre': _comprobanteNombre,
      };

      final resp = await http.post(
        Uri.parse('${ApiService.baseUrl}/finanzas/cuentas-por-cobrar/reportar-pago'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      final body = jsonDecode(resp.body);
      final ok = resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          body is Map &&
          body['status'] == 'success';

      if (!mounted) return;
      setState(() => _enviando = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (body is Map ? body['mensaje']?.toString() : null) ??
                (ok
                    ? (_esPrepagoCita
                        ? 'Prepago de cita reportado correctamente. Queda pendiente por verificación.'
                        : 'Pago reportado correctamente.')
                    : 'No se pudo enviar el reporte de pago.'),
          ),
        ),
      );

      if (ok) {
        Navigator.of(context).pop();
        widget.onPagoEnviado();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _enviando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al enviar reporte: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final safeIdx = _indiceMetodo.clamp(0, _metodosMedico.length - 1);
    final metodoActual = _metodosMedico[safeIdx];
    final tituloMetodo = (metodoActual['titulo'] ?? '').toString().toLowerCase();
    final requiereBanco = tituloMetodo.contains('móvil') ||
        tituloMetodo.contains('movil') ||
        tituloMetodo.contains('transferencia');

    final montoIngresado =
        double.tryParse(_montoCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    final equivUsd = _monedaPagada == 'USD'
        ? montoIngresado
        : (_tasaAplicar > 0 ? montoIngresado / _tasaAplicar : 0.0);
    final equivBs = _monedaPagada == 'BS'
        ? montoIngresado
        : (montoIngresado * _tasaAplicar);

    final List<int> idsDisponibles = _cuotasReportables
        .map((c) => int.tryParse(c['cuota_numero'].toString()) ?? 1)
        .toList();
    final valorCuotaDropdown = _esPrepagoCita
        ? 1
        : (idsDisponibles.isEmpty
            ? _cuotaElegida
            : (idsDisponibles.contains(_cuotaElegida)
                ? _cuotaElegida
                : idsDisponibles.first));

    final List<String> opcionesBanco = _kBancosVenezuela
        .map((b) => '${b['codigo']} - ${b['nombre']}')
        .toList();
    final bancoFinal = opcionesBanco.contains(_bancoSeleccionado)
        ? _bancoSeleccionado
        : opcionesBanco.first;

    int pasoActual = 1;
    String etiquetaPaso() => '${pasoActual++}.';

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Row(
        children: [
          Icon(
            _esPrepagoCita
                ? Icons.payments_outlined
                : Icons.upload_file_outlined,
            color: tema.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _esPrepagoCita
                  ? 'Prepagar Cita (Pago Completo 1/1)'
                  : 'Reportar Pago de Cuota',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: tema.textPrimary,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: tema.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tema.primary.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _medicoNombre,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        if (_esPrepagoCita)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: tema.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Contado · Cuota 1/1',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: tema.primary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _descripcion,
                      style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _esPrepagoCita
                          ? 'Total cita: \$${_saldoUsd.toStringAsFixed(2)} USD (Bs. ${(_saldoUsd * _tasaAplicar).toStringAsFixed(2)}) · Tasa BCV: Bs. ${_tasaAplicar.toStringAsFixed(4)}'
                          : 'Saldo pendiente: \$${_saldoUsd.toStringAsFixed(2)} USD · Tasa BCV: Bs. ${_tasaAplicar.toStringAsFixed(4)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: tema.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (!_esPrepagoCita && _cuotasReportables.isNotEmpty) ...[
                Text(
                  '${etiquetaPaso()} Selecciona la cuota a reportar',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<int>(
                  key: ValueKey('cuota_dd_$valorCuotaDropdown'),
                  initialValue: valorCuotaDropdown,
                  isExpanded: true,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: tema.background,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  items: _cuotasReportables.map((c) {
                    final numC = int.tryParse(c['cuota_numero'].toString()) ?? 1;
                    final mUsd = double.tryParse((c['monto_usd'] ?? '0').toString()) ?? 0.0;
                    final vencRaw = (c['fecha_vencimiento'] ?? '').toString();
                    final vencTxt = vencRaw.isNotEmpty
                        ? ' (Vence: ${_fmtDdMmYyyy(vencRaw)})'
                        : '';
                    final est = (c['estatus'] ?? '').toString();
                    return DropdownMenuItem<int>(
                      value: numC,
                      child: Text(
                        'Cuota $numC de $_cuotasTotal · \$${mUsd.toStringAsFixed(2)} USD$vencTxt${est == 'rechazada' ? ' [Rechazada - Reenviar]' : ''}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    );
                  }).toList(),
                  onChanged: _enviando
                      ? null
                      : (v) {
                          if (v != null) {
                            setState(() {
                              _cuotaElegida = v;
                              _recalcularMonto(v, _monedaPagada);
                            });
                          }
                        },
                ),
                const SizedBox(height: 12),
              ],
              Text(
                '${etiquetaPaso()} Método de cobro configurado por el especialista',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<int>(
                key: ValueKey('metodo_dd_$safeIdx'),
                initialValue: safeIdx,
                isExpanded: true,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: tema.background,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
                items: List.generate(_metodosMedico.length, (i) {
                  return DropdownMenuItem<int>(
                    value: i,
                    child: Text(
                      (_metodosMedico[i]['titulo'] ?? 'Método').toString(),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  );
                }),
                onChanged: _enviando
                    ? null
                    : (v) {
                        if (v != null) {
                          setState(() {
                            _indiceMetodo = v;
                            _bancoSeleccionado = _buscarBancoCoincidente(
                              (_metodosMedico[v]['banco'] ?? '').toString(),
                            );
                          });
                        }
                      },
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 16,
                          color: Color(0xFF047857),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Datos destino · ${(metodoActual['titulo'] ?? 'Método').toString()}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF065F46),
                            ),
                          ),
                        ),
                        if ((metodoActual['detalle'] ?? '').toString().trim().isNotEmpty)
                          InkWell(
                            onTap: () async {
                              await Clipboard.setData(
                                ClipboardData(
                                  text: (metodoActual['detalle'] ?? '').toString(),
                                ),
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Datos destino copiados al portapapeles.'),
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                              }
                            },
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.copy, size: 14, color: Color(0xFF047857)),
                                SizedBox(width: 4),
                                Text(
                                  'Copiar',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF047857),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SelectableText(
                      (metodoActual['detalle'] ?? '').toString().trim().isNotEmpty
                          ? (metodoActual['detalle'] ?? '').toString()
                          : 'Realiza el pago mediante ${(metodoActual['titulo'] ?? 'este método').toString()} y reporta aquí tu número de referencia.',
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF064E3B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _esPrepagoCita
                    ? '${etiquetaPaso()} Moneda y monto fijo del prepago (100%)'
                    : '${etiquetaPaso()} Moneda y monto transferido',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('Bolívares (Bs)'),
                    selected: _monedaPagada == 'BS',
                    onSelected: _enviando
                        ? null
                        : (_) {
                            setState(() {
                              _monedaPagada = 'BS';
                              _recalcularMonto(_cuotaElegida, 'BS');
                            });
                          },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Dólares (USD)'),
                    selected: _monedaPagada == 'USD',
                    onSelected: _enviando
                        ? null
                        : (_) {
                            setState(() {
                              _monedaPagada = 'USD';
                              _recalcularMonto(_cuotaElegida, 'USD');
                            });
                          },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _montoCtrl,
                enabled: !_enviando,
                readOnly: _esPrepagoCita,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: _esPrepagoCita ? null : (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: _esPrepagoCita
                      ? (_monedaPagada == 'BS'
                          ? 'Monto fijo total en Bolívares (Bs)'
                          : 'Monto fijo total en Dólares (\$ USD)')
                      : (_monedaPagada == 'BS'
                          ? 'Monto pagado en Bolívares (Bs)'
                          : 'Monto pagado en Dólares (\$ USD)'),
                  prefixText: _monedaPagada == 'BS' ? 'Bs. ' : '\$ ',
                  suffixIcon: _esPrepagoCita
                      ? Tooltip(
                          message: 'El prepago de cita cubre el 100% en 1 sola cuota',
                          child: Icon(
                            Icons.lock_outline,
                            size: 18,
                            color: tema.textSecondary,
                          ),
                        )
                      : null,
                  filled: true,
                  fillColor: tema.background,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _monedaPagada == 'BS'
                    ? 'Equivalente: \$${equivUsd.toStringAsFixed(2)} USD (Tasa Bs. ${_tasaAplicar.toStringAsFixed(4)})'
                    : 'Equivalente: Bs. ${equivBs.toStringAsFixed(2)} (Tasa Bs. ${_tasaAplicar.toStringAsFixed(4)})',
                style: TextStyle(fontSize: 11.5, color: tema.textSecondary),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _referenciaCtrl,
                      enabled: !_enviando,
                      decoration: InputDecoration(
                        labelText: 'N° de Referencia *',
                        hintText: 'Ej. 00482910',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
                    ),
                    onPressed: _enviando
                        ? null
                        : () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _fechaOperacion,
                              firstDate: DateTime(2023),
                              lastDate: DateTime.now().add(const Duration(days: 1)),
                            );
                            if (picked != null && mounted) {
                              setState(() => _fechaOperacion = picked);
                            }
                          },
                    icon: const Icon(Icons.calendar_today, size: 16),
                    label: Text(_fmtDdMmYyyy(_fmtIso(_fechaOperacion))),
                  ),
                ],
              ),
              if (requiereBanco) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey('banco_dd_$bancoFinal'),
                  initialValue: bancoFinal,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Banco de Venezuela (Código y Entidad)',
                    filled: true,
                    fillColor: tema.background,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  items: opcionesBanco
                      .map(
                        (label) => DropdownMenuItem<String>(
                          value: label,
                          child: Text(
                            label,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _enviando
                      ? null
                      : (v) {
                          if (v != null) setState(() => _bancoSeleccionado = v);
                        },
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _obsCtrl,
                enabled: !_enviando,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Observaciones adicionales (opcional)',
                  filled: true,
                  fillColor: tema.background,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _enviando ? null : _seleccionarComprobante,
                icon: const Icon(Icons.attach_file, size: 18),
                label: Text(
                  _comprobanteNombre != null
                      ? 'Comprobante adjunto: $_comprobanteNombre'
                      : 'Adjuntar capture o comprobante (JPG, PNG, PDF)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _enviando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: tema.primary,
            foregroundColor: Colors.white,
          ),
          onPressed: _enviando
              ? null
              : () => _enviarReporte(valorCuotaDropdown, bancoFinal, requiereBanco),
          icon: const Icon(Icons.send_outlined, size: 17),
          label: Text(
            _enviando
                ? 'Enviando...'
                : (_esPrepagoCita ? 'Reportar Prepago' : 'Enviar Reporte'),
          ),
        ),
      ],
    );
  }
}