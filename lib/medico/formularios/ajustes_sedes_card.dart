import 'package:flutter/material.dart';
import '../../core/theme_service.dart';
import 'mapa_sede_osm_picker.dart';

class AjustesSedesCard extends StatefulWidget {
  final bool expandido;
  final bool completado;
  final List sedesItems;
  final List ubicacionesPermitidas;
  final int indiceSedeGuardando;
  final VoidCallback onToggle;
  final VoidCallback onAgregarSede;
  final Function(int index) onEliminarSede;
  final Function(int index) onGuardarSede;
  final Function(int index, String pais, String estado, String ciudad)? onUbicacionCambiada;

  const AjustesSedesCard({
    super.key,
    required this.expandido,
    required this.completado,
    required this.sedesItems,
    required this.ubicacionesPermitidas,
    required this.indiceSedeGuardando,
    required this.onToggle,
    required this.onAgregarSede,
    required this.onEliminarSede,
    required this.onGuardarSede,
    this.onUbicacionCambiada,
  });

  @override
  State<AjustesSedesCard> createState() => _AjustesSedesCardState();
}

class _AjustesSedesCardState extends State<AjustesSedesCard> {
  static const Map<String, List<double>> _coordsCiudades = {
    'caracas': [10.4806, -66.9036],
    'chacao': [10.4910, -66.8536],
    'el hatillo': [10.4227, -66.8260],
    'los teques': [10.3445, -66.9989],
    'guarenas': [10.4701, -66.6075],
    'guatire': [10.4762, -66.5425],
    'maracaibo': [10.6427, -71.6125],
    'san francisco': [10.5833, -71.6333],
    'cabimas': [10.4000, -71.4400],
    'ciudad ojeda': [10.1972, -71.3186],
    'valencia': [10.1621, -68.0077],
    'naguanagua': [10.2586, -68.0125],
    'san diego': [10.2547, -67.9531],
    'puerto cabello': [10.4678, -68.0125],
    'guacara': [10.2333, -67.8667],
    'maracay': [10.2469, -67.5958],
    'turmero': [10.2300, -67.4700],
    'cagua': [10.1869, -67.4586],
    'la victoria': [10.2250, -67.3300],
    'barquisimeto': [10.0678, -69.3474],
    'cabudare': [10.0289, -69.2564],
    'carora': [10.1750, -70.0778],
    'barcelona': [10.1363, -64.6863],
    'lecheria': [10.1942, -64.6914],
    'lechería': [10.1942, -64.6914],
  };

    List get _ubicacionesLimpias {
    final resultado = [];
    for (final raw in widget.ubicacionesPermitidas) {
      if (raw is Map) {
        final activo = (raw['activo'] ?? 1).toString();
        if (activo == '0' || activo.toLowerCase() == 'false') continue;
        final pais = (raw['pais'] ?? '').toString().trim();
        final estado = (raw['estado'] ?? '').toString().trim();
        final ciudad = (raw['ciudad'] ?? '').toString().trim();
        if (pais.isNotEmpty && estado.isNotEmpty && ciudad.isNotEmpty) {
          resultado.add({
            'pais': pais,
            'estado': estado,
            'ciudad': ciudad,
          });
        }
      }
    }
    return resultado;
  }

  List<String> get _paisesPermitidos {
    final paises = _ubicacionesLimpias.map((u) => u['pais']!).toSet().toList();
    paises.sort();
    return paises;
  }

  List<String> _estadosPorPais(String pais) {
    final estados = _ubicacionesLimpias
        .where((u) => u['pais']!.toLowerCase() == pais.trim().toLowerCase())
        .map((u) => u['estado']!)
        .toSet()
        .toList();
    estados.sort();
    return estados;
  }

  List<String> _ciudadesPorPaisYEstado(String pais, String estado) {
    final ciudades = _ubicacionesLimpias
        .where((u) =>
            u['pais']!.toLowerCase() == pais.trim().toLowerCase() &&
            u['estado']!.toLowerCase() == estado.trim().toLowerCase())
        .map((u) => u['ciudad']!)
        .toSet()
        .toList();
    ciudades.sort();
    return ciudades;
  }

