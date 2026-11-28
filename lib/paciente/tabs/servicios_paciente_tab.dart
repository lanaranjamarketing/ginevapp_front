import 'package:flutter/material.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';
import '../formularios/agendar_cita_paciente_form.dart';

class ServiciosPacienteTab extends StatefulWidget {
  final Map usuario;
  final VoidCallback? onCitaAgendada;

  const ServiciosPacienteTab({
    super.key,
    required this.usuario,
    this.onCitaAgendada,
  });

  @override
  State<ServiciosPacienteTab> createState() => _ServiciosPacienteTabState();
}

class _ServiciosPacienteTabState extends State<ServiciosPacienteTab> {
  final TextEditingController _busquedaCtrl = TextEditingController();

  bool _cargando = true;
  String? _error;

  var _medicos = [];
  String _ciudadSeleccionada = 'Todas';
  String _especialidadSeleccionada = 'Todas';
  String _medicoSeleccionadoId = 'Todos';

  Map? _medicoActivo;

  @override
  void initState() {
    super.initState();
    _cargarCatalogoMedicos();
  }

  @override
  void dispose() {
    _busquedaCtrl.dispose();
    super.dispose();
  }

  List _extraerLista(dynamic fuente) {
    if (fuente is List) {
      return fuente;
    }
    if (fuente is Map) {
      for (final key in ['medicos', 'data', 'items', 'servicios', 'calendarios', 'sedes', 'dias']) {
        if (fuente[key] is List) {
          return fuente[key] as List;
        }
      }
    }
    return [];
  }

  Future _cargarCatalogoMedicos() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    final res = await ApiService.obtenerMedicosDisponibles();
    if (!mounted) return;

    final esOk = res is Map &&
        (res['status'] == 'success' || res['ok'] == true || res['data'] != null);

