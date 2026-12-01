import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:url_launcher/url_launcher.dart';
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
  final MapController _mapController = MapController();

  bool _cargando = true;
  String? _error;

  List _medicos = [];
  List _ubicacionesCatalogo = [];
  List _especialidadesCatalogo = [];

  String _paisSeleccionado = 'Todos';
  String _estadoSeleccionado = 'Todos';
  String _ciudadSeleccionada = 'Todas';
  String _especialidadSeleccionada = 'Todas';
  String _medicoSeleccionadoId = 'Todos';

  // El mapa es secundario: oculto por defecto para dar protagonismo a los especialistas
  bool _mostrarMapa = false;
  double _zoomMapa = 12.0;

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
    if (fuente is List) return fuente;
    if (fuente is Map) {
      for (final key in ['medicos', 'data', 'items', 'servicios', 'calendarios', 'sedes', 'dias']) {
        if (fuente[key] is List) {
          return fuente[key] as List;
        }
      }
    }
    return [];
  }

  List _decodificarSedes(dynamic sedesRaw) {
    if (sedesRaw is List) return sedesRaw;
    if (sedesRaw is String && sedesRaw.trim().startsWith('[')) {
      try {
        final dec = jsonDecode(sedesRaw);
        if (dec is List) return dec;
      } catch (_) {}
    }
    return [];
  }

  String _resolverAvatarUrl(Map m) {
    final candidatos = [
      m['avatar_url'],
      m['avatar'],
      m['foto_url'],
      m['foto'],
      m['imagen_url'],
      m['perfil_avatar'],
    ];
    for (final c in candidatos) {
      final url = (c ?? '').toString().trim();
      if (url.isNotEmpty && url != 'null') {
        if (url.startsWith('http://')) {
          return url.replaceFirst('http://', 'https://');
        }
        return url;
      }
    }
    return '';
  }

  Future _cargarCatalogoMedicos() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    final resultados = await Future.wait([
      ApiService.obtenerMedicosDisponibles(),
      ApiService.obtenerCatalogos(),
    ]);

    if (!mounted) return;

    final resMed = resultados[0];
    final resCat = resultados[1];

    final List ubicaciones = [];
    final List especialidades = [];

    if (resCat is Map && (resCat['status'] == 'success' || resCat['ok'] == true || resCat['data'] != null)) {
      final dataCat = resCat['data'] is Map ? resCat['data'] as Map : resCat;
      if (dataCat['ubicaciones_permitidas'] is List) {
        for (final u in dataCat['ubicaciones_permitidas'] as List) {
          if (u is Map) {
            final activo = (u['activo'] ?? 1).toString();
            if (activo != '0' && activo.toLowerCase() != 'false') {
              ubicaciones.add(Map.from(u));
            }
          }
        }
      }
      if (dataCat['especialidades'] is List) {
        for (final e in dataCat['especialidades'] as List) {
          final nom = (e is Map ? (e['nombre'] ?? e['especialidad'] ?? '') : e).toString().trim();
          if (nom.isNotEmpty) {
            especialidades.add(nom);
          }
        }
      }
    }

    final esOk = resMed is Map &&
        (resMed['status'] == 'success' || resMed['ok'] == true || resMed['data'] != null);

    if (esOk) {
      final raw = _extraerLista(resMed['data'] ?? resMed);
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
        m['avatar_norm'] = _resolverAvatarUrl(m);

        final sedesRaw = _decodificarSedes(m['sedes'] ?? m['sedes_multiples']);
        final sedesList = [];
        for (final s in sedesRaw) {
          if (s is Map) {
            final sedeMap = Map.from(s);
            sedeMap['pais_norm'] = (sedeMap['pais'] ?? m['pais'] ?? 'Venezuela').toString().trim();
            sedeMap['estado_norm'] = (sedeMap['estado'] ?? m['estado'] ?? '').toString().trim();
            sedeMap['ciudad_norm'] = (sedeMap['ciudad'] ?? sedeMap['ubicacion'] ?? '').toString().trim();
            sedeMap['direccion_norm'] = (sedeMap['direccion'] ?? sedeMap['nombre'] ?? '').toString().trim();
            sedesList.add(sedeMap);
          } else if (s != null && s.toString().trim().isNotEmpty) {
            sedesList.add({
              'nombre': s.toString().trim(),
              'pais_norm': (m['pais'] ?? 'Venezuela').toString().trim(),
              'estado_norm': (m['estado'] ?? '').toString().trim(),
              'ciudad_norm': s.toString().trim(),
              'direccion_norm': s.toString().trim(),
            });
          }
        }

        if (sedesList.isEmpty) {
          final paisFb = (m['pais'] ?? m['pais_fiscal'] ?? '').toString().trim();
          final estadoFb = (m['estado'] ?? m['estado_fiscal'] ?? '').toString().trim();
          final ciudadFb = (m['ciudad'] ?? m['sede'] ?? '').toString().trim();
          final dirFb = (m['direccion_detalle'] ?? m['direccion'] ?? m['direccion_fiscal'] ?? '').toString().trim();
          if (paisFb.isNotEmpty || estadoFb.isNotEmpty || ciudadFb.isNotEmpty || dirFb.isNotEmpty) {
            sedesList.add({
              'nombre': 'Consultorio Principal',
              'pais_norm': paisFb.isNotEmpty ? paisFb : 'Venezuela',
              'estado_norm': estadoFb,
              'ciudad_norm': ciudadFb,
              'direccion_norm': dirFb,
              'lat': m['lat'] ?? m['latitud'],
              'lng': m['lng'] ?? m['longitud'],
            });
          }
        }
        m['sedes_norm'] = sedesList;

        final key = m['medico_id_norm'].toString();
        if (key.isNotEmpty) {
          if (mapaPorId.containsKey(key)) {
            final existente = mapaPorId[key] as Map;
            if ((existente['avatar_norm'] ?? '').toString().isEmpty &&
                (m['avatar_norm'] ?? '').toString().isNotEmpty) {
              existente['avatar_norm'] = m['avatar_norm'];
            }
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
        _ubicacionesCatalogo = ubicaciones;
        _especialidadesCatalogo = especialidades;
        _cargando = false;
      });
    } else {
      setState(() {
        _cargando = false;
        _error = (resMed is Map ? resMed['mensaje']?.toString() : null) ??
            'No se pudieron cargar los especialistas disponibles.';
      });
    }
  }

  List _sedesDeMedico(Map medico) {
    return medico['sedes_norm'] is List ? medico['sedes_norm'] as List : [];
  }

  List<String> get _paisesOpciones {
    final setPaises = <String>{};
    for (final u in _ubicacionesCatalogo) {
      if (u is Map) {
        final p = (u['pais'] ?? '').toString().trim();
        if (p.isNotEmpty) setPaises.add(p);
      }
    }
    for (final item in _medicos) {
      if (item is Map) {
        for (final s in _sedesDeMedico(item)) {
          if (s is Map) {
            final p = (s['pais_norm'] ?? s['pais'] ?? '').toString().trim();
            if (p.isNotEmpty) setPaises.add(p);
          }
        }
      }
    }
    final lista = setPaises.toList()..sort();
    return ['Todos', ...lista];
  }

  List<String> get _estadosOpciones {
    final setEstados = <String>{};
    for (final u in _ubicacionesCatalogo) {
      if (u is Map) {
        final p = (u['pais'] ?? '').toString().trim();
        final e = (u['estado'] ?? '').toString().trim();
        if (e.isNotEmpty && (_paisSeleccionado == 'Todos' || p.toLowerCase() == _paisSeleccionado.toLowerCase())) {
          setEstados.add(e);
        }
      }
    }
    for (final item in _medicos) {
      if (item is Map) {
        for (final s in _sedesDeMedico(item)) {
          if (s is Map) {
            final p = (s['pais_norm'] ?? s['pais'] ?? '').toString().trim();
            final e = (s['estado_norm'] ?? s['estado'] ?? '').toString().trim();
            if (e.isNotEmpty && (_paisSeleccionado == 'Todos' || p.toLowerCase() == _paisSeleccionado.toLowerCase())) {
              setEstados.add(e);
            }
          }
        }
      }
    }
    final lista = setEstados.toList()..sort();
    return ['Todos', ...lista];
  }

  List<String> get _ciudadesOpciones {
    final setCiudades = <String>{};
    for (final u in _ubicacionesCatalogo) {
      if (u is Map) {
        final p = (u['pais'] ?? '').toString().trim();
        final e = (u['estado'] ?? '').toString().trim();
        final c = (u['ciudad'] ?? '').toString().trim();
        final okPais = _paisSeleccionado == 'Todos' || p.toLowerCase() == _paisSeleccionado.toLowerCase();
        final okEstado = _estadoSeleccionado == 'Todos' || e.toLowerCase() == _estadoSeleccionado.toLowerCase();
        if (c.isNotEmpty && okPais && okEstado) {
          setCiudades.add(c);
        }
      }
    }
    for (final item in _medicos) {
      if (item is Map) {
        for (final s in _sedesDeMedico(item)) {
          if (s is Map) {
            final p = (s['pais_norm'] ?? s['pais'] ?? '').toString().trim();
            final e = (s['estado_norm'] ?? s['estado'] ?? '').toString().trim();
            final c = (s['ciudad_norm'] ?? s['ciudad'] ?? '').toString().trim();
            final okPais = _paisSeleccionado == 'Todos' || p.toLowerCase() == _paisSeleccionado.toLowerCase();
            final okEstado = _estadoSeleccionado == 'Todos' || e.toLowerCase() == _estadoSeleccionado.toLowerCase();
            if (c.isNotEmpty && okPais && okEstado) {
              setCiudades.add(c);
            }
          }
        }
      }
    }
    final lista = setCiudades.toList()..sort();
    return ['Todas', ...lista];
  }

  List<String> get _especialidadesOpciones {
    final setEsp = <String>{};
    for (final esp in _especialidadesCatalogo) {
      final limpio = esp.toString().trim();
      if (limpio.isNotEmpty) setEsp.add(limpio);
    }
    for (final item in _medicos) {
      if (item is Map) {
        final e = (item['especialidad_norm'] ?? '').toString().trim();
        if (e.isNotEmpty) setEsp.add(e);
      }
    }
    final lista = setEsp.toList()..sort();
    return ['Todas', ...lista];
  }

  bool _sedeCoincideFiltro(Map s) {
    final p = (s['pais_norm'] ?? s['pais'] ?? '').toString().trim();
    final e = (s['estado_norm'] ?? s['estado'] ?? '').toString().trim();
    final c = (s['ciudad_norm'] ?? s['ciudad'] ?? '').toString().trim();

    final okPais = _paisSeleccionado == 'Todos' || p.toLowerCase() == _paisSeleccionado.toLowerCase();
    final okEstado = _estadoSeleccionado == 'Todos' || e.toLowerCase() == _estadoSeleccionado.toLowerCase();
    final okCiudad = _ciudadSeleccionada == 'Todas' || c.toLowerCase() == _ciudadSeleccionada.toLowerCase();

    return okPais && okEstado && okCiudad;
  }

  bool _medicoCoincideUbicacion(Map medico) {
    final sedes = _sedesDeMedico(medico);
    if (_paisSeleccionado == 'Todos' &&
        _estadoSeleccionado == 'Todos' &&
        _ciudadSeleccionada == 'Todas') {
      return true;
    }

    if (sedes.isEmpty) {
      final p = (medico['pais'] ?? '').toString().trim();
      final e = (medico['estado'] ?? '').toString().trim();
      final c = (medico['ciudad'] ?? '').toString().trim();
      final okPais = _paisSeleccionado == 'Todos' || p.toLowerCase() == _paisSeleccionado.toLowerCase();
      final okEstado = _estadoSeleccionado == 'Todos' || e.toLowerCase() == _estadoSeleccionado.toLowerCase();
      final okCiudad = _ciudadSeleccionada == 'Todas' || c.toLowerCase() == _ciudadSeleccionada.toLowerCase();
      return okPais && okEstado && okCiudad;
    }

    for (final s in sedes) {
      if (s is Map && _sedeCoincideFiltro(s)) {
        return true;
      }
    }
    return false;
  }

  List get _medicosFiltrados {
    final q = _busquedaCtrl.text.trim().toLowerCase();
    return _medicos.where((item) {
      if (item is! Map) return false;
      final id = (item['medico_id_norm'] ?? '').toString();
      final esp = (item['especialidad_norm'] ?? '').toString();
      final nombre = (item['nombre_completo'] ?? '').toString().toLowerCase();

      if (_medicoSeleccionadoId != 'Todos' && id != _medicoSeleccionadoId) {
        return false;
      }
      if (_especialidadSeleccionada != 'Todas' &&
          esp.toLowerCase() != _especialidadSeleccionada.toLowerCase()) {
        return false;
      }
      if (!_medicoCoincideUbicacion(item)) {
        return false;
      }
      if (q.isNotEmpty) {
        final sedesTxt = _sedesDeMedico(item)
            .map((s) => s is Map
                ? '${s['pais_norm'] ?? ''} ${s['estado_norm'] ?? ''} ${s['ciudad_norm'] ?? ''} ${s['direccion_norm'] ?? ''}'
                : s.toString())
            .join(' ')
            .toLowerCase();
        if (!nombre.contains(q) && !esp.toLowerCase().contains(q) && !sedesTxt.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  // Solo toma coordenadas GPS reales guardadas por el médico (sin inventar por ciudad)
  LatLng? _coordenadasRealesSede(Map s) {
    final lat = double.tryParse((s['lat'] ?? s['latitud'] ?? '').toString().trim());
    final lng = double.tryParse((s['lng'] ?? s['longitud'] ?? '').toString().trim());
    if (lat != null && lng != null && (lat.abs() > 0.0001 || lng.abs() > 0.0001)) {
      return LatLng(lat, lng);
    }
    return null;
  }

  List _construirPinesMapa(List filtrados) {
    final pines = [];
    for (final item in filtrados) {
      if (item is! Map) continue;
      final sedes = _sedesDeMedico(item);
      for (int i = 0; i < sedes.length; i++) {
        final s = sedes[i];
        if (s is! Map) continue;
        if (!_sedeCoincideFiltro(s)) continue;

        final puntoReal = _coordenadasRealesSede(s);
        if (puntoReal != null) {
          pines.add({
            'medico': item,
            'sede': s,
            'indice_sede': i + 1,
            'punto': puntoReal,
          });
        }
      }
    }
    return pines;
  }

  LatLng _calcularCentroMapa(List pines) {
    if (pines.isNotEmpty) {
      double sumLat = 0;
      double sumLng = 0;
      for (final p in pines) {
        final pt = (p as Map)['punto'] as LatLng;
        sumLat += pt.latitude;
        sumLng += pt.longitude;
      }
      return LatLng(sumLat / pines.length, sumLng / pines.length);
    }
    return const LatLng(10.4806, -66.9036);
  }

  void _centrarMapaEnPines(List pines) {
    if (!_mostrarMapa || pines.isEmpty) return;
    final centro = _calcularCentroMapa(pines);
    final zoomObjetivo = pines.length == 1 ? 15.5 : 12.0;
    _zoomMapa = zoomObjetivo;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        try {
          _mapController.move(centro, zoomObjetivo);
        } catch (_) {}
      }
    });
  }

  Future<void> _abrirEnMapsExterno(Map sede, String nombreMedico) async {
    final punto = _coordenadasRealesSede(sede);

    Uri url;
    if (punto != null) {
      url = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${punto.latitude},${punto.longitude}',
      );
    } else {
      final partes = [
        (sede['direccion_norm'] ?? sede['direccion'] ?? '').toString().trim(),
        (sede['ciudad_norm'] ?? sede['ciudad'] ?? '').toString().trim(),
        (sede['estado_norm'] ?? sede['estado'] ?? '').toString().trim(),
        (sede['pais_norm'] ?? sede['pais'] ?? '').toString().trim(),
      ].where((e) => e.isNotEmpty).join(', ');
      final query = Uri.encodeComponent(partes.isNotEmpty ? partes : nombreMedico);
      url = Uri.parse('https://www.google.com/maps/search/?api=1&query=$query');
    }
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  Widget _construirAvatarMedico(
    AppThemeController tema,
    Map medico, {
    double radio = 26,
    double borde = 0,
  }) {
    final avatarUrl = (medico['avatar_norm'] ?? '').toString().trim();
    final nombre = (medico['nombre_completo'] ?? 'M').toString();
    final limpio = nombre.replaceFirst(RegExp(r'^Dr\(a\)\.\s*', caseSensitive: false), '').trim();
    final inicial = limpio.isNotEmpty ? limpio[0].toUpperCase() : 'M';

    final avatar = CircleAvatar(
      radius: radio,
      backgroundColor: tema.primary.withValues(alpha: 0.14),
      backgroundImage: avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
      onBackgroundImageError: avatarUrl.isNotEmpty ? (_, __) {} : null,
      child: avatarUrl.isEmpty
          ? Text(
              inicial,
              style: TextStyle(
                fontSize: radio * 0.72,
                fontWeight: FontWeight.bold,
                color: tema.primary,
              ),
            )
          : null,
    );

    if (borde <= 0) return avatar;

    return Container(
      padding: EdgeInsets.all(borde),
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: tema.primary, width: borde),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 5, offset: Offset(0, 2)),
        ],
      ),
      child: avatar,
    );
  }

  void _mostrarFichaPinMedico(Map medico, Map sede, int indiceSede) {
    final tema = AppThemeController.instance;
    final nombre = (medico['nombre_completo'] ?? 'Especialista').toString();
    final esp = (medico['especialidad_norm'] ?? '').toString();
    final bio =
        (medico['bio'] ?? medico['tagline'] ?? medico['presentacion'] ?? '').toString().trim();

    final ciudad = (sede['ciudad_norm'] ?? sede['ciudad'] ?? '').toString().trim();
    final estado = (sede['estado_norm'] ?? sede['estado'] ?? '').toString().trim();
    final pais = (sede['pais_norm'] ?? sede['pais'] ?? '').toString().trim();
    final direccion = (sede['direccion_norm'] ?? sede['direccion'] ?? sede['nombre'] ?? '').toString().trim();
    final ubicacionTxt = [ciudad, estado, pais].where((e) => e.isNotEmpty).join(', ');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        contentPadding: const EdgeInsets.all(20),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _construirAvatarMedico(tema, medico, radio: 28, borde: 2),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nombre,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: tema.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          esp,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: tema.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              if (bio.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  bio,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: tema.textSecondary),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: tema.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: tema.borderSoft),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.location_on_rounded, color: tema.primary, size: 18),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Sede #$indiceSede${ubicacionTxt.isNotEmpty ? ' • $ubicacionTxt' : ''}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: tema.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (direccion.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        direccion,
                        style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                      ),
                    ],
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () => _abrirEnMapsExterno(sede, nombre),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.directions_outlined, size: 16, color: tema.primary),
                          const SizedBox(width: 5),
                          Text(
                            'Abrir ruta en Google Maps / Apple Maps',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: tema.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _mostrarBioMedico(medico);
                      },
                      child: const Text('Ver Perfil y Bio'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tema.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() => _medicoActivo = Map.from(medico));
                      },
                      icon: const Icon(Icons.event_available, size: 17),
                      label: const Text(
                        'Agendar Cita',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _mostrarMapaSedesMedico(Map medico) {
    final tema = AppThemeController.instance;
    final nombre = (medico['nombre_completo'] ?? 'Especialista').toString();
    final esp = (medico['especialidad_norm'] ?? '').toString();
    final sedes = _sedesDeMedico(medico);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.map_outlined, color: tema.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sedes de $nombre',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                  Text(
                    esp,
                    style: TextStyle(fontSize: 12, color: tema.primary, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(
            child: sedes.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'Este especialista aún no ha registrado sedes en el mapa.',
                      style: TextStyle(color: tema.textSecondary),
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: List.generate(sedes.length, (i) {
                      final s = sedes[i] is Map ? sedes[i] as Map : {'direccion_norm': sedes[i].toString()};
                      final pais = (s['pais_norm'] ?? s['pais'] ?? '').toString().trim();
                      final estado = (s['estado_norm'] ?? s['estado'] ?? '').toString().trim();
                      final ciudad = (s['ciudad_norm'] ?? s['ciudad'] ?? '').toString().trim();
                      final direccion = (s['direccion_norm'] ?? s['direccion'] ?? s['nombre'] ?? '').toString().trim();
                      final ubicacionLinea = [ciudad, estado, pais].where((e) => e.isNotEmpty).join(', ');
                      final punto = _coordenadasRealesSede(s);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: tema.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: tema.borderSoft),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.location_on_rounded, color: tema.primary, size: 20),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Sede #${i + 1}${ubicacionLinea.isNotEmpty ? ' • $ubicacionLinea' : ''}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: tema.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (direccion.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                direccion,
                                style: TextStyle(fontSize: 13, color: tema.textSecondary),
                              ),
                            ],
                            if (punto != null) ...[
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: double.infinity,
                                  height: 200,
                                  child: FlutterMap(
                                    options: MapOptions(
                                      initialCenter: punto,
                                      initialZoom: 16.0,
                                    ),
                                    children: [
                                      TileLayer(
                                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                        userAgentPackageName: 'com.ginevapp.front',
                                      ),
                                      MarkerLayer(
                                        markers: [
                                          Marker(
                                            point: punto,
                                            width: 44,
                                            height: 44,
                                            alignment: Alignment.topCenter,
                                            child: Icon(
                                              Icons.location_on_rounded,
                                              color: Colors.red.shade700,
                                              size: 42,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ] else ...[
                              const SizedBox(height: 8),
                              Text(
                                'El especialista aún no ha marcado el pin GPS exacto de esta sede.',
                                style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: tema.textSecondary),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerRight,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: tema.primary,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => _abrirEnMapsExterno(s, nombre),
                                icon: const Icon(Icons.directions_outlined, size: 17),
                                label: const Text('Cómo llegar (Google Maps / Apple Maps)'),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: tema.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              setState(() => _medicoActivo = Map.from(medico));
            },
            icon: const Icon(Icons.event_available, size: 16),
            label: const Text('Agendar Cita'),
          ),
        ],
      ),
    );
  }

  void _mostrarBioMedico(Map medico) {
    final tema = AppThemeController.instance;
    final nombre = (medico['nombre_completo'] ?? 'Especialista').toString();
    final esp = (medico['especialidad_norm'] ?? '').toString();
    final universidad = (medico['universidad'] ?? '').toString().trim();
    final mpps = (medico['mpps'] ?? '').toString().trim();
    final cmm = (medico['cmm'] ?? '').toString().trim();
    final bio =
        (medico['bio'] ?? medico['tagline'] ?? medico['presentacion'] ?? 'Sin biografía registrada.')
            .toString();
    final sedes = _sedesDeMedico(medico);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            _construirAvatarMedico(tema, medico, radio: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                nombre,
                style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(esp, style: TextStyle(fontWeight: FontWeight.bold, color: tema.primary)),
                if (universidad.isNotEmpty || mpps.isNotEmpty || cmm.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    [
                      if (universidad.isNotEmpty) 'Univ: $universidad',
                      if (mpps.isNotEmpty) 'MPPS: $mpps',
                      if (cmm.isNotEmpty) 'CMM: $cmm',
                    ].join(' • '),
                    style: TextStyle(fontSize: 12, color: tema.textSecondary),
                  ),
                ],
                const SizedBox(height: 10),
                Text(bio, style: TextStyle(color: tema.textPrimary)),
                if (sedes.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Sedes de atención:',
                    style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                  const SizedBox(height: 6),
                  ...sedes.map((s) {
                    if (s is Map) {
                      final ubic = [
                        (s['ciudad_norm'] ?? s['ciudad'] ?? '').toString(),
                        (s['estado_norm'] ?? s['estado'] ?? '').toString(),
                        (s['pais_norm'] ?? s['pais'] ?? '').toString(),
                      ].where((e) => e.isNotEmpty).join(', ');
                      final dir = (s['direccion_norm'] ?? s['direccion'] ?? s['nombre'] ?? '').toString();
                      final linea = [ubic, dir].where((e) => e.isNotEmpty).join(' — ');
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.location_on_outlined, size: 16, color: tema.primary),
                            const SizedBox(width: 6),
                            Expanded(child: Text(linea)),
                          ],
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text('• $s'),
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _mostrarMapaSedesMedico(medico);
            },
            icon: const Icon(Icons.map_outlined, size: 16),
            label: const Text('Ver en Mapa'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: tema.primary,
              foregroundColor: Colors.white,
            ),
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
    final pinesMapa = _construirPinesMapa(filtrados);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            Text(
              'Servicios y Especialistas',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: tema.textPrimary),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (pinesMapa.isNotEmpty)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _mostrarMapa ? Colors.white : tema.primary,
                      backgroundColor: _mostrarMapa ? tema.primary : Colors.transparent,
                      side: BorderSide(color: tema.primary),
                    ),
                    onPressed: () {
                      setState(() => _mostrarMapa = !_mostrarMapa);
                      if (_mostrarMapa) {
                        _centrarMapaEnPines(pinesMapa);
                      }
                    },
                    icon: const Icon(Icons.map_outlined, size: 16),
                    label: Text(
                      _mostrarMapa ? 'Ocultar Mapa' : 'Explorar en Mapa (${pinesMapa.length})',
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: _cargarCatalogoMedicos,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Actualizar'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        _construirBarraFiltros(tema, pinesMapa),
        if (_mostrarMapa && pinesMapa.isNotEmpty) ...[
          const SizedBox(height: 14),
          _construirMapaSecundarioEspecialistas(tema, pinesMapa),
        ],
        const SizedBox(height: 16),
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

  Widget _construirMapaSecundarioEspecialistas(AppThemeController tema, List pines) {
    final centroInicial = _calcularCentroMapa(pines);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.pin_drop_outlined, color: tema.primary, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Mapa de consultorios (${pines.length} ubicaciones guardadas) • Toca un avatar para agendar',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tema.textPrimary),
                ),
              ),
              TextButton.icon(
                onPressed: () => _centrarMapaEnPines(pines),
                icon: Icon(Icons.center_focus_strong, size: 15, color: tema.primary),
                label: const Text('Centrar', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: double.infinity,
              height: 230,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: centroInicial,
                      initialZoom: _zoomMapa,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.drag | InteractiveFlag.pinchZoom | InteractiveFlag.doubleTapZoom,
                      ),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.ginevapp.front',
                      ),
                      MarkerLayer(
                        markers: pines.map((p) {
                          final pinMap = p as Map;
                          final medico = pinMap['medico'] as Map;
                          final sede = pinMap['sede'] as Map;
                          final indiceSede = (pinMap['indice_sede'] ?? 1) as int;
                          final punto = pinMap['punto'] as LatLng;
                          final nombre = (medico['nombre_completo'] ?? 'Médico').toString();

                          return Marker(
                            point: punto,
                            width: 54,
                            height: 62,
                            alignment: Alignment.topCenter,
                            child: GestureDetector(
                              onTap: () => _mostrarFichaPinMedico(medico, sede, indiceSede),
                              child: Tooltip(
                                message: '$nombre • ${medico['especialidad_norm'] ?? ''}',
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _construirAvatarMedico(tema, medico, radio: 19, borde: 2.5),
                                    CustomPaint(
                                      size: const Size(12, 7),
                                      painter: _TrianguloPinPainter(color: tema.primary),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Column(
                      children: [
                        _botonZoomMapa(
                          icon: Icons.add,
                          onTap: () {
                            try {
                              final z = (_mapController.camera.zoom + 1).clamp(3.0, 19.0);
                              _zoomMapa = z;
                              _mapController.move(_mapController.camera.center, z);
                            } catch (_) {}
                          },
                        ),
                        const SizedBox(height: 4),
                        _botonZoomMapa(
                          icon: Icons.remove,
                          onTap: () {
                            try {
                              final z = (_mapController.camera.zoom - 1).clamp(3.0, 19.0);
                              _zoomMapa = z;
                              _mapController.move(_mapController.camera.center, z);
                            } catch (_) {}
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _botonZoomMapa({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: Colors.white,
      elevation: 2,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: 30,
          height: 30,
          child: Icon(icon, size: 17, color: Colors.black87),
        ),
      ),
    );
  }

  Widget _construirBarraFiltros(AppThemeController tema, List pinesActuales) {
    final paisesOpts = _paisesOpciones;
    if (!paisesOpts.contains(_paisSeleccionado)) {
      _paisSeleccionado = 'Todos';
    }

    final estadosOpts = _estadosOpciones;
    if (!estadosOpts.contains(_estadoSeleccionado)) {
      _estadoSeleccionado = 'Todos';
    }

    final ciudadesOpts = _ciudadesOpciones;
    if (!ciudadesOpts.contains(_ciudadSeleccionada)) {
      _ciudadSeleccionada = 'Todas';
    }

    final espOpts = _especialidadesOpciones;
    if (!espOpts.contains(_especialidadSeleccionada)) {
      _especialidadSeleccionada = 'Todas';
    }

    final esEscritorio = MediaQuery.of(context).size.width >= 900;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: esEscritorio ? 250 : double.infinity,
            child: TextField(
              controller: _busquedaCtrl,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: tema.surface,
                prefixIcon: const Icon(Icons.search, size: 18),
                hintText: 'Buscar médico, especialidad o sede...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          SizedBox(
            width: esEscritorio ? 185 : double.infinity,
            child: DropdownButtonFormField<String>(
              value: _paisSeleccionado,
              isExpanded: true,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'País',
                filled: true,
                fillColor: tema.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              items: paisesOpts
                  .map((p) => DropdownMenuItem<String>(
                        value: p,
                        child: Text(p, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _paisSeleccionado = v;
                    _estadoSeleccionado = 'Todos';
                    _ciudadSeleccionada = 'Todas';
                  });
                  _centrarMapaEnPines(_construirPinesMapa(_medicosFiltrados));
                }
              },
            ),
          ),
          SizedBox(
            width: esEscritorio ? 195 : double.infinity,
            child: DropdownButtonFormField<String>(
              value: _estadoSeleccionado,
              isExpanded: true,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Estado / Región',
                filled: true,
                fillColor: tema.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              items: estadosOpts
                  .map((e) => DropdownMenuItem<String>(
                        value: e,
                        child: Text(e, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _estadoSeleccionado = v;
                    _ciudadSeleccionada = 'Todas';
                  });
                  _centrarMapaEnPines(_construirPinesMapa(_medicosFiltrados));
                }
              },
            ),
          ),
          SizedBox(
            width: esEscritorio ? 195 : double.infinity,
            child: DropdownButtonFormField<String>(
              value: _ciudadSeleccionada,
              isExpanded: true,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Ciudad',
                filled: true,
                fillColor: tema.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              items: ciudadesOpts
                  .map((c) => DropdownMenuItem<String>(
                        value: c,
                        child: Text(c, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() => _ciudadSeleccionada = v);
                  _centrarMapaEnPines(_construirPinesMapa(_medicosFiltrados));
                }
              },
            ),
          ),
          SizedBox(
            width: esEscritorio ? 225 : double.infinity,
            child: DropdownButtonFormField<String>(
              value: _especialidadSeleccionada,
              isExpanded: true,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Especialidad',
                filled: true,
                fillColor: tema.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              items: espOpts
                  .map((e) => DropdownMenuItem<String>(
                        value: e,
                        child: Text(e, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() => _especialidadSeleccionada = v);
                  _centrarMapaEnPines(_construirPinesMapa(_medicosFiltrados));
                }
              },
            ),
          ),
          SizedBox(
            width: esEscritorio ? 215 : double.infinity,
            child: DropdownButtonFormField<String>(
              value: _medicoSeleccionadoId,
              isExpanded: true,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Médico Especialista',
                filled: true,
                fillColor: tema.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              items: [
                const DropdownMenuItem<String>(value: 'Todos', child: Text('Todos los médicos')),
                ..._medicos.map((rawM) {
                  final mapM = rawM as Map;
                  return DropdownMenuItem<String>(
                    value: (mapM['medico_id_norm'] ?? '').toString(),
                    child: Text(
                      (mapM['nombre_completo'] ?? '').toString(),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() => _medicoSeleccionadoId = v);
                  _centrarMapaEnPines(_construirPinesMapa(_medicosFiltrados));
                }
              },
            ),
          ),
          TextButton.icon(
            onPressed: () {
              _busquedaCtrl.clear();
              setState(() {
                _paisSeleccionado = 'Todos';
                _estadoSeleccionado = 'Todos';
                _ciudadSeleccionada = 'Todas';
                _especialidadSeleccionada = 'Todas';
                _medicoSeleccionadoId = 'Todos';
              });
              _centrarMapaEnPines(_construirPinesMapa(_medicosFiltrados));
            },
            icon: const Icon(Icons.filter_alt_off_outlined, size: 17),
            label: const Text('Limpiar filtros'),
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaMedico(AppThemeController tema, Map medico) {
    final nombre = (medico['nombre_completo'] ?? 'Especialista').toString();
    final esp = (medico['especialidad_norm'] ?? '').toString();
    final sedes = _sedesDeMedico(medico);

    final resumenSedes = sedes
        .map((s) {
          if (s is Map) {
            final ciudad = (s['ciudad_norm'] ?? s['ciudad'] ?? '').toString().trim();
            final estado = (s['estado_norm'] ?? s['estado'] ?? '').toString().trim();
            final pais = (s['pais_norm'] ?? s['pais'] ?? '').toString().trim();
            return [ciudad, estado, pais].where((e) => e.isNotEmpty).join(', ');
          }
          return s.toString().trim();
        })
        .where((e) => e.isNotEmpty)
        .toSet()
        .join('  •  ');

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
          _construirAvatarMedico(tema, medico, radio: 28),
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
                if (resumenSedes.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined, size: 15, color: tema.textSecondary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          resumenSedes,
                          style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                        ),
                      ),
                    ],
                  ),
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
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tema.primary,
                        side: BorderSide(color: tema.primary),
                      ),
                      onPressed: () => _mostrarMapaSedesMedico(medico),
                      icon: const Icon(Icons.map_outlined, size: 16),
                      label: const Text('Ver en Mapa'),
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

class _TrianguloPinPainter extends CustomPainter {
  final Color color;

  const _TrianguloPinPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _TrianguloPinPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}