  void _actualizarCoordenadasPorCiudad(
    TextEditingController latCtrl,
    TextEditingController lngCtrl,
    String ciudad,
  ) {
    final coords = _coordsCiudades[ciudad.trim().toLowerCase()];
    if (coords != null) {
      latCtrl.text = coords[0].toStringAsFixed(6);
      lngCtrl.text = coords[1].toStringAsFixed(6);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esEscritorio = MediaQuery.of(context).size.width >= 900;

    String resumenSedes = 'Consultorios, país/estado/ciudad permitidos y pin en el mapa';
    if (widget.completado && widget.sedesItems.isNotEmpty) {
      final primera = widget.sedesItems.first as Map;
      final ciudadTxt = (primera['ciudad'] as TextEditingController).text.trim();
      final estadoTxt = (primera['estado'] as TextEditingController).text.trim();
      final dirTxt = (primera['direccion'] as TextEditingController).text.trim();
      final zona = [ciudadTxt, estadoTxt].where((e) => e.isNotEmpty).join(', ');
      final etiquetaUbicacion = zona.isNotEmpty ? '$zona • $dirTxt' : dirTxt;
      resumenSedes = '${widget.sedesItems.length} sede(s) registrada(s) • $etiquetaUbicacion';
    }

    final colorBorde = widget.completado
        ? Colors.green.shade300
        : (widget.expandido ? tema.primary : tema.borderSoft);

    return Container(
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorBorde, width: widget.expandido ? 1.5 : 1),
        boxShadow: [
          BoxShadow(
            color: tema.primaryDark.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          InkWell(
            onTap: widget.onToggle,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: widget.completado
                        ? Colors.green.shade600
                        : tema.primary.withValues(alpha: 0.14),
                    child: widget.completado
                        ? const Icon(Icons.check, color: Colors.white, size: 19)
                        : Text(
                            '5',
                            style: TextStyle(fontWeight: FontWeight.bold, color: tema.primary),
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Sedes de Atención',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.bold,
                                  color: tema.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (widget.completado)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade50,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.green.shade300),
                                ),
                                child: Text(
                                  'Completado',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green.shade800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          resumenSedes,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    widget.expandido ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    color: tema.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (widget.expandido) ...[
            Divider(height: 1, color: tema.borderSoft),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Selecciona País, Estado y Ciudad habilitados en la plataforma, escribe la dirección detallada y marca el pin.',
                          style: TextStyle(fontSize: 12.5, color: tema.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: tema.primary,
                          side: BorderSide(color: tema.primary),
                        ),
                        onPressed: widget.onAgregarSede,
                        icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                        label: const Text('+ Agregar otra Sede'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_paisesPermitidos.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.amber.shade900),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'No hay ubicaciones activas cargadas en base de datos (gm_ubicaciones_permitidas).',
                              style: TextStyle(fontSize: 13, color: Colors.amber.shade900),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ...List.generate(widget.sedesItems.length, (idx) {
                      final sede = widget.sedesItems[idx] as Map;
                      final paisCtrl = sede['pais'] as TextEditingController;
                      final estadoCtrl = sede['estado'] as TextEditingController;
                      final ciudadCtrl = sede['ciudad'] as TextEditingController;
                      final direccionCtrl = sede['direccion'] as TextEditingController;
                      final latCtrl = sede['lat'] as TextEditingController;
                      final lngCtrl = sede['lng'] as TextEditingController;
                      final guardandoEsta = widget.indiceSedeGuardando == idx;

                      // 1. País válido de BD
                      final paisesDisponibles = _paisesPermitidos;
                      String paisSel = paisCtrl.text.trim();
                      if (!paisesDisponibles.contains(paisSel)) {
                        paisSel = paisesDisponibles.first;
                        paisCtrl.text = paisSel;
                      }

                      // 2. Estado válido de BD según País
                      final estadosDisponibles = _estadosPorPais(paisSel);
                      String estadoSel = estadoCtrl.text.trim();
                      if (estadosDisponibles.isNotEmpty && !estadosDisponibles.contains(estadoSel)) {
                        estadoSel = estadosDisponibles.first;
                        estadoCtrl.text = estadoSel;
                      }

                      // 3. Ciudad válida de BD según País y Estado
                      final ciudadesDisponibles = _ciudadesPorPaisYEstado(paisSel, estadoSel);
                      String ciudadSel = ciudadCtrl.text.trim();
                      if (ciudadesDisponibles.isNotEmpty && !ciudadesDisponibles.contains(ciudadSel)) {
                        ciudadSel = ciudadesDisponibles.first;
                        ciudadCtrl.text = ciudadSel;
                      }

                      if (latCtrl.text.trim().isEmpty || lngCtrl.text.trim().isEmpty) {
                        _actualizarCoordenadasPorCiudad(latCtrl, lngCtrl, ciudadSel);
                      }

                      final selectorPais = DropdownButtonFormField<String>(
                        value: paisSel,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'País *',
                          filled: true,
                          fillColor: tema.surface,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: paisesDisponibles
                            .map((p) => DropdownMenuItem<String>(
                                  value: p,
                                  child: Text(p, overflow: TextOverflow.ellipsis),
                                ))
                            .toList(),
                        onChanged: (nuevoPais) {
                          if (nuevoPais == null) return;
                          final estadosNuevos = _estadosPorPais(nuevoPais);
                          final primerEstado = estadosNuevos.isNotEmpty ? estadosNuevos.first : '';
                          final ciudadesNuevas = _ciudadesPorPaisYEstado(nuevoPais, primerEstado);
                          final primeraCiudad = ciudadesNuevas.isNotEmpty ? ciudadesNuevas.first : '';

                          setState(() {
                            paisCtrl.text = nuevoPais;
                            estadoCtrl.text = primerEstado;
                            ciudadCtrl.text = primeraCiudad;
                            _actualizarCoordenadasPorCiudad(latCtrl, lngCtrl, primeraCiudad);
                          });
                          widget.onUbicacionCambiada?.call(idx, nuevoPais, primerEstado, primeraCiudad);
                        },
                      );

                      final selectorEstado = DropdownButtonFormField<String>(
                        value: estadosDisponibles.contains(estadoSel) ? estadoSel : estadosDisponibles.first,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Estado / Provincia *',
                          filled: true,
                          fillColor: tema.surface,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: estadosDisponibles
                            .map((e) => DropdownMenuItem<String>(
                                  value: e,
                                  child: Text(e, overflow: TextOverflow.ellipsis),
                                ))
                            .toList(),
                        onChanged: (nuevoEstado) {
                          if (nuevoEstado == null) return;
                          final ciudadesNuevas = _ciudadesPorPaisYEstado(paisSel, nuevoEstado);
                          final primeraCiudad = ciudadesNuevas.isNotEmpty ? ciudadesNuevas.first : '';

                          setState(() {
                            estadoCtrl.text = nuevoEstado;
                            ciudadCtrl.text = primeraCiudad;
                            _actualizarCoordenadasPorCiudad(latCtrl, lngCtrl, primeraCiudad);
                          });
                          widget.onUbicacionCambiada?.call(idx, paisSel, nuevoEstado, primeraCiudad);
                        },
                      );

                      final selectorCiudad = DropdownButtonFormField<String>(
                        value: ciudadesDisponibles.contains(ciudadSel) ? ciudadSel : ciudadesDisponibles.first,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Ciudad *',
                          filled: true,
                          fillColor: tema.surface,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: ciudadesDisponibles
                            .map((c) => DropdownMenuItem<String>(
                                  value: c,
                                  child: Text(c, overflow: TextOverflow.ellipsis),
                                ))
                            .toList(),
                        onChanged: (nuevaCiudad) {
                          if (nuevaCiudad == null) return;
                          setState(() {
                            ciudadCtrl.text = nuevaCiudad;
                            _actualizarCoordenadasPorCiudad(latCtrl, lngCtrl, nuevaCiudad);
                          });
                          widget.onUbicacionCambiada?.call(idx, paisSel, estadoSel, nuevaCiudad);
                        },
                      );

                      final campoDireccion = TextField(
                        controller: direccionCtrl,
                        decoration: InputDecoration(
                          labelText: 'Dirección detallada (Calle, edificio, piso, consultorio) *',
                          hintText: 'Ej: Av. Principal, Centro Médico, Piso 2, Cons. 204',
                          filled: true,
                          fillColor: tema.surface,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      );

                      return Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: tema.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: tema.borderSoft),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Sede de Consulta #${idx + 1}',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: tema.primary,
                                  ),
                                ),
                                if (widget.sedesItems.length > 1)
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                                    onPressed: () => widget.onEliminarSede(idx),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (esEscritorio) ...[
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: selectorPais),
                                  const SizedBox(width: 12),
                                  Expanded(child: selectorEstado),
                                  const SizedBox(width: 12),
                                  Expanded(child: selectorCiudad),
                                ],
                              ),
                              const SizedBox(height: 12),
                              campoDireccion,
                            ] else ...[
                              selectorPais,
                              const SizedBox(height: 10),
                              selectorEstado,
                              const SizedBox(height: 10),
                              selectorCiudad,
                              const SizedBox(height: 10),
                              campoDireccion,
                            ],
                            const SizedBox(height: 6),
                            SizedBox(
                              width: double.infinity,
                              child: MapaSedeOsmPicker(
                                paisCtrl: paisCtrl,
                                estadoCtrl: estadoCtrl,
                                ciudadCtrl: ciudadCtrl,
                                direccionCtrl: direccionCtrl,
                                latCtrl: latCtrl,
                                lngCtrl: lngCtrl,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: tema.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: guardandoEsta ? null : () => widget.onGuardarSede(idx),
                              icon: guardandoEsta
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Icon(Icons.save_outlined, size: 18),
                              label: Text(
                                guardandoEsta ? 'Guardando Sede...' : 'Guardar Sede',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}