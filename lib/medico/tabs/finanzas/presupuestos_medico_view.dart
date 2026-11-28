// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:convert';
import 'dart:html' as html;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../core/api_service.dart';
import '../../../core/theme_service.dart';
import '../../documentos/presupuesto_doc.dart';
import 'finanzas_helpers.dart';

class PresupuestosMedicoView extends StatefulWidget {
  final AppThemeController tema;
  final bool esMovil;
  final List presupuestos;
  final String? errorCargaApi;
  final double tasaBcv;
  final int medicoId;
  final Map medico;
  final List pacientes;
  final List servicios;
  final Future Function() onRecargarTodo;

  const PresupuestosMedicoView({
    super.key,
    required this.tema,
    required this.esMovil,
    required this.presupuestos,
    this.errorCargaApi,
    required this.tasaBcv,
    required this.medicoId,
    required this.medico,
    required this.pacientes,
    required this.servicios,
    required this.onRecargarTodo,
  });

  @override
  State createState() => _PresupuestosMedicoViewState();
}

class _PresupuestosMedicoViewState extends State<PresupuestosMedicoView> {
  // 'todos', 'vigente', 'vencido', 'aprobado'
  String _filtroEstatus = 'todos';
  int? _aprobandoId;

  // Estado del generador integrado de presupuesto
  bool _mostrarGenerador = false;
  bool _esVisitante = false;
  Map? _pacienteSeleccionado;
  final _buscadorPacCtrl = TextEditingController();
  final _nombreVisitanteCtrl = TextEditingController();
  final _cedulaVisitanteCtrl = TextEditingController();
  final _telefonoVisitanteCtrl = TextEditingController();
  final _observacionesCtrl = TextEditingController();
  final List _itemsSeleccionados = [];
  bool _guardandoPresupuesto = false;

  @override
  void dispose() {
    _buscadorPacCtrl.dispose();
    _nombreVisitanteCtrl.dispose();
    _cedulaVisitanteCtrl.dispose();
    _telefonoVisitanteCtrl.dispose();
    _observacionesCtrl.dispose();
    super.dispose();
  }

  List get _serviciosElegibles {
    final resultado = [];
    for (final e in widget.servicios) {
      if (e is! Map) continue;
      final s = Map.from(e);
      final rawFin = s['permite_financiamiento'];
      final permiteFin = rawFin == true ||
          rawFin == 1 ||
          rawFin?.toString() == '1' ||
          rawFin?.toString().toLowerCase() == 'true';
      final cuotas = int.tryParse((s['cantidad_cuotas'] ?? s['cuotas'] ?? '1').toString()) ?? 1;
      if (!permiteFin && cuotas <= 1) {
        resultado.add(s);
      }
    }
    return resultado;
  }

  double get _totalNuevoUsd {
    double suma = 0.0;
    for (final raw in _itemsSeleccionados) {
      if (raw is! Map) continue;
      final cant = int.tryParse((raw['cantidad'] ?? '1').toString()) ?? 1;
      final prec = double.tryParse((raw['precio_usd'] ?? '0').toString()) ?? 0.0;
      suma += cant * prec;
    }
    return suma;
  }

  void _agregarServicio(Map srv) {
    final id = int.tryParse((srv['id'] ?? '0').toString()) ?? 0;
    final idx = _itemsSeleccionados.indexWhere((x) => x is Map && x['servicio_id'] == id && id > 0);
    setState(() {
      if (idx >= 0) {
        final actual = int.tryParse((_itemsSeleccionados[idx]['cantidad'] ?? '1').toString()) ?? 1;
        _itemsSeleccionados[idx]['cantidad'] = actual + 1;
      } else {
        final precio =
            double.tryParse((srv['precio_usd'] ?? srv['precio'] ?? '0').toString()) ?? 0.0;
        _itemsSeleccionados.add({
          'servicio_id': id,
          'nombre': (srv['nombre'] ?? srv['nombre_servicio'] ?? 'Servicio').toString(),
          'descripcion': (srv['descripcion'] ?? '').toString(),
          'cantidad': 1,
          'precio_usd': precio,
        });
      }
    });
  }

