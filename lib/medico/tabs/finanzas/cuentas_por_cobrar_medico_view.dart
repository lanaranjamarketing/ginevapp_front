import 'package:flutter/material.dart';
import '../../../core/theme_service.dart';
import 'finanzas_helpers.dart';

class CuentasPorCobrarMedicoView extends StatelessWidget {
  final AppThemeController tema;
  final bool esMovil;
  final List cuentas;
  final List movimientos;
  final List pacientes;
  final double tasaBcv;

  final double totFinancUsd;
  final double totAbonosUsd;
  final double totSaldoUsd;

  // Acciones sobre filas
  final Future<void> Function(Map cuenta) onVerPagos;
  final Future<void> Function(Map cuenta) onRegistrarAbono;

  const CuentasPorCobrarMedicoView({
    super.key,
    required this.tema,
    required this.esMovil,
    required this.cuentas,
    required this.movimientos,
    required this.pacientes,
    required this.tasaBcv,
    required this.totFinancUsd,
    required this.totAbonosUsd,
    required this.totSaldoUsd,
    required this.onVerPagos,
    required this.onRegistrarAbono,
  });

  @override
  Widget build(BuildContext context) {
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
                FinanzasHelpers.kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'MONTO FINANCIAMIENTO',
                  usd: totFinancUsd,
                  bs: totFinancUsd * tasaBcv,
                  color: const Color(0xFF0D9488),
                ),
                FinanzasHelpers.kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'TOTAL ABONOS RECIBIDOS',
                  usd: totAbonosUsd,
                  bs: totAbonosUsd * tasaBcv,
                  color: const Color(0xFF0284C7),
                ),
                FinanzasHelpers.kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'SALDO POR COBRAR',
                  usd: totSaldoUsd,
                  bs: totSaldoUsd * tasaBcv,
                  color: const Color(0xFFEF4444),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        if (cuentas.isEmpty)
          FinanzasHelpers.emptyBox(
              tema, 'No hay cuentas por cobrar registradas para el criterio seleccionado.')
        else if (!esMovil)
          _construirTablaDesktop()
        else
          _construirTarjetasMovil(),
      ],
    );
  }

  Widget _construirTablaDesktop() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
            child: Text(
              'Detalle de Cuentas por Cobrar',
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
                    columnSpacing: 22,
                    horizontalMargin: 18,
                    dataRowMinHeight: 56,
                    dataRowMaxHeight: 76,
                    headingRowColor: WidgetStateProperty.all(tema.background),
                    columns: const [
                      DataColumn(
                          label: Text('Cliente', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          label: Text('Descripción / Plan',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          label:
                              Text('Vencimiento', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          numeric: true,
                          label: Text('Financiado (\$)',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          numeric: true,
                          label: Text('Saldo (\$)', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          label: Text('Acciones', style: TextStyle(fontWeight: FontWeight.bold))),
                    ],
                    rows: [
                      ...cuentas.map((raw) {
                        final item = Map.from(raw as Map);
                        final titular = FinanzasHelpers.resolverNombreCliente(item, pacientes);
                        final descripcion =
                            (item['descripcion'] ?? item['concepto'] ?? 'Servicio financiado')
                                .toString();
                        final vencimiento = FinanzasHelpers.fmtFechaDdMmYyyy(
                            (item['fecha_vencimiento'] ?? item['vencimiento'] ?? '').toString());
                        final cuotas = int.tryParse(
                                (item['cantidad_cuotas'] ?? item['cuotas_semanales'] ?? '1')
                                    .toString()) ??
                            1;
                        final pagadas =
                            int.tryParse((item['cuotas_pagadas'] ?? '0').toString()) ?? 0;
                        final frecuencia = (item['frecuencia_cuotas'] ?? 'semanal').toString();
                        final porVerificar = FinanzasHelpers.contarPorVerificarCuenta(item);

                        final vals = FinanzasHelpers.extraerValoresCuenta(
                          item,
                          movimientos: movimientos,
                          pacientes: pacientes,
                          tasaBcv: tasaBcv,
                        );
                        final montoUsd = (vals['total_usd'] as num?)?.toDouble() ?? 0.0;
                        final saldoUsd = (vals['saldo_usd'] as num?)?.toDouble() ?? 0.0;

                        return DataRow(
                          cells: [
                            DataCell(
                                Text(titular, style: const TextStyle(fontWeight: FontWeight.w600))),
                            DataCell(
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 280),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(descripcion,
                                        style: const TextStyle(fontWeight: FontWeight.w500)),
                                    Text(
                                      'Cuotas: $pagadas / $cuotas ($frecuencia)',
                                      style: TextStyle(fontSize: 11.5, color: tema.textSecondary),
                                    ),
                                    if (porVerificar > 0)
                                      Text(
                                        '$porVerificar pago(s) reportado(s) por verificar',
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
                            DataCell(
                              Text('\$${montoUsd.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      color: Color(0xFF0D9488), fontWeight: FontWeight.w600)),
                            ),
                            DataCell(
                              Text('\$${saldoUsd.toStringAsFixed(2)}',
                                  style: TextStyle(
                                      color: saldoUsd > 0.009
                                          ? const Color(0xFFEF4444)
                                          : const Color(0xFF0D9488),
                                      fontWeight: FontWeight.bold)),
                            ),
                            DataCell(
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor:
                                          porVerificar > 0 ? const Color(0xFFB45309) : null,
                                      side: porVerificar > 0
                                          ? const BorderSide(color: Color(0xFFF59E0B))
                                          : null,
                                      padding:
                                          const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    ),
                                    onPressed: () => onVerPagos(item),
                                    icon: const Icon(Icons.visibility_outlined, size: 15),
                                    label: Text(
                                      porVerificar > 0
                                          ? 'Verificar ($porVerificar)'
                                          : 'Ver Pagos',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  if (saldoUsd > 0.009)
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF0D9488),
                                        foregroundColor: Colors.white,
                                        padding:
                                            const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      ),
                                      onPressed: () => onRegistrarAbono(item),
                                      icon: const Icon(Icons.payments_outlined, size: 15),
                                      label: const Text('Abonar', style: TextStyle(fontSize: 12)),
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
                          const DataCell(
                              Text('TOTALES:', style: TextStyle(fontWeight: FontWeight.bold))),
                          DataCell(
                            Text('\$${totFinancUsd.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, color: Color(0xFF0D9488))),
                          ),
                          DataCell(
                            Text('\$${totSaldoUsd.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, color: Color(0xFFEF4444))),
                          ),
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

  Widget _construirTarjetasMovil() {
    return Column(
      children: cuentas.map((raw) {
        final item = Map.from(raw as Map);
        final titular = FinanzasHelpers.resolverNombreCliente(item, pacientes);
        final descripcion =
            (item['descripcion'] ?? item['concepto'] ?? 'Servicio financiado').toString();
        final vencimiento = FinanzasHelpers.fmtFechaDdMmYyyy(
            (item['fecha_vencimiento'] ?? item['vencimiento'] ?? '').toString());
        final cuotas = int.tryParse(
                (item['cantidad_cuotas'] ?? item['cuotas_semanales'] ?? '1').toString()) ??
            1;
        final pagadas = int.tryParse((item['cuotas_pagadas'] ?? '0').toString()) ?? 0;
        final porVerificar = FinanzasHelpers.contarPorVerificarCuenta(item);

        final vals = FinanzasHelpers.extraerValoresCuenta(
          item,
          movimientos: movimientos,
          pacientes: pacientes,
          tasaBcv: tasaBcv,
        );
        final montoUsd = (vals['total_usd'] as num?)?.toDouble() ?? 0.0;
        final saldoUsd = (vals['saldo_usd'] as num?)?.toDouble() ?? 0.0;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: porVerificar > 0
                  ? const Color(0xFFF59E0B).withValues(alpha: 0.6)
                  : tema.borderSoft,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(titular,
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
              Text('Cuotas: $pagadas / $cuotas',
                  style: TextStyle(fontSize: 11.5, color: tema.textSecondary)),
              if (porVerificar > 0) ...[
                const SizedBox(height: 4),
                Text('$porVerificar pago(s) reportado(s) por verificar',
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
                  Text('Saldo: \$${saldoUsd.toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.bold, color: Color(0xFFEF4444))),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: porVerificar > 0 ? const Color(0xFFB45309) : null,
                      side: porVerificar > 0
                          ? const BorderSide(color: Color(0xFFF59E0B))
                          : null,
                    ),
                    onPressed: () => onVerPagos(item),
                    icon: const Icon(Icons.visibility_outlined, size: 16),
                    label: Text(porVerificar > 0 ? 'Verificar ($porVerificar)' : 'Ver Pagos'),
                  ),
                  if (saldoUsd > 0.009) ...[
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0D9488),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => onRegistrarAbono(item),
                      icon: const Icon(Icons.payments_outlined, size: 16),
                      label: const Text('Abonar'),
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