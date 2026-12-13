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
  String _vistaActiva = 'movimientos'; // movimientos | suscripciones
  String _filtroEstatus = 'todos'; // todos | por_verificar | aprobado | rechazado
  final _buscadorCtrl = TextEditingController();

  double _tasaBcv = 1.0;
  double _ingresosTotalesUsd = 0.0;
  double _ingresosMesUsd = 0.0;
  double _porVerificarUsd = 0.0;
  int _suscripcionesActivasCount = 0;
  int _trialsActivosCount = 0;

  List _movimientos = [];
  List _suscripciones = [];
  List _medicos = [];
  List _planes = [];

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

  Future<void> _cargarTodo() async {
    if (!mounted) return;
    setState(() => _cargando = true);

    final resultados = await Future.wait([
      ApiService.obtenerTasaBcvActual(),
      ApiService.obtenerFinanzasMaster(masterId: _masterId),
      ApiService.obtenerSuscripcionesMaster(_masterId),
      ApiService.obtenerUsuariosMaster(masterId: _masterId, rol: 'gm_medico'),
      ApiService.obtenerPlanesMaster(_masterId),
    ]);

    if (!mounted) return;

    final resTasa = resultados[0];
    final resFinanzas = resultados[1];
    final resSusc = resultados[2];
    final resMedicos = resultados[3];
    final resPlanes = resultados[4];

    if (resTasa is Map && resTasa['status'] == 'success' && resTasa['data'] is Map) {
      final val = double.tryParse((resTasa['data']['tasa_usd'] ?? '1').toString()) ?? 1.0;
      if (val > 0) _tasaBcv = val;
    }

    if (resSusc is Map && resSusc['status'] == 'success') {
      final rawS = resSusc['data'] ?? resSusc['suscripciones'] ?? [];
      if (rawS is List) {
        _suscripciones = List.from(rawS);
      }
    }

    if (resMedicos is Map && resMedicos['status'] == 'success') {
      final rawM = resMedicos['data'] ?? resMedicos['usuarios'] ?? [];
      if (rawM is List) {
        _medicos = List.from(rawM);
      }
    }

    if (resPlanes is Map && resPlanes['status'] == 'success') {
      final rawP = resPlanes['data'] ?? resPlanes['planes'] ?? [];
      if (rawP is List) {
        _planes = List.from(rawP);
      }
    }

    if (resFinanzas is Map && resFinanzas['status'] == 'success') {
      final kpis = resFinanzas['kpis'] is Map ? resFinanzas['kpis'] as Map : resFinanzas;
      final rawMov = resFinanzas['data'] ?? resFinanzas['movimientos'] ?? [];
      _movimientos = rawMov is List ? List.from(rawMov) : [];

      _ingresosTotalesUsd =
          double.tryParse((kpis['ingresos_totales_usd'] ?? '0').toString()) ?? 0.0;
      _ingresosMesUsd =
          double.tryParse((kpis['ingresos_mes_usd'] ?? '0').toString()) ?? 0.0;
      _porVerificarUsd =
          double.tryParse((kpis['por_verificar_usd'] ?? '0').toString()) ?? 0.0;
      _suscripcionesActivasCount =
          int.tryParse((kpis['suscripciones_activas'] ?? '0').toString()) ?? 0;
      _trialsActivosCount =
          int.tryParse((kpis['trials_activos'] ?? '0').toString()) ?? 0;
    } else {
      // Fallback consolidado desde suscripciones si el endpoint específico aún no tiene registros
      _movimientos = [];
      double sumTotal = 0.0;
      int activas = 0;
      int trials = 0;

      for (final raw in _suscripciones) {
        if (raw is! Map) continue;
        final est = (raw['estatus'] ?? '').toString().toLowerCase();
        final monto = double.tryParse(
                (raw['monto_usd'] ?? raw['precio_usd'] ?? '0').toString()) ??
            0.0;

        if (est == 'activa' || est == 'pagada') {
          activas++;
          sumTotal += monto;
        } else if (est == 'trial_activo' || est == 'trial') {
          trials++;
        }

        if (monto > 0) {
          _movimientos.add({
            'id': raw['id'] ?? 0,
            'fecha': raw['fecha_pago'] ?? raw['fecha_inicio'] ?? raw['created_at'] ?? '',
            'medico_nombre': raw['medico_nombre'] ??
                '${raw['nombre'] ?? ''} ${raw['apellido'] ?? ''}'.trim(),
            'plan_nombre': raw['plan_nombre'] ?? 'Suscripción GinevApp',
            'metodo_pago': raw['metodo_pago'] ?? 'Suscripción',
            'referencia': raw['referencia'] ?? '-',
            'monto_usd': monto,
            'monto_bs': monto * _tasaBcv,
            'estatus': (est == 'por_verificar' || est == 'pendiente')
                ? 'por_verificar'
                : (est == 'rechazada' ? 'rechazado' : 'aprobado'),
          });
        }
      }

      _ingresosTotalesUsd = sumTotal;
      _ingresosMesUsd = sumTotal;
      _suscripcionesActivasCount = activas;
      _trialsActivosCount = trials;
    }

    if (!mounted) return;
    setState(() => _cargando = false);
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

  bool _cumpleFiltros(Map m) {
    final est = (m['estatus'] ?? 'aprobado').toString().toLowerCase();
    if (_filtroEstatus != 'todos' && est != _filtroEstatus) {
      return false;
    }

    final q = _buscadorCtrl.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      final med = (m['medico_nombre'] ?? m['nombre'] ?? '').toString().toLowerCase();
      final plan = (m['plan_nombre'] ?? m['concepto'] ?? '').toString().toLowerCase();
      final ref = (m['referencia'] ?? '').toString().toLowerCase();
      if (!med.contains(q) && !plan.contains(q) && !ref.contains(q)) {
        return false;
      }
    }
    return true;
  }

  Widget _badgeEstatus(String estatus) {
    final e = estatus.toLowerCase();
    if (e == 'aprobado' || e == 'activa' || e == 'pagada') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFD1FAE5),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          'Aprobado / Activo',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Color(0xFF065F46),
          ),
        ),
      );
    }
    if (e == 'por_verificar' || e == 'pendiente') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          'Por Verificar',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Color(0xFF92400E),
          ),
        ),
      );
    }
    if (e == 'trial_activo' || e == 'trial') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFE0F2FE),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          'Trial Gratuito',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Color(0xFF075985),
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        e == 'rechazado' ? 'Rechazado' : 'Vencido / Suspendido',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Color(0xFF991B1B),
        ),
      ),
    );
  }

  Future<void> _abrirModalRegistrarIngreso() async {
    final tema = AppThemeController.instance;
    int? medicoIdSel = _medicos.isNotEmpty
        ? int.tryParse(((_medicos.first as Map)['id'] ?? '0').toString())
        : null;
    int? planIdSel = _planes.isNotEmpty
        ? int.tryParse(((_planes.first as Map)['id'] ?? '0').toString())
        : null;

    double montoInicial = 25.0;
    if (_planes.isNotEmpty) {
      montoInicial = double.tryParse(
              ((_planes.first as Map)['precio_usd'] ?? '25').toString()) ??
          25.0;
    }

    final montoCtrl = TextEditingController(text: montoInicial.toStringAsFixed(2));
    final refCtrl = TextEditingController();
    final obsCtrl = TextEditingController();
    String metodoPago = 'Transferencia / Pago Móvil';
    int diasVigencia = 30;
    bool guardando = false;

    await showDialog(
      context: context,
      barrierDismissible: !guardando,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Row(
              children: [
                Icon(Icons.add_card_rounded, color: tema.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Registrar Pago / Renovación de Plan',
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
                    if (_medicos.isNotEmpty) ...[
                      const Text('Especialista / Médico *',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<int>(
                        value: medicoIdSel,
                        isExpanded: true,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: _medicos.map((raw) {
                          final m = raw as Map;
                          final id = int.tryParse((m['id'] ?? '0').toString()) ?? 0;
                          final nom = '${m['nombre'] ?? ''} ${m['apellido'] ?? ''}'.trim();
                          final ci = (m['cedula'] ?? '').toString();
                          return DropdownMenuItem<int>(
                            value: id,
                            child: Text(
                              '$nom${ci.isNotEmpty ? ' ($ci)' : ''}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: guardando
                            ? null
                            : (v) => setModal(() => medicoIdSel = v),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_planes.isNotEmpty) ...[
                      const Text('Plan Contratado',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<int>(
                        value: planIdSel,
                        isExpanded: true,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: _planes.map((raw) {
                          final p = raw as Map;
                          final id = int.tryParse((p['id'] ?? '0').toString()) ?? 0;
                          final nom = (p['nombre'] ?? 'Plan').toString();
                          final pr = double.tryParse((p['precio_usd'] ?? '0').toString()) ?? 0.0;
                          return DropdownMenuItem<int>(
                            value: id,
                            child: Text('$nom (\$${pr.toStringAsFixed(2)})'),
                          );
                        }).toList(),
                        onChanged: guardando
                            ? null
                            : (v) {
                                setModal(() {
                                  planIdSel = v;
                                  for (final raw in _planes) {
                                    final p = raw as Map;
                                    if ((int.tryParse((p['id'] ?? '0').toString()) ?? 0) == v) {
                                      final pr = double.tryParse(
                                              (p['precio_usd'] ?? '25').toString()) ??
                                          25.0;
                                      montoCtrl.text = pr.toStringAsFixed(2);
                                      diasVigencia = int.tryParse(
                                              (p['duracion_dias'] ?? '30').toString()) ??
                                          30;
                                    }
                                  }
                                });
                              },
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: montoCtrl,
                            enabled: !guardando,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: 'Monto Recibido (USD) *',
                              prefixText: '\$ ',
                              filled: true,
                              fillColor: tema.background,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: diasVigencia,
                            decoration: InputDecoration(
                              labelText: 'Extender Vigencia',
                              filled: true,
                              fillColor: tema.background,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            items: const [
                              DropdownMenuItem(value: 30, child: Text('+30 días (1 mes)')),
                              DropdownMenuItem(value: 90, child: Text('+90 días (Trimestre)')),
                              DropdownMenuItem(value: 180, child: Text('+180 días (Semestre)')),
                              DropdownMenuItem(value: 365, child: Text('+365 días (1 año)')),
                            ],
                            onChanged: guardando
                                ? null
                                : (v) {
                                    if (v != null) setModal(() => diasVigencia = v);
                                  },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: metodoPago,
                      decoration: InputDecoration(
                        labelText: 'Método de Pago',
                        filled: true,
                        fillColor: tema.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'Transferencia / Pago Móvil',
                            child: Text('Transferencia / Pago Móvil')),
                        DropdownMenuItem(value: 'Zelle', child: Text('Zelle')),
                        DropdownMenuItem(
                            value: 'Efectivo USD', child: Text('Efectivo USD')),
                        DropdownMenuItem(
                            value: 'Binance / USDT', child: Text('Binance / USDT')),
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
                    const SizedBox(height: 12),
                    TextField(
                      controller: obsCtrl,
                      enabled: !guardando,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Notas administrativas (opcional)',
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
                        final monto = double.tryParse(
                                montoCtrl.text.trim().replaceAll(',', '.')) ??
                            0.0;
                        if (medicoIdSel == null || medicoIdSel! <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Selecciona un médico.')),
                          );
                          return;
                        }
                        if (monto <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Ingresa un monto válido en USD.')),
                          );
                          return;
                        }

                        setModal(() => guardando = true);

                        final res = await ApiService.registrarIngresoManualMaster(
                          _masterId,
                          {
                            'medico_id': medicoIdSel,
                            'plan_id': planIdSel ?? 0,
                            'monto_usd': monto,
                            'tasa_bcv': _tasaBcv,
                            'monto_bs': monto * _tasaBcv,
                            'dias_vigencia': diasVigencia,
                            'metodo_pago': metodoPago,
                            'referencia': refCtrl.text.trim(),
                            'observaciones': obsCtrl.text.trim(),
                          },
                        );

                        if (!mounted) return;
                        setModal(() => guardando = false);

                        final ok = res is Map && res['status'] == 'success';
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              (res is Map ? res['mensaje']?.toString() : null) ??
                                  (ok
                                      ? 'Ingreso registrado y suscripción activada.'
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
                label: Text(guardando ? 'Guardando...' : 'Registrar y Activar'),
              ),
            ],
          );
        },
      ),
    );

    montoCtrl.dispose();
    refCtrl.dispose();
    obsCtrl.dispose();
  }

  Future<void> _procesarVerificacion(Map mov, String accion) async {
    final id = int.tryParse((mov['id'] ?? '0').toString()) ?? 0;
    if (id <= 0) return;

    final res = await ApiService.verificarPagoSuscripcionMaster(
      masterId: _masterId,
      id: id,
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
                      ? 'Pago aprobado y suscripción activada.'
                      : 'Reporte marcado como rechazado.')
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

    final movFiltrados = _movimientos.where((raw) {
      if (raw is! Map) return false;
      return _cumpleFiltros(raw);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // CABECERA DEL MÓDULO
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
                    'Finanzas y Recaudación de la Plataforma',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: tema.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Control de ingresos por planes de médicos, validación de pagos y vigencia de suscripciones.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _cargando ? null : _cargarTodo,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Actualizar'),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _abrirModalRegistrarIngreso,
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: const Text('Registrar Pago / Renovación'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 4 TARJETAS KPI FINANCIERAS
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
              titulo: 'INGRESOS CONSOLIDADOS',
              valor: '\$${_ingresosTotalesUsd.toStringAsFixed(2)}',
              subtitulo: 'Bs. ${(_ingresosTotalesUsd * _tasaBcv).toStringAsFixed(2)}',
              icono: Icons.account_balance_wallet_outlined,
              color: const Color(0xFF0D9488),
            ),
            _kpiCard(
              tema,
              titulo: 'RECAUDADO ESTE MES',
              valor: '\$${_ingresosMesUsd.toStringAsFixed(2)}',
              subtitulo: 'Tasa BCV: Bs. ${_tasaBcv.toStringAsFixed(2)}',
              icono: Icons.trending_up_rounded,
              color: tema.primary,
            ),
            _kpiCard(
              tema,
              titulo: 'PAGOS POR VERIFICAR',
              valor: '\$${_porVerificarUsd.toStringAsFixed(2)}',
              subtitulo: 'Pendientes de conciliación',
              icono: Icons.pending_actions_outlined,
              color: const Color(0xFFD97706),
            ),
            _kpiCard(
              tema,
              titulo: 'SUSCRIPCIONES ACTIVAS',
              valor: '$_suscripcionesActivasCount',
              subtitulo: '$_trialsActivosCount en prueba gratuita',
              icono: Icons.verified_user_outlined,
              color: const Color(0xFF0284C7),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // SELECTOR DE VISTA + FILTROS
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
                    children: [
                      ChoiceChip(
                        avatar: const Icon(Icons.receipt_long_outlined, size: 16),
                        label: Text('Ingresos y Reportes (${movFiltrados.length})'),
                        selected: _vistaActiva == 'movimientos',
                        selectedColor: tema.primary.withValues(alpha: 0.16),
                        onSelected: (_) => setState(() => _vistaActiva = 'movimientos'),
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.card_membership_outlined, size: 16),
                        label: Text('Estado de Suscripciones (${_suscripciones.length})'),
                        selected: _vistaActiva == 'suscripciones',
                        selectedColor: tema.primary.withValues(alpha: 0.16),
                        onSelected: (_) => setState(() => _vistaActiva = 'suscripciones'),
                      ),
                    ],
                  ),
                  SizedBox(
                    width: 280,
                    child: TextField(
                      controller: _buscadorCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Buscar médico, plan o referencia...',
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
              if (_vistaActiva == 'movimientos') ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chipEstatus(tema, 'todos', 'Todos'),
                    _chipEstatus(tema, 'por_verificar', 'Por Verificar'),
                    _chipEstatus(tema, 'aprobado', 'Aprobados'),
                    _chipEstatus(tema, 'rechazado', 'Rechazados'),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // CONTENIDO PRINCIPAL
        if (_cargando)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: CircularProgressIndicator(color: tema.primary),
            ),
          )
        else if (_vistaActiva == 'movimientos')
          _construirListadoMovimientos(tema, movFiltrados, esEscritorio)
        else
          _construirListadoSuscripciones(tema, esEscritorio),
      ],
    );
  }

  Widget _chipEstatus(AppThemeController tema, String valor, String label) {
    final activo = _filtroEstatus == valor;
    return FilterChip(
      label: Text(label),
      selected: activo,
      selectedColor: tema.primary.withValues(alpha: 0.16),
      onSelected: (_) => setState(() => _filtroEstatus = valor),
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
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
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

  Widget _construirListadoMovimientos(
    AppThemeController tema,
    List movimientos,
    bool esEscritorio,
  ) {
    if (movimientos.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Text(
          'No hay movimientos financieros registrados con los filtros actuales.',
          textAlign: TextAlign.center,
          style: TextStyle(color: tema.textSecondary),
        ),
      );
    }

    if (!esEscritorio) {
      return Column(
        children: movimientos.map((raw) {
          final m = raw as Map;
          final est = (m['estatus'] ?? 'aprobado').toString();
          final montoUsd = double.tryParse((m['monto_usd'] ?? '0').toString()) ?? 0.0;
          final montoBs = double.tryParse((m['monto_bs'] ?? '0').toString()) ??
              (montoUsd * _tasaBcv);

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
                      child: Text(
                        (m['medico_nombre'] ?? 'Especialista').toString(),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                    _badgeEstatus(est),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${m['plan_nombre'] ?? 'Plan'} · ${m['metodo_pago'] ?? ''}',
                  style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                ),
                Text(
                  'Fecha: ${_fmtFecha((m['fecha'] ?? '').toString())} · Ref: ${m['referencia'] ?? '-'}',
                  style: TextStyle(fontSize: 12, color: tema.textSecondary),
                ),
                const Divider(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '\$${montoUsd.toStringAsFixed(2)} USD',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0D9488),
                      ),
                    ),
                    Text(
                      'Bs. ${montoBs.toStringAsFixed(2)}',
                      style: TextStyle(fontSize: 12, color: tema.textSecondary),
                    ),
                  ],
                ),
                if (est == 'por_verificar') ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: () => _procesarVerificacion(m, 'rechazar'),
                        child: const Text('Rechazar'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0D9488),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => _procesarVerificacion(m, 'aprobar'),
                        child: const Text('Aprobar Pago'),
                      ),
                    ],
                  ),
                ],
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
                  DataColumn(label: Text('Médico', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Plan / Concepto', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Método / Ref.', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(numeric: true, label: Text('Monto USD', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(numeric: true, label: Text('Monto Bs.', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Estatus', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Acciones', style: TextStyle(fontWeight: FontWeight.bold))),
                ],
                rows: movimientos.map((raw) {
                  final m = raw as Map;
                  final est = (m['estatus'] ?? 'aprobado').toString();
                  final montoUsd = double.tryParse((m['monto_usd'] ?? '0').toString()) ?? 0.0;
                  final montoBs = double.tryParse((m['monto_bs'] ?? '0').toString()) ??
                      (montoUsd * _tasaBcv);

                  return DataRow(
                    cells: [
                      DataCell(Text(_fmtFecha((m['fecha'] ?? '').toString()))),
                      DataCell(Text(
                        (m['medico_nombre'] ?? 'Especialista').toString(),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      )),
                      DataCell(Text((m['plan_nombre'] ?? 'Plan').toString())),
                      DataCell(Text('${m['metodo_pago'] ?? '-'} (${m['referencia'] ?? '-'})')),
                      DataCell(Text(
                        '\$${montoUsd.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0D9488),
                        ),
                      )),
                      DataCell(Text('Bs. ${montoBs.toStringAsFixed(2)}')),
                      DataCell(_badgeEstatus(est)),
                      DataCell(
                        est == 'por_verificar'
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Aprobar pago',
                                    icon: const Icon(Icons.check_circle, color: Color(0xFF0D9488)),
                                    onPressed: () => _procesarVerificacion(m, 'aprobar'),
                                  ),
                                  IconButton(
                                    tooltip: 'Rechazar pago',
                                    icon: const Icon(Icons.cancel, color: Color(0xFFEF4444)),
                                    onPressed: () => _procesarVerificacion(m, 'rechazar'),
                                  ),
                                ],
                              )
                            : const Text('-', style: TextStyle(color: Colors.grey)),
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

  Widget _construirListadoSuscripciones(AppThemeController tema, bool esEscritorio) {
    final q = _buscadorCtrl.text.trim().toLowerCase();
    final filtradas = _suscripciones.where((raw) {
      if (raw is! Map) return false;
      if (q.isEmpty) return true;
      final nom = (raw['medico_nombre'] ?? raw['nombre'] ?? '').toString().toLowerCase();
      final plan = (raw['plan_nombre'] ?? '').toString().toLowerCase();
      return nom.contains(q) || plan.contains(q);
    }).toList();

    if (filtradas.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Text(
          'No hay suscripciones registradas.',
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
                  DataColumn(label: Text('Especialista', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Plan', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Inicio', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Vencimiento', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(numeric: true, label: Text('Tarifa USD', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Estatus', style: TextStyle(fontWeight: FontWeight.bold))),
                ],
                rows: filtradas.map((raw) {
                  final s = raw as Map;
                  final nom = (s['medico_nombre'] ??
                          '${s['nombre'] ?? ''} ${s['apellido'] ?? ''}'.trim())
                      .toString();
                  final plan = (s['plan_nombre'] ?? 'Plan Básico').toString();
                  final ini = _fmtFecha((s['fecha_inicio'] ?? '').toString());
                  final fin = _fmtFecha((s['fecha_fin'] ?? s['fecha_vencimiento'] ?? '').toString());
                  final monto = double.tryParse(
                          (s['monto_usd'] ?? s['precio_usd'] ?? '0').toString()) ??
                      0.0;
                  final est = (s['estatus'] ?? 'activa').toString();

                  return DataRow(
                    cells: [
                      DataCell(Text(nom, style: const TextStyle(fontWeight: FontWeight.w600))),
                      DataCell(Text(plan)),
                      DataCell(Text(ini)),
                      DataCell(Text(fin)),
                      DataCell(Text('\$${monto.toStringAsFixed(2)}')),
                      DataCell(_badgeEstatus(est)),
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