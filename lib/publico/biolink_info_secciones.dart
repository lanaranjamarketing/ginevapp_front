import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme_service.dart';

class BiolinkServiciosSeccion extends StatelessWidget {
  final List servicios;

  const BiolinkServiciosSeccion({
    super.key,
    required this.servicios,
  });

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: servicios.isEmpty
          ? Text(
              'Este especialista aún no ha publicado servicios en su catálogo.',
              style: TextStyle(fontSize: 13, color: tema.textSecondary),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: servicios.whereType().map((srv) {
                final nombre = (srv['nombre'] ?? 'Servicio').toString();
                final desc = (srv['descripcion'] ?? '').toString();
                final precio = (srv['precio_usd'] ?? srv['precio'] ?? '').toString();

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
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
                          children: [
                            Text(
                              nombre,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: tema.textPrimary,
                              ),
                            ),
                            if (desc.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                desc,
                                style: TextStyle(fontSize: 12, color: tema.textSecondary),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (precio.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: tema.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '\$$precio',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: tema.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }
}

class BiolinkHorariosUbicacionSeccion extends StatelessWidget {
  final List sedes;
  final List horariosGeneral;

  const BiolinkHorariosUbicacionSeccion({
    super.key,
    required this.sedes,
    required this.horariosGeneral,
  });

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sedes.isEmpty && horariosGeneral.isEmpty)
            Text(
              'El especialista aún no ha configurado sedes u horarios de atención.',
              style: TextStyle(fontSize: 13, color: tema.textSecondary),
            ),
          ...sedes.whereType().map((s) {
            final nombreSede = (s['nombre_sede'] ?? 'Consultorio').toString();
            final direccion = (s['direccion'] ?? '').toString();
            final estado = (s['estado'] ?? '').toString();
            final ciudad = (s['ciudad'] ?? '').toString();
            final ubicacionSub = [ciudad, estado].where((e) => e.isNotEmpty).join(', ');
            final horariosList = (s['horarios'] is List) ? List.from(s['horarios']) : [];
            final lat = double.tryParse((s['lat'] ?? '').toString());
            final lng = double.tryParse((s['lng'] ?? '').toString());
            final tieneCoords = lat != null && lng != null && (lat != 0 || lng != 0);

            return Container(
              margin: const EdgeInsets.only(bottom: 14),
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
                    children: [
                      Icon(Icons.apartment_rounded, color: tema.primary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          nombreSede,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: tema.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (ubicacionSub.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      ubicacionSub,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: tema.primary,
                      ),
                    ),
                  ],
                  if (direccion.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      direccion,
                      style: TextStyle(fontSize: 13, height: 1.35, color: tema.textSecondary),
                    ),
                  ],
                  if (horariosList.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: tema.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tema.primary.withValues(alpha: 0.25)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.access_time_rounded, size: 16, color: tema.primary),
                              const SizedBox(width: 6),
                              Text(
                                'Horario de atención en esta sede:',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: tema.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ...horariosList.map(
                            (h) => Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text(
                                '• ${h.toString()}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: tema.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (tieneCoords) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        height: 185,
                        width: double.infinity,
                        child: FlutterMap(
                          options: MapOptions(
                            initialCenter: LatLng(lat, lng),
                            initialZoom: 16.0,
                          ),
                          children: [
                            TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.ginevapp.app',
                            ),
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: LatLng(lat, lng),
                                  width: 42,
                                  height: 42,
                                  child: Icon(Icons.location_pin, color: tema.primary, size: 42),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () async {
                          final url = Uri.parse(
                            'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                          );
                          await launchUrl(url, mode: LaunchMode.externalApplication);
                        },
                        icon: Icon(Icons.directions_outlined, size: 17, color: tema.primary),
                        label: Text(
                          'Abrir en Google Maps / Cómo llegar',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: tema.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
          if (horariosGeneral.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: tema.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tema.borderSoft),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Resumen Semanal de Consulta',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: tema.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...horariosGeneral.whereType().map(
                        (hg) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• ${(hg['texto'] ?? '').toString()}',
                            style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}