  dynamic _decodificarSeguro(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  Future _guardarYGenerarPresupuesto() async {
    final pacId = _esVisitante
        ? 0
        : (int.tryParse((_pacienteSeleccionado?['user_id'] ?? _pacienteSeleccionado?['id'] ?? '0')
                .toString()) ??
            0);
    final pacNombre = _esVisitante
        ? _nombreVisitanteCtrl.text.trim()
        : '${_pacienteSeleccionado?['nombre'] ?? ''} ${_pacienteSeleccionado?['apellido'] ?? ''}'
            .trim();
    final pacCedula = _esVisitante
        ? _cedulaVisitanteCtrl.text.trim()
        : (_pacienteSeleccionado?['cedula'] ?? '').toString().trim();
    final pacTel = _esVisitante
        ? _telefonoVisitanteCtrl.text.trim()
        : (_pacienteSeleccionado?['whatsapp'] ?? _pacienteSeleccionado?['telefono'] ?? '')
            .toString()
            .trim();

    if (!_esVisitante && pacId <= 0) {
      _mostrarSnack(
        'Selecciona un paciente registrado o cambia a Paciente Nuevo / Visitante.',
        esError: true,
      );
      return;
    }
    if (_esVisitante && pacNombre.isEmpty) {
      _mostrarSnack('Ingresa el nombre del paciente visitante.', esError: true);
      return;
    }
    if (_itemsSeleccionados.isEmpty) {
      _mostrarSnack('Agrega al menos un servicio o combo al presupuesto.', esError: true);
      return;
    }

    setState(() => _guardandoPresupuesto = true);
    try {
      final resp = await http.post(
        Uri.parse('${ApiService.baseUrl}/presupuestos'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'medico_id': widget.medicoId,
          'paciente_id': pacId,
          'paciente_nombre': pacNombre,
          'paciente_cedula': pacCedula,
          'paciente_telefono': pacTel,
          'tasa_bcv': widget.tasaBcv,
          'observaciones': _observacionesCtrl.text.trim(),
          'color_primario': FinanzasHelpers.colorAHex(widget.tema.primary),
          'items': _itemsSeleccionados,
        }),
      );

      final data = _decodificarSeguro(resp.body);
      if (!mounted) return;
      setState(() => _guardandoPresupuesto = false);

      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data is Map &&
          data['status'] == 'success') {
        final pdfUrl = (data['url_pdf'] ?? data['pdf_url'] ?? '').toString().trim();
        if (pdfUrl.isNotEmpty) {
          html.window.open(pdfUrl, '_blank');
        } else {
          final itemsCopia = _itemsSeleccionados.map((e) => Map.from(e as Map)).toList();
          await PresupuestoDocDialog.mostrar(
            context,
            medico: Map.from(widget.medico),
            pacienteNombre: pacNombre,
            pacienteCedula: pacCedula,
            pacienteTelefono: pacTel,
            items: itemsCopia,
            tasaBcv: widget.tasaBcv,
            observaciones: _observacionesCtrl.text.trim(),
          );
        }

        _itemsSeleccionados.clear();
        _observacionesCtrl.clear();
        _nombreVisitanteCtrl.clear();
        _cedulaVisitanteCtrl.clear();
        _telefonoVisitanteCtrl.clear();
        if (mounted) {
          setState(() => _mostrarGenerador = false);
        }

        _mostrarSnack(data['mensaje']?.toString() ?? 'Presupuesto generado correctamente.');
        await widget.onRecargarTodo();
      } else {
        _mostrarSnack(
          (data is Map ? data['mensaje']?.toString() : null) ??
              'Error HTTP ${resp.statusCode} al generar el presupuesto.',
          esError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardandoPresupuesto = false);
      _mostrarSnack('Error de conexión al generar presupuesto: $e', esError: true);
    }
  }

