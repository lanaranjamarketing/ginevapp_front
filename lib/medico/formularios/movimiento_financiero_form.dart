import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/connectivity_service.dart';
import '../../core/offline_sync_service.dart';
import '../../core/theme_service.dart';

class MovimientoFinancieroForm extends StatefulWidget {
  final int medicoId;
  final List pacientes;
  final double tasaBcv;
  final String tipoInicial; // 'abono' (haber) o 'cargo' (debe)
  final VoidCallback onGuardado;

  const MovimientoFinancieroForm({
    super.key,
    required this.medicoId,
    required this.pacientes,
    required this.tasaBcv,
    this.tipoInicial = 'abono',
    required this.onGuardado,
  });

  @override
  State<MovimientoFinancieroForm> createState() => _MovimientoFinancieroFormState();
}

class _MovimientoFinancieroFormState extends State<MovimientoFinancieroForm> {
  late String _tipoMovimiento;
  int? _pacienteIdSel;
  final _conceptoCtrl = TextEditingController();
  final _montoCtrl = TextEditingController();
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _tipoMovimiento = widget.tipoInicial;
    if (widget.pacientes.isNotEmpty) {
      _pacienteIdSel = int.tryParse(
        (widget.pacientes.first['user_id'] ?? widget.pacientes.first['id'] ?? '').toString(),
      );
    }
    _conceptoCtrl.text = _tipoMovimiento == 'abono' ? 'Abono / Pago de consulta' : 'Cargo por consulta médica';
  }

  @override
  void dispose() {
    _conceptoCtrl.dispose();
    _montoCtrl.dispose();
    super.dispose();
  }

  Future<void> _guardarOfflineEnCola(Map<String, dynamic> payload) async {
    await OfflineSyncService.instance.encolarOperacion(
      tipoAccion: 'registrar_movimiento_financiero',
      endpoint: '/finanzas',
      metodo: 'POST',
      payload: payload,
    );
    if (!mounted) return;
    setState(() => _guardando = false);
    Navigator.pop(context);
    widget.onGuardado();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Sin conexión: movimiento guardado offline para sincronizar.'),
        backgroundColor: AppThemeController.instance.primary,
      ),
    );
  }

  Future<void> _guardar() async {
    final monto = double.tryParse(_montoCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    if (_pacienteIdSel == null || _pacienteIdSel! <= 0 || _conceptoCtrl.text.trim().isEmpty || monto <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Selecciona un paciente, indica el concepto y un monto mayor a 0.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    final debeUsd = _tipoMovimiento == 'cargo' ? monto : 0.0;
    final haberUsd = _tipoMovimiento == 'abono' ? monto : 0.0;
    final payload = <String, dynamic>{
      'medico_id': widget.medicoId,
      'paciente_id': _pacienteIdSel,
      'concepto': _conceptoCtrl.text.trim(),
      'debe': debeUsd,
      'haber': haberUsd,
      'debe_bs': debeUsd * widget.tasaBcv,
      'haber_bs': haberUsd * widget.tasaBcv,
      'tasa_bcv': widget.tasaBcv,
    };

    setState(() => _guardando = true);

    final hayRed = kIsWeb ? true : await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed && !kIsWeb) {
      await _guardarOfflineEnCola(payload);
      return;
    }

    dynamic res;
    try {
      res = await ApiService.registrarMovimientoFinanciero(payload);
    } catch (_) {
      res = null;
    }

    if (!mounted) return;
    setState(() => _guardando = false);

    if (res is Map && res['status'] == 'success') {
      Navigator.pop(context);
      widget.onGuardado();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['mensaje'] ?? 'Movimiento registrado correctamente.'),
          backgroundColor: AppThemeController.instance.primary,
        ),
      );
    } else if (!kIsWeb &&
        (res == null || (res is Map && (res['mensaje'] ?? '').toString().contains('Error de conexión')))) {
      await _guardarOfflineEnCola(payload);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res is Map ? res['mensaje'] : null) ?? 'No se pudo registrar el movimiento.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final montoUsd = double.tryParse(_montoCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    final equivBs = (montoUsd * widget.tasaBcv).toStringAsFixed(2);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Row(
        children: [
          Icon(
            _tipoMovimiento == 'abono' ? Icons.payments_outlined : Icons.receipt_long_outlined,
            color: tema.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _tipoMovimiento == 'abono' ? 'Registrar Pago / Abono' : 'Registrar Cargo / Honorario',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'abono', label: Text('Abono (Ingreso)'), icon: Icon(Icons.arrow_downward)),
                  ButtonSegment(value: 'cargo', label: Text('Cargo (Por Cobrar)'), icon: Icon(Icons.arrow_upward)),
                ],
                selected: {_tipoMovimiento},
                onSelectionChanged: (sel) {
                  setState(() {
                    _tipoMovimiento = sel.first;
                    if (_conceptoCtrl.text.trim().isEmpty ||
                        _conceptoCtrl.text == 'Abono / Pago de consulta' ||
                        _conceptoCtrl.text == 'Cargo por consulta médica') {
                      _conceptoCtrl.text =
                          _tipoMovimiento == 'abono' ? 'Abono / Pago de consulta' : 'Cargo por consulta médica';
                    }
                  });
                },
              ),
              const SizedBox(height: 16),
              const Text('Paciente: *', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(height: 6),
              if (widget.pacientes.isEmpty)
                const Text(
                  'No tienes pacientes registrados. Crea un paciente primero.',
                  style: TextStyle(color: Colors.red, fontSize: 13),
                )
              else
                DropdownButtonFormField<int>(
                  initialValue: _pacienteIdSel,
                  isExpanded: true,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  items: widget.pacientes.map<DropdownMenuItem<int>>((p) {
                    final id = int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0;
                    final nom = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.trim();
                    final ced = (p['cedula'] ?? '').toString();
                    return DropdownMenuItem<int>(
                      value: id,
                      child: Text(ced.isNotEmpty ? '$nom - C.I: $ced' : nom, overflow: TextOverflow.ellipsis),
                    );
                  }).toList(),
                  onChanged: (v) => setState(() => _pacienteIdSel = v),
                ),
              const SizedBox(height: 14),
              TextField(
                controller: _conceptoCtrl,
                decoration: InputDecoration(
                  labelText: 'Concepto / Descripción *',
                  hintText: 'Ej. Abono en efectivo / Pago móvil Ref. 1234',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _montoCtrl,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Monto en USD (\$) *',
                  hintText: '0.00',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: tema.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: tema.borderSoft),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Tasa BCV: Bs. ${widget.tasaBcv.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12)),
                    Text(
                      'Equivalente: Bs. $equivBs',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.primary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: tema.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: _guardando ? null : _guardar,
          child: Text(_guardando ? 'Guardando...' : 'Guardar Movimiento', style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}