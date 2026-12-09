import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../../core/theme_service.dart';
import 'citas_helpers.dart';

class CitasCalendarioSlider extends StatefulWidget {
  final DateTime? diaEditando;
  final bool diaEditandoLabora;
  final int diaEditandoCuposMax;
  final Set<String> bloquesBloqueadosDia;
  final TextEditingController cuposDiaEditCtrl;
  final TextEditingController nuevoBloqueoHoraCtrl;

  final bool Function(DateTime fecha) medicoLaboraEnFecha;
  final bool Function(DateTime fecha) esOrdenLlegadaEnFecha;
  final int Function(DateTime fecha) citasRegistradasEnFecha;
  final int Function(DateTime fecha) cuposDisponiblesEnFecha;
  final double Function(DateTime fecha) porcentajeOcupacionEnFecha;
  final List<String> Function(DateTime fecha) bloquesBaseDelDia;

  final void Function(DateTime fecha) onAbrirEditorDia;
  final VoidCallback onCerrarEditorDia;
  final ValueChanged<bool> onCambiarLaboraDia;
  final ValueChanged<int> onCambiarCuposMaxDia;
  final void Function(String hora, bool bloqueado) onToggleBloqueHora;
  final VoidCallback onAgregarBloqueoManual;
  final Future<void> Function() onGuardarEdicionDia;

  const CitasCalendarioSlider({
    super.key,
    required this.diaEditando,
    required this.diaEditandoLabora,
    required this.diaEditandoCuposMax,
    required this.bloquesBloqueadosDia,
    required this.cuposDiaEditCtrl,
    required this.nuevoBloqueoHoraCtrl,
    required this.medicoLaboraEnFecha,
    required this.esOrdenLlegadaEnFecha,
    required this.citasRegistradasEnFecha,
    required this.cuposDisponiblesEnFecha,
    required this.porcentajeOcupacionEnFecha,
    required this.bloquesBaseDelDia,
    required this.onAbrirEditorDia,
    required this.onCerrarEditorDia,
    required this.onCambiarLaboraDia,
    required this.onCambiarCuposMaxDia,
    required this.onToggleBloqueHora,
    required this.onAgregarBloqueoManual,
    required this.onGuardarEdicionDia,
  });

  @override
  State<CitasCalendarioSlider> createState() => _CitasCalendarioSliderState();
}

class _CitasCalendarioSliderState extends State<CitasCalendarioSlider> {
  final ScrollController _scrollCtrl = ScrollController();
  bool _centradoInicial = false;
  bool _ajustandoSnap = false;
  double _ultimoAncho = 0;

  static const int _diasAnteriores = 15;
  static const int _diasPosteriores = 30;
  static const int _totalDias = _diasAnteriores + 1 + _diasPosteriores;
  static const int _indiceHoy = _diasAnteriores;
  static const double _anchoTarjeta = 158.0;
  static const double _margenTarjeta = 10.0;
  static const double _pasoItem = _anchoTarjeta + _margenTarjeta;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  DateTime _normalizarDia(DateTime f) => DateTime(f.year, f.month, f.day);

  double _offsetParaIndice(int indice) {
    if (_ultimoAncho <= 0) return 0.0;
    final centroItem = (indice * _pasoItem) + (_anchoTarjeta / 2);
    return (centroItem - (_ultimoAncho / 2))
        .clamp(0.0, _scrollCtrl.position.maxScrollExtent);
  }

  int _indiceCentradoActual() {
    if (!_scrollCtrl.hasClients || _ultimoAncho <= 0) return _indiceHoy;
    final centroViewport = _scrollCtrl.offset + (_ultimoAncho / 2);
    final idx = ((centroViewport - (_anchoTarjeta / 2)) / _pasoItem).round();
    return idx.clamp(0, _totalDias - 1);
  }

