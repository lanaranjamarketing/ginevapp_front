import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../../core/theme_service.dart';

class MapaSedeOsmPicker extends StatefulWidget {
  final TextEditingController paisCtrl;
  final TextEditingController estadoCtrl;
  final TextEditingController ciudadCtrl;
  final TextEditingController direccionCtrl;
  final TextEditingController latCtrl;
  final TextEditingController lngCtrl;

  const MapaSedeOsmPicker({
    super.key,
    required this.paisCtrl,
    required this.estadoCtrl,
    required this.ciudadCtrl,
    required this.direccionCtrl,
    required this.latCtrl,
    required this.lngCtrl,
  });

  @override
  State<MapaSedeOsmPicker> createState() => _MapaSedeOsmPickerState();
}

class _MapaSedeOsmPickerState extends State<MapaSedeOsmPicker> {
  final MapController _mapController = MapController();
  late LatLng _puntoSeleccionado;
  double _zoomActual = 15.0;
  bool _buscando = false;
  String? _mensajeEstado;

  @override
  void initState() {
    super.initState();
    _sincronizarDesdeControladores(moverMapa: false);
  }

  @override
  void didUpdateWidget(covariant MapaSedeOsmPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sincronizarDesdeControladores(moverMapa: true);
  }

  void _sincronizarDesdeControladores({required bool moverMapa}) {
    final latParsed = double.tryParse(widget.latCtrl.text.trim());
    final lngParsed = double.tryParse(widget.lngCtrl.text.trim());

    if (latParsed != null && lngParsed != null) {
      final nuevoPunto = LatLng(latParsed, lngParsed);
      final cambioPunto = !moverMapa ||
          (nuevoPunto.latitude - _puntoSeleccionado.latitude).abs() > 0.000001 ||
          (nuevoPunto.longitude - _puntoSeleccionado.longitude).abs() > 0.000001;

      _puntoSeleccionado = nuevoPunto;
      if (_zoomActual < 13.0) {
        _zoomActual = 15.0;
      }

      if (moverMapa && cambioPunto) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            try {
              _mapController.move(_puntoSeleccionado, _zoomActual);
            } catch (_) {}
          }
        });
      }
    } else if (!moverMapa) {
      _puntoSeleccionado = const LatLng(10.4806, -66.9036);
      _zoomActual = 12.0;
    }
  }

  double _obtenerZoomReal() {
    try {
      return _mapController.camera.zoom;
    } catch (_) {
      return _zoomActual;
    }
  }

  void _actualizarPunto(LatLng nuevoPunto, {double? zoom, bool centrar = true}) {
    final zoomObjetivo = (zoom ?? _obtenerZoomReal()).clamp(3.0, 19.0);
    setState(() {
      _puntoSeleccionado = nuevoPunto;
      _zoomActual = zoomObjetivo;
      widget.latCtrl.text = nuevoPunto.latitude.toStringAsFixed(6);
      widget.lngCtrl.text = nuevoPunto.longitude.toStringAsFixed(6);
    });
    if (centrar) {
      try {
        _mapController.move(nuevoPunto, zoomObjetivo);
      } catch (_) {}
    }
  }

  Future<void> _buscarPorDireccion() async {
    final partes = [
      widget.direccionCtrl.text.trim(),
      widget.ciudadCtrl.text.trim(),
      widget.estadoCtrl.text.trim(),
      widget.paisCtrl.text.trim(),
    ].where((p) => p.isNotEmpty).toList();

    if (partes.isEmpty) {
      setState(() {
        _mensajeEstado = 'Escribe al menos país, estado, ciudad o dirección para buscar.';
      });
      return;
    }

    setState(() {
      _buscando = true;
      _mensajeEstado = null;
    });

    try {
      LatLng? encontrado = await _consultarNominatim(partes.join(', '));
      String? mensaje;

      if (encontrado == null && partes.length > 1) {
        final partesZona = [
          widget.ciudadCtrl.text.trim(),
          widget.estadoCtrl.text.trim(),
          widget.paisCtrl.text.trim(),
        ].where((p) => p.isNotEmpty).toList();

        if (partesZona.isNotEmpty) {
          encontrado = await _consultarNominatim(partesZona.join(', '));
          if (encontrado != null) {
            mensaje =
                'Se ubicó la zona (${partesZona.join(', ')}). Toca el mapa para ajustar el punto exacto.';
          }
        }
      }

      if (encontrado != null) {
        _actualizarPunto(encontrado, zoom: 16.5, centrar: true);
        if (mounted) {
          setState(() {
            _mensajeEstado = mensaje ?? 'Ubicación encontrada. Puedes tocar el mapa para afinar el punto.';
          });
        }
      } else if (mounted) {
        setState(() {
          _mensajeEstado =
              'No se halló esa dirección exacta. Toca directamente en el mapa para marcar tu consultorio.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _mensajeEstado =
              'Error de conexión al buscar dirección. Puedes marcar el punto manualmente en el mapa.';
        });
      }
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  Future<LatLng?> _consultarNominatim(String query) async {
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': query,
      'format': 'json',
      'limit': '1',
      'accept-language': 'es',
    });

    final res = await http.get(uri, headers: {
      'User-Agent': 'GinevApp-Medical-Platform/1.0',
    });

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      if (data is List && data.isNotEmpty) {
        final lat = double.tryParse(data[0]['lat'].toString());
        final lon = double.tryParse(data[0]['lon'].toString());
        if (lat != null && lon != null) {
          return LatLng(lat, lon);
        }
      }
    }
    return null;
  }

  Future<void> _completarDireccionDesdePin() async {
    setState(() {
      _buscando = true;
      _mensajeEstado = null;
    });

    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'lat': _puntoSeleccionado.latitude.toString(),
        'lon': _puntoSeleccionado.longitude.toString(),
        'format': 'json',
        'accept-language': 'es',
      });

      final res = await http.get(uri, headers: {
        'User-Agent': 'GinevApp-Medical-Platform/1.0',
      });

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map) {
          final addr = data['address'] is Map ? data['address'] as Map : {};
          final pais = (addr['country'] ?? '').toString().trim();
          final estado = (addr['state'] ?? addr['region'] ?? '').toString().trim();
          final ciudad = (addr['city'] ?? addr['town'] ?? addr['village'] ?? addr['municipality'] ?? '')
              .toString()
              .trim();
          final display = (data['display_name'] ?? '').toString().trim();

          if (widget.paisCtrl.text.trim().isEmpty && pais.isNotEmpty) {
            widget.paisCtrl.text = pais;
          }
          if (widget.estadoCtrl.text.trim().isEmpty && estado.isNotEmpty) {
            widget.estadoCtrl.text = estado;
          }
          if (widget.ciudadCtrl.text.trim().isEmpty && ciudad.isNotEmpty) {
            widget.ciudadCtrl.text = ciudad;
          }
          if (widget.direccionCtrl.text.trim().isEmpty && display.isNotEmpty) {
            widget.direccionCtrl.text = display;
          }

          if (mounted) {
            setState(() {
              _mensajeEstado = 'Datos de referencia completados desde el pin sin alterar tu selección activa.';
            });
          }
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _mensajeEstado = 'No se pudo obtener la dirección inversa del punto.';
        });
      }
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.pin_drop_outlined, color: tema.primary, size: 19),
                  const SizedBox(width: 6),
                  Text(
                    'Ubicación exacta en el mapa (OpenStreetMap)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.textPrimary),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: _buscando ? null : _buscarPorDireccion,
                    icon: _buscando
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.search_rounded, size: 16),
                    label: Text(
                      _buscando ? 'Ubicando...' : 'Ubicar dirección en el mapa',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tema.primaryDark,
                      side: BorderSide(color: tema.borderSoft),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: _buscando ? null : _completarDireccionDesdePin,
                    icon: Icon(Icons.my_location_outlined, size: 15, color: tema.primary),
                    label: const Text('Tomar datos del pin', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Toca cualquier punto del mapa para colocar el marcador exactamente sobre tu consultorio.',
            style: TextStyle(fontSize: 12, color: tema.textSecondary),
          ),
          if (_mensajeEstado != null) ...[
            const SizedBox(height: 6),
            Text(
              _mensajeEstado!,
              style: TextStyle(fontSize: 12, color: tema.primaryDark, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: double.infinity,
              height: 250,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _puntoSeleccionado,
                      initialZoom: _zoomActual,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.drag | InteractiveFlag.pinchZoom | InteractiveFlag.doubleTapZoom,
                      ),
                      onTap: (_, latLng) => _actualizarPunto(latLng, centrar: false),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.ginevapp.front',
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _puntoSeleccionado,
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
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Column(
                      children: [
                        _botonZoom(
                          icon: Icons.add,
                          onTap: () {
                            final z = (_obtenerZoomReal() + 1).clamp(3.0, 19.0);
                            _actualizarPunto(_puntoSeleccionado, zoom: z);
                          },
                        ),
                        const SizedBox(height: 4),
                        _botonZoom(
                          icon: Icons.remove,
                          onTap: () {
                            final z = (_obtenerZoomReal() - 1).clamp(3.0, 19.0);
                            _actualizarPunto(_puntoSeleccionado, zoom: z);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: widget.latCtrl,
                  readOnly: true,
                  decoration: InputDecoration(
                    labelText: 'Latitud GPS',
                    isDense: true,
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: widget.lngCtrl,
                  readOnly: true,
                  decoration: InputDecoration(
                    labelText: 'Longitud GPS',
                    isDense: true,
                    filled: true,
                    fillColor: tema.background,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _botonZoom({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: Colors.white,
      elevation: 2,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 18, color: Colors.black87),
        ),
      ),
    );
  }
}