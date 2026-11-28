import 'package:flutter/material.dart';
import '../../../core/theme_service.dart';
import 'finanzas_helpers.dart';

class CuentasPorPagarMedicoView extends StatelessWidget {
  final AppThemeController tema;
  final bool esMovil;
  final List cuentas;
  final List movimientos;
  final List pacientes;
  final double tasaBcv;

  final double totCompromisoUsd;
  final double totAbonosUsd;
  final double totSaldoUsd;

  // Formulario Nueva Cuenta por Pagar
  final TextEditingController proveedorCxpCtrl;
  final TextEditingController descripcionCxpCtrl;
  final TextEditingController montoCxpCtrl;
  final DateTime vencimientoCxp;
  final ValueChanged<DateTime> onVencimientoCxpChanged;
  final bool guardandoCxp;
  final VoidCallback onRegistrarCuentaPorPagar;

  // Acciones sobre filas
  final Future<void> Function(Map cuenta) onVerPagos;
  final Future<void> Function(Map cuenta) onRegistrarPago;

  const CuentasPorPagarMedicoView({
    super.key,
    required this.tema,
    required this.esMovil,
    required this.cuentas,
    required this.movimientos,
    required this.pacientes,
    required this.tasaBcv,
    required this.totCompromisoUsd,
    required this.totAbonosUsd,
    required this.totSaldoUsd,
    required this.proveedorCxpCtrl,
    required this.descripcionCxpCtrl,
    required this.montoCxpCtrl,
    required this.vencimientoCxp,
    required this.onVencimientoCxpChanged,
    required this.guardandoCxp,
    required this.onRegistrarCuentaPorPagar,
    required this.onVerPagos,
    required this.onRegistrarPago,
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
                  titulo: 'TOTAL COMPROMISOS',
                  usd: totCompromisoUsd,
                  bs: totCompromisoUsd * tasaBcv,
                  color: const Color(0xFF0284C7),
                ),
                FinanzasHelpers.kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'TOTAL PAGADO / ABONADO',
                  usd: totAbonosUsd,
                  bs: totAbonosUsd * tasaBcv,
                  color: const Color(0xFF0D9488),
                ),
                FinanzasHelpers.kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'SALDO POR PAGAR',
                  usd: totSaldoUsd,
                  bs: totSaldoUsd * tasaBcv,
                  color: const Color(0xFFEF4444),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Registrar Nueva Cuenta por Pagar (Proveedores / Insumos / Servicios)',
                style:
                    TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
              const Divider(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  SizedBox(
                    width: esMovil ? double.infinity : 230,
                    child: TextField(
                      controller: proveedorCxpCtrl,
                      decoration: InputDecoration(
                        labelText: 'Proveedor / Acreedor *',
                        hintText: 'Ej: Laboratorio Clínico, Alquiler...',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: esMovil ? double.infinity : 260,
                    child: TextField(
                      controller: descripcionCxpCtrl,
                      decoration: InputDecoration(
                        labelText: 'Concepto / Factura *',
                        hintText: 'Ej: Insumos descartables lote #4',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: esMovil ? 140 : 145,
                    child: TextField(
                      controller: montoCxpCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Monto (\$ USD) *',
                        hintText: '0.00',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: vencimientoCxp,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) onVencimientoCxpChanged(picked);
                    },
                    icon: const Icon(Icons.event, size: 16),
                    label: Text(
                        'Vence: ${FinanzasHelpers.fmtFechaDdMmYyyy(FinanzasHelpers.fmtFechaIso(vencimientoCxp))}'),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: guardandoCxp ? null : onRegistrarCuentaPorPagar,
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: Text(guardandoCxp ? 'Guardando...' : 'Agregar Cuenta'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (cuentas.isEmpty)
          FinanzasHelpers.emptyBox(
              tema, 'No tienes cuentas por pagar registradas en este periodo.')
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
              'Detalle de Cuentas por Pagar',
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
                          label: Text('Proveedor', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          label: Text('Descripción / Plan',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          label:
                              Text('Vencimiento', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          numeric: true,
                          label: Text('Monto (\$)', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          numeric: true,
                          label: Text('Saldo (\$)', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          label: Text('Acciones', style: TextStyle(fontWeight: FontWeight.bold))),
                    ],
                    rows: [
                      ...cuentas.map((raw) {
                        final item = Map.from(raw as Map);
                        final titular =
                            (item['proveedor'] ?? item['beneficiario'] ?? 'Proveedor').toString();
                        final descripcion =
                            (item['descripcion'] ?? item['concepto'] ?? 'Compromiso financiero')
                                .toString();
                        final vencimiento = FinanzasHelpers.fmtFechaDdMmYyyy(
                            (item['fecha_vencimiento'] ?? item['vencimiento'] ?? '').toString());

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
                                child: Text(descripcion,
                                    style: const TextStyle(fontWeight: FontWeight.w500)),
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
                                      padding:
                                          const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    ),
                                    onPressed: () => onVerPagos(item),
                                    icon: const Icon(Icons.visibility_outlined, size: 15),
                                    label: const Text('Ver Pagos', style: TextStyle(fontSize: 12)),
                                  ),
                                  if (saldoUsd > 0.009)
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF0D9488),
                                        foregroundColor: Colors.white,
                                        padding:
                                            const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      ),
                                      onPressed: () => onRegistrarPago(item),
                                      icon: const Icon(Icons.payments_outlined, size: 15),
                                      label: const Text('Pagar', style: TextStyle(fontSize: 12)),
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
                            Text('\$${totCompromisoUsd.toStringAsFixed(2)}',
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
        final titular = (item['proveedor'] ?? item['beneficiario'] ?? 'Proveedor').toString();
        final descripcion =
            (item['descripcion'] ?? item['concepto'] ?? 'Compromiso financiero').toString();
        final vencimiento = FinanzasHelpers.fmtFechaDdMmYyyy(
            (item['fecha_vencimiento'] ?? item['vencimiento'] ?? '').toString());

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
            border: Border.all(color: tema.borderSoft),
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
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Monto: \$${montoUsd.toStringAsFixed(2)}',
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
                    onPressed: () => onVerPagos(item),
                    icon: const Icon(Icons.visibility_outlined, size: 16),
                    label: const Text('Ver Pagos'),
                  ),
                  if (saldoUsd > 0.009) ...[
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0D9488),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => onRegistrarPago(item),
                      icon: const Icon(Icons.payments_outlined, size: 16),
                      label: const Text('Pagar'),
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