import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme_service.dart';
import 'finanzas_helpers.dart';

class LibroDiarioMedicoView extends StatelessWidget {
  final AppThemeController tema;
  final bool esMovil;
  final List registros;
  final double tasaBcv;

  final double totDebeUsd;
  final double totHaberUsd;
  final double totSaldoUsd;
  final double totDebeBs;
  final double totHaberBs;
  final double totSaldoBs;

  // Formulario de egresos
  final TextEditingController conceptoEgresoCtrl;
  final TextEditingController montoEgresoCtrl;
  final String monedaEgreso;
  final ValueChanged<String> onMonedaEgresoChanged;
  final VoidCallback onMontoEgresoChanged;
  final bool guardandoEgreso;
  final VoidCallback onRegistrarEgreso;
  final double montoEgresoInput;
  final String equivEgresoTexto;

  // Selección y acciones en tabla
  final List egresosSeleccionados;
  final void Function(int id, bool checked) onToggleEgresoSeleccionado;
  final VoidCallback onEliminarEgresosSeleccionados;
  final Future<void> Function(Map mov) onConfirmarYFacturar;

  // Mapa {cuenta_cobrar_id: saldo_pendiente_usd} para bloquear facturación parcial
  final Map<int, double> saldosCuentasPorCobrar;

  const LibroDiarioMedicoView({
    super.key,
    required this.tema,
    required this.esMovil,
    required this.registros,
    required this.tasaBcv,
    required this.totDebeUsd,
    required this.totHaberUsd,
    required this.totSaldoUsd,
    required this.totDebeBs,
    required this.totHaberBs,
    required this.totSaldoBs,
    required this.conceptoEgresoCtrl,
    required this.montoEgresoCtrl,
    required this.monedaEgreso,
    required this.onMonedaEgresoChanged,
    required this.onMontoEgresoChanged,
    required this.guardandoEgreso,
    required this.onRegistrarEgreso,
    required this.montoEgresoInput,
    required this.equivEgresoTexto,
    required this.egresosSeleccionados,
    required this.onToggleEgresoSeleccionado,
    required this.onEliminarEgresosSeleccionados,
    required this.onConfirmarYFacturar,
    this.saldosCuentasPorCobrar = const {},
  });

