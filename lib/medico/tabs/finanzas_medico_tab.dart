import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';
import '../formularios/presupuesto_form.dart';
import 'finanzas/presupuestos_medico_view.dart';
import 'finanzas/finanzas_helpers.dart';
import 'finanzas/finanzas_modales_dialog.dart';
import 'finanzas/libro_diario_medico_view.dart';
import 'finanzas/cuentas_por_pagar_medico_view.dart';
import 'finanzas/cuentas_por_cobrar_medico_view.dart';
import 'finanzas/pagos_medico_view.dart';

class FinanzasMedicoTab extends StatefulWidget {
  final Map usuario;
  final bool abrirPresupuestoInicial;
  final VoidCallback? onTasaActualizada;

  const FinanzasMedicoTab({
    super.key,
    required this.usuario,
    this.abrirPresupuestoInicial = false,
    this.onTasaActualizada,
  });

  @override
  State<FinanzasMedicoTab> createState() => _FinanzasMedicoTabState();
}

class _FinanzasMedicoTabState extends State<FinanzasMedicoTab> {
  bool _cargando = true;
  bool _sincronizandoBcv = false;
  bool _guardandoEgreso = false;
  bool _guardandoCxp = false;
  bool _modoPresupuesto = false;

  // Secciones: 'libro_diario', 'cuentas_por_pagar', 'cuentas_por_cobrar', 'pagos', 'presupuestos'
  String _seccionActiva = 'libro_diario';

  var _movimientos = [];
  var _cuentasPorCobrar = [];
  var _cuentasPorPagar = [];
  var _presupuestos = [];
  var _pacientes = [];
  var _servicios = [];
  double _tasaBcv = 1.0;
  String _ultimaActBcv = '';

  // Formulario Egresos (Libro Diario)
  final _conceptoEgresoCtrl = TextEditingController();
  final _montoEgresoCtrl = TextEditingController();
  String _monedaEgreso = 'USD';
  final _egresosSeleccionados = [];

  // Formulario Nueva Cuenta por Pagar (Médico)
  final _proveedorCxpCtrl = TextEditingController();
  final _descripcionCxpCtrl = TextEditingController();
  final _montoCxpCtrl = TextEditingController();
  DateTime _vencimientoCxp = DateTime.now().add(const Duration(days: 7));

  // Filtros globales
  String _filtroPeriodo = 'todos';
  DateTime _fechaDia = DateTime.now();
  String _mesSeleccionado =
      '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}';
  DateTime _fechaInicio = DateTime.now();
  DateTime _fechaFin = DateTime.now();
  final _buscadorCtrl = TextEditingController();

  int get _medicoId {
    final uid = int.tryParse((widget.usuario['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((widget.usuario['id'] ?? '0').toString()) ?? 0;
  }

  Map<int, double> get _saldosCuentasPorCobrar {
    final mapa = <int, double>{};
    for (final raw in _cuentasPorCobrar) {
      if (raw is! Map) continue;
      final cuenta = Map.from(raw);
      final id = int.tryParse((cuenta['id'] ?? cuenta['cuenta_id'] ?? '0').toString()) ?? 0;
      if (id <= 0) continue;

      final vals = FinanzasHelpers.extraerValoresCuenta(
        cuenta,
        movimientos: _movimientos,
        pacientes: _pacientes,
        tasaBcv: _tasaBcv,
      );
      final saldo = (vals['saldo_usd'] as num?)?.toDouble() ?? 0.0;
      mapa[id] = saldo;
    }
    return mapa;
  }

  @override
  void initState() {
    super.initState();
    _modoPresupuesto = widget.abrirPresupuestoInicial;
    if (_modoPresupuesto) {
      _seccionActiva = 'presupuestos';
    }
    _cargarTodo();
  }

  @override
  void dispose() {
    _conceptoEgresoCtrl.dispose();
    _montoEgresoCtrl.dispose();
    _proveedorCxpCtrl.dispose();
    _descripcionCxpCtrl.dispose();
    _montoCxpCtrl.dispose();
    _buscadorCtrl.dispose();
    super.dispose();
  }

  Future<void> _abrirPdfExterno(String pdfUrl) async {
    final uri = Uri.tryParse(pdfUrl);
    if (uri == null) return;
    final lanzado = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!lanzado && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('No se pudo abrir el PDF de la factura.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future _cargarCuentasPorCobrarFallback() async {
    try {
      final uri = Uri.parse('${ApiService.baseUrl}/finanzas/cuentas-por-cobrar')
          .replace(queryParameters: {'medico_id': _medicoId.toString()});
      final resp = await http.get(uri);
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map) return decoded;
      }
    } catch (_) {}

    try {
      final res = await ApiService.obtenerCuentasPorCobrarMedico(medicoId: _medicoId);
      if (res is Map) return res;
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al cargar cuentas por cobrar: $e'};
    }
    return {'status': 'error', 'mensaje': 'Error al cargar cuentas por cobrar'};
  }

  Future _cargarCuentasPorPagarFallback() async {
    try {
      final uri = Uri.parse('${ApiService.baseUrl}/finanzas/cuentas-por-pagar')
          .replace(queryParameters: {'medico_id': _medicoId.toString()});
      final resp = await http.get(uri);
      if (resp.statusCode == 200) {
        return jsonDecode(resp.body);
      }
    } catch (_) {}
    return {'status': 'fallback', 'data': []};
  }

  Future _cargarPresupuestosFallback() async {
    try {
      final uri = Uri.parse('${ApiService.baseUrl}/presupuestos')
          .replace(queryParameters: {'medico_id': _medicoId.toString()});
      final resp = await http.get(uri);
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map) return decoded;
        if (decoded is List) return {'status': 'success', 'data': decoded};
      }
    } catch (_) {}
    return {'status': 'fallback', 'data': []};
  }