    if (esOk) {
      final raw = _extraerLista(res['data'] ?? res);
      final mapaPorId = {};

      for (final item in raw) {
        if (item is! Map) continue;
        final m = Map.from(item);
        final idStr = (m['medico_id'] ?? m['user_id'] ?? m['id'] ?? '').toString().trim();
        final nombre = (m['nombre'] ?? m['medico_nombre'] ?? '').toString().trim();
        final apellido = (m['apellido'] ?? m['medico_apellido'] ?? '').toString().trim();
        final nombreCompleto = '$nombre $apellido'.trim();

        m['medico_id_norm'] = idStr.isNotEmpty ? idStr : nombreCompleto;
        m['nombre_completo'] = nombreCompleto.isNotEmpty
            ? (nombreCompleto.toLowerCase().startsWith('dr')
                ? nombreCompleto
                : 'Dr(a). $nombreCompleto')
            : 'Especialista';
        m['especialidad_norm'] =
            (m['especialidad'] ?? m['medico_especialidad'] ?? 'Medicina General')
                .toString()
                .trim();

        final sedesRaw = m['sedes'];
        final sedesList = [];
        if (sedesRaw is List) {
          for (final s in sedesRaw) {
            if (s is Map) {
              sedesList.add(Map.from(s));
            } else if (s != null && s.toString().trim().isNotEmpty) {
              sedesList.add({
                'nombre': s.toString().trim(),
                'ciudad': s.toString().trim(),
              });
            }
          }
        } else {
          final ciudadFallback =
              (m['ciudad'] ?? m['estado'] ?? m['sede'] ?? '').toString().trim();
          if (ciudadFallback.isNotEmpty) {
            sedesList.add({
              'nombre': ciudadFallback,
              'ciudad': ciudadFallback,
            });
          }
        }
        m['sedes_norm'] = sedesList;

        final key = m['medico_id_norm'].toString();
        if (key.isNotEmpty) {
          if (mapaPorId.containsKey(key)) {
            final existente = mapaPorId[key] as Map;
            final existentesSedes = List.from(existente['sedes_norm'] as List);
            existentesSedes.addAll(sedesList);
            existente['sedes_norm'] = existentesSedes;
          } else {
            mapaPorId[key] = m;
          }
        }
      }

      setState(() {
        _medicos = mapaPorId.values.toList();
        _cargando = false;
      });
    } else {
      setState(() {
        _cargando = false;
        _error = (res is Map ? res['mensaje']?.toString() : null) ??
            'No se pudieron cargar los especialistas disponibles.';
      });
    }
  }

  String _ciudadDeMedico(Map medico) {
    final sedes = medico['sedes_norm'] is List ? medico['sedes_norm'] as List : [];
    for (final s in sedes) {
      if (s is Map) {
        final c = (s['ciudad'] ?? s['estado'] ?? s['ubicacion'] ?? s['nombre'] ?? '')
            .toString()
            .trim();
        if (c.isNotEmpty) return c;
      }
    }
    return (medico['ciudad'] ?? medico['estado'] ?? '').toString().trim();
  }

  List<String> get _ciudadesOpciones {
    final setCiudades = <String>{};
    for (final item in _medicos) {
      if (item is Map) {
        final c = _ciudadDeMedico(item);
        if (c.isNotEmpty) setCiudades.add(c);
      }
    }
    final lista = setCiudades.toList()..sort();
    return ['Todas', ...lista];
  }

  List<String> get _especialidadesOpciones {
    final setEsp = <String>{};
    for (final item in _medicos) {
      if (item is Map) {
        final e = (item['especialidad_norm'] ?? '').toString().trim();
        if (e.isNotEmpty) setEsp.add(e);
      }
    }
    final lista = setEsp.toList()..sort();
    return ['Todas', ...lista];
  }

  List get _medicosFiltrados {
    final q = _busquedaCtrl.text.trim().toLowerCase();
    return _medicos.where((item) {
      if (item is! Map) return false;
      final id = (item['medico_id_norm'] ?? '').toString();
      final esp = (item['especialidad_norm'] ?? '').toString();
      final ciudad = _ciudadDeMedico(item);
      final nombre = (item['nombre_completo'] ?? '').toString().toLowerCase();

      if (_medicoSeleccionadoId != 'Todos' && id != _medicoSeleccionadoId) {
        return false;
      }
      if (_especialidadSeleccionada != 'Todas' && esp != _especialidadSeleccionada) {
        return false;
      }
      if (_ciudadSeleccionada != 'Todas' &&
          ciudad.toLowerCase() != _ciudadSeleccionada.toLowerCase()) {
        return false;
      }
      if (q.isNotEmpty && !nombre.contains(q) && !esp.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
  }

  void _mostrarBioMedico(Map medico) {
    final tema = AppThemeController.instance;
    final nombre = (medico['nombre_completo'] ?? 'Especialista').toString();
    final esp = (medico['especialidad_norm'] ?? '').toString();
    final bio =
        (medico['bio'] ?? medico['tagline'] ?? medico['presentacion'] ?? 'Sin biografía registrada.')
            .toString();
    final sedes = medico['sedes_norm'] is List ? medico['sedes_norm'] as List : [];

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(nombre),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(esp, style: TextStyle(fontWeight: FontWeight.bold, color: tema.primary)),
              const SizedBox(height: 10),
              Text(bio),
              if (sedes.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('Sedes de atención:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                ...sedes.map((s) {
                  final texto = s is Map
                      ? (s['nombre'] ?? s['ciudad'] ?? s['direccion'] ?? '').toString()
                      : s.toString();
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('• $texto'),
                  );
                }),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() => _medicoActivo = Map.from(medico));
            },
            child: const Text('Elegir y Agendar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    if (_cargando) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _error!,
              style: const TextStyle(color: Color(0xFF991B1B), fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _cargarCatalogoMedicos,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    if (_medicoActivo != null) {
      return AgendarCitaPacienteForm(
        usuario: Map.from(widget.usuario),
        medico: _medicoActivo!,
        onVolver: () => setState(() => _medicoActivo = null),
        onCitaAgendada: widget.onCitaAgendada,
      );
    }

    final filtrados = _medicosFiltrados;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Servicios y Especialistas',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            OutlinedButton.icon(
              onPressed: _cargarCatalogoMedicos,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Actualizar'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _construirBarraFiltros(tema),
        const SizedBox(height: 18),
        if (filtrados.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: tema.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Text(
              'No se encontraron especialistas con los filtros seleccionados.',
              textAlign: TextAlign.center,
              style: TextStyle(color: tema.textSecondary),
            ),
          )
        else
          ...filtrados.map((item) => _construirTarjetaMedico(tema, item as Map)),
      ],
    );
  }

  Widget _construirBarraFiltros(AppThemeController tema) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 220,
            child: TextField(
              controller: _busquedaCtrl,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search, size: 18),
                hintText: 'Buscar médico o especialidad',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          DropdownButton<String>(
            value: _ciudadSeleccionada,
            items: _ciudadesOpciones
                .map((c) => DropdownMenuItem<String>(value: c, child: Text('Ciudad: $c')))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _ciudadSeleccionada = v);
            },
          ),
          DropdownButton<String>(
            value: _especialidadSeleccionada,
            items: _especialidadesOpciones
                .map((e) => DropdownMenuItem<String>(value: e, child: Text('Especialidad: $e')))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _especialidadSeleccionada = v);
            },
          ),
          DropdownButton<String>(
            value: _medicoSeleccionadoId,
            items: [
              const DropdownMenuItem<String>(value: 'Todos', child: Text('Médico: Todos')),
              ..._medicos.map((rawM) {
                final mapM = rawM as Map;
                return DropdownMenuItem<String>(
                  value: (mapM['medico_id_norm'] ?? '').toString(),
                  child: Text((mapM['nombre_completo'] ?? '').toString()),
                );
              }),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _medicoSeleccionadoId = v);
            },
          ),
          TextButton(
            onPressed: () {
              _busquedaCtrl.clear();
              setState(() {
                _ciudadSeleccionada = 'Todas';
                _especialidadSeleccionada = 'Todas';
                _medicoSeleccionadoId = 'Todos';
              });
            },
            child: const Text('Limpiar filtros'),
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaMedico(AppThemeController tema, Map medico) {
    final nombre = (medico['nombre_completo'] ?? 'Especialista').toString();
    final esp = (medico['especialidad_norm'] ?? '').toString();
    final ciudad = _ciudadDeMedico(medico);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: tema.primary.withValues(alpha: 0.12),
            child: Icon(Icons.person_rounded, color: tema.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nombre,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: tema.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  esp,
                  style: TextStyle(fontSize: 13, color: tema.primary, fontWeight: FontWeight.w600),
                ),
                if (ciudad.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Sede / Ciudad: $ciudad',
                      style: TextStyle(fontSize: 12, color: tema.textSecondary)),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => _mostrarBioMedico(medico),
                      child: const Text('Ver Bio'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tema.primary,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => setState(() => _medicoActivo = Map.from(medico)),
                      icon: const Icon(Icons.event_available, size: 16),
                      label: const Text('Seleccionar Servicios y Horario'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}