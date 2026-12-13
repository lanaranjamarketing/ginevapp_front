import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class FinanzasMasterTab extends StatefulWidget {
  final Map usuario;
  final VoidCallback? onActualizado;

  const FinanzasMasterTab({
    super.key,
    required this.usuario,
    this.onActualizado,
  });

  @override
  State<FinanzasMasterTab> createState() => _FinanzasMasterTabState();
}

class _FinanzasMasterTabState extends State<FinanzasMasterTab> {
  bool _cargando = true;
  String _vistaActiva = 'cxc'; // cxc | consultas | verificar
  int _medicoFiltroId = 0; // 0 = todos los médicos
  final _buscadorCtrl = TextEditingController();

  double _tasaBcv = 1.0;
  List _medicos = [];
  List _pacientes = [];
  List _cuentasPorCobrar = [];
  List _consultasPendientes = [];
  List _pagosPorVerificar = [];

  int get _masterId {
    final uid = int.tryParse((widget.usuario['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((widget.usuario['id'] ?? '0').toString()) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  @override
  void dispose() {
    _buscadorCtrl.dispose();
    super.dispose();
  }

  double _toDouble(dynamic val) {
    if (val == null) return 0.0;
    return double.tryParse(val.toString().replaceAll(',', '.')) ?? 0.0;
  }

  int _toInt(dynamic val) {
    if (val == null) return 0;
    return int.tryParse(val.toString()) ?? 0;
  }

  int _extraerUsuarioId(Map u) {
    final uid = _toInt(u['user_id']);
    return uid > 0 ? uid : _toInt(u['id']);
  }

  String _fmtFecha(String raw) {
    final limpio = raw.trim();
    if (limpio.isEmpty) return '-';
    final soloFecha = limpio.split(' ').first.split('T').first;
    final partes = soloFecha.split('-');
    if (partes.length == 3) {
      return '${partes[2].padLeft(2, '0')}/${partes[1].padLeft(2, '0')}/${partes[0]}';
    }
    return soloFecha;
  }

  Future<void> _cargarTodo() async {
    if (!mounted) return;
    setState(() => _cargando = true);

    final resultados = await Future.wait([
      ApiService.obtenerTasaBcvActual(),
      ApiService.obtenerUsuariosMaster(masterId: _masterId, rol: 'gm_medico'),
      ApiService.obtenerUsuariosMaster(masterId: _masterId, rol: 'gm_paciente'),
      ApiService.obtenerCobranzaPacientesMaster(
        masterId: _masterId,
        medicoId: _medicoFiltroId > 0 ? _medicoFiltroId : null,
      ),
    ]);

    if (!mounted) return;

    final resTasa = resultados[0];
    final resMedicos = resultados[1];
    final resPacientes = resultados[2];
    final resCobranza = resultados[3];

    if (resTasa is Map && resTasa['status'] == 'success' && resTasa['data'] is Map) {
      final val = _toDouble(resTasa['data']['tasa_usd']);
      if (val > 0) _tasaBcv = val;
    }

    final Map<int, String> mapaNombresMedicos = {};
    if (resMedicos is Map && resMedicos['status'] == 'success') {
      final rawM = resMedicos['data'] ?? resMedicos['usuarios'] ?? [];
      if (rawM is List) {
        _medicos = List.from(rawM);
        for (final raw in _medicos) {
          if (raw is Map) {
            final mid = _extraerUsuarioId(raw);
            final nom = 'Dr(a). ${raw['nombre'] ?? ''} ${raw['apellido'] ?? ''}'.trim();
            if (mid > 0) mapaNombresMedicos[mid] = nom;
          }
        }
      }
    }

    if (resPacientes is Map && resPacientes['status'] == 'success') {
      final rawP = resPacientes['data'] ?? resPacientes['usuarios'] ?? [];
      if (rawP is List) {
        _pacientes = List.from(rawP);
      }
    }

    if (resCobranza is Map && resCobranza['status'] == 'success') {
      final tasaBackend = _toDouble(resCobranza['tasa_bcv']);
      if (tasaBackend > 0) _tasaBcv = tasaBackend;

      final rawCxc = resCobranza['cuentas_por_cobrar'] ?? resCobranza['data'] ?? [];
      final rawCitas = resCobranza['consultas_pendientes'] ?? [];
      final rawVerif = resCobranza['pagos_por_verificar'] ?? [];

      _cuentasPorCobrar = rawCxc is List ? List.from(rawCxc) : [];
      _consultasPendientes = rawCitas is List ? List.from(rawCitas) : [];
      _pagosPorVerificar = rawVerif is List ? List.from(rawVerif) : [];
    } else {
      // Respaldo automático: consolidar cuentas por cobrar y citas de los médicos registrados
      final List cxcConsolidado = [];
      final List citasConsolidado = [];
      final List verifConsolidado = [];

      final medicosAConsultar = _medicoFiltroId > 0
          ? _medicos.where((m) => m is Map && _extraerUsuarioId(m) == _medicoFiltroId).toList()
          : _medicos;

      for (final rawMed in medicosAConsultar) {
        if (rawMed is! Map) continue;
        final mid = _extraerUsuarioId(rawMed);
        if (mid <= 0) continue;
        final nomMedico = mapaNombresMedicos[mid] ?? 'Especialista #$mid';

        final resCxcMed = await ApiService.obtenerCuentasPorCobrarMedico(medicoId: mid);
        if (resCxcMed is Map && resCxcMed['status'] == 'success') {
          final lista = resCxcMed['data'] ?? resCxcMed['cuentas'] ?? [];
          if (lista is List) {
            for (final item in lista) {
              if (item is! Map) continue;
              final copia = Map<String, dynamic>.from(item);
              copia['medico_id'] = mid;
              copia['medico_nombre'] = copia['medico_nombre'] ?? nomMedico;

              final saldo = _toDouble(copia['saldo_usd'] ?? copia['saldo']);
              if (saldo > 0.009) {
                cxcConsolidado.add(copia);
              }

              final reportes = copia['reportes_pagos'];
              if (reportes is List) {
                for (final rep in reportes) {
                  if (rep is Map &&
                      (rep['estatus'] ?? '').toString().toLowerCase() == 'por_verificar') {
                    final repCopia = Map<String, dynamic>.from(rep);
                    repCopia['medico_id'] = mid;
                    repCopia['medico_nombre'] = nomMedico;
                    repCopia['paciente_nombre'] =
                        copia['paciente_nombre'] ?? copia['cliente'] ?? 'Paciente';
                    repCopia['descripcion'] =
                        copia['descripcion'] ?? copia['concepto'] ?? 'Cuota';
                    verifConsolidado.add(repCopia);
                  }
                }
              }
            }
          }
        }

        final resCitasMed = await ApiService.obtenerCitasMedico(medicoId: mid);
        if (resCitasMed is Map && resCitasMed['status'] == 'success') {
          final listaC = resCitasMed['data'] ?? resCitasMed['citas'] ?? [];
          if (listaC is List) {
            for (final item in listaC) {
              if (item is! Map) continue;
              final estCita =
                  (item['estado_cita'] ?? item['estado'] ?? '').toString().toLowerCase();
              final estPago =
                  (item['estatus_pago'] ?? item['estado_pago'] ?? '').toString().toLowerCase();
              final esFinanciado = _toInt(item['es_financiado']) == 1;
              final monto = _toDouble(item['total_usd'] ?? item['monto_usd'] ?? item['precio']);

              if (estCita != 'cancelada' &&
                  !esFinanciado &&
                  estPago != 'pagado' &&
                  estPago != 'pagada' &&
                  monto > 0) {
                final copiaC = Map<String, dynamic>.from(item);
                copiaC['medico_id'] = mid;
                copiaC['medico_nombre'] = nomMedico;
                citasConsolidado.add(copiaC);
              }
            }
          }
        }
      }

      _cuentasPorCobrar = cxcConsolidado;
      _consultasPendientes = citasConsolidado;
      _pagosPorVerificar = verifConsolidado;
    }

    if (!mounted) return;
    setState(() => _cargando = false);
  }

  bool _coincideBusqueda(Map item) {
    final mid = _toInt(item['medico_id']);
    if (_medicoFiltroId > 0 && mid != _medicoFiltroId) return false;

    final q = _buscadorCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return true;

    final pac = (item['paciente_nombre'] ??
            item['cliente'] ??
            '${item['nombre'] ?? ''} ${item['apellido'] ?? ''}')
        .toString()
        .toLowerCase();
    final ced = (item['paciente_cedula'] ?? item['cedula'] ?? '').toString().toLowerCase();
    final med = (item['medico_nombre'] ?? '').toString().toLowerCase();
    final desc = (item['descripcion'] ??
            item['procedimiento'] ??
            item['concepto'] ??
            '')
        .toString()
        .toLowerCase();

    return pac.contains(q) || ced.contains(q) || med.contains(q) || desc.contains(q);
  }

  // ===========================================================================
  // MODAL GENERAL: REGISTRAR NUEVO PAGO / ABONO DESDE CAJA CENTRAL MASTER
  // ===========================================================================
  Future<void> _abrirModalNuevoPagoGeneral() async {
    final tema = AppThemeController.instance;

    if (_medicos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay médicos registrados para acreditar el pago.'),
        ),
      );
      return;
    }

    final primerMedico = _medicos.first as Map;
    int medicoSeleccionadoId = _medicoFiltroId > 0 &&
            _medicos.any((m) => m is Map && _extraerUsuarioId(m) == _medicoFiltroId)
        ? _medicoFiltroId
        : _extraerUsuarioId(primerMedico);

    int pacienteSeleccionadoId = _pacientes.isNotEmpty
        ? _extraerUsuarioId(_pacientes.first as Map)
        : 0;

    String tipoOperacion = 'pago_consulta'; // pago_consulta | abono_cxc
    int cuentaSeleccionadaId = 0;
    String moneda = 'USD';
    String metodoPago = 'Efectivo USD';
    final montoCtrl = TextEditingController();
    final conceptoCtrl = TextEditingController(text: 'Consulta Médica');
    final refCtrl = TextEditingController();
    final notasCtrl = TextEditingController();
    bool guardando = false;

    String nombreMedicoPorId(int id) {
      for (final raw in _medicos) {
        if (raw is Map && _extraerUsuarioId(raw) == id) {
          return 'Dr(a). ${raw['nombre'] ?? ''} ${raw['apellido'] ?? ''}'.trim();
        }
      }
      return 'Especialista #$id';
    }

    String nombrePacientePorId(int id) {
      for (final raw in _pacientes) {
        if (raw is Map && _extraerUsuarioId(raw) == id) {
          final ced = (raw['cedula'] ?? '').toString().trim();
          final nom = '${raw['nombre'] ?? ''} ${raw['apellido'] ?? ''}'.trim();
          return ced.isNotEmpty ? '$nom ($ced)' : nom;
        }
      }
      return '';
    }

    await showDialog(
      context: context,
      barrierDismissible: !guardando,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final cuentasDisponibles = _cuentasPorCobrar.where((raw) {
            if (raw is! Map) return false;
            final mid = _toInt(raw['medico_id']);
            final pid = _toInt(raw['paciente_id']);
            final coincideMed = mid == medicoSeleccionadoId;
            final coincidePac = pacienteSeleccionadoId <= 0 || pid == pacienteSeleccionadoId;
            return coincideMed && coincidePac;
          }).toList();

          if (tipoOperacion == 'abono_cxc') {
            if (cuentasDisponibles.isNotEmpty &&
                !cuentasDisponibles.any((c) => _toInt((c as Map)['id'] ?? c['cuenta_id']) == cuentaSeleccionadaId)) {
              final primera = cuentasDisponibles.first as Map;
              cuentaSeleccionadaId = _toInt(primera['id'] ?? primera['cuenta_id']);
            } else if (cuentasDisponibles.isEmpty) {
              cuentaSeleccionadaId = 0;
            }
          }

          final montoIngresado = _toDouble(montoCtrl.text);
          final montoUsdFinal = moneda == 'USD'
              ? montoIngresado
              : (_tasaBcv > 0 ? montoIngresado / _tasaBcv : 0.0);
          final montoBsFinal = moneda == 'BS'
              ? montoIngresado
              : (montoIngresado * _tasaBcv);

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Row(
              children: [
                Icon(Icons.point_of_sale_rounded, color: tema.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Registrar Pago de Paciente (Caja Master)',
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
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: tema.primary.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tema.primary.withValues(alpha: 0.25)),
                      ),
                      child: Text(
                        'El monto registrado se acreditará inmediatamente en el Libro Diario y cuentas del médico seleccionado.',
                        style: TextStyle(fontSize: 12, color: tema.textPrimary),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 1. MÉDICO BENEFICIARIO
                    DropdownButtonFormField<int>(
                      key: ValueKey('med_modal_$medicoSeleccionadoId'),
                      initialValue: medicoSeleccionadoId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: '1. Médico Tratante (Beneficiario) *',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: _medicos.map((raw) {
                        final m = raw as Map;
                        final id = _extraerUsuarioId(m);
                        final nom = 'Dr(a). ${m['nombre'] ?? ''} ${m['apellido'] ?? ''}'.trim();
                        return DropdownMenuItem<int>(
                          value: id,
                          child: Text(nom, overflow: TextOverflow.ellipsis),
                        );
                      }).toList(),
                      onChanged: guardando
                          ? null
                          : (v) {
                              if (v == null) return;
                              setModal(() {
                                medicoSeleccionadoId = v;
                                cuentaSeleccionadaId = 0;
                              });
                            },
                    ),
                    const SizedBox(height: 12),

                    // 2. PACIENTE
                    DropdownButtonFormField<int>(
                      key: ValueKey('pac_modal_$pacienteSeleccionadoId'),
                      initialValue: pacienteSeleccionadoId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: '2. Paciente *',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: [
                        const DropdownMenuItem<int>(
                          value: 0,
                          child: Text('Paciente general / Sin ficha vinculada'),
                        ),
                        ..._pacientes.map((raw) {
                          final p = raw as Map;
                          final id = _extraerUsuarioId(p);
                          final ced = (p['cedula'] ?? '').toString().trim();
                          final nom = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.trim();
                          return DropdownMenuItem<int>(
                            value: id,
                            child: Text(
                              ced.isNotEmpty ? '$nom · CI $ced' : nom,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }),
                      ],
                      onChanged: guardando
                          ? null
                          : (v) {
                              if (v == null) return;
                              setModal(() {
                                pacienteSeleccionadoId = v;
                                cuentaSeleccionadaId = 0;
                              });
                            },
                    ),
                    const SizedBox(height: 12),

                    // 3. TIPO DE OPERACIÓN
                    DropdownButtonFormField<String>(
                      key: ValueKey('tipo_op_$tipoOperacion'),
                      initialValue: tipoOperacion,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: '3. Tipo de Cobro *',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'pago_consulta',
                          child: Text('Pago de Consulta / Servicio de Contado'),
                        ),
                        DropdownMenuItem(
                          value: 'abono_cxc',
                          child: Text('Abono a Cuenta por Cobrar (Financiamiento)'),
                        ),
                      ],
                      onChanged: guardando
                          ? null
                          : (v) {
                              if (v == null) return;
                              setModal(() {
                                tipoOperacion = v;
                                if (tipoOperacion == 'pago_consulta' &&
                                    conceptoCtrl.text.trim().isEmpty) {
                                  conceptoCtrl.text = 'Consulta Médica';
                                }
                              });
                            },
                    ),

                    if (tipoOperacion == 'abono_cxc') ...[
                      const SizedBox(height: 12),
                      if (cuentasDisponibles.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFF59E0B)),
                          ),
                          child: const Text(
                            'Este médico/paciente no tiene cuentas por cobrar abiertas. Cambia a "Pago de Consulta / Servicio de Contado" para acreditarlo directo al Libro Diario del médico.',
                            style: TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                          ),
                        )
                      else
                        DropdownButtonFormField<int>(
                          key: ValueKey('cta_modal_$cuentaSeleccionadaId'),
                          initialValue: cuentaSeleccionadaId,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'Cuenta por Cobrar a Abonar *',
                            filled: true,
                            fillColor: tema.background,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          items: cuentasDisponibles.map((raw) {
                            final c = raw as Map;
                            final cid = _toInt(c['id'] ?? c['cuenta_id']);
                            final desc = (c['descripcion'] ?? c['concepto'] ?? 'Cuenta').toString();
                            final saldo = _toDouble(c['saldo_usd'] ?? c['saldo']);
                            return DropdownMenuItem<int>(
                              value: cid,
                              child: Text(
                                '$desc · Saldo: \$${saldo.toStringAsFixed(2)}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: guardando
                              ? null
                              : (v) {
                                  if (v != null) {
                                    setModal(() {
                                      cuentaSeleccionadaId = v;
                                      final sel = cuentasDisponibles.firstWhere(
                                        (e) => _toInt((e as Map)['id'] ?? e['cuenta_id']) == v,
                                      ) as Map;
                                      final s = _toDouble(sel['saldo_usd'] ?? sel['saldo']);
                                      montoCtrl.text = (moneda == 'USD' ? s : s * _tasaBcv)
                                          .toStringAsFixed(2);
                                    });
                                  }
                                },
                        ),
                    ],

                    const SizedBox(height: 12),

                    // 4. MONEDA Y MONTO
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('mon_modal_$moneda'),
                            initialValue: moneda,
                            decoration: InputDecoration(
                              labelText: 'Moneda',
                              filled: true,
                              fillColor: tema.background,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'USD', child: Text('USD (\$)')),
                              DropdownMenuItem(value: 'BS', child: Text('Bolívares (Bs.)')),
                            ],
                            onChanged: guardando
                                ? null
                                : (v) {
                                    if (v == null || v == moneda) return;
                                    setModal(() {
                                      final actual = _toDouble(montoCtrl.text);
                                      moneda = v;
                                      if (actual > 0) {
                                        montoCtrl.text = (moneda == 'BS'
                                                ? actual * _tasaBcv
                                                : (_tasaBcv > 0 ? actual / _tasaBcv : actual))
                                            .toStringAsFixed(2);
                                      }
                                      metodoPago = moneda == 'BS'
                                          ? 'Pago Móvil / Transferencia Bs'
                                          : 'Efectivo USD';
                                    });
                                  },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: montoCtrl,
                            enabled: !guardando,
                            onChanged: (_) => setModal(() {}),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: 'Monto Recibido *',
                              hintText: '0.00',
                              prefixText: moneda == 'USD' ? '\$ ' : 'Bs. ',
                              filled: true,
                              fillColor: tema.background,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Equivalente a acreditar: \$${montoUsdFinal.toStringAsFixed(2)} USD  |  Bs. ${montoBsFinal.toStringAsFixed(2)} (Tasa BCV: ${_tasaBcv.toStringAsFixed(2)})',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: tema.primary,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 5. MÉTODO DE PAGO Y REFERENCIA
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('met_modal_$metodoPago'),
                            initialValue: metodoPago,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Método de Pago',
                              filled: true,
                              fillColor: tema.background,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'Efectivo USD', child: Text('Efectivo USD')),
                              DropdownMenuItem(
                                  value: 'Pago Móvil / Transferencia Bs',
                                  child: Text('Pago Móvil / Transferencia Bs')),
                              DropdownMenuItem(value: 'Zelle', child: Text('Zelle')),
                              DropdownMenuItem(
                                  value: 'Punto de Venta / Débito',
                                  child: Text('Punto de Venta / Débito')),
                            ],
                            onChanged: guardando
                                ? null
                                : (v) {
                                    if (v != null) setModal(() => metodoPago = v);
                                  },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: refCtrl,
                            enabled: !guardando,
                            decoration: InputDecoration(
                              labelText: 'N° Referencia',
                              filled: true,
                              fillColor: tema.background,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 6. CONCEPTO / SERVICIO
                    TextField(
                      controller: conceptoCtrl,
                      enabled: !guardando,
                      decoration: InputDecoration(
                        labelText: 'Concepto / Servicio Cobrado *',
                        hintText: 'Ej. Consulta Ginecológica + Eco Transvaginal',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notasCtrl,
                      enabled: !guardando,
                      decoration: InputDecoration(
                        labelText: 'Observación adicional (opcional)',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: guardando ? null : () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: guardando
                    ? null
                    : () async {
                        if (medicoSeleccionadoId <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Selecciona un médico tratante.')),
                          );
                          return;
                        }
                        if (montoUsdFinal <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Ingresa un monto mayor a cero.')),
                          );
                          return;
                        }
                        if (tipoOperacion == 'abono_cxc' && cuentaSeleccionadaId <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('No hay una cuenta por cobrar seleccionada para abonar.'),
                            ),
                          );
                          return;
                        }

                        setModal(() => guardando = true);

                        final pacNombre = nombrePacientePorId(pacienteSeleccionadoId);
                        final medNombre = nombreMedicoPorId(medicoSeleccionadoId);
                        final baseConcepto = conceptoCtrl.text.trim().isNotEmpty
                            ? conceptoCtrl.text.trim()
                            : (tipoOperacion == 'abono_cxc'
                                ? 'Abono Cuenta por Cobrar'
                                : 'Consulta Médica');
                        final conceptoFinal =
                            '$baseConcepto (Caja Master)${pacNombre.isNotEmpty ? ' - $pacNombre' : ''}'
                            '${refCtrl.text.trim().isNotEmpty ? ' · Ref: ${refCtrl.text.trim()}' : ''}';

                        dynamic res = await ApiService.registrarPagoPacienteMaster(
                          masterId: _masterId,
                          datos: {
                            'tipo_operacion': tipoOperacion,
                            if (cuentaSeleccionadaId > 0) 'cuenta_id': cuentaSeleccionadaId,
                            if (cuentaSeleccionadaId > 0) 'id': cuentaSeleccionadaId,
                            'medico_id': medicoSeleccionadoId,
                            'paciente_id': pacienteSeleccionadoId,
                            'monto_usd': double.parse(montoUsdFinal.toStringAsFixed(2)),
                            'monto_bs': double.parse(montoBsFinal.toStringAsFixed(2)),
                            'tasa_bcv': _tasaBcv,
                            'moneda': moneda,
                            'metodo_pago': metodoPago,
                            'referencia': refCtrl.text.trim(),
                            'concepto': conceptoFinal,
                            'observaciones': notasCtrl.text.trim(),
                          },
                        );

                        if (res is! Map || res['status'] != 'success') {
                          if (tipoOperacion == 'abono_cxc' && cuentaSeleccionadaId > 0) {
                            res = await ApiService.registrarAbonoCuentaPorCobrar({
                              'cuenta_id': cuentaSeleccionadaId,
                              'id': cuentaSeleccionadaId,
                              'medico_id': medicoSeleccionadoId,
                              'paciente_id': pacienteSeleccionadoId,
                              'monto_usd': double.parse(montoUsdFinal.toStringAsFixed(2)),
                              'monto_bs': double.parse(montoBsFinal.toStringAsFixed(2)),
                              'tasa_bcv': _tasaBcv,
                              'metodo_pago': metodoPago,
                              'referencia': refCtrl.text.trim(),
                              'concepto': conceptoFinal,
                            });
                          } else {
                            res = await ApiService.registrarMovimientoFinanciero({
                              'medico_id': medicoSeleccionadoId,
                              'paciente_id': pacienteSeleccionadoId,
                              'tipo': 'ingreso',
                              'concepto': conceptoFinal,
                              'metodo_pago': metodoPago,
                              'referencia': refCtrl.text.trim(),
                              'debe': double.parse(montoUsdFinal.toStringAsFixed(2)),
                              'haber': 0.0,
                              'debe_bs': double.parse(montoBsFinal.toStringAsFixed(2)),
                              'haber_bs': 0.0,
                              'tasa_bcv': _tasaBcv,
                            });
                          }
                        }

                        if (!mounted) return;
                        setModal(() => guardando = false);

                        final ok = res is Map && res['status'] == 'success';
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              (res is Map ? res['mensaje']?.toString() : null) ??
                                  (ok
                                      ? 'Pago registrado y acreditado en las finanzas de $medNombre.'
                                      : 'No se pudo registrar el pago.'),
                            ),
                          ),
                        );

                        if (ok) {
                          Navigator.pop(ctx);
                          await _cargarTodo();
                          widget.onActualizado?.call();
                        }
                      },
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: Text(guardando ? 'Registrando...' : 'Registrar y Acreditar al Médico'),
              ),
            ],
          );
        },
      ),
    );

    montoCtrl.dispose();
    conceptoCtrl.dispose();
    refCtrl.dispose();
    notasCtrl.dispose();
  }

  // ===========================================================================
  // MODAL: REGISTRAR ABONO A CUENTA POR COBRAR DE PACIENTE -> REFLEJADO AL MÉDICO
  // ===========================================================================
  Future<void> _abrirModalAbonoCuenta(Map cuenta) async {
    final tema = AppThemeController.instance;
    final cuentaId = _toInt(cuenta['id'] ?? cuenta['cuenta_id']);
    final medicoId = _toInt(cuenta['medico_id']);
    final pacienteId = _toInt(cuenta['paciente_id']);
    final pacienteNombre =
        (cuenta['paciente_nombre'] ?? cuenta['cliente'] ?? 'Paciente').toString();
    final medicoNombre = (cuenta['medico_nombre'] ?? 'Médico').toString();
    final descripcion =
        (cuenta['descripcion'] ?? cuenta['concepto'] ?? 'Servicio Financiado').toString();

    final debeUsd = _toDouble(cuenta['debe_usd'] ?? cuenta['debe']);
    final haberUsd = _toDouble(cuenta['haber_usd'] ?? cuenta['haber']);
    final saldoUsd = _toDouble(cuenta['saldo_usd'] ?? cuenta['saldo']) > 0
        ? _toDouble(cuenta['saldo_usd'] ?? cuenta['saldo'])
        : (debeUsd - haberUsd).clamp(0.0, double.infinity);

    final proxCuota = cuenta['proxima_cuota_pendiente'] is Map
        ? cuenta['proxima_cuota_pendiente'] as Map
        : null;
    final sugeridoUsd = proxCuota != null
        ? _toDouble(proxCuota['saldo_cuota_usd'] ?? proxCuota['monto_cuota_usd'])
        : saldoUsd;

    String moneda = 'USD';
    String metodoPago = 'Efectivo USD';
    final montoCtrl = TextEditingController(
      text: (sugeridoUsd > 0 ? sugeridoUsd : saldoUsd).toStringAsFixed(2),
    );
    final refCtrl = TextEditingController();
    final notasCtrl = TextEditingController();
    bool guardando = false;

    await showDialog(
      context: context,
      barrierDismissible: !guardando,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final montoIngresado = _toDouble(montoCtrl.text);
          final montoUsdFinal = moneda == 'USD'
              ? montoIngresado
              : (_tasaBcv > 0 ? montoIngresado / _tasaBcv : 0.0);
          final montoBsFinal = moneda == 'BS'
              ? montoIngresado
              : (montoIngresado * _tasaBcv);

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Row(
              children: [
                Icon(Icons.payments_outlined, color: tema.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Registrar Abono de Paciente',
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
              width: 480,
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
                        border: Border.all(color: tema.borderSoft),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Paciente: $pacienteNombre',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Médico beneficiario: $medicoNombre',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: tema.primary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Concepto: $descripcion',
                            style: TextStyle(fontSize: 12, color: tema.textSecondary),
                          ),
                          const Divider(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Saldo pendiente: \$${saldoUsd.toStringAsFixed(2)} USD',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFB45309),
                                  fontSize: 13,
                                ),
                              ),
                              if (proxCuota != null)
                                Text(
                                  'Cuota #${proxCuota['numero_cuota']}: \$${sugeridoUsd.toStringAsFixed(2)}',
                                  style: TextStyle(fontSize: 12, color: tema.textSecondary),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('mon_abono_$moneda'),
                            initialValue: moneda,
                            decoration: InputDecoration(
                              labelText: 'Moneda',
                              filled: true,
                              fillColor: tema.background,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'USD', child: Text('USD (\$)')),
                              DropdownMenuItem(value: 'BS', child: Text('Bolívares (Bs.)')),
                            ],
                            onChanged: guardando
                                ? null
                                : (v) {
                                    if (v == null || v == moneda) return;
                                    setModal(() {
                                      moneda = v;
                                      if (moneda == 'BS') {
                                        montoCtrl.text =
                                            (sugeridoUsd * _tasaBcv).toStringAsFixed(2);
                                        metodoPago = 'Pago Móvil / Transferencia Bs';
                                      } else {
                                        montoCtrl.text = sugeridoUsd.toStringAsFixed(2);
                                        metodoPago = 'Efectivo USD';
                                      }
                                    });
                                  },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: montoCtrl,
                            enabled: !guardando,
                            onChanged: (_) => setModal(() {}),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: 'Monto Recibido *',
                              prefixText: moneda == 'USD' ? '\$ ' : 'Bs. ',
                              filled: true,
                              fillColor: tema.background,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Equivalente a abonar: \$${montoUsdFinal.toStringAsFixed(2)} USD  |  Bs. ${montoBsFinal.toStringAsFixed(2)} (Tasa BCV: ${_tasaBcv.toStringAsFixed(2)})',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: tema.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('met_abono_$metodoPago'),
                      initialValue: metodoPago,
                      decoration: InputDecoration(
                        labelText: 'Método de Pago',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Efectivo USD', child: Text('Efectivo USD')),
                        DropdownMenuItem(
                            value: 'Pago Móvil / Transferencia Bs',
                            child: Text('Pago Móvil / Transferencia Bs')),
                        DropdownMenuItem(value: 'Zelle', child: Text('Zelle')),
                        DropdownMenuItem(
                            value: 'Punto de Venta / Débito',
                            child: Text('Punto de Venta / Débito')),
                      ],
                      onChanged: guardando
                          ? null
                          : (v) {
                              if (v != null) setModal(() => metodoPago = v);
                            },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: refCtrl,
                      enabled: !guardando,
                      decoration: InputDecoration(
                        labelText: 'N° Referencia / Recibo',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notasCtrl,
                      enabled: !guardando,
                      decoration: InputDecoration(
                        labelText: 'Observación (opcional)',
                        hintText: 'Ej. Cobrado en recepción central',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: guardando ? null : () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: guardando
                    ? null
                    : () async {
                        if (montoUsdFinal <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Ingresa un monto válido.')),
                          );
                          return;
                        }
                        if (montoUsdFinal > (saldoUsd + 0.05)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'El abono (\$${montoUsdFinal.toStringAsFixed(2)}) supera el saldo pendiente (\$${saldoUsd.toStringAsFixed(2)}).',
                              ),
                            ),
                          );
                          return;
                        }

                        setModal(() => guardando = true);

                        final concepto =
                            'Abono CxC (Caja Master) - $pacienteNombre - $descripcion'
                            '${refCtrl.text.trim().isNotEmpty ? ' (Ref: ${refCtrl.text.trim()})' : ''}';

                        dynamic res = await ApiService.registrarPagoPacienteMaster(
                          masterId: _masterId,
                          datos: {
                            'tipo_operacion': 'abono_cxc',
                            'cuenta_id': cuentaId,
                            'id': cuentaId,
                            'medico_id': medicoId,
                            'paciente_id': pacienteId,
                            'monto_usd': double.parse(montoUsdFinal.toStringAsFixed(2)),
                            'monto_bs': double.parse(montoBsFinal.toStringAsFixed(2)),
                            'tasa_bcv': _tasaBcv,
                            'moneda': moneda,
                            'metodo_pago': metodoPago,
                            'referencia': refCtrl.text.trim(),
                            'concepto': concepto,
                            'observaciones': notasCtrl.text.trim(),
                          },
                        );

                        if (res is! Map || res['status'] != 'success') {
                          res = await ApiService.registrarAbonoCuentaPorCobrar({
                            'cuenta_id': cuentaId,
                            'id': cuentaId,
                            'medico_id': medicoId,
                            'paciente_id': pacienteId,
                            'monto_usd': double.parse(montoUsdFinal.toStringAsFixed(2)),
                            'monto_bs': double.parse(montoBsFinal.toStringAsFixed(2)),
                            'tasa_bcv': _tasaBcv,
                            'metodo_pago': metodoPago,
                            'referencia': refCtrl.text.trim(),
                            'concepto': concepto,
                          });
                        }

                        if (!mounted) return;
                        setModal(() => guardando = false);

                        final ok = res is Map && res['status'] == 'success';
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              (res is Map ? res['mensaje']?.toString() : null) ??
                                  (ok
                                      ? 'Pago abonado y reflejado en las finanzas de $medicoNombre.'
                                      : 'No se pudo registrar el abono.'),
                            ),
                          ),
                        );

                        if (ok) {
                          Navigator.pop(ctx);
                          await _cargarTodo();
                          widget.onActualizado?.call();
                        }
                      },
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: Text(guardando ? 'Procesando...' : 'Confirmar Abono al Médico'),
              ),
            ],
          );
        },
      ),
    );

    montoCtrl.dispose();
    refCtrl.dispose();
    notasCtrl.dispose();
  }

  // ===========================================================================
  // MODAL: REGISTRAR PAGO DE CONSULTA DE CONTADO -> REFLEJADO AL MÉDICO
  // ===========================================================================
  Future<void> _abrirModalPagoConsulta(Map cita) async {
    final tema = AppThemeController.instance;
    final citaId = _toInt(cita['id'] ?? cita['cita_id']);
    final medicoId = _toInt(cita['medico_id']);
    final pacienteId = _toInt(cita['paciente_id']);
    final pacienteNombre = (cita['paciente_nombre'] ??
            '${cita['nombre'] ?? ''} ${cita['apellido'] ?? ''}'.trim())
        .toString();
    final medicoNombre = (cita['medico_nombre'] ?? 'Especialista').toString();
    final procedimiento =
        (cita['procedimiento'] ?? cita['servicio_nombre'] ?? 'Consulta Médica').toString();
    final montoTotalUsd =
        _toDouble(cita['total_usd'] ?? cita['monto_usd'] ?? cita['precio']);

    String moneda = 'USD';
    String metodoPago = 'Efectivo USD';
    final montoCtrl = TextEditingController(text: montoTotalUsd.toStringAsFixed(2));
    final refCtrl = TextEditingController();
    bool guardando = false;

    await showDialog(
      context: context,
      barrierDismissible: !guardando,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final valIngresado = _toDouble(montoCtrl.text);
          final usdFinal = moneda == 'USD'
              ? valIngresado
              : (_tasaBcv > 0 ? valIngresado / _tasaBcv : 0.0);
          final bsFinal = moneda == 'BS'
              ? valIngresado
              : (valIngresado * _tasaBcv);

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Row(
              children: [
                Icon(Icons.medical_services_outlined, color: tema.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cobrar Consulta de Paciente',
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
              width: 470,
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
                        border: Border.all(color: tema.borderSoft),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Paciente: $pacienteNombre',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Médico beneficiario: $medicoNombre',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: tema.primary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Servicio: $procedimiento (Cita #$citaId)',
                            style: TextStyle(fontSize: 12, color: tema.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('mon_cita_$moneda'),
                            initialValue: moneda,
                            decoration: InputDecoration(
                              labelText: 'Moneda',
                              filled: true,
                              fillColor: tema.background,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'USD', child: Text('USD (\$)')),
                              DropdownMenuItem(value: 'BS', child: Text('Bolívares (Bs.)')),
                            ],
                            onChanged: guardando
                                ? null
                                : (v) {
                                    if (v == null || v == moneda) return;
                                    setModal(() {
                                      moneda = v;
                                      if (moneda == 'BS') {
                                        montoCtrl.text =
                                            (montoTotalUsd * _tasaBcv).toStringAsFixed(2);
                                        metodoPago = 'Pago Móvil / Transferencia Bs';
                                      } else {
                                        montoCtrl.text = montoTotalUsd.toStringAsFixed(2);
                                        metodoPago = 'Efectivo USD';
                                      }
                                    });
                                  },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: montoCtrl,
                            enabled: !guardando,
                            onChanged: (_) => setModal(() {}),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: 'Monto Cobrado *',
                              prefixText: moneda == 'USD' ? '\$ ' : 'Bs. ',
                              filled: true,
                              fillColor: tema.background,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Ingreso en Libro Diario del Médico: \$${usdFinal.toStringAsFixed(2)} USD  |  Bs. ${bsFinal.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: tema.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('met_cita_$metodoPago'),
                      initialValue: metodoPago,
                      decoration: InputDecoration(
                        labelText: 'Método de Pago',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Efectivo USD', child: Text('Efectivo USD')),
                        DropdownMenuItem(
                            value: 'Pago Móvil / Transferencia Bs',
                            child: Text('Pago Móvil / Transferencia Bs')),
                        DropdownMenuItem(value: 'Zelle', child: Text('Zelle')),
                        DropdownMenuItem(
                            value: 'Punto de Venta / Débito',
                            child: Text('Punto de Venta / Débito')),
                      ],
                      onChanged: guardando
                          ? null
                          : (v) {
                              if (v != null) setModal(() => metodoPago = v);
                            },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: refCtrl,
                      enabled: !guardando,
                      decoration: InputDecoration(
                        labelText: 'N° Referencia / Comprobante',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: guardando ? null : () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: guardando
                    ? null
                    : () async {
                        if (usdFinal <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Ingresa un monto válido.')),
                          );
                          return;
                        }

                        setModal(() => guardando = true);

                        final concepto =
                            'Consulta Pagada (Caja Master) - $pacienteNombre - $procedimiento (Cita #$citaId)'
                            '${refCtrl.text.trim().isNotEmpty ? ' - Ref: ${refCtrl.text.trim()}' : ''}';

                        dynamic res = await ApiService.registrarPagoPacienteMaster(
                          masterId: _masterId,
                          datos: {
                            'tipo_operacion': 'pago_consulta',
                            'cita_id': citaId,
                            'medico_id': medicoId,
                            'paciente_id': pacienteId,
                            'monto_usd': double.parse(usdFinal.toStringAsFixed(2)),
                            'monto_bs': double.parse(bsFinal.toStringAsFixed(2)),
                            'tasa_bcv': _tasaBcv,
                            'moneda': moneda,
                            'metodo_pago': metodoPago,
                            'referencia': refCtrl.text.trim(),
                            'concepto': concepto,
                          },
                        );

                        if (res is! Map || res['status'] != 'success') {
                          res = await ApiService.registrarMovimientoFinanciero({
                            'medico_id': medicoId,
                            'paciente_id': pacienteId,
                            'cita_id': citaId,
                            'tipo': 'ingreso',
                            'concepto': concepto,
                            'metodo_pago': metodoPago,
                            'referencia': refCtrl.text.trim(),
                            'debe': double.parse(usdFinal.toStringAsFixed(2)),
                            'haber': 0.0,
                            'debe_bs': double.parse(bsFinal.toStringAsFixed(2)),
                            'haber_bs': 0.0,
                            'tasa_bcv': _tasaBcv,
                          });
                        }

                        if (!mounted) return;
                        setModal(() => guardando = false);

                        final ok = res is Map && res['status'] == 'success';
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              (res is Map ? res['mensaje']?.toString() : null) ??
                                  (ok
                                      ? 'Pago de consulta registrado en las finanzas de $medicoNombre.'
                                      : 'No se pudo registrar el pago.'),
                            ),
                          ),
                        );

                        if (ok) {
                          Navigator.pop(ctx);
                          await _cargarTodo();
                          widget.onActualizado?.call();
                        }
                      },
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: Text(guardando ? 'Registrando...' : 'Registrar Ingreso al Médico'),
              ),
            ],
          );
        },
      ),
    );

    montoCtrl.dispose();
    refCtrl.dispose();
  }

  Future<void> _procesarVerificacion(Map pago, String accion) async {
    final pagoId = _toInt(pago['id'] ?? pago['pago_id']);
    final medicoId = _toInt(pago['medico_id']);
    if (pagoId <= 0 || medicoId <= 0) return;

    final res = await ApiService.validarPagoPacienteMaster(
      masterId: _masterId,
      medicoId: medicoId,
      pagoId: pagoId,
      accion: accion,
    );

    if (!mounted) return;
    final ok = res is Map && res['status'] == 'success';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          (res is Map ? res['mensaje']?.toString() : null) ??
              (ok
                  ? (accion == 'aprobar'
                      ? 'Pago aprobado y acreditado al médico.'
                      : 'Reporte rechazado.')
                  : 'No se pudo procesar la verificación.'),
        ),
      ),
    );

    if (ok) {
      await _cargarTodo();
      widget.onActualizado?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esEscritorio = MediaQuery.of(context).size.width >= 900;

    final cxcFiltradas =
        _cuentasPorCobrar.where((e) => e is Map && _coincideBusqueda(e)).toList();
    final citasFiltradas =
        _consultasPendientes.where((e) => e is Map && _coincideBusqueda(e)).toList();
    final verifFiltrados =
        _pagosPorVerificar.where((e) => e is Map && _coincideBusqueda(e)).toList();

    double totalPorCobrarUsd = 0.0;
    for (final raw in cxcFiltradas) {
      final m = raw as Map;
      totalPorCobrarUsd += _toDouble(m['saldo_usd'] ?? m['saldo']);
    }

    double totalConsultasUsd = 0.0;
    for (final raw in citasFiltradas) {
      final m = raw as Map;
      totalConsultasUsd += _toDouble(m['total_usd'] ?? m['monto_usd'] ?? m['precio']);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // CABECERA CON BOTÓN PRINCIPAL DE REGISTRO DE PAGO
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Caja Central y Cobranza de Pacientes',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: tema.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Registra pagos de consultas o cuotas de pacientes y acredítalos directamente en las finanzas de su médico.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: _cargando ? null : _abrirModalNuevoPagoGeneral,
                    icon: const Icon(Icons.add_card_rounded, size: 18),
                    label: const Text(
                      'Registrar Pago / Abono',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: _cargando ? null : _cargarTodo,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Actualizar'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // KPIs
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: esEscritorio ? 4 : 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: esEscritorio ? 2.15 : 1.55,
          children: [
            _kpiCard(
              tema,
              titulo: 'CUENTAS POR COBRAR',
              valor: '\$${totalPorCobrarUsd.toStringAsFixed(2)}',
              subtitulo: '${cxcFiltradas.length} financiamiento(s) activo(s)',
              icono: Icons.account_balance_wallet_outlined,
              color: const Color(0xFFD97706),
            ),
            _kpiCard(
              tema,
              titulo: 'CONSULTAS POR COBRAR',
              valor: '\$${totalConsultasUsd.toStringAsFixed(2)}',
              subtitulo: '${citasFiltradas.length} cita(s) de contado',
              icono: Icons.medical_services_outlined,
              color: tema.primary,
            ),
            _kpiCard(
              tema,
              titulo: 'REPORTES POR VERIFICAR',
              valor: '${verifFiltrados.length}',
              subtitulo: 'Comprobantes en revisión',
              icono: Icons.pending_actions_outlined,
              color: const Color(0xFF0284C7),
            ),
            _kpiCard(
              tema,
              titulo: 'TASA BCV VIGENTE',
              valor: 'Bs. ${_tasaBcv.toStringAsFixed(2)}',
              subtitulo: 'Conversión automática',
              icono: Icons.currency_exchange_rounded,
              color: const Color(0xFF0D9488),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // FILTROS Y PESTAÑAS DE OPERACIÓN
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        avatar: const Icon(Icons.credit_score_outlined, size: 16),
                        label: Text('Cuentas por Cobrar (${cxcFiltradas.length})'),
                        selected: _vistaActiva == 'cxc',
                        selectedColor: tema.primary.withValues(alpha: 0.16),
                        onSelected: (_) => setState(() => _vistaActiva = 'cxc'),
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.event_available_outlined, size: 16),
                        label: Text('Consultas Pendientes (${citasFiltradas.length})'),
                        selected: _vistaActiva == 'consultas',
                        selectedColor: tema.primary.withValues(alpha: 0.16),
                        onSelected: (_) => setState(() => _vistaActiva = 'consultas'),
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.fact_check_outlined, size: 16),
                        label: Text('Por Verificar (${verifFiltrados.length})'),
                        selected: _vistaActiva == 'verificar',
                        selectedColor: tema.primary.withValues(alpha: 0.16),
                        onSelected: (_) => setState(() => _vistaActiva = 'verificar'),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      SizedBox(
                        width: 240,
                        child: DropdownButtonFormField<int>(
                          key: ValueKey('filtro_med_$_medicoFiltroId'),
                          initialValue: _medicoFiltroId,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'Filtrar por Médico',
                            isDense: true,
                            filled: true,
                            fillColor: tema.background,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          items: [
                            const DropdownMenuItem<int>(
                              value: 0,
                              child: Text('Todos los médicos'),
                            ),
                            ..._medicos.map((raw) {
                              final m = raw as Map;
                              final id = _extraerUsuarioId(m);
                              final nom =
                                  'Dr(a). ${m['nombre'] ?? ''} ${m['apellido'] ?? ''}'.trim();
                              return DropdownMenuItem<int>(
                                value: id,
                                child: Text(nom, overflow: TextOverflow.ellipsis),
                              );
                            }),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() => _medicoFiltroId = v);
                            _cargarTodo();
                          },
                        ),
                      ),
                      SizedBox(
                        width: 260,
                        child: TextField(
                          controller: _buscadorCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Buscar paciente, cédula o servicio...',
                            prefixIcon: const Icon(Icons.search, size: 18),
                            isDense: true,
                            filled: true,
                            fillColor: tema.background,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_cargando)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: CircularProgressIndicator(color: tema.primary),
            ),
          )
        else if (_vistaActiva == 'cxc')
          _construirTablaCuentasPorCobrar(tema, cxcFiltradas, esEscritorio)
        else if (_vistaActiva == 'consultas')
          _construirTablaConsultasPendientes(tema, citasFiltradas, esEscritorio)
        else
          _construirTablaPagosPorVerificar(tema, verifFiltrados, esEscritorio),
      ],
    );
  }

  Widget _kpiCard(
    AppThemeController tema, {
    required String titulo,
    required String valor,
    required String subtitulo,
    required IconData icono,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: tema.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  valor,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitulo,
                  style: TextStyle(fontSize: 11, color: tema.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icono, color: color, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _construirTablaCuentasPorCobrar(
    AppThemeController tema,
    List cuentas,
    bool esEscritorio,
  ) {
    if (cuentas.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Column(
          children: [
            Text(
              'No hay cuentas por cobrar de pacientes con saldo pendiente.',
              textAlign: TextAlign.center,
              style: TextStyle(color: tema.textSecondary),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: _abrirModalNuevoPagoGeneral,
              icon: const Icon(Icons.add_card_rounded, size: 18),
              label: const Text('Registrar Pago Directo'),
            ),
          ],
        ),
      );
    }

    if (!esEscritorio) {
      return Column(
        children: cuentas.map((raw) {
          final c = raw as Map;
          final pac = (c['paciente_nombre'] ?? c['cliente'] ?? 'Paciente').toString();
          final med = (c['medico_nombre'] ?? 'Especialista').toString();
          final desc = (c['descripcion'] ?? c['concepto'] ?? 'Financiamiento').toString();
          final debe = _toDouble(c['debe_usd'] ?? c['debe']);
          final haber = _toDouble(c['haber_usd'] ?? c['haber']);
          final saldo = _toDouble(c['saldo_usd'] ?? c['saldo']);

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(pac, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
                Text(med,
                    style: TextStyle(
                        fontSize: 12.5, color: tema.primary, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(desc, style: TextStyle(fontSize: 12.5, color: tema.textSecondary)),
                Text(
                  'Vence: ${_fmtFecha((c['fecha_vencimiento'] ?? '').toString())}',
                  style: TextStyle(fontSize: 12, color: tema.textSecondary),
                ),
                const Divider(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Debe: \$${debe.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12)),
                    Text('Haber: \$${haber.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12)),
                    Text(
                      'Saldo: \$${saldo.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFB45309),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _abrirModalAbonoCuenta(c),
                    icon: const Icon(Icons.payments_outlined, size: 16),
                    label: const Text('Registrar Pago'),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(tema.background),
                columns: const [
                  DataColumn(label: Text('Fecha', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Paciente', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Médico Tratante', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Descripción', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Vencimiento', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(numeric: true, label: Text('Debe', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(numeric: true, label: Text('Haber', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(numeric: true, label: Text('Saldo', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Acción', style: TextStyle(fontWeight: FontWeight.bold))),
                ],
                rows: cuentas.map((raw) {
                  final c = raw as Map;
                  final debe = _toDouble(c['debe_usd'] ?? c['debe']);
                  final haber = _toDouble(c['haber_usd'] ?? c['haber']);
                  final saldo = _toDouble(c['saldo_usd'] ?? c['saldo']);

                  return DataRow(
                    cells: [
                      DataCell(Text(_fmtFecha((c['fecha_credito'] ?? c['fecha'] ?? '').toString()))),
                      DataCell(Text(
                        (c['paciente_nombre'] ?? c['cliente'] ?? 'Paciente').toString(),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      )),
                      DataCell(Text(
                        (c['medico_nombre'] ?? 'Especialista').toString(),
                        style: TextStyle(color: tema.primary, fontWeight: FontWeight.w600),
                      )),
                      DataCell(Text((c['descripcion'] ?? c['concepto'] ?? '-').toString())),
                      DataCell(Text(_fmtFecha((c['fecha_vencimiento'] ?? '').toString()))),
                      DataCell(Text('\$${debe.toStringAsFixed(2)}')),
                      DataCell(Text('\$${haber.toStringAsFixed(2)}',
                          style: const TextStyle(color: Color(0xFF0D9488)))),
                      DataCell(Text(
                        '\$${saldo.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFB45309),
                        ),
                      )),
                      DataCell(
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: tema.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          onPressed: () => _abrirModalAbonoCuenta(c),
                          icon: const Icon(Icons.payments_outlined, size: 16),
                          label: const Text('Abonar'),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _construirTablaConsultasPendientes(
    AppThemeController tema,
    List citas,
    bool esEscritorio,
  ) {
    if (citas.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Column(
          children: [
            Text(
              'No hay consultas de contado pendientes por cobrar.',
              textAlign: TextAlign.center,
              style: TextStyle(color: tema.textSecondary),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: _abrirModalNuevoPagoGeneral,
              icon: const Icon(Icons.add_card_rounded, size: 18),
              label: const Text('Registrar Pago de Consulta'),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(tema.background),
                columns: const [
                  DataColumn(label: Text('Fecha Cita', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Paciente', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Médico Tratante', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Servicio / Procedimiento', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(numeric: true, label: Text('Monto USD', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(numeric: true, label: Text('Monto Bs.', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Acción', style: TextStyle(fontWeight: FontWeight.bold))),
                ],
                rows: citas.map((raw) {
                  final c = raw as Map;
                  final pac = (c['paciente_nombre'] ??
                          '${c['nombre'] ?? ''} ${c['apellido'] ?? ''}'.trim())
                      .toString();
                  final montoUsd =
                      _toDouble(c['total_usd'] ?? c['monto_usd'] ?? c['precio']);

                  return DataRow(
                    cells: [
                      DataCell(Text(_fmtFecha((c['fecha_cita'] ?? '').toString()))),
                      DataCell(Text(pac, style: const TextStyle(fontWeight: FontWeight.w600))),
                      DataCell(Text(
                        (c['medico_nombre'] ?? 'Especialista').toString(),
                        style: TextStyle(color: tema.primary, fontWeight: FontWeight.w600),
                      )),
                      DataCell(Text((c['procedimiento'] ?? 'Consulta').toString())),
                      DataCell(Text(
                        '\$${montoUsd.toStringAsFixed(2)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      )),
                      DataCell(Text('Bs. ${(montoUsd * _tasaBcv).toStringAsFixed(2)}')),
                      DataCell(
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0D9488),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          onPressed: () => _abrirModalPagoConsulta(c),
                          icon: const Icon(Icons.point_of_sale_outlined, size: 16),
                          label: const Text('Registrar Pago'),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _construirTablaPagosPorVerificar(
    AppThemeController tema,
    List reportes,
    bool esEscritorio,
  ) {
    if (reportes.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Text(
          'No hay pagos reportados por pacientes pendientes de verificación.',
          textAlign: TextAlign.center,
          style: TextStyle(color: tema.textSecondary),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(tema.background),
                columns: const [
                  DataColumn(label: Text('Fecha', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Paciente', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Médico', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Método / Ref.', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(numeric: true, label: Text('Monto USD', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Validar', style: TextStyle(fontWeight: FontWeight.bold))),
                ],
                rows: reportes.map((raw) {
                  final r = raw as Map;
                  final montoUsd = _toDouble(r['monto_usd']);

                  return DataRow(
                    cells: [
                      DataCell(Text(_fmtFecha((r['fecha_pago'] ?? r['created_at'] ?? '').toString()))),
                      DataCell(Text(
                        (r['paciente_nombre'] ?? 'Paciente').toString(),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      )),
                      DataCell(Text((r['medico_nombre'] ?? 'Especialista').toString())),
                      DataCell(Text('${r['metodo_pago'] ?? '-'} · Ref: ${r['referencia'] ?? '-'}')),
                      DataCell(Text(
                        '\$${montoUsd.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0D9488),
                        ),
                      )),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Aprobar y acreditar al médico',
                              icon: const Icon(Icons.check_circle, color: Color(0xFF0D9488)),
                              onPressed: () => _procesarVerificacion(r, 'aprobar'),
                            ),
                            IconButton(
                              tooltip: 'Rechazar reporte',
                              icon: const Icon(Icons.cancel, color: Color(0xFFEF4444)),
                              onPressed: () => _procesarVerificacion(r, 'rechazar'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          );
        },
      ),
    );
  }
}