  Future<void> _cargarTodo() async {
    setState(() => _cargando = true);
    final results = await Future.wait([
      ApiService.obtenerFinanzasMedico(medicoId: _medicoId),
      ApiService.obtenerTasaBcvActual(),
      ApiService.obtenerPacientesMedico(medicoId: _medicoId, limit: 'todos'),
      ApiService.obtenerServiciosMedico(_medicoId),
      _cargarCuentasPorCobrarFallback(),
      _cargarCuentasPorPagarFallback(),
      _cargarPresupuestosFallback(),
    ]);

    if (!mounted) return;

    final resFin = results[0];
    final resTasa = results[1];
    final resPac = results[2];
    final resServ = results[3];
    final resCxc = results[4];
    final resCxp = results[5];
    final resPres = results[6];

    if (resFin is Map && resFin['status'] == 'success') {
      _movimientos = resFin['data'] is Iterable ? List.from(resFin['data']) : [];
    }

    if (resTasa is Map && resTasa['status'] == 'success' && resTasa['data'] is Map) {
      final val = double.tryParse((resTasa['data']['tasa_usd'] ?? '1').toString()) ?? 1.0;
      if (val > 0) _tasaBcv = val;
      _ultimaActBcv = (resTasa['data']['fecha'] ?? '').toString();
    }

    if (resPac is Map && resPac['status'] == 'success' && resPac['data'] is Iterable) {
      _pacientes = List.from(resPac['data']);
    }

    if (resServ is Map && resServ['status'] == 'success' && resServ['data'] is Iterable) {
      _servicios = List.from(resServ['data']);
    }

    if (resCxc is Map && resCxc['status'] == 'success') {
      final fuente = resCxc['data'] is Iterable
          ? resCxc['data']
          : (resCxc['data'] is Map && resCxc['data']['cuentas'] is Iterable
              ? resCxc['data']['cuentas']
              : []);
      _cuentasPorCobrar = List.from(fuente);
    } else {
      _cuentasPorCobrar = _movimientos.where((raw) {
        if (raw is! Map) return false;
        final concepto = (raw['concepto'] ?? '').toString().toLowerCase();
        final tipo = (raw['tipo_movimiento'] ?? raw['origen'] ?? '').toString().toLowerCase();
        return concepto.contains('financ') ||
            concepto.contains('crédito') ||
            concepto.contains('credito') ||
            tipo.contains('cuenta_por_cobrar') ||
            tipo.contains('financiamiento');
      }).toList();
    }

    if (resCxp is Map && resCxp['status'] == 'success') {
      final fuenteCxp = resCxp['data'] is Iterable
          ? resCxp['data']
          : (resCxp['cuentas'] is Iterable ? resCxp['cuentas'] : []);
      _cuentasPorPagar = List.from(fuenteCxp);
    } else {
      _cuentasPorPagar = _movimientos.where((raw) {
        if (raw is! Map) return false;
        final concepto = (raw['concepto'] ?? '').toString().toLowerCase();
        return concepto.contains('[cxp]') || concepto.contains('cuenta por pagar');
      }).toList();
    }

    bool cargadosDesdeApiPres = false;
    if (resPres is Map && (resPres['status'] == 'success' || resPres['ok'] == true)) {
      final rawData = resPres['data'];
      final fuentePres = rawData is Iterable
          ? rawData
          : (rawData is Map && rawData['presupuestos'] is Iterable
              ? rawData['presupuestos']
              : (resPres['presupuestos'] is Iterable ? resPres['presupuestos'] : const []));
      _presupuestos = List.from(fuentePres);
      cargadosDesdeApiPres = true;
    }

    if (!cargadosDesdeApiPres) {
      _presupuestos = _movimientos.where((raw) {
        if (raw is! Map) return false;
        final concepto = (raw['concepto'] ?? '').toString().toLowerCase();
        return concepto.contains('presupuesto');
      }).toList();
    }

    _egresosSeleccionados.clear();
    setState(() => _cargando = false);
  }