  void _centrarEnHoy({bool animado = false}) {
    if (!_scrollCtrl.hasClients ||
        !_scrollCtrl.position.hasContentDimensions ||
        _ultimoAncho <= 0) {
      return;
    }
    final destino = _offsetParaIndice(_indiceHoy);
    if (animado) {
      _scrollCtrl.animateTo(
        destino,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scrollCtrl.jumpTo(destino);
    }
  }

  void _moverPorDias(int cantidadDias) {
    if (!_scrollCtrl.hasClients ||
        !_scrollCtrl.position.hasContentDimensions ||
        _ultimoAncho <= 0) {
      return;
    }
    final actual = _indiceCentradoActual();
    final nuevoIndice = (actual + cantidadDias).clamp(0, _totalDias - 1);
    final destino = _offsetParaIndice(nuevoIndice);
    _scrollCtrl.animateTo(
      destino,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _encajarTarjetaMasCercana() {
    if (_ajustandoSnap ||
        !_scrollCtrl.hasClients ||
        !_scrollCtrl.position.hasContentDimensions ||
        _ultimoAncho <= 0) {
      return;
    }
    final idx = _indiceCentradoActual();
    final destino = _offsetParaIndice(idx);
    if ((_scrollCtrl.offset - destino).abs() < 2.0) return;
    _ajustandoSnap = true;
    _scrollCtrl
        .animateTo(
          destino,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        )
        .whenComplete(() => _ajustandoSnap = false);
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final ahora = DateTime.now();
    final baseHoy = DateTime(ahora.year, ahora.month, ahora.day);
    final inicioRango = baseHoy.subtract(const Duration(days: _diasAnteriores));
    final diaEditandoNorm =
        widget.diaEditando != null ? _normalizarDia(widget.diaEditando!) : null;
    final esMovil = MediaQuery.of(context).size.width < 650;
    final pasoBoton = esMovil ? 1 : 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    'Desliza los días • Toca uno para gestionar disponibilidad y cupos',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: tema.textPrimary,
                    ),
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _leyendaColor(Colors.green.shade600, 'Día laboral'),
                      _leyendaColor(Colors.red.shade600, '< 30% ocupación'),
                      _leyendaColor(Colors.grey.shade500, 'No laboral'),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: tema.primary,
                          backgroundColor: tema.primary.withValues(alpha: 0.1),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () => _centrarEnHoy(animado: true),
                        icon: const Icon(Icons.my_location_rounded, size: 14),
                        label: const Text(
                          'Centrar Hoy',
                          style: TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Día anterior',
                    style: IconButton.styleFrom(
                      backgroundColor: tema.surface,
                      foregroundColor: tema.primary,
                      side: BorderSide(color: tema.borderSoft),
                      padding: const EdgeInsets.all(6),
                      minimumSize: const Size(34, 34),
                    ),
                    onPressed: () => _moverPorDias(-pasoBoton),
                    icon: const Icon(Icons.chevron_left_rounded, size: 20),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        _ultimoAncho = constraints.maxWidth;
                        if (!_centradoInicial && _ultimoAncho > 0) {
                          _centradoInicial = true;
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) _centrarEnHoy(animado: false);
                          });
                        }

                        final rellenoLateral = _ultimoAncho > _anchoTarjeta
                            ? (_ultimoAncho - _anchoTarjeta) / 2
                            : 0.0;

                        return NotificationListener<ScrollEndNotification>(
                          onNotification: (_) {
                            if (esMovil) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) _encajarTarjetaMasCercana();
                              });
                            }
                            return false;
                          },
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(context).copyWith(
                              scrollbars: !esMovil,
                              dragDevices: {
                                PointerDeviceKind.touch,
                                PointerDeviceKind.mouse,
                                PointerDeviceKind.trackpad,
                                PointerDeviceKind.stylus,
                                PointerDeviceKind.unknown,
                              },
                            ),
                            child: SingleChildScrollView(
                              controller: _scrollCtrl,
                              scrollDirection: Axis.horizontal,
                              physics: const ClampingScrollPhysics(),
                              padding: EdgeInsets.symmetric(
                                  horizontal: rellenoLateral),
                              child: Row(
                                children: List.generate(_totalDias, (i) {
                                  final fecha = _normalizarDia(
                                    inicioRango.add(Duration(days: i)),
                                  );
                                  final esHoy = fecha == baseHoy;
                                  final seleccionadoParaEditar =
                                      diaEditandoNorm != null &&
                                          diaEditandoNorm == fecha;
                                  final labora =
                                      widget.medicoLaboraEnFecha(fecha);
                                  final esOrdenLlegada =
                                      widget.esOrdenLlegadaEnFecha(fecha);
                                  final registradas =
                                      widget.citasRegistradasEnFecha(fecha);
                                  final disponibles =
                                      widget.cuposDisponiblesEnFecha(fecha);
                                  final ocupacion =
                                      widget.porcentajeOcupacionEnFecha(fecha);
                                  final ocupacionPct =
                                      (ocupacion * 100).round();
                                  final nombreDia =
                                      CitasHelpers.diasEspCorto[fecha.weekday] ??
                                          '';

                                  Color colorEstadoDia;
                                  Color fondoPill;
                                  String etiquetaIndicador;

                                  if (!labora) {
                                    colorEstadoDia = Colors.grey.shade600;
                                    fondoPill = Colors.grey.shade200;
                                    etiquetaIndicador = 'Pausa';
                                  } else if (ocupacion < 0.30) {
                                    colorEstadoDia = Colors.red.shade700;
                                    fondoPill = Colors.red.shade50;
                                    etiquetaIndicador = '$ocupacionPct% ocup.';
                                  } else if (ocupacion < 0.80) {
                                    colorEstadoDia = Colors.green.shade700;
                                    fondoPill = Colors.green.shade50;
                                    etiquetaIndicador = '$ocupacionPct% ocup.';
                                  } else {
                                    colorEstadoDia = tema.primaryDark;
                                    fondoPill =
                                        tema.primary.withValues(alpha: 0.12);
                                    etiquetaIndicador = '$ocupacionPct% lleno';
                                  }

                                  return InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => widget.onAbrirEditorDia(fecha),
                                    child: Container(
                                      width: _anchoTarjeta,
                                      margin: EdgeInsets.only(
                                          right: i == _totalDias - 1
                                              ? 0
                                              : _margenTarjeta),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: esHoy
                                            ? tema.primary
                                                .withValues(alpha: 0.06)
                                            : (!labora
                                                ? Colors.grey.shade100
                                                : tema.surface),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: seleccionadoParaEditar || esHoy
                                              ? tema.primary
                                              : colorEstadoDia.withValues(
                                                  alpha: 0.45),
                                          width: seleccionadoParaEditar || esHoy
                                              ? 2.2
                                              : 1.2,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    '$nombreDia ${CitasHelpers.formatearFechaCorta(fecha)}',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: esHoy
                                                          ? tema.primaryDark
                                                          : tema.textPrimary,
                                                    ),
                                                  ),
                                                  if (esHoy) ...[
                                                    const SizedBox(width: 5),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 5,
                                                        vertical: 1,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: tema.primary,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(6),
                                                      ),
                                                      child: const Text(
                                                        'HOY',
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 9,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              Icon(
                                                Icons.edit_calendar_outlined,
                                                size: 15,
                                                color: colorEstadoDia,
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: fondoPill,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                                child: Text(
                                                  etiquetaIndicador,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: colorEstadoDia,
                                                  ),
                                                ),
                                              ),
                                              if (labora && esOrdenLlegada) ...[
                                                const SizedBox(width: 4),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 5,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: tema.primary
                                                        .withValues(alpha: 0.1),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                  ),
                                                  child: Text(
                                                    'Llegada',
                                                    style: TextStyle(
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: tema.primary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            '$registradas citas reg.',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: tema.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            labora
                                                ? '$disponibles cupos disp.'
                                                : '0 cupos disp.',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: labora && disponibles > 0
                                                  ? Colors.green.shade700
                                                  : tema.textSecondary,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(4),
                                            child: LinearProgressIndicator(
                                              value: labora ? ocupacion : 0.0,
                                              minHeight: 5,
                                              backgroundColor:
                                                  Colors.grey.shade200,
                                              valueColor:
                                                  AlwaysStoppedAnimation(
                                                      colorEstadoDia),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Día siguiente',
                    style: IconButton.styleFrom(
                      backgroundColor: tema.surface,
                      foregroundColor: tema.primary,
                      side: BorderSide(color: tema.borderSoft),
                      padding: const EdgeInsets.all(6),
                      minimumSize: const Size(34, 34),
                    ),
                    onPressed: () => _moverPorDias(pasoBoton),
                    icon: const Icon(Icons.chevron_right_rounded, size: 20),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (diaEditandoNorm != null) ...[
          const SizedBox(height: 16),
          _construirPanelEdicionDia(tema, diaEditandoNorm),
        ],
      ],
    );
  }

  Widget _leyendaColor(Color color, String texto) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(texto,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _construirPanelEdicionDia(AppThemeController tema, DateTime dia) {
    final esOrdenLlegada = widget.esOrdenLlegadaEnFecha(dia);
    final registradas = widget.citasRegistradasEnFecha(dia);
    final bloques = widget.bloquesBaseDelDia(dia);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.primary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Editar Día: ${CitasHelpers.formatearFechaVisible(dia)}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: tema.primaryDark,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: tema.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        esOrdenLlegada
                            ? 'Modalidad: Orden de Llegada'
                            : 'Modalidad: Por Bloques',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: tema.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: widget.onCerrarEditorDia,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Día laboral habilitado',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              widget.diaEditandoLabora
                  ? (esOrdenLlegada
                      ? 'Disponible para recibir pacientes por orden de llegada.'
                      : 'Disponible para agendar citas en los bloques no bloqueados.')
                  : 'Día bloqueado; no se admitirán nuevas citas en esta fecha.',
            ),
            value: widget.diaEditandoLabora,
            activeTrackColor: tema.primary,
            onChanged: widget.onCambiarLaboraDia,
          ),
          if (widget.diaEditandoLabora) ...[
            const SizedBox(height: 8),
            if (esOrdenLlegada) ...[
              Text(
                'Ajustar cantidad máxima de cupos para este día (Citas ya agendadas: $registradas):',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: tema.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  IconButton.outlined(
                    onPressed: () {
                      final actual =
                          int.tryParse(widget.cuposDiaEditCtrl.text.trim()) ??
                              widget.diaEditandoCuposMax;
                      if (actual > registradas) {
                        widget.onCambiarCuposMaxDia(actual - 1);
                      }
                    },
                    icon: const Icon(Icons.remove),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: widget.cuposDiaEditCtrl,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      onChanged: (val) {
                        final parsed = int.tryParse(val.trim());
                        if (parsed != null && parsed >= 0) {
                          widget.onCambiarCuposMaxDia(parsed);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: 'Cupos día',
                        isDense: true,
                        filled: true,
                        fillColor: tema.surface,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    onPressed: () {
                      final actual =
                          int.tryParse(widget.cuposDiaEditCtrl.text.trim()) ??
                              widget.diaEditandoCuposMax;
                      widget.onCambiarCuposMaxDia(actual + 1);
                    },
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ] else ...[
              Text(
                'Bloquear / desbloquear bloques del día (para que no agenden más):',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: tema.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: bloques.map((hora) {
                  final bloqueado = widget.bloquesBloqueadosDia.contains(hora);
                  return FilterChip(
                    selected: bloqueado,
                    selectedColor: Colors.red.shade100,
                    checkmarkColor: Colors.red.shade800,
                    avatar: Icon(
                      bloqueado ? Icons.block : Icons.schedule,
                      size: 16,
                      color: bloqueado ? Colors.red.shade800 : tema.primary,
                    ),
                    label: Text(
                      bloqueado ? '$hora (Bloqueado)' : hora,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color:
                            bloqueado ? Colors.red.shade900 : tema.textPrimary,
                      ),
                    ),
                    onSelected: (sel) => widget.onToggleBloqueHora(hora, sel),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 170,
                    child: TextField(
                      controller: widget.nuevoBloqueoHoraCtrl,
                      decoration: InputDecoration(
                        hintText: 'Ej. 12:00',
                        labelText: 'Bloquear otra hora',
                        isDense: true,
                        filled: true,
                        fillColor: tema.surface,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: widget.onAgregarBloqueoManual,
                    icon: const Icon(Icons.add_circle_outline, size: 17),
                    label: const Text('Bloquear hora'),
                  ),
                ],
              ),
            ],
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: widget.onGuardarEdicionDia,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text(
                  'Guardar Cambios del Día',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              OutlinedButton(
                onPressed: widget.onCerrarEditorDia,
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}