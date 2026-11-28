import 'package:flutter/material.dart';
import '../../../core/theme_service.dart';
import 'finanzas_helpers.dart';

class PagosMedicoView extends StatelessWidget {
  final AppThemeController tema;
  final bool esMovil;
  final List pagos;
  final double tasaBcv;

  const PagosMedicoView({
    super.key,
    required this.tema,
    required this.esMovil,
    required this.pagos,
    required this.tasaBcv,
  });

  @override
  Widget build(BuildContext context) {
    double totalCobrosUsd = 0.0;
    double totalPagosSalientesUsd = 0.0;

    for (final raw in pagos) {
      final m = Map.from(raw as Map);
      totalCobrosUsd += double.tryParse((m['debe'] ?? '0').toString()) ?? 0.0;
      totalPagosSalientesUsd += double.tryParse((m['haber'] ?? '0').toString()) ?? 0.0;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final ancho = constraints.maxWidth >= 600
                ? (constraints.maxWidth - 14) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                FinanzasHelpers.kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'PAGOS RECIBIDOS (COBROS / ABONOS)',
                  usd: totalCobrosUsd,
                  bs: totalCobrosUsd * tasaBcv,
                  color: const Color(0xFF0D9488),
                ),
                FinanzasHelpers.kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'PAGOS REALIZADOS (PROVEEDORES / GASTOS)',
                  usd: totalPagosSalientesUsd,
                  bs: totalPagosSalientesUsd * tasaBcv,
                  color: const Color(0xFFEF4444),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        if (pagos.isEmpty)
          FinanzasHelpers.emptyBox(
              tema, 'No hay pagos registrados para el periodo seleccionado.')
        else
          Container(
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
                    'Historial General de Pagos (${pagos.length})',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                ),
                ...pagos.map((raw) {
                  final p = Map.from(raw as Map);
                  final debe = double.tryParse((p['debe'] ?? '0').toString()) ?? 0.0;
                  final haber = double.tryParse((p['haber'] ?? '0').toString()) ?? 0.0;
                  final esIngreso = debe > 0;
                  final montoUsd = esIngreso ? debe : haber;
                  final montoBs = esIngreso
                      ? (double.tryParse((p['debe_bs'] ?? '0').toString()) ?? (debe * tasaBcv))
                      : (double.tryParse((p['haber_bs'] ?? '0').toString()) ?? (haber * tasaBcv));
                  final fecha =
                      FinanzasHelpers.fmtFechaDdMmYyyy((p['fecha'] ?? '').toString());
                  final concepto = (p['concepto'] ?? 'Pago registrado').toString();

                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: tema.borderSoft)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: (esIngreso ? const Color(0xFF0D9488) : const Color(0xFFEF4444))
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            esIngreso ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                            color: esIngreso ? const Color(0xFF0D9488) : const Color(0xFFEF4444),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(concepto,
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5,
                                      color: tema.textPrimary)),
                              const SizedBox(height: 2),
                              Text(
                                '$fecha  •  ${esIngreso ? "Cobro / Ingreso" : "Pago / Egreso"}',
                                style: TextStyle(fontSize: 12, color: tema.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${esIngreso ? "+" : "-"}\$${montoUsd.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color:
                                    esIngreso ? const Color(0xFF0D9488) : const Color(0xFFEF4444),
                              ),
                            ),
                            Text('Bs. ${montoBs.toStringAsFixed(2)}',
                                style: TextStyle(fontSize: 11.5, color: tema.textSecondary)),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
      ],
    );
  }
}