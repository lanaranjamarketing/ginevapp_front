import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';
import '../formularios/agendar_cita_paciente_form.dart';

class ServiciosPacienteTab extends StatefulWidget {
  final Map usuario;
  final VoidCallback onCitaAgendada;

  const ServiciosPacienteTab({
    super.key,
    required this.usuario,
    required this.onCitaAgendada,
  });

  @override
  State<ServiciosPacienteTab> createState() => _ServiciosPacienteTabState();
}

class _ServiciosPacienteTabState extends State<ServiciosPacienteTab> {
  bool _cargando = true;
  bool _vistaMapa = false;

  List> _medicos = [];
  List> _ubicacionesPermitidas = [];

  // Filtros del Marketplace
  String _paisFiltro = 'Todos';
  String _estadoFiltro = 'Todos';
  String _ciudadFiltro = 'Todas';
  String _especialidadFiltro = 'Todas';
  int _medicoIdFiltro = 0;
  final _busquedaCtrl = TextEditingController();

  // Control del Mapa Interactivo
  final MapController _mapController = MapController();
  String _regionMapaSel = 'Todo Venezuela';
  Map<String, dynamic>? _pinSeleccionado;

  // Médico seleccionado para ver servicios y agendar
  Map<String, dynamic>? _medicoSeleccionado;
  List<int> _serviciosSeleccionadosIds = [];

  // Coordenadas y zoom de referencia para regiones y ciudades permitidas
  static const Map<String, List<double>> _centrosRegiones = {
    'todo venezuela': [7.8000, -66.1000, 5.8],
    'venezuela': [7.8000, -66.1000, 5.8],
    'caracas': [10.4806, -66.9036, 12.2],
    'distrito capital': [10.4806, -66.9036, 12.0],
    'chacao': [10.4910, -66.8536, 13.5],
    'el hatillo': [10.4227, -66.8260, 13.0],
    'los teques': [10.3445, -66.9989, 13.0],
    'guarenas': [10.4701, -66.6075, 13.0],
    'guatire': [10.4762, -66.5425, 13.0],
    'miranda': [10.4500, -66.7500, 10.5],
    'maracaibo': [10.6427, -71.6125, 12.0],
    'san francisco': [10.5833, -71.6333, 12.5],
    'cabimas': [10.4000, -71.4400, 12.5],
    'ciudad ojeda': [10.1972, -71.3186, 12.5],
    'zulia': [10.5000, -71.6000, 9.0],
    'valencia': [10.1621, -68.0077, 12.0],
    'naguanagua': [10.2586, -68.0125, 13.0],
    'san diego': [10.2547, -67.9531, 13.0],
    'puerto cabello': [10.4678, -68.0125, 12.5],
    'guacara': [10.2333, -67.8667, 12.5],
    'carabobo': [10.2000, -68.0000, 10.2],
    'maracay': [10.2469, -67.5958, 12.0],
    'turmero': [10.2300, -67.4700, 13.0],
    'cagua': [10.1869, -67.4586, 13.0],
    'la victoria': [10.2250, -67.3300, 12.8],
    'aragua': [10.2200, -67.5000, 10.2],
    'barquisimeto': [10.0678, -69.3474, 12.0],
    'cabudare': [10.0289, -69.2564, 13.0],
    'carora': [10.1750, -70.0778, 12.5],
    'lara': [10.0700, -69.3500, 9.8],
    'barcelona': [10.1363, -64.6863, 12.2],
    'lecheria': [10.1942, -64.6914, 13.5],
    'lechería': [10.1942, -64.6914, 13.5],
    'anzoategui': [10.1500, -64.6900, 9.8],
    'anzoátegui': [10.1500, -64.6900, 9.8],
    'merida': [8.5897, -71.1561, 12.2],
    'mérida': [8.5897, -71.1561, 12.2],
    'san cristobal': [7.7669, -72.2250, 12.2],
    'san cristóbal': [7.7669, -72.2250, 12.2],
    'tachira': [7.8000, -72.2000, 9.8],
    'táchira': [7.8000, -72.2000, 9.8],
    'puerto ordaz': [8.2969, -62.7117, 12.0],
    'ciudad guayana': [8.3512, -62.6410, 11.8],
    'bolivar': [8.2500, -62.7500, 8.8],
    'bolívar': [8.2500, -62.7500, 8.8],
    'porlamar': [10.9577, -63.8697, 12.5],
    'nueva esparta': [10.9900, -63.9100, 10.8],
    'maturin': [9.7469, -63.1833, 12.0],
    'maturín': [9.7469, -63.1833, 12.0],
    'monagas': [9.7500, -63.1800, 9.5],
  };

  @override
  void initState() {
    super.initState();
    _cargarMarketplace();
  }

