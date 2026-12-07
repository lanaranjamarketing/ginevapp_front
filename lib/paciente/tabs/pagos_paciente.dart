import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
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
      if (val.isNotEmpty && val.toLowerCase() != 'null') return val;
    }
    return null;
  }

  String? _extraerFacturaUrl(Map pago) {
    for (final key in [
      'url_factura_pdf',
      'factura_url',
      'url_factura',
      'factura_pdf',
      'pdf_factura',
      'factura_archivo',
    ]) {
      final val = (pago[key] ?? '').toString().trim();
      if (val.isNotEmpty && val.toLowerCase() != 'null') return val;
    }
    return null;
  }

  bool _tieneFactura(Map pago) {
    if (_extraerFacturaUrl(pago) != null) return true;
    final numFact =
        (pago['numero_factura'] ?? pago['factura_numero'] ?? '').toString().trim();
    if (numFact.isNotEmpty && numFact != '0' && numFact.toLowerCase() != 'null') {
      return true;
    }
    final factId = int.tryParse((pago['factura_id'] ?? '0').toString()) ?? 0;
    return factId > 0;
  }

  String _normalizarUrlPublica(String raw) {
    var limpia = raw.trim();
    if (limpia.startsWith('http://api.ginevapp.com')) {
      limpia = limpia.replaceFirst('http://', 'https://');
    }
    if (limpia.startsWith('http://') || limpia.startsWith('https://')) {
      return limpia;
    }
    final baseLimpia = ApiService.baseUrl.replaceAll(RegExp(r'/api/?$'), '');
    return limpia.startsWith('/') ? '$baseLimpia$limpia' : '$baseLimpia/$limpia';
  }

  Future<void> _abrirEnlaceExterno(BuildContext context, String rawUrl) async {
    final fullUrl = _normalizarUrlPublica(rawUrl);
    final uri = Uri.tryParse(fullUrl);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo abrir el enlace: $fullUrl')),
      );
    }
  }

  Widget _construirVistaPreviaDocumento(
    AppThemeController tema,
    String rawDoc, {
    required String etiquetaVacio,
  }) {
    if (rawDoc.startsWith('data:image/')) {
      final partes = rawDoc.split(',');
      final b64 = partes.length > 1 ? partes[1] : rawDoc;
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 340),
          child: Image.memory(
            base64Decode(b64),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) =>
                const Text('No se pudo renderizar la imagen adjunta.'),
          ),
        ),
      );
    }

    if (rawDoc.startsWith('data:application/pdf')) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tema.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tema.primary.withValues(alpha: 0.2)),
        ),
        child: const Row(
          children: [
            Icon(Icons.picture_as_pdf_outlined, color: Color(0xFFDC2626), size: 24),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Documento PDF adjunto registrado correctamente.',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }

    if (rawDoc.startsWith('http://') ||
        rawDoc.startsWith('https://') ||
        rawDoc.startsWith('/')) {
      final url = _normalizarUrlPublica(rawDoc);
      final esPdf = url.toLowerCase().contains('.pdf');
      if (esPdf) {
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: tema.primary.withValues(alpha: 0.2)),
          ),
          child: SelectableText(
            'Documento PDF disponible en:\n$url',
            style: const TextStyle(fontSize: 12),
          ),
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => SelectableText(
                  'Archivo disponible en:\n$url',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return SelectableText(
      rawDoc.isNotEmpty ? rawDoc : etiquetaVacio,
      style: const TextStyle(fontSize: 12.5),
    );
  }

  void _abrirModalResumenPago(BuildContext context, Map pago) {
    final tema = AppThemeController.instance;
    final fecha = fmtFechaDdMmYyyy((pago['fecha'] ?? '').toString());
    final concepto = (pago['concepto'] ?? 'Pago realizado').toString();
    final medico = (pago['medico_nombre'] ?? pago['especialista'] ?? '').toString().trim();
    final metodo = (pago['metodo_pago'] ?? '').toString().trim();
    final banco = (pago['banco_destino'] ?? '').toString().trim();
    final referencia = (pago['referencia'] ?? '').toString().trim();
    final cuotaNum = pago['cuota_numero'];
    final totalCuotas = pago['total_cuotas'];
    final montoUsd = double.tryParse((pago['debe'] ?? pago['haber'] ?? '0').toString()) ?? 0.0;
    final montoBs =
        double.tryParse((pago['debe_bs'] ?? '0').toString()) ?? (montoUsd * tasaBcv);
    final adjunto = _extraerAdjunto(pago);
    final facturaUrl = _extraerFacturaUrl(pago);
    final numeroFactura =
        (pago['numero_factura'] ?? pago['factura_numero'] ?? '').toString().trim();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.receipt_long_outlined, color: tema.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Resumen del Pago y Comprobante',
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
                if (medico.isNotEmpty) ...[
                  Text('Especialista / Consultorio: $medico',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                  const SizedBox(height: 3),
                ],
                Text('Concepto: $concepto',
                    style: TextStyle(fontSize: 12.5, color: tema.textSecondary)),
                const SizedBox(height: 3),
                Text(
                  'Fecha de operación: $fecha${cuotaNum != null ? ' · Cuota $cuotaNum${totalCuotas != null ? '/$totalCuotas' : ''}' : ''}',
                  style: TextStyle(fontSize: 12, color: tema.textSecondary),
                ),
                if (metodo.isNotEmpty || referencia.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    '${metodo.isNotEmpty ? 'Método: $metodo' : ''}${banco.isNotEmpty ? ' ($banco)' : ''}${referencia.isNotEmpty ? ' · Ref: $referencia' : ''}',
                    style: TextStyle(fontSize: 12, color: tema.textSecondary),
                  ),
                ],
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
                          Text('Monto Pagado (USD)',
                              style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                          Text('\$${montoUsd.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0D9488))),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Equivalente (Bs)',
                              style: TextStyle(fontSize: 11, color: tema.textSecondary)),
                          Text('Bs. ${montoBs.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0284C7))),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD1FAE5),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Aprobado',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF065F46),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_tieneFactura(pago)) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF93C5FD)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.picture_as_pdf_outlined,
                            color: Color(0xFF1D4ED8), size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Factura Fiscal / Recibo Emitido',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1E3A8A),
                                ),
                              ),
                              if (numeroFactura.isNotEmpty)
                                Text(
                                  'N° Factura: $numeroFactura',
                                  style: const TextStyle(
                                      fontSize: 12, color: Color(0xFF1E40AF)),
                                ),
                            ],
                          ),
                        ),
                        if (facturaUrl != null)
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1D4ED8),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                            ),
                            onPressed: () => _abrirEnlaceExterno(context, facturaUrl),
                            icon: const Icon(Icons.open_in_new, size: 15),
                            label: const Text('Ver Factura PDF',
                                style: TextStyle(fontSize: 12)),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  'Comprobante / Adjunto del Pago',
                  style: TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
                const SizedBox(height: 8),
                if (adjunto != null) ...[
                  _construirVistaPreviaDocumento(
                    tema,
                    adjunto,
                    etiquetaVacio: 'Comprobante adjunto.',
                  ),
                  if (adjunto.startsWith('http://') ||
                      adjunto.startsWith('https://') ||
                      adjunto.startsWith('/')) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: () => _abrirEnlaceExterno(context, adjunto),
                        icon: const Icon(Icons.open_in_new, size: 15),
                        label: const Text('Abrir en pestaña nueva',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ] else
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: tema.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
                    ),
                    child: Text(
                      'Este pago no tiene archivo de capture adjunto.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                    ),
                  ),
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

  Widget _construirAccionesFilaPago(
    BuildContext context,
    AppThemeController tema,
    Map p,
  ) {
    final adjunto = _extraerAdjunto(p);
    final facturaUrl = _extraerFacturaUrl(p);
    final conFactura = _tieneFactura(p);
    final numeroFactura =
        (p['numero_factura'] ?? p['factura_numero'] ?? '').toString().trim();

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: tema.primary,
            side: BorderSide(color: tema.primary.withValues(alpha: 0.45)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          onPressed: () => _abrirModalResumenPago(context, p),
          icon: Icon(
            adjunto != null ? Icons.attachment_outlined : Icons.receipt_long_outlined,
            size: 15,
          ),
          label: Text(
            adjunto != null ? 'Resumen / Adjunto' : 'Ver Resumen',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        if (conFactura)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1D4ED8),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            onPressed: () {
              if (facturaUrl != null) {
                _abrirEnlaceExterno(context, facturaUrl);
              } else {
                _abrirModalResumenPago(context, p);
              }
            },
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 15),
            label: Text(
              numeroFactura.isNotEmpty ? 'Factura #$numeroFactura' : 'Ver Factura',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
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
                    dataRowMinHeight: 56,
                    dataRowMaxHeight: 78,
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
                          label: Text('Comprobante / Factura',
                              style: TextStyle(fontWeight: FontWeight.bold))),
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

                        return DataRow(
                          cells: [
                            DataCell(Text(fecha)),
                            DataCell(
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 340),
                                child: Text(concepto),
                              ),
                            ),
                            DataCell(Text('\$${montoUsd.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    color: Color(0xFF0D9488), fontWeight: FontWeight.bold))),
                            DataCell(Text('Bs. ${montoBs.toStringAsFixed(2)}')),
                            DataCell(_construirAccionesFilaPago(context, tema, p)),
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

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tema.primary.withValues(alpha: 0.15)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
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
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                                color: tema.textPrimary)),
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
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: _construirAccionesFilaPago(context, tema, p),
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