  Future<void> _abrirPdfExterno(String pdfUrl) async {
    final uri = Uri.tryParse(pdfUrl);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  // Filtra asientos contables reales (excluye presupuestos pendientes en $0.00 y respaldos internos sin monto)
  List get _registrosContables {
    return registros.where((raw) {
      if (raw is! Map) return false;
      final debe = double.tryParse((raw['debe'] ?? raw['debe_usd'] ?? '0').toString()) ?? 0.0;
      final haber = double.tryParse((raw['haber'] ?? raw['haber_usd'] ?? '0').toString()) ?? 0.0;
      if (debe <= 0 && haber <= 0) return false;

      final concepto = (raw['concepto'] ?? raw['descripcion'] ?? '').toString().toLowerCase();
      if (concepto.startsWith('[cxp]') || concepto.startsWith('[cxc]')) {
        return false;
      }
      return true;
    }).toList();
  }

  double _resolverSaldoPendienteCxc(Map r, int cuentaCobrarId) {
    // 1. Campos devueltos directamente por FinanzaServicioController::listarFinanzas
    final rawSaldo = r['cxc_saldo_usd'] ??
        r['saldo_pendiente_cxc'] ??
        r['saldo_pendiente_usd'] ??
        r['saldo_cuenta'];
    if (rawSaldo != null && rawSaldo.toString().trim().isNotEmpty) {
      return double.tryParse(rawSaldo.toString()) ?? 0.0;
    }
    // 2. Mapa de Cuentas por Cobrar cargado en FinanzasMedicoTab
    if (saldosCuentasPorCobrar.containsKey(cuentaCobrarId)) {
      return saldosCuentasPorCobrar[cuentaCobrarId] ?? 0.0;
    }
    return 0.0;
  }

  ({
    bool esFinanciado,
    int cuentaCobrarId,
    double saldoPendiente,
    int cuotasPagadas,
    int cantidadCuotas,
    bool puedeFacturar,
  }) _obtenerInfoFinanciamiento(Map r) {
    final concepto = (r['concepto'] ?? '').toString();
    final debe = double.tryParse((r['debe'] ?? '0').toString()) ?? 0.0;
    final haber = double.tryParse((r['haber'] ?? '0').toString()) ?? 0.0;
    final esEgreso = concepto.contains('[EGRESO]') || haber > 0;
    final estaFacturado = (int.tryParse((r['facturado'] ?? '0').toString()) ?? 0) == 1;

    final cuentaCobrarId = int.tryParse(
          (r['cuenta_cobrar_id'] ?? r['cuenta_por_cobrar_id'] ?? r['cuenta_id'] ?? '0').toString(),
        ) ??
        0;

    if (esEgreso || debe <= 0 || cuentaCobrarId <= 0) {
      return (
        esFinanciado: false,
        cuentaCobrarId: 0,
        saldoPendiente: 0.0,
        cuotasPagadas: 1,
        cantidadCuotas: 1,
        puedeFacturar: !esEgreso && debe > 0 && !estaFacturado,
      );
    }

    final saldo = _resolverSaldoPendienteCxc(r, cuentaCobrarId);
    final cuotasTot = int.tryParse((r['cxc_cantidad_cuotas'] ?? '1').toString()) ?? 1;
    final cuotasPag = int.tryParse((r['cxc_cuotas_pagadas'] ?? '0').toString()) ?? 0;

    final flagBackend = r['puede_facturar'];
    final habilitado = flagBackend != null
        ? (int.tryParse(flagBackend.toString()) ?? 0) == 1
        : (saldo <= 0.009 && cuotasPag >= cuotasTot);

    return (
      esFinanciado: true,
      cuentaCobrarId: cuentaCobrarId,
      saldoPendiente: saldo > 0.009 ? saldo : 0.0,
      cuotasPagadas: cuotasPag,
      cantidadCuotas: cuotasTot > 0 ? cuotasTot : 1,
      puedeFacturar: !estaFacturado && habilitado,
    );
  }

  @override
  Widget build(BuildContext context) {
    final asientos = _registrosContables;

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
                  titulo: 'TOTAL INGRESOS (DEBE)',
                  usd: totDebeUsd,
                  bs: totDebeBs,
                  color: const Color(0xFF0D9488),
                ),
                FinanzasHelpers.kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'TOTAL EGRESOS (HABER)',
                  usd: totHaberUsd,
                  bs: totHaberBs,
                  color: const Color(0xFFEF4444),
                ),
                FinanzasHelpers.kpiCard(
                  tema,
                  ancho: ancho,
                  titulo: 'BALANCE / SALDO NETO',
                  usd: totSaldoUsd,
                  bs: totSaldoBs,
                  color: const Color(0xFF0284C7),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Registro de Salida de Dinero / Gastos Operativos (Egresos)',
                style:
                    TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
              const Divider(height: 22),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  SizedBox(
                    width: esMovil ? double.infinity : 320,
                    child: TextField(
                      controller: conceptoEgresoCtrl,
                      decoration: InputDecoration(
                        labelText: 'Motivo / Concepto del Egreso *',
                        hintText: 'Ej: Pago de alquiler, insumos médicos...',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: esMovil ? 150 : 160,
                    child: TextField(
                      controller: montoEgresoCtrl,
                      onChanged: (_) => onMontoEgresoChanged(),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Monto *',
                        hintText: '0.00',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: esMovil ? 170 : 185,
                    child: DropdownButtonFormField<String>(
                      value: monedaEgreso,
                      decoration: InputDecoration(
                        labelText: 'Moneda *',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'USD', child: Text('Dólares (\$ USD)')),
                        DropdownMenuItem(value: 'BS', child: Text('Bolívares (Bs)')),
                      ],
                      onChanged: (v) {
                        if (v != null) onMonedaEgresoChanged(v);
                      },
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEF4444),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: guardandoEgreso ? null : onRegistrarEgreso,
                    icon: const Icon(Icons.remove_circle_outline, size: 18),
                    label: Text(guardandoEgreso ? 'Guardando...' : 'Guardar Egreso',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              if (montoEgresoInput > 0) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.green.shade300),
                  ),
                  child: Text(
                    'Equivalente estimado: $equivEgresoTexto',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade900),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (egresosSeleccionados.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: onEliminarEgresosSeleccionados,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: Text(
                  'Eliminar egresos seleccionados (${egresosSeleccionados.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
        if (asientos.isEmpty)
          FinanzasHelpers.emptyBox(
              tema, 'No se encontraron asientos en el Libro Diario para este periodo.')
        else if (!esMovil)
          _construirTablaContableDesktop(asientos)
        else
          _construirTarjetasContablesMovil(asientos),
      ],
    );
  }

  Widget _construirAccionFila(Map r) {
    final id = int.tryParse((r['id'] ?? '0').toString()) ?? 0;
    final concepto = (r['concepto'] ?? '').toString();
    final debe = double.tryParse((r['debe'] ?? '0').toString()) ?? 0.0;
    final haber = double.tryParse((r['haber'] ?? '0').toString()) ?? 0.0;
    final esEgreso = concepto.contains('[EGRESO]') || haber > 0;
    final estaFacturado = (int.tryParse((r['facturado'] ?? '0').toString()) ?? 0) == 1;

    if (!esEgreso && debe > 0) {
      if (estaFacturado) {
        final pdfUrl = (r['url_factura_pdf'] ?? '').toString();
        final numFact = (r['numero_factura'] ?? id.toString().padLeft(6, '0')).toString();
        return Tooltip(
          message: 'Descargar Factura Serie A N° $numFact',
          child: InkWell(
            onTap: () {
              if (pdfUrl.isNotEmpty) {
                _abrirPdfExterno(pdfUrl);
              } else {
                onConfirmarYFacturar(r);
              }
            },
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: const Color(0xFF0D9488),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.download, color: Colors.white, size: 18),
            ),
          ),
        );
      }

      final infoFin = _obtenerInfoFinanciamiento(r);

      // Bloqueo para ingresos asociados a un financiamiento (cuenta_cobrar_id > 0)
      if (infoFin.esFinanciado) {
        if (!infoFin.puedeFacturar) {
          return Tooltip(
            message:
                'Cuotas pagadas: ${infoFin.cuotasPagadas}/${infoFin.cantidadCuotas} · Saldo restante: \$${infoFin.saldoPendiente.toStringAsFixed(2)} USD. Se facturará consolidado al liquidar la última cuota.',
            child: const Checkbox(
              value: false,
              onChanged: null, // Deshabilitado hasta liquidar el plan
            ),
          );
        }

        // Saldo == $0.00 y cuotas completas -> Habilitado para facturar consolidado
        return Tooltip(
          message:
              'Plan liquidado (${infoFin.cuotasPagadas}/${infoFin.cantidadCuotas} cuotas) · Emitir Factura Serie A consolidada por el monto total',
          child: Checkbox(
            value: false,
            activeColor: tema.primary,
            onChanged: (_) => onConfirmarYFacturar(r),
          ),
        );
      }

      // Ingreso de contado normal
      return Tooltip(
        message: 'Marcar para facturar (Factura Serie A)',
        child: Checkbox(
          value: false,
          activeColor: tema.primary,
          onChanged: (_) => onConfirmarYFacturar(r),
        ),
      );
    }

    if (esEgreso && id > 0) {
      return Tooltip(
        message: 'Seleccionar egreso',
        child: Checkbox(
          value: egresosSeleccionados.contains(id),
          activeColor: const Color(0xFFEF4444),
          onChanged: (checked) => onToggleEgresoSeleccionado(id, checked == true),
        ),
      );
    }

    return const Text('-', style: TextStyle(color: Colors.grey));
  }