  @override
  void dispose() {
    _busquedaCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarMarketplace() async {
    setState(() => _cargando = true);

    final resultados = await Future.wait([
      ApiService.obtenerMarketplaceServicios(),
      ApiService.obtenerCatalogos(),
    ]);

    if (!mounted) return;

    final resMarket = resultados[0];
    final resCat = resultados[1];

    final listaMedicos = >[];
    if (resMarket is Map && resMarket['status'] == 'success' && resMarket['medicos'] is List) {
      for (final m in (resMarket['medicos'] as List)) {
        if (m is Map) {
          listaMedicos.add(Map<String, dynamic>.from(m));
        }
      }
    }

    final listaUbicaciones = >[];
    if (resCat is Map && resCat['status'] == 'success' && resCat['data'] is Map) {
      final catData = resCat['data'] as Map;
      if (catData['ubicaciones_permitidas'] is List) {
        for (final u in (catData['ubicaciones_permitidas'] as List)) {
          if (u is Map) {
            final activo = (u['activo'] ?? 1).toString();
            if (activo == '0' || activo.toLowerCase() == 'false') continue;
            listaUbicaciones.add(Map<String, dynamic>.from(u));
          }
        }
      }
    }

    setState(() {
      _medicos = listaMedicos;
      _ubicacionesPermitidas = listaUbicaciones;
      _cargando = false;
    });
  }

  String _nombreCompletoMedico(Map<String, dynamic> med) {
    final sexo = (med['sexo'] ?? '').toString().toLowerCase();
    final prefijo = sexo == 'femenino' ? 'Dra.' : (sexo == 'masculino' ? 'Dr.' : 'Dr(a).');
    final nom = (med['nombre'] ?? '').toString().trim();
    final segNom = (med['segundo_nombre'] ?? '').toString().trim();
    final ape = (med['apellido'] ?? '').toString().trim();
    final segApe = (med['segundo_apellido'] ?? '').toString().trim();
    final full = [nom, segNom, ape, segApe].where((e) => e.isNotEmpty).join(' ');
    return full.isNotEmpty ? '$prefijo $full' : 'Especialista Médico';
  }

  String _inicialesMedico(Map<String, dynamic> med) {
    final nom = (med['nombre'] ?? '').toString().trim();
    final ape = (med['apellido'] ?? '').toString().trim();
    final i1 = nom.isNotEmpty ? nom[0].toUpperCase() : 'M';
    final i2 = ape.isNotEmpty ? ape[0].toUpperCase() : '';
    return '$i1$i2';
  }

  String _normalizarUrlAvatar(String raw) {
    final val = raw.trim();
    if (val.isEmpty || val.toLowerCase() == 'null') return '';
    if (val.startsWith('http://')) {
      return val.replaceFirst('http://', 'https://');
    }
    if (val.startsWith('https://')) return val;
    final clean = val.startsWith('/') ? val : '/$val';
    return 'https://api.ginevapp.com$clean';
  }

  List> _sedesDeMedico(Map<String, dynamic> med) {
    final res = >[];
    if (med['sedes'] is List) {
      for (final s in (med['sedes'] as List)) {
        if (s is Map) {
          res.add(Map<String, dynamic>.from(s));
        }
      }
    }
    if (res.isEmpty) {
      res.add({
        'nombre': 'Consultorio Principal',
        'pais': (med['pais'] ?? 'Venezuela').toString(),
        'estado': (med['estado'] ?? '').toString(),
        'ciudad': (med['ciudad'] ?? '').toString(),
        'direccion': (med['direccion_detalle'] ?? '').toString(),
        'lat': med['lat'],
        'lng': med['lng'],
      });
    }
    return res;
  }

  List> _serviciosDeMedico(Map<String, dynamic> med) {
    final res = >[];
    if (med['servicios'] is List) {
      for (final s in (med['servicios'] as List)) {
        if (s is Map) {
          res.add(Map<String, dynamic>.from(s));
        }
      }
    }
    return res;
  }

  List<String> get _paisesDisponibles {
    final set = <String>{'Todos'};
    for (final u in _ubicacionesPermitidas) {
      final p = (u['pais'] ?? '').toString().trim();
      if (p.isNotEmpty) set.add(p);
    }
    for (final m in _medicos) {
      for (final s in _sedesDeMedico(m)) {
        final p = (s['pais'] ?? '').toString().trim();
        if (p.isNotEmpty) set.add(p);
      }
    }
    return set.toList();
  }

  List<String> get _estadosDisponibles {
    final set = <String>{'Todos'};
    for (final u in _ubicacionesPermitidas) {
      final p = (u['pais'] ?? '').toString().trim();
      final e = (u['estado'] ?? '').toString().trim();
      if (_paisFiltro != 'Todos' && p.toLowerCase() != _paisFiltro.toLowerCase()) continue;
      if (e.isNotEmpty) set.add(e);
    }
    for (final m in _medicos) {
      for (final s in _sedesDeMedico(m)) {
        final p = (s['pais'] ?? '').toString().trim();
        final e = (s['estado'] ?? '').toString().trim();
        if (_paisFiltro != 'Todos' && p.toLowerCase() != _paisFiltro.toLowerCase()) continue;
        if (e.isNotEmpty) set.add(e);
      }
    }
    return set.toList();
  }

  List<String> get _ciudadesDisponibles {
    final set = <String>{'Todas'};
    for (final u in _ubicacionesPermitidas) {
      final p = (u['pais'] ?? '').toString().trim();
      final e = (u['estado'] ?? '').toString().trim();
      final c = (u['ciudad'] ?? '').toString().trim();
      if (_paisFiltro != 'Todos' && p.toLowerCase() != _paisFiltro.toLowerCase()) continue;
      if (_estadoFiltro != 'Todos' && e.toLowerCase() != _estadoFiltro.toLowerCase()) continue;
      if (c.isNotEmpty) set.add(c);
    }
    for (final m in _medicos) {
      for (final s in _sedesDeMedico(m)) {
        final p = (s['pais'] ?? '').toString().trim();
        final e = (s['estado'] ?? '').toString().trim();
        final c = (s['ciudad'] ?? '').toString().trim();
        if (_paisFiltro != 'Todos' && p.toLowerCase() != _paisFiltro.toLowerCase()) continue;
        if (_estadoFiltro != 'Todos' && e.toLowerCase() != _estadoFiltro.toLowerCase()) continue;
        if (c.isNotEmpty) set.add(c);
      }
    }
    return set.toList();
  }

  List<String> get _especialidadesDisponibles {
    final set = <String>{'Todas'};
    for (final m in _medicos) {
      final esp = (m['especialidad'] ?? '').toString().trim();
      if (esp.isNotEmpty) set.add(esp);
    }
    return set.toList();
  }

  List<String> get _opcionesRegionesMapa {
    final opciones = <String>['Todo Venezuela', 'Caracas'];
    final vistos = <String>{'todo venezuela', 'caracas'};

    for (final u in _ubicacionesPermitidas) {
      final ciudad = (u['ciudad'] ?? '').toString().trim();
      final estado = (u['estado'] ?? '').toString().trim();
      if (ciudad.isNotEmpty && !vistos.contains(ciudad.toLowerCase())) {
        vistos.add(ciudad.toLowerCase());
        opciones.add(ciudad);
      }
      if (estado.isNotEmpty && !vistos.contains(estado.toLowerCase())) {
        vistos.add(estado.toLowerCase());
        opciones.add(estado);
      }
    }

    for (final m in _medicos) {
      for (final s in _sedesDeMedico(m)) {
        final ciudad = (s['ciudad'] ?? '').toString().trim();
        final estado = (s['estado'] ?? '').toString().trim();
        if (ciudad.isNotEmpty && !vistos.contains(ciudad.toLowerCase())) {
          vistos.add(ciudad.toLowerCase());
          opciones.add(ciudad);
        }
        if (estado.isNotEmpty && !vistos.contains(estado.toLowerCase())) {
          vistos.add(estado.toLowerCase());
          opciones.add(estado);
        }
      }
    }
    return opciones;
  }

  List> get _medicosFiltrados {
    final q = _busquedaCtrl.text.trim().toLowerCase();

    return _medicos.where((med) {
      final uid = int.tryParse((med['user_id'] ?? med['id'] ?? '0').toString()) ?? 0;
      if (_medicoIdFiltro > 0 && uid != _medicoIdFiltro) return false;

      final esp = (med['especialidad'] ?? '').toString().trim();
      if (_especialidadFiltro != 'Todas' && esp.toLowerCase() != _especialidadFiltro.toLowerCase()) {
        return false;
      }

      final sedes = _sedesDeMedico(med);
      if (_paisFiltro != 'Todos') {
        final okPais = sedes.any(
          (s) => (s['pais'] ?? '').toString().trim().toLowerCase() == _paisFiltro.toLowerCase(),
        );
        if (!okPais) return false;
      }

      if (_estadoFiltro != 'Todos') {
        final okEstado = sedes.any(
          (s) => (s['estado'] ?? '').toString().trim().toLowerCase() == _estadoFiltro.toLowerCase(),
        );
        if (!okEstado) return false;
      }

      if (_ciudadFiltro != 'Todas') {
        final okCiudad = sedes.any(
          (s) => (s['ciudad'] ?? '').toString().trim().toLowerCase() == _ciudadFiltro.toLowerCase(),
        );
        if (!okCiudad) return false;
      }

      if (q.isNotEmpty) {
        final nombreDoc = _nombreCompletoMedico(med).toLowerCase();
        final bio = (med['bio'] ?? med['tagline'] ?? '').toString().toLowerCase();
        final ubicacionesTxt = sedes
            .map((s) => '${s['ciudad'] ?? ''} ${s['estado'] ?? ''} ${s['direccion'] ?? ''}')
            .join(' ')
            .toLowerCase();
        final serviciosTxt = _serviciosDeMedico(med)
            .map((srv) => '${srv['nombre_servicio'] ?? ''} ${srv['descripcion'] ?? ''}')
            .join(' ')
            .toLowerCase();

        if (!nombreDoc.contains(q) &&
            !esp.toLowerCase().contains(q) &&
            !bio.contains(q) &&
            !ubicacionesTxt.contains(q) &&
            !serviciosTxt.contains(q)) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  /// Construye la lista de marcadores para el mapa combinando coordenadas GPS exactas
  /// y respaldo por ciudad/estado permitido para que todos los médicos aparezcan con su avatar.
  List> get _pinesMapa {
    final pines = >[];
    final regionLower = _regionMapaSel.trim().toLowerCase();
    final filtrarPorRegion = regionLower != 'todo venezuela' && regionLower != 'venezuela';

    int offsetIndex = 0;

    for (final med in _medicosFiltrados) {
      final sedes = _sedesDeMedico(med);
      for (int i = 0; i < sedes.length; i++) {
        final s = sedes[i];
        final ciudad = (s['ciudad'] ?? '').toString().trim();
        final estado = (s['estado'] ?? '').toString().trim();
        final pais = (s['pais'] ?? 'Venezuela').toString().trim();

        if (filtrarPorRegion) {
          final coincideCiudad = ciudad.toLowerCase() == regionLower;
          final coincideEstado = estado.toLowerCase() == regionLower;
          // Para Caracas incluir también municipios del Área Metropolitana (Chacao, El Hatillo, Baruta, Sucre)
          final esAreaCaracas = regionLower == 'caracas' &&
              ['caracas', 'chacao', 'el hatillo', 'baruta', 'sucre', 'distrito capital']
                  .contains(ciudad.toLowerCase());
          if (!coincideCiudad && !coincideEstado && !esAreaCaracas) {
            continue;
          }
        }

        double? lat = double.tryParse((s['lat'] ?? '').toString());
        double? lng = double.tryParse((s['lng'] ?? '').toString());
        bool esUbicacionExacta = lat != null && lng != null && (lat != 0 || lng != 0);

        if (!esUbicacionExacta) {
          final refCiudad = _centrosRegiones[ciudad.toLowerCase()] ??
              _centrosRegiones[estado.toLowerCase()] ??
              _centrosRegiones['caracas']!;
          // Ligero desplazamiento en espiral para evitar solapamiento si varios médicos están en la misma ciudad sin GPS exacto
          final deltaLat = ((offsetIndex % 5) - 2) * 0.0045;
          final deltaLng = (((offsetIndex ~/ 5) % 5) - 2) * 0.0045;
          lat = refCiudad[0] + deltaLat;
          lng = refCiudad[1] + deltaLng;
          offsetIndex++;
        }

        pines.add({
          'medico': med,
          'sede': s,
          'sede_index': i,
          'total_sedes': sedes.length,
          'lat': lat,
          'lng': lng,
          'exacta': esUbicacionExacta,
          'ciudad': ciudad,
          'estado': estado,
          'pais': pais,
        });
      }
    }

    return pines;
  }

  void _cambiarRegionMapa(String nuevaRegion) {
    setState(() {
      _regionMapaSel = nuevaRegion;
      _pinSeleccionado = null;
    });

    final datosCentro = _centrosRegiones[nuevaRegion.trim().toLowerCase()];
    if (datosCentro != null) {
      _mapController.move(LatLng(datosCentro[0], datosCentro[1]), datosCentro[2]);
    } else {
      final pines = _pinesMapa;
      if (pines.isNotEmpty) {
        final primero = pines.first;
        _mapController.move(
          LatLng((primero['lat'] as double), (primero['lng'] as double)),
          12.0,
        );
      }
    }
  }

  Future<void> _abrirEnGoogleMaps(double lat, double lng, String etiqueta) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _mostrarPerfilCompletoModal(Map<String, dynamic> med) {
    final tema = AppThemeController.instance;
    final nombre = _nombreCompletoMedico(med);
    final especialidad = (med['especialidad'] ?? 'Especialista Médico').toString();
    final universidad = (med['universidad'] ?? '').toString().trim();
    final tagline = (med['tagline'] ?? '').toString().trim();
    final bio = (med['bio'] ?? '').toString().trim();
    final mpps = (med['mpps'] ?? '').toString().trim();
    final cmm = (med['cmm'] ?? '').toString().trim();
    final avatarUrl = _normalizarUrlAvatar((med['avatar_url'] ?? '').toString());
    final sedes = _sedesDeMedico(med);
    final servicios = _serviciosDeMedico(med);

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [tema.primaryDark, tema.primary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: Colors.white,
                      backgroundImage: avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                      child: avatarUrl.isEmpty
                          ? Text(
                              _inicialesMedico(med),
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: tema.primary,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nombre,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            especialidad,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.9),
                            ),
                          ),
                          if (tagline.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              tagline,
                              style: TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (mpps.isNotEmpty)
                            _chipCredencial(tema, Icons.verified_user_outlined, 'MPPS: $mpps'),
                          if (cmm.isNotEmpty)
                            _chipCredencial(tema, Icons.medical_information_outlined, 'CMM: $cmm'),
                          if (universidad.isNotEmpty)
                            _chipCredencial(tema, Icons.school_outlined, universidad),
                        ],
                      ),
                      if (bio.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Biografía Profesional',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: tema.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          bio,
                          style: TextStyle(fontSize: 13.5, height: 1.45, color: tema.textSecondary),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Text(
                        'Sedes de Atención (${sedes.length})',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: tema.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...sedes.map((s) {
                        final ubic = [s['ciudad'], s['estado'], s['pais']]
                            .map((e) => (e ?? '').toString().trim())
                            .where((e) => e.isNotEmpty)
                            .join(', ');
                        final dir = (s['direccion'] ?? '').toString().trim();
                        final lat = double.tryParse((s['lat'] ?? '').toString());
                        final lng = double.tryParse((s['lng'] ?? '').toString());
                        final tieneGps = lat != null && lng != null && (lat != 0 || lng != 0);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: tema.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: tema.borderSoft),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.location_on_outlined, color: tema.primary, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ubic.isNotEmpty ? ubic : 'Consultorio',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: tema.textPrimary,
                                      ),
                                    ),
                                    if (dir.isNotEmpty)
                                      Text(
                                        dir,
                                        style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                                      ),
                                  ],
                                ),
                              ),
                              if (tieneGps)
                                TextButton.icon(
                                  onPressed: () => _abrirEnGoogleMaps(lat, lng, ubic),
                                  icon: const Icon(Icons.directions, size: 16),
                                  label: const Text('Mapa'),
                                ),
                            ],
                          ),
                        );
                      }),
                      if (servicios.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Servicios y Paquetes Disponibles',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: tema.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...servicios.map((srv) {
                          final nomSrv = (srv['nombre_servicio'] ?? 'Consulta').toString();
                          final precio = (srv['precio_usd'] ?? srv['precio'] ?? '0').toString();
                          final esCombo = (srv['tipo'] ?? '').toString().toLowerCase() == 'combo';
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              esCombo ? Icons.inventory_2_outlined : Icons.medical_services_outlined,
                              color: tema.primary,
                              size: 20,
                            ),
                            title: Text(
                              nomSrv,
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                            ),
                            trailing: Text(
                              '\$$precio USD',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: tema.primary,
                                fontSize: 13.5,
                              ),
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      setState(() {
                        _medicoSeleccionado = med;
                        _serviciosSeleccionadosIds = [];
                      });
                    },
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: const Text(
                      'Seleccionar Especialista y Agendar',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chipCredencial(AppThemeController tema, IconData icon, String texto) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tema.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tema.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: tema.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              texto,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tema.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esEscritorio = MediaQuery.of(context).size.width >= 900;

    if (_cargando) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: CircularProgressIndicator(color: tema.primary),
        ),
      );
    }

    // Si el paciente ya seleccionó un especialista, mostrar el flujo guiado de servicios + agenda
    if (_medicoSeleccionado != null) {
      return _construirFlujoAgendamiento(tema);
    }

    final listaFiltrada = _medicosFiltrados;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Encabezado con conmutador Lista / Explorar en Mapa siempre visible
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: tema.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.local_hospital_outlined, color: tema.primary, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Directorio y Servicios Médicos',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: tema.textPrimary,
                            ),
                          ),
                          Text(
                            '${listaFiltrada.length} especialista(s) disponible(s) para consulta',
                            style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                          ),
                        ],
                      ),
                    ],
                  ),
                  // Botones de cambio de vista: Lista vs Explorar en Mapa
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: tema.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: tema.borderSoft),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _botonModoVista(
                          tema,
                          activo: !_vistaMapa,
                          icono: Icons.grid_view_rounded,
                          etiqueta: 'Tarjetas',
                          onTap: () => setState(() => _vistaMapa = false),
                        ),
                        const SizedBox(width: 4),
                        _botonModoVista(
                          tema,
                          activo: _vistaMapa,
                          icono: Icons.map_outlined,
                          etiqueta: 'Explorar en Mapa',
                          onTap: () => setState(() => _vistaMapa = true),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Buscador rápido
              TextField(
                controller: _busquedaCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Buscar por médico, especialidad, ciudad, clínica o servicio...',
                  prefixIcon: Icon(Icons.search, color: tema.primary),
                  suffixIcon: _busquedaCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _busquedaCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: tema.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: tema.borderSoft),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Filtros en cascada: País -> Estado -> Ciudad -> Especialidad -> Médico
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: esEscritorio ? 170 : 155,
                    child: _dropdownFiltro(
                      tema,
                      label: 'País',
                      valor: _paisesDisponibles.contains(_paisFiltro) ? _paisFiltro : 'Todos',
                      items: _paisesDisponibles,
                      onChanged: (v) {
                        setState(() {
                          _paisFiltro = v ?? 'Todos';
                          _estadoFiltro = 'Todos';
                          _ciudadFiltro = 'Todas';
                        });
                      },
                    ),
                  ),
                  SizedBox(
                    width: esEscritorio ? 185 : 155,
                    child: _dropdownFiltro(
                      tema,
                      label: 'Estado',
                      valor: _estadosDisponibles.contains(_estadoFiltro) ? _estadoFiltro : 'Todos',
                      items: _estadosDisponibles,
                      onChanged: (v) {
                        setState(() {
                          _estadoFiltro = v ?? 'Todos';
                          _ciudadFiltro = 'Todas';
                        });
                      },
                    ),
                  ),
                  SizedBox(
                    width: esEscritorio ? 185 : 155,
                    child: _dropdownFiltro(
                      tema,
                      label: 'Ciudad',
                      valor: _ciudadesDisponibles.contains(_ciudadFiltro) ? _ciudadFiltro : 'Todas',
                      items: _ciudadesDisponibles,
                      onChanged: (v) {
                        setState(() {
                          _ciudadFiltro = v ?? 'Todas';
                        });
                      },
                    ),
                  ),
                  SizedBox(
                    width: esEscritorio ? 220 : 185,
                    child: _dropdownFiltro(
                      tema,
                      label: 'Especialidad',
                      valor: _especialidadesDisponibles.contains(_especialidadFiltro)
                          ? _especialidadFiltro
                          : 'Todas',
                      items: _especialidadesDisponibles,
                      onChanged: (v) {
                        setState(() {
                          _especialidadFiltro = v ?? 'Todas';
                        });
                      },
                    ),
                  ),
                  if (_paisFiltro != 'Todos' ||
                      _estadoFiltro != 'Todos' ||
                      _ciudadFiltro != 'Todas' ||
                      _especialidadFiltro != 'Todas' ||
                      _medicoIdFiltro > 0 ||
                      _busquedaCtrl.text.isNotEmpty)
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _paisFiltro = 'Todos';
                          _estadoFiltro = 'Todos';
                          _ciudadFiltro = 'Todas';
                          _especialidadFiltro = 'Todas';
                          _medicoIdFiltro = 0;
                          _busquedaCtrl.clear();
                        });
                      },
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                      label: const Text('Limpiar filtros'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Contenido principal: Vista Mapa Interactivo o Tarjetas Marketplace
        if (_vistaMapa)
          _construirSeccionMapa(tema, esEscritorio)
        else if (listaFiltrada.isEmpty)
          _construirEstadoVacio(tema)
        else
          _construirGridMedicos(tema, esEscritorio, listaFiltrada),
      ],
    );
  }

  Widget _botonModoVista(
    AppThemeController tema, {
    required bool activo,
    required IconData icono,
    required String etiqueta,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: activo ? tema.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 17, color: activo ? Colors.white : tema.textSecondary),
            const SizedBox(width: 6),
            Text(
              etiqueta,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: activo ? Colors.white : tema.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirSeccionMapa(AppThemeController tema, bool esEscritorio) {
    final pines = _pinesMapa;
    final regiones = _opcionesRegionesMapa;
    final regionActual = regiones.contains(_regionMapaSel) ? _regionMapaSel : regiones.first;
    final centroInicial = _centrosRegiones[regionActual.toLowerCase()] ?? [7.8000, -66.1000, 5.8];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Barra de navegación rápida por Venezuela, Caracas y ubicaciones permitidas
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.explore_outlined, color: tema.primary, size: 22),
                  const SizedBox(width: 8),
                  Text(
                    'Mapa de Especialistas (${pines.length} consultorio(s))',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: tema.textPrimary,
                    ),
                  ),
                ],
              ),
              SizedBox(
                width: esEscritorio ? 260 : double.infinity,
                child: _dropdownFiltro(
                  tema,
                  label: 'Navegar región / ciudad',
                  valor: regionActual,
                  items: regiones,
                  onChanged: (val) {
                    if (val != null) _cambiarRegionMapa(val);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Chips de acceso directo rápido (Todo Venezuela, Caracas, Valencia, Maracaibo, etc.)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: regiones.take(10).map((reg) {
                final sel = reg.toLowerCase() == regionActual.toLowerCase();
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(reg),
                    selected: sel,
                    selectedColor: tema.primary,
                    labelStyle: TextStyle(
                      color: sel ? Colors.white : tema.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                    onSelected: (_) => _cambiarRegionMapa(reg),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          // Contenedor del Mapa OpenStreetMap con Pines de Avatar
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: esEscritorio ? 470 : 410,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: LatLng(centroInicial[0], centroInicial[1]),
                      initialZoom: centroInicial[2],
                      onTap: (_, __) {
                        if (_pinSeleccionado != null) {
                          setState(() => _pinSeleccionado = null);
                        }
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.ginevapp.app',
                      ),
                      MarkerLayer(
                        markers: pines.map((pin) {
                          final med = pin['medico'] as Map<String, dynamic>;
                          final lat = pin['lat'] as double;
                          final lng = pin['lng'] as double;
                          final avatarUrl = _normalizarUrlAvatar((med['avatar_url'] ?? '').toString());
                          final seleccionado = _pinSeleccionado != null &&
                              (_pinSeleccionado!['medico'] as Map)['user_id'] == med['user_id'] &&
                              _pinSeleccionado!['sede_index'] == pin['sede_index'];

                          return Marker(
                            point: LatLng(lat, lng),
                            width: seleccionado ? 64 : 54,
                            height: seleccionado ? 72 : 62,
                            alignment: Alignment.topCenter,
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _pinSeleccionado = pin;
                                });
                              },
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.all(2.5),
                                    decoration: BoxDecoration(
                                      color: seleccionado ? tema.primaryDark : Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: seleccionado ? Colors.amber.shade400 : tema.primary,
                                        width: seleccionado ? 3 : 2.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.25),
                                          blurRadius: 6,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: CircleAvatar(
                                      radius: seleccionado ? 22 : 19,
                                      backgroundColor: tema.primary.withValues(alpha: 0.15),
                                      backgroundImage:
                                          avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                                      child: avatarUrl.isEmpty
                                          ? Text(
                                              _inicialesMedico(med),
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                                color: tema.primary,
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                  Icon(
                                    Icons.arrow_drop_down,
                                    color: seleccionado ? tema.primaryDark : tema.primary,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),

                  // Tarjeta flotante inferior cuando el paciente toca un médico en el mapa
                  if (_pinSeleccionado != null)
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: _construirTarjetaPinSeleccionado(tema, _pinSeleccionado!),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirTarjetaPinSeleccionado(
    AppThemeController tema,
    Map<String, dynamic> pin,
  ) {
    final med = pin['medico'] as Map<String, dynamic>;
    final sede = pin['sede'] as Map<String, dynamic>;
    final nombre = _nombreCompletoMedico(med);
    final especialidad = (med['especialidad'] ?? 'Especialista Médico').toString();
    final avatarUrl = _normalizarUrlAvatar((med['avatar_url'] ?? '').toString());
    final ubicacion = [pin['ciudad'], pin['estado']]
        .map((e) => (e ?? '').toString().trim())
        .where((e) => e.isNotEmpty)
        .join(', ');
    final direccion = (sede['direccion'] ?? '').toString().trim();
    final lat = pin['lat'] as double;
    final lng = pin['lng'] as double;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.primary, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: tema.primary.withValues(alpha: 0.14),
                backgroundImage: avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                child: avatarUrl.isEmpty
                    ? Text(
                        _inicialesMedico(med),
                        style: TextStyle(fontWeight: FontWeight.bold, color: tema.primary),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombre,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary,
                      ),
                    ),
                    Text(
                      especialidad,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: tema.primary,
                      ),
                    ),
                    if (ubicacion.isNotEmpty || direccion.isNotEmpty)
                      Text(
                        [ubicacion, direccion].where((e) => e.isNotEmpty).join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: tema.textSecondary),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => setState(() => _pinSeleccionado = null),
                icon: const Icon(Icons.close, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: () => _mostrarPerfilCompletoModal(med),
                icon: const Icon(Icons.person_search_outlined, size: 17),
                label: const Text('Ver Bio y Perfil'),
              ),
              OutlinedButton.icon(
                onPressed: () => _abrirEnGoogleMaps(lat, lng, nombre),
                icon: const Icon(Icons.directions_outlined, size: 17),
                label: const Text('Cómo llegar'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  setState(() {
                    _medicoSeleccionado = med;
                    _serviciosSeleccionadosIds = [];
                  });
                },
                icon: const Icon(Icons.calendar_today_outlined, size: 16),
                label: const Text('Agendar Cita'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirGridMedicos(
    AppThemeController tema,
    bool esEscritorio,
    List> medicos,
  ) {
    if (!esEscritorio) {
      return Column(
        children: medicos
            .map((med) => Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _construirTarjetaMedico(tema, med),
                ))
            .toList(),
      );
    }

    // En escritorio distribuimos en filas de 2 tarjetas equilibradas
    final filas = <Widget>[];
    for (int i = 0; i < medicos.length; i += 2) {
      final izq = medicos[i];
      final der = (i + 1 < medicos.length) ? medicos[i + 1] : null;
      filas.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _construirTarjetaMedico(tema, izq)),
              const SizedBox(width: 16),
              Expanded(child: der != null ? _construirTarjetaMedico(tema, der) : const SizedBox()),
            ],
          ),
        ),
      );
    }
    return Column(children: filas);
  }

  Widget _construirTarjetaMedico(AppThemeController tema, Map<String, dynamic> med) {
    final nombre = _nombreCompletoMedico(med);
    final especialidad = (med['especialidad'] ?? 'Especialista Médico').toString();
    final tagline = (med['tagline'] ?? '').toString().trim();
    final universidad = (med['universidad'] ?? '').toString().trim();
    final avatarUrl = _normalizarUrlAvatar((med['avatar_url'] ?? '').toString());
    final sedes = _sedesDeMedico(med);
    final servicios = _serviciosDeMedico(med);

    final ciudadesSedes = sedes
        .map((s) {
          final c = (s['ciudad'] ?? '').toString().trim();
          final e = (s['estado'] ?? '').toString().trim();
          final p = (s['pais'] ?? '').toString().trim();
          return [c, e, p].where((x) => x.isNotEmpty).join(', ');
        })
        .where((txt) => txt.isNotEmpty)
        .toSet()
        .join(' • ');

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tema.borderSoft),
        boxShadow: [
          BoxShadow(
            color: tema.primaryDark.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: tema.primary.withValues(alpha: 0.14),
                backgroundImage: avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                child: avatarUrl.isEmpty
                    ? Text(
                        _inicialesMedico(med),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: tema.primary,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombre,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: tema.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        especialidad,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: tema.primary,
                        ),
                      ),
                    ),
                    if (universidad.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        universidad,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: tema.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (tagline.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              tagline,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: tema.textSecondary, height: 1.35),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.location_on_outlined, size: 16, color: tema.primary),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  ciudadesSedes.isNotEmpty ? ciudadesSedes : 'Venezuela',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tema.textPrimary),
                ),
              ),
            ],
          ),
          const Divider(height: 22),

          // Vista previa de servicios/combos
          Text(
            servicios.isEmpty
                ? 'Consulta Médica Especializada'
                : 'Servicios destacados (${servicios.length}):',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: tema.textPrimary),
          ),
          const SizedBox(height: 6),
          if (servicios.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: servicios.take(3).map((srv) {
                final nomSrv = (srv['nombre_servicio'] ?? 'Consulta').toString();
                final precio = (srv['precio_usd'] ?? srv['precio'] ?? '0').toString();
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: tema.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: tema.borderSoft),
                  ),
                  child: Text(
                    '$nomSrv • \$$precio',
                    style: TextStyle(fontSize: 11.5, color: tema.textPrimary),
                  ),
                );
              }).toList(),
            ),
          const SizedBox(height: 14),

          // Botones de acción
          Row(
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: tema.primary,
                  side: BorderSide(color: tema.primary),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => _mostrarPerfilCompletoModal(med),
                icon: const Icon(Icons.info_outline, size: 17),
                label: const Text('Ver Bio y Perfil'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    setState(() {
                      _medicoSeleccionado = med;
                      _serviciosSeleccionadosIds = [];
                    });
                  },
                  icon: const Icon(Icons.calendar_month_outlined, size: 17),
                  label: const Text(
                    'Elegir y Agendar',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirFlujoAgendamiento(AppThemeController tema) {
    final med = _medicoSeleccionado!;
    final nombre = _nombreCompletoMedico(med);
    final especialidad = (med['especialidad'] ?? 'Especialista Médico').toString();
    final avatarUrl = _normalizarUrlAvatar((med['avatar_url'] ?? '').toString());
    final servicios = _serviciosDeMedico(med);

    double totalUsd = 0;
    for (final srv in servicios) {
      final sid = int.tryParse((srv['id'] ?? '0').toString()) ?? 0;
      if (_serviciosSeleccionadosIds.contains(sid)) {
        totalUsd += double.tryParse((srv['precio_usd'] ?? srv['precio'] ?? '0').toString()) ?? 0;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barra de regreso al Marketplace
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () {
                setState(() {
                  _medicoSeleccionado = null;
                  _serviciosSeleccionadosIds = [];
                });
              },
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Volver al Directorio'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Agendando consulta con $nombre',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: tema.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Resumen del especialista elegido
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tema.primary.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: tema.primary.withValues(alpha: 0.14),
                backgroundImage: avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                child: avatarUrl.isEmpty
                    ? Text(
                        _inicialesMedico(med),
                        style: TextStyle(fontWeight: FontWeight.bold, color: tema.primary),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombre,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary,
                      ),
                    ),
                    Text(
                      especialidad,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: tema.primary,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => _mostrarPerfilCompletoModal(med),
                icon: const Icon(Icons.info_outline, size: 17),
                label: const Text('Ver Perfil'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Paso 1: Selección de servicios o combos (si el médico tiene catálogo cargado)
        if (servicios.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '1. Selecciona los servicios o combos deseados',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary,
                      ),
                    ),
                    if (totalUsd > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: tema.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Total: \$${totalUsd.toStringAsFixed(2)} USD',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: tema.primary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                ...servicios.map((srv) {
                  final sid = int.tryParse((srv['id'] ?? '0').toString()) ?? 0;
                  final nomSrv = (srv['nombre_servicio'] ?? 'Consulta').toString();
                  final desc = (srv['descripcion'] ?? '').toString();
                  final precio = (srv['precio_usd'] ?? srv['precio'] ?? '0').toString();
                  final seleccionado = _serviciosSeleccionadosIds.contains(sid);

                  return CheckboxListTile(
                    value: seleccionado,
                    activeColor: tema.primary,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      nomSrv,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: desc.isNotEmpty ? Text(desc, style: const TextStyle(fontSize: 12)) : null,
                    secondary: Text(
                      '\$$precio USD',
                      style: TextStyle(fontWeight: FontWeight.bold, color: tema.primary),
                    ),
                    onChanged: (val) {
                      setState(() {
                        if (val == true) {
                          if (!_serviciosSeleccionadosIds.contains(sid)) {
                            _serviciosSeleccionadosIds.add(sid);
                          }
                        } else {
                          _serviciosSeleccionadosIds.remove(sid);
                        }
                      });
                    },
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Paso 2: Formulario de fecha, sede y horario (AgendarCitaPacienteForm)
        AgendarCitaPacienteForm(
          usuario: widget.usuario,
          medicoPreseleccionado: med,
          serviciosPreseleccionadosIds: _serviciosSeleccionadosIds,
          onCitaAgendada: () {
            setState(() {
              _medicoSeleccionado = null;
              _serviciosSeleccionadosIds = [];
            });
            widget.onCitaAgendada();
          },
        ),
      ],
    );
  }

  Widget _construirEstadoVacio(AppThemeController tema) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 48, color: tema.textSecondary),
          const SizedBox(height: 10),
          Text(
            'No se encontraron especialistas con los filtros actuales',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
          ),
          const SizedBox(height: 6),
          Text(
            'Prueba ampliando la ciudad, el estado o explorando todo el mapa de Venezuela.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: tema.textSecondary),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: tema.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              setState(() {
                _paisFiltro = 'Todos';
                _estadoFiltro = 'Todos';
                _ciudadFiltro = 'Todas';
                _especialidadFiltro = 'Todas';
                _medicoIdFiltro = 0;
                _busquedaCtrl.clear();
                _vistaMapa = true;
                _regionMapaSel = 'Todo Venezuela';
              });
            },
            icon: const Icon(Icons.map_outlined, size: 18),
            label: const Text('Ver todos en el Mapa'),
          ),
        ],
      ),
    );
  }

  Widget _dropdownFiltro(
    AppThemeController tema, {
    required String label,
    required String valor,
    required List<String> items,
    required Function(String?) onChanged,
  }) {
    final listaUnica = items.toSet().toList();
    final seleccionado = listaUnica.contains(valor) ? valor : listaUnica.first;

    return DropdownButtonFormField<String>(
      value: seleccionado,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: tema.background,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      items: listaUnica
          .map((item) => DropdownMenuItem<String>(
                value: item,
                child: Text(item, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
              ))
          .toList(),
      onChanged: onChanged,
    );
  }
}