// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:convert';
import '../../../core/web_utils.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../core/api_service.dart';
import '../../../core/theme_service.dart';
import 'finanzas_helpers.dart';

class FinanzasModalesDialog {
  static Future<bool> procesarValidacionPagoReporte({
    required BuildContext context,
    required int medicoId,
    required int pagoId,
    required String accion,
    String motivoRechazo = '',
  }) async {
    try {
      final resp = await http.post(
        Uri.parse('${ApiService.baseUrl}/finanzas/cuentas-por-cobrar/validar-pago'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'pago_id': pagoId,
          'medico_id': medicoId,
          'accion': accion,
          'motivo_rechazo': motivoRechazo,
        }),
      );
      final body = jsonDecode(resp.body);
      final ok = resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          body is Map &&
          body['status'] == 'success';

      if (!context.mounted) return ok;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (body is Map ? body['mensaje']?.toString() : null) ??
                (ok
                    ? (accion == 'aprobar'
                        ? 'Pago aprobado y registrado en el Libro Diario.'
                        : 'Reporte rechazado.')
                    : 'No se pudo procesar la validación.'),
          ),
          backgroundColor: ok
              ? (accion == 'aprobar' ? const Color(0xFF0D9488) : Colors.orange.shade800)
              : Colors.red.shade700,
        ),
      );
      return ok;
    } catch (e) {
      if (!context.mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al validar pago: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return false;
    }
  }

  static Future<void> abrirModalVerPagos({
    required BuildContext context,
    required Map cuenta,
    required int medicoId,
    required List movimientos,
    required List pacientes,
    required double tasaBcv,
    required Future<void> Function() onRecargarTodo,
    bool esPorPagar = false,
  }) async {
    final tema = AppThemeController.instance;
    final titular = esPorPagar
        ? (cuenta['proveedor'] ?? cuenta['beneficiario'] ?? 'Proveedor / Acreedor').toString()
        : FinanzasHelpers.resolverNombreCliente(cuenta, pacientes);
    final descripcion =
        (cuenta['descripcion'] ?? cuenta['concepto'] ?? 'Compromiso financiero').toString();
    final valores = FinanzasHelpers.extraerValoresCuenta(
      cuenta,
      movimientos: movimientos,
      pacientes: pacientes,
      tasaBcv: tasaBcv,
    );
    final totalUsd = (valores['total_usd'] as num?)?.toDouble() ?? 0.0;
    final abonosUsd = (valores['abonos_usd'] as num?)?.toDouble() ?? 0.0;
    final saldoUsd = (valores['saldo_usd'] as num?)?.toDouble() ?? 0.0;
    final cuotas = int.tryParse(
            (cuenta['cantidad_cuotas'] ?? cuenta['cuotas_semanales'] ?? '1').toString()) ??
        1;
    final cuotasPagadas = int.tryParse((cuenta['cuotas_pagadas'] ?? '0').toString()) ?? 0;
    final frecuencia = (cuenta['frecuencia_cuotas'] ?? 'semanal').toString();
    final pagos = FinanzasHelpers.obtenerPagosDeCuenta(
      cuenta,
      movimientos: movimientos,
      pacientes: pacientes,
      tasaBcv: tasaBcv,
      esPorPagar: esPorPagar,
    ).toList();
    int? procesandoPagoId;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            children: [
              Icon(Icons.receipt_long_outlined, color: tema.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  esPorPagar ? 'Historial de Pagos Realizados' : 'Historial de Pagos y Abonos',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${esPorPagar ? "Proveedor" : "Cliente"}: $titular',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                  const SizedBox(height: 2),
                  Text('Concepto: $descripcion',
                      style: TextStyle(fontSize: 12.5, color: tema.textSecondary)),
                  if (!esPorPagar) ...[
                    const SizedBox(height: 2),
                    Text('Plan: $cuotas cuota(s) ($frecuencia) · Pagadas: $cuotasPagadas de $cuotas',
                        style: TextStyle(fontSize: 12, color: tema.textSecondary)),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: tema.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: tema.borderSoft),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(esPorPagar ? 'Monto Compromiso' : 'Monto Financiado',
                                style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                            Text('\$${totalUsd.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0D9488))),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Total Abonado',
                                style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                            Text('\$${abonosUsd.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0284C7))),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('Saldo Pendiente',
                                style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                            Text('\$${saldoUsd.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFEF4444))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Pagos y Reportes (${pagos.length})',
                    style: TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                  const SizedBox(height: 8),
                  if (pagos.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: tema.background,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: tema.borderSoft),
                      ),
                      child: Text(
                        'Aún no se han registrado abonos ni reportes de pago para esta cuenta.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                      ),
                    )
                  else
                    ...pagos.map((rawP) {
                      final p = rawP is Map ? rawP : {};
                      final pagoId = int.tryParse((p['pago_id'] ?? '0').toString()) ?? 0;
                      final fechaPago =
                          FinanzasHelpers.fmtFechaDdMmYyyy((p['fecha'] ?? '').toString());
                      final conceptoPago = (p['concepto'] ?? 'Abono').toString();
                      final obsPago = (p['observaciones'] ?? '').toString();
                      final mUsd = (p['monto_usd'] as num?)?.toDouble() ?? 0.0;
                      final mBs = (p['monto_bs'] as num?)?.toDouble() ?? 0.0;
                      final estatus = (p['estatus'] ?? 'aprobado').toString();
                      final motivoRechazo = (p['motivo_rechazo'] ?? '').toString();
                      final comprobanteUrl = (p['comprobante_url'] ?? '').toString();
                      final esPorVerificar = estatus == 'por_verificar' && pagoId > 0;
                      final ocupandoEste = procesandoPagoId == pagoId;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: esPorVerificar ? const Color(0xFFFFFBEB) : tema.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: esPorVerificar
                                ? const Color(0xFFF59E0B).withValues(alpha: 0.6)
                                : tema.borderSoft,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(fechaPago,
                                              style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: tema.textSecondary)),
                                          const SizedBox(width: 8),
                                          FinanzasHelpers.badgeEstatusReporte(estatus),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(conceptoPago,
                                          style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: tema.textPrimary)),
                                      if (obsPago.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text('Nota paciente: $obsPago',
                                              style: TextStyle(
                                                  fontSize: 11.5, color: tema.textSecondary)),
                                        ),
                                      if (estatus == 'rechazado' && motivoRechazo.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text('Motivo rechazo: $motivoRechazo',
                                              style: const TextStyle(
                                                  fontSize: 11.5, color: Color(0xFF991B1B))),
                                        ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('\$${mUsd.toStringAsFixed(2)} USD',
                                        style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF0284C7))),
                                    Text('Bs. ${mBs.toStringAsFixed(2)}',
                                        style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                                  ],
                                ),
                              ],
                            ),
                            if (comprobanteUrl.isNotEmpty || esPorVerificar) ...[
                              const Divider(height: 14),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                alignment: WrapAlignment.end,
                                children: [
                                  if (comprobanteUrl.isNotEmpty)
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                      ),
                                      onPressed: () {
                                        final url = comprobanteUrl.startsWith('http')
                                            ? comprobanteUrl
                                            : '${ApiService.baseUrl.replaceAll('/api', '')}$comprobanteUrl';
                                        abrirUrlExterna(url);
                                      },
                                      icon: const Icon(Icons.attachment, size: 15),
                                      label: const Text('Ver Comprobante',
                                          style: TextStyle(fontSize: 12)),
                                    ),
                                  if (esPorVerificar) ...[
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFFDC2626),
                                        side: const BorderSide(color: Color(0xFFDC2626)),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                      ),
                                      onPressed: ocupandoEste
                                          ? null
                                          : () async {
                                              final motivoCtrl = TextEditingController();
                                              final confirmarRechazo = await showDialog<bool>(
                                                context: ctx,
                                                builder: (rCtx) => AlertDialog(
                                                  title: const Text('Rechazar reporte de pago',
                                                      style: TextStyle(fontSize: 16)),
                                                  content: TextField(
                                                    controller: motivoCtrl,
                                                    decoration: const InputDecoration(
                                                      labelText: 'Motivo (opcional)',
                                                      hintText:
                                                          'Ej: Referencia no localizada o monto incompleto',
                                                    ),
                                                  ),
                                                  actions: [
                                                    TextButton(
                                                      onPressed: () => Navigator.pop(rCtx, false),
                                                      child: const Text('Cancelar'),
                                                    ),
                                                    ElevatedButton(
                                                      style: ElevatedButton.styleFrom(
                                                        backgroundColor: const Color(0xFFDC2626),
                                                        foregroundColor: Colors.white,
                                                      ),
                                                      onPressed: () => Navigator.pop(rCtx, true),
                                                      child: const Text('Rechazar Pago'),
                                                    ),
                                                  ],
                                                ),
                                              );
                                              if (confirmarRechazo != true) return;
                                              setModalState(() => procesandoPagoId = pagoId);
                                              final ok = await procesarValidacionPagoReporte(
                                                context: context,
                                                medicoId: medicoId,
                                                pagoId: pagoId,
                                                accion: 'rechazar',
                                                motivoRechazo: motivoCtrl.text.trim(),
                                              );
                                              if (!context.mounted) return;
                                              setModalState(() => procesandoPagoId = null);
                                              if (ok) {
                                                Navigator.pop(ctx);
                                                await onRecargarTodo();
                                              }
                                            },
                                      icon: const Icon(Icons.close, size: 15),
                                      label: const Text('Rechazar', style: TextStyle(fontSize: 12)),
                                    ),
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF0D9488),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                      ),
                                      onPressed: ocupandoEste
                                          ? null
                                          : () async {
                                              setModalState(() => procesandoPagoId = pagoId);
                                              final ok = await procesarValidacionPagoReporte(
                                                context: context,
                                                medicoId: medicoId,
                                                pagoId: pagoId,
                                                accion: 'aprobar',
                                              );
                                              if (!context.mounted) return;
                                              setModalState(() => procesandoPagoId = null);
                                              if (ok) {
                                                Navigator.pop(ctx);
                                                await onRecargarTodo();
                                              }
                                            },
                                      icon: const Icon(Icons.check_circle_outline, size: 15),
                                      label: Text(
                                        ocupandoEste ? 'Validando...' : 'Aprobar Pago',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
            if (saldoUsd > 0.009)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  abrirDialogoAbono(
                    context: context,
                    cuenta: cuenta,
                    medicoId: medicoId,
                    movimientos: movimientos,
                    pacientes: pacientes,
                    tasaBcv: tasaBcv,
                    onRecargarTodo: onRecargarTodo,
                    esPorPagar: esPorPagar,
                  );
                },
                icon: const Icon(Icons.payments_outlined, size: 16),
                label: Text(esPorPagar ? 'Registrar Pago' : 'Registrar Abono Manual'),
              ),
          ],
        ),
      ),
    );
  }

  static Future<void> abrirDialogoAbono({
    required BuildContext context,
    required Map cuenta,
    required int medicoId,
    required List movimientos,
    required List pacientes,
    required double tasaBcv,
    required Future<void> Function() onRecargarTodo,
    bool esPorPagar = false,
  }) async {
    final tema = AppThemeController.instance;
    final valores = FinanzasHelpers.extraerValoresCuenta(
      cuenta,
      movimientos: movimientos,
      pacientes: pacientes,
      tasaBcv: tasaBcv,
    );
    final saldoActualUsd = (valores['saldo_usd'] as num?)?.toDouble() ?? 0.0;
    final saldoActualBs = saldoActualUsd * tasaBcv;

    final titular = esPorPagar
        ? (cuenta['proveedor'] ?? cuenta['beneficiario'] ?? 'Proveedor').toString()
        : FinanzasHelpers.resolverNombreCliente(cuenta, pacientes);
    final descripcion =
        (cuenta['descripcion'] ?? cuenta['concepto'] ?? 'Cuenta pendiente').toString();
    final cuentaId = int.tryParse((cuenta['id'] ?? cuenta['cuenta_id'] ?? '0').toString()) ?? 0;
    final pacienteId = int.tryParse((cuenta['paciente_id'] ?? '0').toString()) ?? 0;

    final montoCtrl = TextEditingController(
      text: saldoActualUsd > 0 ? saldoActualUsd.toStringAsFixed(2) : '',
    );
    final obsCtrl = TextEditingController(
      text: esPorPagar
          ? 'Pago a cuenta por pagar - $titular'
          : 'Abono a cuenta por cobrar - $titular',
    );
    String monedaAbono = 'USD';
    bool enviando = false;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            final rawInput =
                double.tryParse(montoCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
            final montoAbonoUsd = monedaAbono == 'USD'
                ? rawInput
                : (tasaBcv > 0 ? rawInput / tasaBcv : 0.0);
            final montoAbonoBs =
                monedaAbono == 'BS' ? rawInput : (montoAbonoUsd * tasaBcv);
            final nuevoSaldoUsd = (saldoActualUsd - montoAbonoUsd).clamp(0.0, double.infinity);
            final nuevoSaldoBs = nuevoSaldoUsd * tasaBcv;
            final excedeSaldo = montoAbonoUsd > (saldoActualUsd + 0.01);

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              title: Text(
                esPorPagar
                    ? 'Registrar Pago a Cuenta por Pagar'
                    : 'Registrar Abono a Cuenta por Cobrar',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('${esPorPagar ? "Proveedor" : "Cliente"}: $titular',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 2),
                      Text('Concepto: $descripcion',
                          style: TextStyle(fontSize: 12, color: tema.textSecondary)),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: tema.background,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: tema.borderSoft),
                        ),
                        child: Text(
                          'Saldo pendiente actual: \$${saldoActualUsd.toStringAsFixed(2)} USD  (Bs. ${saldoActualBs.toStringAsFixed(2)})',
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFFEF4444)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: montoCtrl,
                              onChanged: (_) => setStateDialog(() {}),
                              keyboardType:
                                  const TextInputType.numberWithOptions(decimal: true),
                              decoration: InputDecoration(
                                labelText: 'Monto a pagar *',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: monedaAbono,
                              decoration: InputDecoration(
                                labelText: 'Moneda',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              items: const [
                                DropdownMenuItem(value: 'USD', child: Text('USD (\$)')),
                                DropdownMenuItem(value: 'BS', child: Text('Bs.')),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                setStateDialog(() {
                                  monedaAbono = v;
                                  if (v == 'BS' && saldoActualBs > 0) {
                                    montoCtrl.text = saldoActualBs.toStringAsFixed(2);
                                  } else if (v == 'USD' && saldoActualUsd > 0) {
                                    montoCtrl.text = saldoActualUsd.toStringAsFixed(2);
                                  }
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: obsCtrl,
                        decoration: InputDecoration(
                          labelText: 'Detalle / Referencia del pago',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.teal.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.teal.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Monto a registrar: \$${montoAbonoUsd.toStringAsFixed(2)} USD  |  Bs. ${montoAbonoBs.toStringAsFixed(2)}',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.teal.shade900),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Nuevo saldo pendiente: \$${nuevoSaldoUsd.toStringAsFixed(2)} USD  (Bs. ${nuevoSaldoBs.toStringAsFixed(2)})',
                              style: TextStyle(fontSize: 12, color: Colors.teal.shade900),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              esPorPagar
                                  ? 'Se registrará como salida en el HABER del Libro Diario.'
                                  : 'Se sumará como entrada en el DEBE del Libro Diario.',
                              style: TextStyle(fontSize: 11, color: Colors.teal.shade800),
                            ),
                          ],
                        ),
                      ),
                      if (excedeSaldo) ...[
                        const SizedBox(height: 6),
                        const Text(
                          'El monto no puede superar el saldo pendiente.',
                          style: TextStyle(
                              fontSize: 12, color: Color(0xFFEF4444), fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: enviando ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: (enviando || montoAbonoUsd <= 0 || excedeSaldo)
                      ? null
                      : () async {
                          setStateDialog(() => enviando = true);

                          final payload = {
                            'cuenta_id': cuentaId,
                            'id': cuentaId,
                            'medico_id': medicoId,
                            'paciente_id': pacienteId,
                            'monto_usd': double.parse(montoAbonoUsd.toStringAsFixed(2)),
                            'monto_bs': double.parse(montoAbonoBs.toStringAsFixed(2)),
                            'haber_usd': double.parse(montoAbonoUsd.toStringAsFixed(2)),
                            'haber_bs': double.parse(montoAbonoBs.toStringAsFixed(2)),
                            'tasa_bcv': tasaBcv,
                            'concepto': obsCtrl.text.trim().isEmpty
                                ? (esPorPagar
                                    ? 'Pago cuenta por pagar - $titular'
                                    : 'Abono cuenta por cobrar - $titular')
                                : obsCtrl.text.trim(),
                            'fecha': FinanzasHelpers.fmtFechaIso(DateTime.now()),
                          };

                          dynamic res;
                          if (esPorPagar) {
                            try {
                              final resp = await http.post(
                                Uri.parse('${ApiService.baseUrl}/finanzas/cuentas-por-pagar/abonar'),
                                headers: {'Content-Type': 'application/json'},
                                body: jsonEncode(payload),
                              );
                              if (resp.statusCode == 200) {
                                res = jsonDecode(resp.body);
                              }
                            } catch (_) {}

                            if (res is! Map || (res['status'] != 'success' && res['ok'] != true)) {
                              res = await ApiService.registrarMovimientoFinanciero({
                                'medico_id': medicoId,
                                'cuenta_id': cuentaId,
                                'concepto': '[ABONO CXP] ${payload['concepto']}',
                                'debe': 0.0,
                                'haber': payload['monto_usd'],
                                'debe_bs': 0.0,
                                'haber_bs': payload['monto_bs'],
                                'tasa_bcv': tasaBcv,
                                'fecha': payload['fecha'],
                              });
                            }
                          } else {
                            res = await ApiService.registrarAbonoCuentaPorCobrar(payload);
                            if (res is! Map || (res['status'] != 'success' && res['ok'] != true)) {
                              res = await ApiService.registrarMovimientoFinanciero({
                                'medico_id': medicoId,
                                'paciente_id': pacienteId,
                                'cuenta_id': cuentaId,
                                'concepto': '[ABONO CXC] ${payload['concepto']}',
                                'debe': payload['monto_usd'],
                                'haber': 0.0,
                                'debe_bs': payload['monto_bs'],
                                'haber_bs': 0.0,
                                'tasa_bcv': tasaBcv,
                                'fecha': payload['fecha'],
                              });
                            }
                          }

                          if (!context.mounted) return;
                          setStateDialog(() => enviando = false);

                          final ok = res is Map && (res['status'] == 'success' || res['ok'] == true);
                          if (ok) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  (res['mensaje']?.toString()) ??
                                      (esPorPagar
                                          ? 'Pago registrado en Cuentas por Pagar y Libro Diario.'
                                          : 'Abono registrado en Cuentas por Cobrar y Libro Diario.'),
                                ),
                                backgroundColor: const Color(0xFF0D9488),
                              ),
                            );
                            await onRecargarTodo();
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text((res is Map ? res['mensaje']?.toString() : null) ??
                                    'No se pudo registrar el movimiento.'),
                                backgroundColor: Colors.red.shade700,
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.check_circle_outline, size: 17),
                  label: Text(enviando ? 'Registrando...' : 'Confirmar'),
                ),
              ],
            );
          },
        );
      },
    );

    montoCtrl.dispose();
    obsCtrl.dispose();
  }
}