  Widget _construirDescripcionCelda(Map r, String concepto, bool esEgreso) {
    final estaFacturado = (int.tryParse((r['facturado'] ?? '0').toString()) ?? 0) == 1;
    final infoFin = _obtenerInfoFinanciamiento(r);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          concepto,
          style: TextStyle(
            color: esEgreso ? const Color(0xFFEF4444) : tema.textPrimary,
            fontWeight: esEgreso ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        if (!estaFacturado && infoFin.esFinanciado && !infoFin.puedeFacturar) ...[
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.schedule, size: 12, color: Color(0xFFB45309)),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  'Cuotas ${infoFin.cuotasPagadas}/${infoFin.cantidadCuotas} · Saldo pendiente: \$${infoFin.saldoPendiente.toStringAsFixed(2)} USD',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
        ] else if (!estaFacturado && infoFin.esFinanciado && infoFin.puedeFacturar) ...[
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle_outline, size: 12, color: Color(0xFF0D9488)),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  'Plan liquidado (${infoFin.cuotasPagadas}/${infoFin.cantidadCuotas}) · Listo para factura consolidada',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0D9488),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _construirTablaContableDesktop(List asientos) {
    return Container(
      width: double.infinity,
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
                dataRowMinHeight: 54,
                dataRowMaxHeight: 78,
                headingRowColor: WidgetStateProperty.all(tema.background),
                columns: const [
                  DataColumn(label: Text('Acción', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Fecha', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      label: Text('Concepto / Descripción',
                          style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      numeric: true,
                      label: Text('Debe (\$)', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      numeric: true,
                      label: Text('Haber (\$)', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      numeric: true,
                      label: Text('Saldo (\$)', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      numeric: true,
                      label: Text('Debe (Bs)', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      numeric: true,
                      label: Text('Haber (Bs)', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(
                      numeric: true,
                      label: Text('Saldo (Bs)', style: TextStyle(fontWeight: FontWeight.bold))),
                ],
                rows: [
                  ...asientos.map((raw) {
                    final r = Map.from(raw as Map);
                    final concepto = (r['concepto'] ?? '').toString();
                    final debe = double.tryParse((r['debe'] ?? '0').toString()) ?? 0.0;
                    final haber = double.tryParse((r['haber'] ?? '0').toString()) ?? 0.0;
                    final saldo =
                        double.tryParse((r['saldo'] ?? (debe - haber).toString()).toString()) ??
                            (debe - haber);
                    final debeBs =
                        double.tryParse((r['debe_bs'] ?? '0').toString()) ?? (debe * tasaBcv);
                    final haberBs =
                        double.tryParse((r['haber_bs'] ?? '0').toString()) ?? (haber * tasaBcv);
                    final saldoBs = double.tryParse(
                            (r['saldo_bs'] ?? (debeBs - haberBs).toString()).toString()) ??
                        (debeBs - haberBs);
                    final esEgreso = concepto.contains('[EGRESO]') || haber > 0;

                    return DataRow(
                      cells: [
                        DataCell(_construirAccionFila(r)),
                        DataCell(
                            Text(FinanzasHelpers.fmtFechaDdMmYyyy((r['fecha'] ?? '').toString()))),
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 280),
                            child: _construirDescripcionCelda(r, concepto, esEgreso),
                          ),
                        ),
                        DataCell(Text('\$${debe.toStringAsFixed(2)}',
                            style: const TextStyle(color: Color(0xFF0D9488)))),
                        DataCell(Text('\$${haber.toStringAsFixed(2)}',
                            style: const TextStyle(color: Color(0xFFEF4444)))),
                        DataCell(Text('\$${saldo.toStringAsFixed(2)}',
                            style: const TextStyle(fontWeight: FontWeight.bold))),
                        DataCell(Text('Bs. ${debeBs.toStringAsFixed(2)}')),
                        DataCell(Text('Bs. ${haberBs.toStringAsFixed(2)}')),
                        DataCell(Text('Bs. ${saldoBs.toStringAsFixed(2)}',
                            style: const TextStyle(fontWeight: FontWeight.bold))),
                      ],
                    );
                  }),
                  DataRow(
                    color: WidgetStateProperty.all(Colors.blueGrey.shade100),
                    cells: [
                      const DataCell(Text('')),
                      const DataCell(Text('')),
                      const DataCell(
                          Text('TOTALES GENERALES:', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataCell(Text('\$${totDebeUsd.toStringAsFixed(2)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, color: Color(0xFF0D9488)))),
                      DataCell(Text('\$${totHaberUsd.toStringAsFixed(2)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, color: Color(0xFFEF4444)))),
                      DataCell(Text('\$${totSaldoUsd.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.bold))),
                      DataCell(Text('Bs. ${totDebeBs.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.bold))),
                      DataCell(Text('Bs. ${totHaberBs.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.bold))),
                      DataCell(Text('Bs. ${totSaldoBs.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.bold))),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _construirTarjetasContablesMovil(List asientos) {
    return Column(
      children: asientos.map((raw) {
        final r = Map.from(raw as Map);
        final concepto = (r['concepto'] ?? '').toString();
        final debe = double.tryParse((r['debe'] ?? '0').toString()) ?? 0.0;
        final haber = double.tryParse((r['haber'] ?? '0').toString()) ?? 0.0;
        final saldo = debe - haber;
        final debeBs = double.tryParse((r['debe_bs'] ?? '0').toString()) ?? (debe * tasaBcv);
        final haberBs = double.tryParse((r['haber_bs'] ?? '0').toString()) ?? (haber * tasaBcv);
        final saldoBs = debeBs - haberBs;
        final esEgreso = concepto.contains('[EGRESO]') || haber > 0;
        final estaFacturado = (int.tryParse((r['facturado'] ?? '0').toString()) ?? 0) == 1;
        final infoFin = _obtenerInfoFinanciamiento(r);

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
                  Text(FinanzasHelpers.fmtFechaDdMmYyyy((r['fecha'] ?? '').toString()),
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: tema.textSecondary)),
                  _construirAccionFila(r),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                concepto,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: esEgreso ? const Color(0xFFEF4444) : tema.textPrimary,
                ),
              ),
              if (!estaFacturado && infoFin.esFinanciado && !infoFin.puedeFacturar) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.schedule, size: 13, color: Color(0xFFB45309)),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Cuotas ${infoFin.cuotasPagadas}/${infoFin.cantidadCuotas} · Saldo pendiente: \$${infoFin.saldoPendiente.toStringAsFixed(2)} USD',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else if (!estaFacturado && infoFin.esFinanciado && infoFin.puedeFacturar) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.check_circle_outline, size: 13, color: Color(0xFF0D9488)),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Plan liquidado (${infoFin.cuotasPagadas}/${infoFin.cantidadCuotas}) · Listo para factura consolidada',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0D9488),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Debe: \$${debe.toStringAsFixed(2)} (Bs. ${debeBs.toStringAsFixed(2)})',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF0D9488))),
                  Text('Haber: \$${haber.toStringAsFixed(2)} (Bs. ${haberBs.toStringAsFixed(2)})',
                      style: const TextStyle(fontSize: 12, color: Color(0xFFEF4444))),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Saldo: \$${saldo.toStringAsFixed(2)}  |  Bs. ${saldoBs.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}