  void _mostrarSnack(String msg, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: esError ? Colors.red.shade700 : const Color(0xFF0D9488),
      ),
    );
  }

  String _resolverPdfUrl(Map pr) {
    final directa = (pr['url_pdf'] ?? pr['pdf_url'] ?? '').toString().trim();
    if (directa.isNotEmpty) return directa;
    final id = int.tryParse((pr['id'] ?? '0').toString()) ?? 0;
    if (id > 0) {
      return '${ApiService.baseUrl}/presupuestos/pdf?id=$id';
    }
    return '';
  }

  String _resolverEstatus(Map pr) {
    final rawEst = (pr['estatus'] ?? pr['estado'] ?? 'pendiente').toString().toLowerCase().trim();
    if (rawEst == 'aprobado' || rawEst == 'cargado' || rawEst == 'facturado') {
      return 'aprobado';
    }
    final concepto = (pr['concepto'] ?? '').toString().toLowerCase();
    if (concepto.startsWith('presupuesto aprobado')) {
      return 'aprobado';
    }
    final venceRaw = (pr['fecha_vencimiento'] ?? '').toString().trim();
    final soloVence = venceRaw.split(' ').first.split('T').first;
    if (soloVence.isNotEmpty) {
      final hoy = DateTime.now();
      final hoyIso =
          '${hoy.year}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}';
      if (soloVence.compareTo(hoyIso) < 0) {
        return 'vencido';
      }
      return 'vigente';
    }
    return 'vigente';
  }

  List _extraerItems(Map pr) {
    final rawItems = pr['items'] ?? pr['items_json'] ?? pr['detalle_json'];
    if (rawItems is List) return rawItems;
    if (rawItems is String && rawItems.trim().isNotEmpty) {
      final decoded = _decodificarSeguro(rawItems);
      if (decoded is List) return decoded;
    }
    return const [];
  }

  double _resolverMontoUsd(Map pr) {
    final directo = double.tryParse(
          (pr['total_usd'] ??
                  pr['monto_total_usd'] ??
                  pr['subtotal_usd'] ??
                  pr['debe'] ??
                  '0')
              .toString(),
        ) ??
        0.0;
    if (directo > 0) return directo;

    final items = _extraerItems(pr);
    double suma = 0.0;
    for (final it in items) {
      if (it is Map) {
        final sub = double.tryParse((it['subtotal_usd'] ?? '').toString());
        if (sub != null && sub > 0) {
          suma += sub;
        } else {
          final cant = double.tryParse((it['cantidad'] ?? '1').toString()) ?? 1.0;
          final prec = double.tryParse((it['precio_usd'] ?? it['precio'] ?? '0').toString()) ?? 0.0;
          suma += cant * prec;
        }
      }
    }
    return suma;
  }

  String _resumirItems(Map pr) {
    final items = _extraerItems(pr);
    if (items.isNotEmpty) {
      final partes = [];
      for (final it in items) {
        if (it is Map) {
          final cant = it['cantidad'] ?? 1;
          final nom = (it['nombre'] ?? it['servicio'] ?? '').toString().trim();
          if (nom.isNotEmpty) partes.add('${cant}x $nom');
        }
      }
      if (partes.isNotEmpty) return partes.join(', ');
    }
    return (pr['concepto'] ?? pr['descripcion'] ?? pr['observaciones'] ?? 'Presupuesto médico')
        .toString();
  }

  Widget _badgeEstatus(String estatus) {
    Color bg;
    Color fg;
    String texto;

    switch (estatus) {
      case 'aprobado':
        bg = const Color(0xFFD1FAE5);
        fg = const Color(0xFF065F46);
        texto = 'Aprobado';
        break;
      case 'vencido':
        bg = const Color(0xFFFEE2E2);
        fg = const Color(0xFF991B1B);
        texto = 'Vencido';
        break;
      default:
        bg = const Color(0xFFDBEAFE);
        fg = const Color(0xFF1E40AF);
        texto = 'Vigente';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(
        texto,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }

  Future _cargarAlDebe(Map pr) async {
    final id = int.tryParse((pr['id'] ?? '0').toString()) ?? 0;
    if (id <= 0) return;

    int pacienteId = int.tryParse((pr['paciente_id'] ?? '0').toString()) ?? 0;

    if (pacienteId <= 0 && widget.pacientes.isNotEmpty) {
      int? seleccionado;
      final confirmado = await showDialog(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: const Text(
              'Asociar Paciente para Cargar al Debe',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            content: SizedBox(
              width: 420,
              child: DropdownButtonFormField(
                initialValue: seleccionado,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Seleccionar Paciente *',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
                items: widget.pacientes.where((e) => e is Map).map((rawP) {
                  final p = rawP as Map;
                  final pid = int.tryParse((p['user_id'] ?? p['id'] ?? '0').toString()) ?? 0;
                  final nom = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.trim();
                  final ced = (p['cedula'] ?? '').toString();
                  return DropdownMenuItem(
                    value: pid,
                    child: Text(
                      ced.isNotEmpty ? '$nom - C.I: $ced' : nom,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (v) => setDlg(() => seleccionado = int.tryParse(v.toString())),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
              ElevatedButton(
                onPressed: (seleccionado ?? 0) <= 0 ? null : () => Navigator.pop(ctx, true),
                child: const Text('Continuar'),
              ),
            ],
          ),
        ),
      );
      if (confirmado != true || (seleccionado ?? 0) <= 0) return;
      pacienteId = seleccionado!;
    }

    setState(() => _aprobandoId = id);
    try {
      final resp = await http.post(
        Uri.parse('${ApiService.baseUrl}/presupuestos/$id/aprobar'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'medico_id': widget.medicoId,
          'paciente_id': pacienteId,
        }),
      );
      final data = _decodificarSeguro(resp.body);
      if (!mounted) return;
      setState(() => _aprobandoId = null);

      final ok = resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          data is Map &&
          (data['status'] == 'success' || data['ok'] == true);

      _mostrarSnack(
        (data is Map ? data['mensaje']?.toString() : null) ??
            (ok
                ? 'Presupuesto aprobado y cargado al Debe del Libro Diario.'
                : 'No se pudo aprobar el presupuesto.'),
        esError: !ok,
      );
      if (ok) {
        await widget.onRecargarTodo();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _aprobandoId = null);
      _mostrarSnack('Error al aprobar presupuesto: $e', esError: true);
    }
  }

  Widget _construirGeneradorInline(AppThemeController tema) {
    final qPac = _buscadorPacCtrl.text.trim().toLowerCase();
    final pacientesSugeridos = qPac.isEmpty
        ? const []
        : widget.pacientes
            .where((p) {
              if (p is! Map) return false;
              final nom = '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.toLowerCase();
              final ced = (p['cedula'] ?? '').toString().toLowerCase();
              return nom.contains(qPac) || ced.contains(qPac);
            })
            .take(6)
            .toList();

    final totalUsd = _totalNuevoUsd;
    final totalBs = totalUsd * widget.tasaBcv;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.primary.withValues(alpha: 0.45), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nuevo Presupuesto Médico',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary,
                      ),
                    ),
                    Text(
                      'Numeración correlativa automática, QR de validación y vigencia de 3 días.',
                      style: TextStyle(fontSize: 12, color: tema.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Cerrar formulario',
                onPressed: () => setState(() => _mostrarGenerador = false),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const Divider(height: 22),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Paciente Registrado'),
                selected: !_esVisitante,
                onSelected: (_) => setState(() => _esVisitante = false),
              ),
              ChoiceChip(
                label: const Text('Paciente Nuevo / Visitante'),
                selected: _esVisitante,
                onSelected: (_) => setState(() {
                  _esVisitante = true;
                  _pacienteSeleccionado = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!_esVisitante) ...[
            if (_pacienteSeleccionado != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: tema.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: tema.primary.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.person, color: tema.primary, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${_pacienteSeleccionado!['nombre'] ?? ''} ${_pacienteSeleccionado!['apellido'] ?? ''}  (C.I: ${_pacienteSeleccionado!['cedula'] ?? 'S/I'})',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _pacienteSeleccionado = null;
                        _buscadorPacCtrl.clear();
                      }),
                      child: const Text('Cambiar'),
                    ),
                  ],
                ),
              )
            else ...[
              TextField(
                controller: _buscadorPacCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Buscar Paciente por Nombre o Cédula *',
                  prefixIcon: const Icon(Icons.person_search_outlined),
                  filled: true,
                  fillColor: tema.background,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              if (pacientesSugeridos.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(
                    color: tema.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: tema.borderSoft),
                  ),
                  child: Column(
                    children: pacientesSugeridos.map((p) {
                      final m = Map.from(p as Map);
                      return ListTile(
                        dense: true,
                        title: Text('${m['nombre'] ?? ''} ${m['apellido'] ?? ''}'.trim()),
                        subtitle: Text('C.I: ${m['cedula'] ?? 'S/I'}'),
                        onTap: () => setState(() {
                          _pacienteSeleccionado = m;
                          _buscadorPacCtrl.clear();
                        }),
                      );
                    }).toList(),
                  ),
                ),
            ],
          ] else ...[
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: widget.esMovil ? double.infinity : 260,
                  child: TextField(
                    controller: _nombreVisitanteCtrl,
                    decoration: InputDecoration(
                      labelText: 'Nombre Completo *',
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                SizedBox(
                  width: widget.esMovil ? double.infinity : 170,
                  child: TextField(
                    controller: _cedulaVisitanteCtrl,
                    decoration: InputDecoration(
                      labelText: 'Cédula / ID',
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                SizedBox(
                  width: widget.esMovil ? double.infinity : 190,
                  child: TextField(
                    controller: _telefonoVisitanteCtrl,
                    decoration: InputDecoration(
                      labelText: 'Teléfono / WhatsApp',
                      filled: true,
                      fillColor: tema.background,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Text(
            'Agregar Servicios o Combos al Presupuesto:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: tema.textPrimary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _serviciosElegibles.map((rawSrv) {
              final srv = Map.from(rawSrv as Map);
              final nom = (srv['nombre'] ?? srv['nombre_servicio'] ?? 'Servicio').toString();
              final prec =
                  double.tryParse((srv['precio_usd'] ?? srv['precio'] ?? '0').toString()) ?? 0.0;
              return ActionChip(
                avatar: Icon(Icons.add_circle, size: 16, color: tema.primary),
                label: Text(
                  '$nom (\$${prec.toStringAsFixed(2)})',
                  style: const TextStyle(fontSize: 12),
                ),
                onPressed: () => _agregarServicio(srv),
              );
            }).toList(),
          ),
          if (_itemsSeleccionados.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tema.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Column(
                children: [
                  ...List.generate(_itemsSeleccionados.length, (i) {
                    final it = _itemsSeleccionados[i];
                    final cant = int.tryParse((it['cantidad'] ?? '1').toString()) ?? 1;
                    final prec = (it['precio_usd'] as num).toDouble();
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${it['nombre']} (\$${prec.toStringAsFixed(2)} c/u)',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline, size: 18),
                            onPressed: () => setState(() {
                              if (cant > 1) {
                                _itemsSeleccionados[i]['cantidad'] = cant - 1;
                              } else {
                                _itemsSeleccionados.removeAt(i);
                              }
                            }),
                          ),
                          Text('$cant', style: const TextStyle(fontWeight: FontWeight.bold)),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline, size: 18),
                            onPressed: () =>
                                setState(() => _itemsSeleccionados[i]['cantidad'] = cant + 1),
                          ),
                          SizedBox(
                            width: 75,
                            child: Text(
                              '\$${(cant * prec).toStringAsFixed(2)}',
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0D9488),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'Total: \$${totalUsd.toStringAsFixed(2)} USD  |  Bs. ${totalBs.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0D9488),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _observacionesCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'Observaciones / Condiciones adicionales (opcional)',
              filled: true,
              fillColor: tema.background,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => setState(() => _mostrarGenerador = false),
                child: const Text('Cancelar'),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                ),
                onPressed: _guardandoPresupuesto ? null : _guardarYGenerarPresupuesto,
                icon: const Icon(Icons.picture_as_pdf, size: 18),
                label: Text(
                  _guardandoPresupuesto ? 'Generando...' : 'Guardar y Generar Presupuesto PDF',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = widget.tema;

    int cntTodos = 0, cntVigentes = 0, cntVencidos = 0, cntAprobados = 0;
    final filtrados = [];

    for (final raw in widget.presupuestos) {
      if (raw is! Map) continue;
      final pr = Map.from(raw);
      final est = _resolverEstatus(pr);
      cntTodos++;
      if (est == 'aprobado') {
        cntAprobados++;
      } else if (est == 'vencido') {
        cntVencidos++;
      } else {
        cntVigentes++;
      }

      if (_filtroEstatus == 'todos' || _filtroEstatus == est) {
        filtrados.add(pr);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.errorCargaApi != null && widget.errorCargaApi!.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber.shade400),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Aviso del servidor al consultar gm_presupuestos: ${widget.errorCargaApi}. Mostrando respaldo contable.',
                    style: TextStyle(fontSize: 12.5, color: Colors.amber.shade900),
                  ),
                ),
              ],
            ),
          ),

        // Cabecera + Filtros unificados
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gestión de Presupuestos Médicos',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: tema.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Consulta presupuestos emitidos (incluye solicitudes por Bio Link), filtra por vigencia y cárgalos al Debe.',
                        style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    ),
                    onPressed: () => setState(() => _mostrarGenerador = !_mostrarGenerador),
                    icon: Icon(
                      _mostrarGenerador ? Icons.expand_less : Icons.add_circle_outline,
                      size: 18,
                    ),
                    label: Text(_mostrarGenerador ? 'Ocultar Formulario' : 'Nuevo Presupuesto'),
                  ),
                ],
              ),
              const Divider(height: 22),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text('Todos ($cntTodos)'),
                    selected: _filtroEstatus == 'todos',
                    selectedColor: tema.primary.withValues(alpha: 0.16),
                    onSelected: (_) => setState(() => _filtroEstatus = 'todos'),
                  ),
                  ChoiceChip(
                    label: Text('Vigentes ($cntVigentes)'),
                    selected: _filtroEstatus == 'vigente',
                    selectedColor: const Color(0xFFDBEAFE),
                    onSelected: (_) => setState(() => _filtroEstatus = 'vigente'),
                  ),
                  ChoiceChip(
                    label: Text('Vencidos ($cntVencidos)'),
                    selected: _filtroEstatus == 'vencido',
                    selectedColor: const Color(0xFFFEE2E2),
                    onSelected: (_) => setState(() => _filtroEstatus = 'vencido'),
                  ),
                  ChoiceChip(
                    label: Text('Aprobados ($cntAprobados)'),
                    selected: _filtroEstatus == 'aprobado',
                    selectedColor: const Color(0xFFD1FAE5),
                    onSelected: (_) => setState(() => _filtroEstatus = 'aprobado'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_mostrarGenerador) _construirGeneradorInline(tema),

        if (filtrados.isEmpty)
          FinanzasHelpers.emptyBox(
            tema,
            'No hay presupuestos que coincidan con el filtro seleccionado.',
          )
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
                    'Presupuestos Registrados (${filtrados.length})',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: tema.textPrimary,
                    ),
                  ),
                ),
                ...filtrados.map((rawPr) {
                  final pr = Map.from(rawPr as Map);
                  final id = int.tryParse((pr['id'] ?? '0').toString()) ?? 0;
                  final numPres = (pr['numero_presupuesto'] ?? '').toString().trim();
                  final cliente = FinanzasHelpers.resolverNombreCliente(pr, widget.pacientes);
                  final detalle = _resumirItems(pr);
                  final fechaEmision = FinanzasHelpers.fmtFechaDdMmYyyy(
                    (pr['fecha_emision'] ?? pr['fecha'] ?? pr['created_at'] ?? '').toString(),
                  );
                  final fechaVence =
                      FinanzasHelpers.fmtFechaDdMmYyyy((pr['fecha_vencimiento'] ?? '').toString());
                  final estatus = _resolverEstatus(pr);

                  final montoUsd = _resolverMontoUsd(pr);
                  final tasaItem = double.tryParse((pr['tasa_bcv'] ?? '0').toString()) ?? 0.0;
                  final tasaUsar = tasaItem > 0 ? tasaItem : widget.tasaBcv;
                  final rawBs = double.tryParse((pr['total_bs'] ?? '0').toString()) ?? 0.0;
                  final montoBs = rawBs > 0 ? rawBs : (montoUsd * tasaUsar);
                  final pdfUrl = _resolverPdfUrl(pr);
                  final cargandoEste = _aprobandoId == id && id > 0;

                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: tema.borderSoft)),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (numPres.isNotEmpty)
                                    Text(
                                      'N° $numPres',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13.5,
                                        color: tema.primary,
                                      ),
                                    ),
                                  Text(
                                    '$cliente  •  Emitido: $fechaEmision',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5,
                                      color: tema.textPrimary,
                                    ),
                                  ),
                                  _badgeEstatus(estatus),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                detalle,
                                style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                              ),
                              if (fechaVence != '-') ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Vence: $fechaVence',
                                  style: TextStyle(fontSize: 11.5, color: tema.textSecondary),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '\$${montoUsd.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14.5,
                                    color: Color(0xFF0D9488),
                                  ),
                                ),
                                Text(
                                  'Bs. ${montoBs.toStringAsFixed(2)}',
                                  style: TextStyle(fontSize: 11.5, color: tema.textSecondary),
                                ),
                              ],
                            ),
                            if (pdfUrl.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              IconButton(
                                tooltip: 'Ver / Imprimir Presupuesto PDF',
                                onPressed: () => html.window.open(pdfUrl, '_blank'),
                                icon: Icon(Icons.picture_as_pdf_outlined, color: tema.primary),
                              ),
                            ],
                            if (estatus != 'aprobado' && id > 0) ...[
                              const SizedBox(width: 6),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0D9488),
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                ),
                                onPressed: cargandoEste ? null : () => _cargarAlDebe(pr),
                                icon: const Icon(Icons.check_circle_outline, size: 16),
                                label: Text(
                                  cargandoEste ? 'Cargando...' : 'Cargar al Debe',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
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