  int get _totalReportesPorVerificar {
    int total = 0;
    for (final raw in _cuentasPorCobrar) {
      if (raw is Map) {
        total += FinanzasHelpers.contarPorVerificarCuenta(Map.from(raw));
      }
    }
    return total;
  }

  Future<void> _registrarCuentaPorPagar() async {
    final proveedor = _proveedorCxpCtrl.text.trim();
    final desc = _descripcionCxpCtrl.text.trim();
    final monto = double.tryParse(_montoCxpCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;

    if (proveedor.isEmpty || desc.isEmpty || monto <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Complete proveedor, descripción y monto válido en USD.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    setState(() => _guardandoCxp = true);
    final payload = {
      'medico_id': _medicoId,
      'proveedor': proveedor,
      'descripcion': desc,
      'monto_total_usd': monto,
      'saldo_pendiente_usd': monto,
      'fecha_credito': FinanzasHelpers.fmtFechaIso(DateTime.now()),
      'fecha_vencimiento': FinanzasHelpers.fmtFechaIso(_vencimientoCxp),
      'tasa_bcv': _tasaBcv,
    };

    dynamic res;
    try {
      final resp = await http.post(
        Uri.parse('${ApiService.baseUrl}/finanzas/cuentas-por-pagar'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      if (resp.statusCode == 200) {
        res = jsonDecode(resp.body);
      }
    } catch (_) {}

    if (res is! Map || (res['status'] != 'success' && res['ok'] != true)) {
      res = await ApiService.registrarMovimientoFinanciero({
        'medico_id': _medicoId,
        'concepto':
            '[CXP] $proveedor - $desc (Vence: ${FinanzasHelpers.fmtFechaDdMmYyyy(FinanzasHelpers.fmtFechaIso(_vencimientoCxp))})',
        'debe': 0.0,
        'haber': 0.0,
        'debe_bs': 0.0,
        'haber_bs': 0.0,
        'monto_total_usd': monto,
        'saldo_pendiente_usd': monto,
        'fecha': FinanzasHelpers.fmtFechaIso(DateTime.now()),
        'fecha_vencimiento': FinanzasHelpers.fmtFechaIso(_vencimientoCxp),
      });
    }

    if (!mounted) return;
    setState(() => _guardandoCxp = false);

    if (res is Map && (res['status'] == 'success' || res['ok'] == true)) {
      _proveedorCxpCtrl.clear();
      _descripcionCxpCtrl.clear();
      _montoCxpCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cuenta por pagar registrada exitosamente.'),
          backgroundColor: Color(0xFF0D9488),
        ),
      );
      await _cargarTodo();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('No se pudo registrar la cuenta por pagar.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _sincronizarTasaAutomatica() async {
    setState(() => _sincronizandoBcv = true);
    final res = await ApiService.sincronizarTasaBcv();
    if (!mounted) return;
    setState(() => _sincronizandoBcv = false);

    if (res is Map && res['status'] == 'success') {
      final nuevaTasa = double.tryParse((res['tasa_usd'] ?? '0').toString()) ?? 0.0;
      if (nuevaTasa > 0) {
        setState(() => _tasaBcv = nuevaTasa);
      }
      widget.onTasaActualizada?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tasa BCV actualizada: Bs. ${_tasaBcv.toStringAsFixed(4)} / USD'),
          backgroundColor: AppThemeController.instance.primary,
        ),
      );
    }
  }

  void _abrirDialogoTasaManual() {
    final tema = AppThemeController.instance;
    final ctrl = TextEditingController(text: _tasaBcv.toStringAsFixed(4));

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Actualizar Tasa BCV Manualmente',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Valor del Dólar (Bs.)',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: tema.primary, foregroundColor: Colors.white),
            onPressed: () async {
              final val = double.tryParse(ctrl.text.trim().replaceAll(',', '.')) ?? 0.0;
              if (val <= 0) return;
              Navigator.pop(ctx);
              final res = await ApiService.guardarTasaBcvManual(val);
              if (!mounted) return;
              if (res is Map && res['status'] == 'success') {
                setState(() => _tasaBcv = val);
                widget.onTasaActualizada?.call();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: const Text('Tasa BCV guardada.'), backgroundColor: tema.primary),
                );
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  Future<void> _registrarEgreso() async {
    final concepto = _conceptoEgresoCtrl.text.trim();
    final monto = double.tryParse(_montoEgresoCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    if (concepto.isEmpty || monto <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Ingrese un motivo y un monto válido para el egreso.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    setState(() => _guardandoEgreso = true);
    try {
      final resp = await http.post(
        Uri.parse('${ApiService.baseUrl}/finanzas/egreso'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'medico_id': _medicoId,
          'concepto': concepto,
          'monto': monto,
          'moneda': _monedaEgreso,
        }),
      );
      final data = jsonDecode(resp.body);
      if (!mounted) return;
      setState(() => _guardandoEgreso = false);

      if (data is Map && data['status'] == 'success') {
        _conceptoEgresoCtrl.clear();
        _montoEgresoCtrl.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['mensaje'] ?? 'Egreso registrado exitosamente.'),
            backgroundColor: Colors.green.shade700,
          ),
        );
        await _cargarTodo();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text((data is Map ? data['mensaje'] : null) ?? 'No se pudo registrar el egreso.'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardandoEgreso = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error de conexión: $e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _eliminarEgresosSeleccionados() async {
    if (_egresosSeleccionados.isEmpty) return;

    final confirmar = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text('Eliminar Egresos Seleccionados',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        content: Text(
            '¿Está seguro de que desea eliminar los ${_egresosSeleccionados.length} egreso(s) seleccionados?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      final resp = await http.post(
        Uri.parse('${ApiService.baseUrl}/finanzas/eliminar-egresos'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'medico_id': _medicoId,
          'ids': List.from(_egresosSeleccionados),
        }),
      );
      final data = jsonDecode(resp.body);
      if (!mounted) return;

      if (data is Map && data['status'] == 'success') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['mensaje'] ?? 'Egresos eliminados correctamente.'),
            backgroundColor: Colors.green.shade700,
          ),
        );
        await _cargarTodo();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al eliminar: $e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _confirmarYFacturar(Map mov) async {
    final tema = AppThemeController.instance;
    final cuentaCobrarId = int.tryParse(
          (mov['cuenta_cobrar_id'] ?? mov['cuenta_por_cobrar_id'] ?? mov['cuenta_id'] ?? '0')
              .toString(),
        ) ??
        0;
    final esFinanciadoLiquidado = cuentaCobrarId > 0;

    final confirmar = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          esFinanciadoLiquidado
              ? 'Confirmación de Facturación Consolidada'
              : 'Confirmación de Facturación',
          style: TextStyle(color: tema.primary, fontWeight: FontWeight.bold, fontSize: 18),
        ),
        content: Text(
          esFinanciadoLiquidado
              ? 'Este plan de financiamiento ya está liquidado (\$0.00).\n¿Desea emitir la Factura Serie A oficial por el monto total consolidado del servicio financiado?'
              : '¿Desea facturar esta transacción?\nSe emitirá una Factura Serie A oficial y no podrá volver a facturarse.',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: tema.primary, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, Facturar', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    final finanzaId = int.tryParse((mov['id'] ?? '0').toString()) ?? 0;
    if (finanzaId <= 0) return;

    try {
      final resp = await http.post(
        Uri.parse('${ApiService.baseUrl}/finanzas/facturar'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'finanza_id': finanzaId,
          if (cuentaCobrarId > 0) 'cuenta_cobrar_id': cuentaCobrarId,
          'color_primario': FinanzasHelpers.colorAHex(tema.primary),
        }),
      );
      final data = jsonDecode(resp.body);
      if (!mounted) return;

      if (data is Map && data['status'] == 'success') {
        final pdfUrl = (data['url_factura_pdf'] ?? '').toString();
        if (pdfUrl.isNotEmpty) {
          await _abrirPdfExterno(pdfUrl);
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['mensaje'] ?? 'Factura Serie A generada correctamente.'),
            backgroundColor: tema.primary,
          ),
        );
        await _cargarTodo();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text((data is Map ? data['mensaje'] : null) ?? 'No se pudo generar la factura.'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al facturar: $e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  bool _cumpleFiltroFechaYTexto(Map m, {String? textoExtra}) {
    final q = _buscadorCtrl.text.trim().toLowerCase();
    final diaStr = FinanzasHelpers.fmtFechaIso(_fechaDia);
    final iniStr = FinanzasHelpers.fmtFechaIso(_fechaInicio);
    final finStr = FinanzasHelpers.fmtFechaIso(_fechaFin);

    final fecha = (m['fecha_emision'] ??
            m['fecha_credito'] ??
            m['fecha'] ??
            m['created_at'] ??
            '')
        .toString()
        .trim();
    final soloDia = fecha.split(' ').first.split('T').first;

    if (_filtroPeriodo == 'dia' && soloDia.isNotEmpty && soloDia != diaStr) return false;
    if (_filtroPeriodo == 'mes' && soloDia.isNotEmpty && !soloDia.startsWith(_mesSeleccionado)) {
      return false;
    }
    if (_filtroPeriodo == 'custom' && soloDia.isNotEmpty) {
      if (soloDia.compareTo(iniStr) < 0 || soloDia.compareTo(finStr) > 0) return false;
    }

    if (q.isNotEmpty) {
      final pac = FinanzasHelpers.resolverNombreCliente(m, _pacientes).toLowerCase();
      final prov = (m['proveedor'] ?? m['beneficiario'] ?? '').toString().toLowerCase();
      final numPres = (m['numero_presupuesto'] ?? '').toString().toLowerCase();
      final ced = (m['paciente_cedula'] ?? '').toString().toLowerCase();
      final con = (m['concepto'] ?? m['descripcion'] ?? m['observaciones'] ?? '')
          .toString()
          .toLowerCase();
      final extra = (textoExtra ?? '').toLowerCase();
      if (!pac.contains(q) &&
          !prov.contains(q) &&
          !numPres.contains(q) &&
          !ced.contains(q) &&
          !con.contains(q) &&
          !extra.contains(q)) {
        return false;
      }
    }
    return true;
  }

  Iterable get _registrosFiltrados {
    final lista = [];
    for (final raw in _movimientos) {
      if (raw is! Map) continue;
      final m = Map.from(raw);
      if (_cumpleFiltroFechaYTexto(m)) lista.add(m);
    }
    return lista;
  }

  Iterable get _cuentasPorCobrarFiltradas {
    final lista = [];
    for (final raw in _cuentasPorCobrar) {
      if (raw is! Map) continue;
      final item = Map.from(raw);
      if (_cumpleFiltroFechaYTexto(item)) lista.add(item);
    }
    return lista;
  }

  Iterable get _cuentasPorPagarFiltradas {
    final lista = [];
    for (final raw in _cuentasPorPagar) {
      if (raw is! Map) continue;
      final item = Map.from(raw);
      if (_cumpleFiltroFechaYTexto(item)) lista.add(item);
    }
    return lista;
  }

  Iterable get _pagosFiltrados {
    final lista = [];
    for (final raw in _movimientos) {
      if (raw is! Map) continue;
      final m = Map.from(raw);
      final debe = double.tryParse((m['debe'] ?? '0').toString()) ?? 0.0;
      final haber = double.tryParse((m['haber'] ?? '0').toString()) ?? 0.0;
      if (debe <= 0 && haber <= 0) continue;
      if (_cumpleFiltroFechaYTexto(m)) lista.add(m);
    }
    return lista;
  }

  Iterable get _presupuestosFiltrados {
    final lista = [];
    for (final raw in _presupuestos) {
      if (raw is! Map) continue;
      final item = Map.from(raw);
      if (_cumpleFiltroFechaYTexto(item)) lista.add(item);
    }
    return lista;
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esMovil = MediaQuery.of(context).size.width <= 768;

    if (_modoPresupuesto) {
      return PresupuestoForm(
        medicoId: _medicoId,
        medico: Map.from(widget.usuario),
        pacientes: _pacientes,
        servicios: _servicios,
        tasaBcv: _tasaBcv,
        onVolver: () => setState(() => _modoPresupuesto = false),
        onCargoRegistrado: () async {
          setState(() => _modoPresupuesto = false);
          await _cargarTodo();
        },
      );
    }

    final registros = _registrosFiltrados.toList();
    final cxpLista = _cuentasPorPagarFiltradas.toList();
    final cxcLista = _cuentasPorCobrarFiltradas.toList();
    final pagosLista = _pagosFiltrados.toList();
    final presupuestosLista = _presupuestosFiltrados.toList();
    final totalPorVerificar = _totalReportesPorVerificar;

    double totDebeUsd = 0, totHaberUsd = 0, totSaldoUsd = 0;
    double totDebeBs = 0, totHaberBs = 0, totSaldoBs = 0;
    for (final raw in registros) {
      final r = Map.from(raw as Map);
      final dUsd = double.tryParse((r['debe'] ?? '0').toString()) ?? 0.0;
      final hUsd = double.tryParse((r['haber'] ?? '0').toString()) ?? 0.0;
      final dBs = double.tryParse((r['debe_bs'] ?? '0').toString()) ?? (dUsd * _tasaBcv);
      final hBs = double.tryParse((r['haber_bs'] ?? '0').toString()) ?? (hUsd * _tasaBcv);
      totDebeUsd += dUsd;
      totHaberUsd += hUsd;
      totSaldoUsd += (dUsd - hUsd);
      totDebeBs += dBs;
      totHaberBs += hBs;
      totSaldoBs += (dBs - hBs);
    }

    double cxcTotalFinancUsd = 0, cxcTotalAbonosUsd = 0, cxcSaldoUsd = 0;
    for (final raw in cxcLista) {
      final vals = FinanzasHelpers.extraerValoresCuenta(
        Map.from(raw as Map),
        movimientos: _movimientos,
        pacientes: _pacientes,
        tasaBcv: _tasaBcv,
      );
      cxcTotalFinancUsd += (vals['total_usd'] as num?)?.toDouble() ?? 0.0;
      cxcTotalAbonosUsd += (vals['abonos_usd'] as num?)?.toDouble() ?? 0.0;
      cxcSaldoUsd += (vals['saldo_usd'] as num?)?.toDouble() ?? 0.0;
    }

    double cxpTotalUsd = 0, cxpAbonosUsd = 0, cxpSaldoUsd = 0;
    for (final raw in cxpLista) {
      final vals = FinanzasHelpers.extraerValoresCuenta(
        Map.from(raw as Map),
        movimientos: _movimientos,
        pacientes: _pacientes,
        tasaBcv: _tasaBcv,
      );
      cxpTotalUsd += (vals['total_usd'] as num?)?.toDouble() ?? 0.0;
      cxpAbonosUsd += (vals['abonos_usd'] as num?)?.toDouble() ?? 0.0;
      cxpSaldoUsd += (vals['saldo_usd'] as num?)?.toDouble() ?? 0.0;
    }

    final montoEgresoInput =
        double.tryParse(_montoEgresoCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    final equivEgresoTexto = _monedaEgreso == 'USD'
        ? 'Bs. ${(montoEgresoInput * _tasaBcv).toStringAsFixed(2)}'
        : '\$${(montoEgresoInput / (_tasaBcv > 0 ? _tasaBcv : 1)).toStringAsFixed(2)} USD';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // CABECERA FINANZAS MÉDICO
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
            spacing: 14,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Control Financiero del Consultorio',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Libro Diario, Cuentas por Pagar, Cuentas por Cobrar, Pagos y Presupuestos.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => setState(() => _modoPresupuesto = true),
                    icon: const Icon(Icons.request_quote_outlined, size: 18),
                    label: const Text('Nuevo Presupuesto'),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: tema.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: tema.borderSoft),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('Tasa BCV Oficial: ',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            Text(
                              'Bs. ${_tasaBcv.toStringAsFixed(4)} / USD',
                              style: TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.bold, color: tema.primary),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: _abrirDialogoTasaManual,
                              child:
                                  Icon(Icons.edit_outlined, size: 15, color: tema.textSecondary),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: _sincronizandoBcv ? null : _sincronizarTasaAutomatica,
                              child: Icon(Icons.sync, size: 15, color: tema.primary),
                            ),
                          ],
                        ),
                        if (_ultimaActBcv.isNotEmpty)
                          Text(
                            'Última actualización: $_ultimaActBcv',
                            style: TextStyle(fontSize: 10, color: tema.textSecondary),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5 PESTAÑAS DE FINANZAS MÉDICO
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            ChoiceChip(
              avatar: const Icon(Icons.menu_book_outlined, size: 16),
              label: Text('Libro Diario (${registros.length})'),
              selected: _seccionActiva == 'libro_diario',
              selectedColor: tema.primary.withValues(alpha: 0.16),
              onSelected: (_) => setState(() => _seccionActiva = 'libro_diario'),
            ),
            ChoiceChip(
              avatar: const Icon(Icons.outbound_outlined, size: 16),
              label: Text('Cuentas por Pagar (${cxpLista.length})'),
              selected: _seccionActiva == 'cuentas_por_pagar',
              selectedColor: tema.primary.withValues(alpha: 0.16),
              onSelected: (_) => setState(() => _seccionActiva = 'cuentas_por_pagar'),
            ),
            ChoiceChip(
              avatar: const Icon(Icons.account_balance_wallet_outlined, size: 16),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Cuentas por Cobrar (${cxcLista.length})'),
                  if (totalPorVerificar > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$totalPorVerificar',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ],
              ),
              selected: _seccionActiva == 'cuentas_por_cobrar',
              selectedColor: tema.primary.withValues(alpha: 0.16),
              onSelected: (_) => setState(() => _seccionActiva = 'cuentas_por_cobrar'),
            ),
            ChoiceChip(
              avatar: const Icon(Icons.payments_outlined, size: 16),
              label: Text('Pagos (${pagosLista.length})'),
              selected: _seccionActiva == 'pagos',
              selectedColor: tema.primary.withValues(alpha: 0.16),
              onSelected: (_) => setState(() => _seccionActiva = 'pagos'),
            ),
            ChoiceChip(
              avatar: const Icon(Icons.request_quote_outlined, size: 16),
              label: Text('Presupuestos (${presupuestosLista.length})'),
              selected: _seccionActiva == 'presupuestos',
              selectedColor: tema.primary.withValues(alpha: 0.16),
              onSelected: (_) => setState(() => _seccionActiva = 'presupuestos'),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // BARRA DE FILTROS GLOBAL
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Filtrar por:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              SizedBox(
                width: 245,
                child: DropdownButtonFormField<String>(
                  value: _filtroPeriodo,
                  isExpanded: true,
                  isDense: true,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'todos',
                      child: Text('Todo el Histórico', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'dia',
                      child: Text('Día Específico', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'mes',
                      child: Text('Mes Actual / Elegir Mes', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'custom',
                      child: Text('Rango Personalizado', overflow: TextOverflow.ellipsis),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _filtroPeriodo = v);
                  },
                ),
              ),
              if (_filtroPeriodo == 'dia')
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _fechaDia,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) setState(() => _fechaDia = picked);
                  },
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(
                      'Fecha: ${FinanzasHelpers.fmtFechaDdMmYyyy(FinanzasHelpers.fmtFechaIso(_fechaDia))}'),
                ),
              if (_filtroPeriodo == 'mes')
                SizedBox(
                  width: 150,
                  child: TextFormField(
                    initialValue: _mesSeleccionado,
                    decoration: InputDecoration(
                      labelText: 'Mes (AAAA-MM)',
                      isDense: true,
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onChanged: (v) {
                      if (v.trim().length >= 7) {
                        setState(() => _mesSeleccionado = v.trim().substring(0, 7));
                      }
                    },
                  ),
                ),
              if (_filtroPeriodo == 'custom') ...[
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _fechaInicio,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) setState(() => _fechaInicio = picked);
                  },
                  icon: const Icon(Icons.date_range, size: 16),
                  label: Text(
                      'Desde: ${FinanzasHelpers.fmtFechaDdMmYyyy(FinanzasHelpers.fmtFechaIso(_fechaInicio))}'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _fechaFin,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) setState(() => _fechaFin = picked);
                  },
                  icon: const Icon(Icons.date_range, size: 16),
                  label: Text(
                      'Hasta: ${FinanzasHelpers.fmtFechaDdMmYyyy(FinanzasHelpers.fmtFechaIso(_fechaFin))}'),
                ),
              ],
              SizedBox(
                width: 245,
                child: TextField(
                  controller: _buscadorCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Buscar cliente, proveedor o N°...',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _cargarTodo,
                icon: const Icon(Icons.refresh, size: 17),
                label: const Text('Actualizar'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        if (_cargando)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: CircularProgressIndicator(color: tema.primary),
            ),
          )
        else if (_seccionActiva == 'libro_diario')
          LibroDiarioMedicoView(
            tema: tema,
            esMovil: esMovil,
            registros: registros,
            tasaBcv: _tasaBcv,
            totDebeUsd: totDebeUsd,
            totHaberUsd: totHaberUsd,
            totSaldoUsd: totSaldoUsd,
            totDebeBs: totDebeBs,
            totHaberBs: totHaberBs,
            totSaldoBs: totSaldoBs,
            conceptoEgresoCtrl: _conceptoEgresoCtrl,
            montoEgresoCtrl: _montoEgresoCtrl,
            monedaEgreso: _monedaEgreso,
            onMonedaEgresoChanged: (v) => setState(() => _monedaEgreso = v),
            onMontoEgresoChanged: () => setState(() {}),
            guardandoEgreso: _guardandoEgreso,
            onRegistrarEgreso: _registrarEgreso,
            montoEgresoInput: montoEgresoInput,
            equivEgresoTexto: equivEgresoTexto,
            egresosSeleccionados: _egresosSeleccionados,
            onToggleEgresoSeleccionado: (id, checked) {
              setState(() {
                if (checked) {
                  if (!_egresosSeleccionados.contains(id)) {
                    _egresosSeleccionados.add(id);
                  }
                } else {
                  _egresosSeleccionados.remove(id);
                }
              });
            },
            onEliminarEgresosSeleccionados: _eliminarEgresosSeleccionados,
            onConfirmarYFacturar: _confirmarYFacturar,
            saldosCuentasPorCobrar: _saldosCuentasPorCobrar,
          )
        else if (_seccionActiva == 'cuentas_por_pagar')
          CuentasPorPagarMedicoView(
            tema: tema,
            esMovil: esMovil,
            cuentas: cxpLista,
            movimientos: _movimientos,
            pacientes: _pacientes,
            tasaBcv: _tasaBcv,
            totCompromisoUsd: cxpTotalUsd,
            totAbonosUsd: cxpAbonosUsd,
            totSaldoUsd: cxpSaldoUsd,
            proveedorCxpCtrl: _proveedorCxpCtrl,
            descripcionCxpCtrl: _descripcionCxpCtrl,
            montoCxpCtrl: _montoCxpCtrl,
            vencimientoCxp: _vencimientoCxp,
            onVencimientoCxpChanged: (picked) => setState(() => _vencimientoCxp = picked),
            guardandoCxp: _guardandoCxp,
            onRegistrarCuentaPorPagar: _registrarCuentaPorPagar,
            onVerPagos: (cuenta) => FinanzasModalesDialog.abrirModalVerPagos(
              context: context,
              cuenta: cuenta,
              medicoId: _medicoId,
              movimientos: _movimientos,
              pacientes: _pacientes,
              tasaBcv: _tasaBcv,
              onRecargarTodo: _cargarTodo,
              esPorPagar: true,
            ),
            onRegistrarPago: (cuenta) => FinanzasModalesDialog.abrirDialogoAbono(
              context: context,
              cuenta: cuenta,
              medicoId: _medicoId,
              movimientos: _movimientos,
              pacientes: _pacientes,
              tasaBcv: _tasaBcv,
              onRecargarTodo: _cargarTodo,
              esPorPagar: true,
            ),
          )
        else if (_seccionActiva == 'cuentas_por_cobrar')
          CuentasPorCobrarMedicoView(
            tema: tema,
            esMovil: esMovil,
            cuentas: cxcLista,
            movimientos: _movimientos,
            pacientes: _pacientes,
            tasaBcv: _tasaBcv,
            totFinancUsd: cxcTotalFinancUsd,
            totAbonosUsd: cxcTotalAbonosUsd,
            totSaldoUsd: cxcSaldoUsd,
            onVerPagos: (cuenta) => FinanzasModalesDialog.abrirModalVerPagos(
              context: context,
              cuenta: cuenta,
              medicoId: _medicoId,
              movimientos: _movimientos,
              pacientes: _pacientes,
              tasaBcv: _tasaBcv,
              onRecargarTodo: _cargarTodo,
              esPorPagar: false,
            ),
            onRegistrarAbono: (cuenta) => FinanzasModalesDialog.abrirDialogoAbono(
              context: context,
              cuenta: cuenta,
              medicoId: _medicoId,
              movimientos: _movimientos,
              pacientes: _pacientes,
              tasaBcv: _tasaBcv,
              onRecargarTodo: _cargarTodo,
              esPorPagar: false,
            ),
          )
        else if (_seccionActiva == 'pagos')
          PagosMedicoView(
            tema: tema,
            esMovil: esMovil,
            pagos: pagosLista,
            tasaBcv: _tasaBcv,
          )
        else
          PresupuestosMedicoView(
            tema: tema,
            esMovil: esMovil,
            presupuestos: presupuestosLista,
            tasaBcv: _tasaBcv,
            medicoId: _medicoId,
            medico: Map.from(widget.usuario),
            pacientes: _pacientes,
            servicios: _servicios,
            onRecargarTodo: _cargarTodo,
          ),
      ],
    );
  }
}