import 'package:flutter/material.dart';
import '../../core/theme_service.dart';

class CuentasPorPagarPaciente extends StatelessWidget {
  final List cuentas;
  final double tasaBcv;
  final double totFinanciadoUsd;
  final double totAbonadoUsd;
  final double totPorPagarUsd;
  final Map Function(Map) extraerValoresCuenta;
  final Iterable Function(Map) obtenerPagosDeCuenta;
  final String Function(String) fmtFechaDdMmYyyy;
  final void Function(Map cuenta, {int? cuotaPreseleccionada}) onReportarPago;
  final VoidCallback onRefresh;

  const CuentasPorPagarPaciente({
    super.key,
    required this.cuentas,
    required this.tasaBcv,
    required this.totFinanciadoUsd,
    required this.totAbonadoUsd,
    required this.totPorPagarUsd,
    required this.extraerValoresCuenta,
    required this.obtenerPagosDeCuenta,
    required this.fmtFechaDdMmYyyy,
    required this.onReportarPago,
    required this.onRefresh,
  });

  Widget _badgeEstatusReporte(String estatus) {
    switch (estatus) {
      case 'aprobado':
      case 'pagada':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFD1FAE5),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text('Aprobado',
              style: TextStyle(
                  fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF065F46))),
        );
      case 'por_verificar':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF3C7),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text('En revisión',
              style: TextStyle(
                  fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF92400E))),
        );
      case 'rechazado':
      case 'rechazada':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFFEE2E2),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text('Rechazado',
              style: TextStyle(
                  fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF991B1B))),
        );
      default:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text('Pendiente',
              style: TextStyle(
                  fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF4B5563))),
        );
    }
  }

  Future<void> _abrirModalVerPagos(BuildContext context, Map cuenta) async {
    final tema = AppThemeController.instance;
    final medicoNombre =
        (cuenta['medico_nombre'] ?? cuenta['especialista'] ?? 'Consultorio Médico').toString();
    final descripcion =
        (cuenta['descripcion'] ?? cuenta['concepto'] ?? 'Servicio financiado').toString();
    final valores = extraerValoresCuenta(cuenta);
    final totalUsd = (valores['total_usd'] as num?)?.toDouble() ?? 0.0;
    final abonosUsd = (valores['abonos_usd'] as num?)?.toDouble() ?? 0.0;
    final saldoUsd = (valores['saldo_usd'] as num?)?.toDouble() ?? 0.0;
    final montoCuotaUsd = (valores['monto_cuota_usd'] as num?)?.toDouble() ?? 0.0;
    final cuotas = (valores['cuotas_total'] as int?) ?? 1;
    final pagadas = (valores['cuotas_pagadas'] as int?) ?? 0;
    final frecuencia = (cuenta['frecuencia_cuotas'] ?? 'semanal').toString();
    final pagosCuenta = obtenerPagosDeCuenta(cuenta).toList();
    final cronograma =
        cuenta['cronograma_cuotas'] is List ? List.from(cuenta['cronograma_cuotas']) : [];

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.receipt_long_outlined, color: tema.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Detalle de Cuotas y Pagos',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 510,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Especialista / Consultorio: $medicoNombre',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                const SizedBox(height: 2),
                Text('Servicio: $descripcion',
                    style: TextStyle(fontSize: 12.5, color: tema.textSecondary)),
                const SizedBox(height: 2),
                Text(
                  'Plan: $cuotas cuota(s) de \$${montoCuotaUsd.toStringAsFixed(2)} ($frecuencia) · Pagadas: $pagadas de $cuotas',
                  style: TextStyle(fontSize: 12, color: tema.textSecondary),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tema.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: tema.primary.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Total Plan',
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
                          Text('Abonado',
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
                          Text('Por Pagar',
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
                if (cronograma.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text('Cronograma de Cuotas',
                      style: TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.bold, color: tema.textPrimary)),
                  const SizedBox(height: 8),
                  ...cronograma.map((rawC) {
                    final c = Map.from(rawC as Map);
                    final numC = int.tryParse((c['cuota_numero'] ?? 1).toString()) ?? 1;
                    final label = (c['semana_label'] ?? 'Cuota $numC').toString();
                    final venc =
                        fmtFechaDdMmYyyy((c['fecha_vencimiento'] ?? '').toString());
                    final mUsd = double.tryParse((c['monto_usd'] ?? '0').toString()) ?? 0.0;
                    final est = (c['estatus'] ?? 'pendiente').toString();
                    final puedeReportar = est != 'pagada' && est != 'por_verificar';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: tema.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$label · \$${mUsd.toStringAsFixed(2)} USD',
                                    style: const TextStyle(
                                        fontSize: 12.5, fontWeight: FontWeight.w600)),
                                Text('Vence: $venc',
                                    style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                              ],
                            ),
                          ),
                          _badgeEstatusReporte(est),
                          if (puedeReportar && saldoUsd > 0.009) ...[
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () {
                                Navigator.pop(ctx);
                                onReportarPago(cuenta, cuotaPreseleccionada: numC);
                              },
                              child: const Text('Reportar', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 14),
                Text('Historial de Reportes y Abonos (${pagosCuenta.length})',
                    style: TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.bold, color: tema.textPrimary)),
                const SizedBox(height: 8),
                if (pagosCuenta.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: tema.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
                    ),
                    child: Text(
                      'Aún no se registran abonos o reportes en esta cuenta.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                    ),
                  )
                else
                  ...pagosCuenta.map((rawP) {
                    final p = Map.from(rawP as Map);
                    final mUsd = (p['monto_usd'] as num?)?.toDouble() ?? 0.0;
                    final mBs = (p['monto_bs'] as num?)?.toDouble() ?? (mUsd * tasaBcv);
                    final est = (p['estatus'] ?? 'aprobado').toString();
                    final motivo = (p['motivo_rechazo'] ?? '').toString();

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: tema.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(fmtFechaDdMmYyyy((p['fecha'] ?? '').toString()),
                                        style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: tema.textSecondary)),
                                    const SizedBox(width: 8),
                                    _badgeEstatusReporte(est),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text((p['concepto'] ?? 'Abono').toString(),
                                    style: TextStyle(fontSize: 12.5, color: tema.textPrimary)),
                                if (est == 'rechazado' && motivo.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Text('Motivo: $motivo',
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
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0284C7))),
                              Text('Bs. ${mBs.toStringAsFixed(2)}',
                                  style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        actions: [
          if (saldoUsd > 0.009)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: tema.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(ctx);
                onReportarPago(cuenta);
              },
              icon: const Icon(Icons.upload_file_outlined, size: 16),
              label: const Text('Reportar Pago'),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esMovil = MediaQuery.of(context).size.width <= 768;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final ancho = constraints.maxWidth >= 780
                ? (constraints.maxWidth - 28) / 3
                : constraints.maxWidth;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                _kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'TOTAL FINANCIADO',
                  usd: totFinanciadoUsd,
                  bs: totFinanciadoUsd * tasaBcv,
                  color: const Color(0xFF0D9488),
                ),
                _kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'TOTAL ABONADO',
                  usd: totAbonadoUsd,
                  bs: totAbonadoUsd * tasaBcv,
                  color: const Color(0xFF0284C7),
                ),
                _kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'SALDO POR PAGAR',
                  usd: totPorPagarUsd,
                  bs: totPorPagarUsd * tasaBcv,
                  color: const Color(0xFFEF4444),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        if (cuentas.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
            ),
            child: Center(
              child: Text(
                'No tienes cuentas por pagar registradas en este periodo.',
                textAlign: TextAlign.center,
                style: TextStyle(color: tema.textSecondary, fontStyle: FontStyle.italic),
              ),
            ),
          )
        else if (!esMovil)
          _tablaDesktop(context, tema)
        else
          _tarjetasMovil(context, tema),
      ],
    );
  }

  Widget _tablaDesktop(BuildContext context, AppThemeController tema) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
            child: Text(
              'Detalle de Mis Cuentas por Pagar',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: constraints.maxWidth),
                  child: DataTable(
                    dataRowMinHeight: 58,
                    dataRowMaxHeight: 84,
                    columnSpacing: 20,
                    horizontalMargin: 18,
                    headingRowColor: WidgetStateProperty.all(tema.background),
                    columns: const [
                      DataColumn(
                          label: Text('Especialista / Consultorio',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          label: Text('Descripción / Plan',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          label: Text('Vencimiento',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          numeric: true,
                          label: Text('Financiado (\$)',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          numeric: true,
                          label: Text('Saldo (\$)',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          label: Text('Acciones',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                    ],
                    rows: [
                      ...cuentas.map((raw) {
                        final item = Map.from(raw as Map);
                        final medico = (item['medico_nombre'] ??
                                item['especialista'] ??
                                'Consultorio Médico')
                            .toString();
                        final descripcion =
                            (item['descripcion'] ?? item['concepto'] ?? 'Servicio financiado')
                                .toString();
                        final vencimiento = fmtFechaDdMmYyyy(
                            (item['fecha_vencimiento'] ?? item['vencimiento'] ?? '').toString());
                        final frecuencia = (item['frecuencia_cuotas'] ?? 'semanal').toString();

                        final vals = extraerValoresCuenta(item);
                        final montoUsd = (vals['total_usd'] as num?)?.toDouble() ?? 0.0;
                        final saldoUsd = (vals['saldo_usd'] as num?)?.toDouble() ?? 0.0;
                        final montoCuotaUsd =
                            (vals['monto_cuota_usd'] as num?)?.toDouble() ?? 0.0;
                        final cuotas = (vals['cuotas_total'] as int?) ?? 1;
                        final pagadas = (vals['cuotas_pagadas'] as int?) ?? 0;
                        final enRevision =
                            int.tryParse((item['pagos_por_verificar'] ?? '0').toString()) ?? 0;

                        return DataRow(
                          cells: [
                            DataCell(Text(medico,
                                style: const TextStyle(fontWeight: FontWeight.w600))),
                            DataCell(
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 270),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(descripcion,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w500)),
                                    Text(
                                      'Cuotas: $pagadas / $cuotas ($frecuencia · \$${montoCuotaUsd.toStringAsFixed(2)} c/u)',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          TextStyle(fontSize: 11, color: tema.textSecondary),
                                    ),
                                    if (enRevision > 0)
                                      Text(
                                        '$enRevision pago(s) en revisión',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFFD97706)),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            DataCell(Text(vencimiento)),
                            DataCell(Text('\$${montoUsd.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    color: Color(0xFF0D9488), fontWeight: FontWeight.w600))),
                            DataCell(Text('\$${saldoUsd.toStringAsFixed(2)}',
                                style: TextStyle(
                                    color: saldoUsd > 0.009
                                        ? const Color(0xFFEF4444)
                                        : const Color(0xFF0D9488),
                                    fontWeight: FontWeight.bold))),
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (saldoUsd > 0.009) ...[
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: tema.primary,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                      ),
                                      onPressed: () => onReportarPago(item),
                                      icon: const Icon(Icons.upload_file_outlined, size: 15),
                                      label: const Text('Reportar Pago',
                                          style: TextStyle(fontSize: 12)),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 6),
                                    ),
                                    onPressed: () => _abrirModalVerPagos(context, item),
                                    icon: const Icon(Icons.visibility_outlined, size: 15),
                                    label:
                                        const Text('Ver Pagos', style: TextStyle(fontSize: 12)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }),
                      DataRow(
                        color: WidgetStateProperty.all(Colors.blueGrey.shade100),
                        cells: [
                          const DataCell(Text('')),
                          const DataCell(Text('')),
                          const DataCell(Text('TOTALES:',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                          DataCell(Text('\$${totFinanciadoUsd.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, color: Color(0xFF0D9488)))),
                          DataCell(Text('\$${totPorPagarUsd.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, color: Color(0xFFEF4444)))),
                          const DataCell(Text('')),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _tarjetasMovil(BuildContext context, AppThemeController tema) {
    return Column(
      children: cuentas.map((raw) {
        final item = Map.from(raw as Map);
        final medico =
            (item['medico_nombre'] ?? item['especialista'] ?? 'Consultorio Médico').toString();
        final descripcion =
            (item['descripcion'] ?? item['concepto'] ?? 'Servicio financiado').toString();
        final vencimiento = fmtFechaDdMmYyyy(
            (item['fecha_vencimiento'] ?? item['vencimiento'] ?? '').toString());
        final frecuencia = (item['frecuencia_cuotas'] ?? 'semanal').toString();

        final vals = extraerValoresCuenta(item);
        final montoUsd = (vals['total_usd'] as num?)?.toDouble() ?? 0.0;
        final saldoUsd = (vals['saldo_usd'] as num?)?.toDouble() ?? 0.0;
        final montoCuotaUsd = (vals['monto_cuota_usd'] as num?)?.toDouble() ?? 0.0;
        final cuotas = (vals['cuotas_total'] as int?) ?? 1;
        final pagadas = (vals['cuotas_pagadas'] as int?) ?? 0;
        final enRevision =
            int.tryParse((item['pagos_por_verificar'] ?? '0').toString()) ?? 0;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(medico,
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.bold, color: tema.textPrimary)),
                  ),
                  Text('Vence: $vencimiento',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600, color: tema.primary)),
                ],
              ),
              const SizedBox(height: 4),
              Text(descripcion, style: TextStyle(fontSize: 13, color: tema.textSecondary)),
              const SizedBox(height: 2),
              Text(
                  'Cuotas: $pagadas / $cuotas ($frecuencia · \$${montoCuotaUsd.toStringAsFixed(2)} c/u)',
                  style: TextStyle(fontSize: 11.5, color: tema.textSecondary)),
              if (enRevision > 0) ...[
                const SizedBox(height: 4),
                Text('$enRevision pago(s) en revisión por el consultorio',
                    style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFD97706))),
              ],
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Financiado: \$${montoUsd.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF0D9488))),
                  Text('Por pagar: \$${saldoUsd.toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFEF4444))),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  if (saldoUsd > 0.009)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tema.primary,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => onReportarPago(item),
                      icon: const Icon(Icons.upload_file_outlined, size: 16),
                      label: const Text('Reportar Pago'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _abrirModalVerPagos(context, item),
                    icon: const Icon(Icons.visibility_outlined, size: 16),
                    label: const Text('Ver Pagos'),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _kpiCard(
    AppThemeController tema, {
    required double ancho,
    required String titulo,
    required double usd,
    required double bs,
    required Color color,
  }) {
    return Container(
      width: ancho,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo,
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.bold, color: tema.textSecondary)),
          const SizedBox(height: 6),
          Text('\$${usd.toStringAsFixed(2)}',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 2),
          Text('Bs. ${bs.toStringAsFixed(2)}',
              style: TextStyle(fontSize: 12, color: tema.textSecondary)),
        ],
      ),
    );
  }
}