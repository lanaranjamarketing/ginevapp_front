import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class PagosPaciente extends StatelessWidget {
  final List pagos;
  final double tasaBcv;
  final double totPagosHistoricoUsd;
  final double totPagosHistoricoBs;
  final double totPorPagarUsd;
  final String Function(String) fmtFechaDdMmYyyy;

  const PagosPaciente({
    super.key,
    required this.pagos,
    required this.tasaBcv,
    required this.totPagosHistoricoUsd,
    required this.totPagosHistoricoBs,
    required this.totPorPagarUsd,
    required this.fmtFechaDdMmYyyy,
  });

  String? _extraerAdjunto(Map pago) {
    for (final key in [
      'comprobante_url',
      'adjunto_url',
      'comprobante',
      'adjunto',
      'archivo_url',
      'comprobante_base64',
      'adjunto_base64',
    ]) {
      final val = (pago[key] ?? '').toString().trim();
      if (val.isNotEmpty) return val;
    }
    return null;
  }

  void _abrirVisorAdjunto(BuildContext context, Map pago, String adjunto) {
    final tema = AppThemeController.instance;
    final concepto = (pago['concepto'] ?? pago['descripcion'] ?? 'Comprobante de pago').toString();

    Widget cuerpoAdjunto;
    if (adjunto.startsWith('data:image/')) {
      final partes = adjunto.split(',');
      final b64 = partes.length > 1 ? partes[1] : adjunto;
      cuerpoAdjunto = Image.memory(
        base64Decode(b64),
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const Text('No se pudo cargar la imagen adjunta.'),
      );
    } else if (adjunto.startsWith('http://') ||
        adjunto.startsWith('https://') ||
        adjunto.startsWith('/')) {
      final url = adjunto.startsWith('http')
          ? adjunto
          : '${ApiService.baseUrl.replaceAll('/api', '')}$adjunto';
      cuerpoAdjunto = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: Image.network(
              url,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => SelectableText(
                'Adjunto disponible en:\n$url',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SelectableText(url, style: TextStyle(fontSize: 11.5, color: tema.textSecondary)),
        ],
      );
    } else {
      cuerpoAdjunto = SelectableText(
        'Adjunto registrado: $adjunto',
        style: const TextStyle(fontSize: 12.5),
      );
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.attachment_outlined, color: tema.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Adjunto · $concepto',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(child: cuerpoAdjunto),
        ),
        actions: [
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
            final ancho = constraints.maxWidth >= 600
                ? (constraints.maxWidth - 14) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                _kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'TOTAL PAGOS REALIZADOS',
                  usd: totPagosHistoricoUsd,
                  bs: totPagosHistoricoBs,
                  color: const Color(0xFF0D9488),
                ),
                _kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'SALDO PENDIENTE GLOBAL',
                  usd: totPorPagarUsd,
                  bs: totPorPagarUsd * tasaBcv,
                  color: const Color(0xFFEF4444),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        if (pagos.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
            ),
            child: Center(
              child: Text(
                'No hay pagos registrados para el periodo seleccionado.',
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
              'Historial de Pagos Realizados (${pagos.length})',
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
                    dataRowMinHeight: 54,
                    dataRowMaxHeight: 72,
                    columnSpacing: 22,
                    horizontalMargin: 18,
                    headingRowColor: WidgetStateProperty.all(tema.background),
                    columns: const [
                      DataColumn(label: Text('Fecha', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          label: Text('Concepto / Servicio',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          numeric: true,
                          label: Text('Monto (\$ USD)',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          numeric: true,
                          label: Text('Equivalente (Bs)',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(
                          label: Text('Adjunto', style: TextStyle(fontWeight: FontWeight.bold))),
                    ],
                    rows: [
                      ...pagos.map((raw) {
                        final p = Map.from(raw as Map);
                        final fecha = fmtFechaDdMmYyyy((p['fecha'] ?? '').toString());
                        final concepto = (p['concepto'] ?? 'Pago realizado').toString();
                        final montoUsd =
                            double.tryParse((p['debe'] ?? p['haber'] ?? '0').toString()) ?? 0.0;
                        final montoBs = double.tryParse((p['debe_bs'] ?? '0').toString()) ??
                            (montoUsd * tasaBcv);
                        final adjunto = _extraerAdjunto(p);

                        return DataRow(
                          cells: [
                            DataCell(Text(fecha)),
                            DataCell(
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 360),
                                child: Text(concepto),
                              ),
                            ),
                            DataCell(Text('\$${montoUsd.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    color: Color(0xFF0D9488), fontWeight: FontWeight.bold))),
                            DataCell(Text('Bs. ${montoBs.toStringAsFixed(2)}')),
                            DataCell(
                              adjunto != null
                                  ? IconButton(
                                      tooltip: 'Ver comprobante adjunto',
                                      icon: Icon(Icons.visibility_outlined,
                                          size: 20, color: tema.primary),
                                      onPressed: () =>
                                          _abrirVisorAdjunto(context, p, adjunto),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        );
                      }),
                      DataRow(
                        color: WidgetStateProperty.all(Colors.blueGrey.shade100),
                        cells: [
                          const DataCell(Text('')),
                          const DataCell(Text('TOTAL PAGADO:',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                          DataCell(Text('\$${totPagosHistoricoUsd.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, color: Color(0xFF0D9488)))),
                          DataCell(Text('Bs. ${totPagosHistoricoBs.toStringAsFixed(2)}',
                              style: const TextStyle(fontWeight: FontWeight.bold))),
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
      children: pagos.map((raw) {
        final p = Map.from(raw as Map);
        final fecha = fmtFechaDdMmYyyy((p['fecha'] ?? '').toString());
        final concepto = (p['concepto'] ?? 'Pago realizado').toString();
        final montoUsd = double.tryParse((p['debe'] ?? p['haber'] ?? '0').toString()) ?? 0.0;
        final montoBs =
            double.tryParse((p['debe_bs'] ?? '0').toString()) ?? (montoUsd * tasaBcv);
        final adjunto = _extraerAdjunto(p);

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D9488).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.check_circle_outline,
                    color: Color(0xFF0D9488), size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(concepto,
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13.5, color: tema.textPrimary)),
                    const SizedBox(height: 2),
                    Text('Fecha: $fecha',
                        style: TextStyle(fontSize: 12, color: tema.textSecondary)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('\$${montoUsd.toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: Color(0xFF0D9488))),
                  Text('Bs. ${montoBs.toStringAsFixed(2)}',
                      style: TextStyle(fontSize: 11.5, color: tema.textSecondary)),
                  if (adjunto != null)
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'Ver comprobante adjunto',
                      icon: Icon(Icons.visibility_outlined, size: 19, color: tema.primary),
                      onPressed: () => _abrirVisorAdjunto(context, p, adjunto),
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