import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class AparienciaMasterTab extends StatefulWidget {
  final Map usuario;

  const AparienciaMasterTab({super.key, required this.usuario});

  @override
  State createState() => _AparienciaMasterTabState();
}

class _AparienciaMasterTabState extends State {
  bool _cargando = true;
  bool _guardando = false;

  // Paleta por defecto institucional (GinevApp)
  static const Map _paletaDefault = {
    'theme_primary': '#C2186B',
    'theme_primary_dark': '#4A0E2E',
    'theme_secondary': '#E91E63',
    'theme_background': '#FDF6F8',
    'theme_surface': '#FFFFFF',
    'theme_text_primary': '#2D1320',
    'theme_text_secondary': '#6E4B5B',
    'theme_border_soft': '#F3D1DF',
  };

  // Presets rápidos de un clic
  static const List _presets = [
    {
      'nombre': 'Magenta Clínico (Original)',
      'colores': _paletaDefault,
    },
    {
      'nombre': 'Azul Médico Moderno',
      'colores': {
        'theme_primary': '#0284C7',
        'theme_primary_dark': '#0C4A6E',
        'theme_secondary': '#38BDF8',
        'theme_background': '#F0F9FF',
        'theme_surface': '#FFFFFF',
        'theme_text_primary': '#0F172A',
        'theme_text_secondary': '#475569',
        'theme_border_soft': '#BAE6FD',
      },
    },
    {
      'nombre': 'Esmeralda Salud',
      'colores': {
        'theme_primary': '#059669',
        'theme_primary_dark': '#064E3B',
        'theme_secondary': '#10B981',
        'theme_background': '#ECFDF5',
        'theme_surface': '#FFFFFF',
        'theme_text_primary': '#062C22',
        'theme_text_secondary': '#3B6356',
        'theme_border_soft': '#A7F3D0',
      },
    },
    {
      'nombre': 'Índigo Ejecutivo',
      'colores': {
        'theme_primary': '#4F46E5',
        'theme_primary_dark': '#1E1B4B',
        'theme_secondary': '#818CF8',
        'theme_background': '#F5F3FF',
        'theme_surface': '#FFFFFF',
        'theme_text_primary': '#1E1B4B',
        'theme_text_secondary': '#4C4A73',
        'theme_border_soft': '#DDD6FE',
      },
    },
  ];

  final List _camposColor = const [
    {
      'key': 'theme_primary',
      'titulo': 'Color Primario (Acento Principal)',
      'desc': 'Botones principales, íconos destacados, bordes activos y badges.',
    },
    {
      'key': 'theme_primary_dark',
      'titulo': 'Primario Oscuro (Barra Navegación)',
      'desc': 'Barra superior web, AppBar móvil y encabezados oscuros.',
    },
    {
      'key': 'theme_secondary',
      'titulo': 'Color Secundario',
      'desc': 'Detalles complementarios, gradientes e indicadores suaves.',
    },
    {
      'key': 'theme_background',
      'titulo': 'Fondo General de Pantalla',
      'desc': 'Fondo base detrás de las tarjetas en todos los paneles.',
    },
    {
      'key': 'theme_surface',
      'titulo': 'Superficie de Tarjetas y Modales',
      'desc': 'Color de contenedores, formularios y cuadros de diálogo.',
    },
    {
      'key': 'theme_text_primary',
      'titulo': 'Texto Principal',
      'desc': 'Títulos, encabezados y valores numéricos de alta jerarquía.',
    },
    {
      'key': 'theme_text_secondary',
      'titulo': 'Texto Secundario / Subtítulos',
      'desc': 'Etiquetas descriptivas, fechas e información auxiliar.',
    },
    {
      'key': 'theme_border_soft',
      'titulo': 'Bordes Suaves y Divisores',
      'desc': 'Líneas de contorno en tarjetas, tablas e inputs.',
    },
  ];

  final Map _coloresEditando = {};
  final Map _hexControllers = {};

  Map get _usuarioActual => (widget as AparienciaMasterTab).usuario;

  int get _masterId {
    final uid = int.tryParse((_usuarioActual['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((_usuarioActual['id'] ?? '0').toString()) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    final temaActual = AppThemeController.instance;
    _coloresEditando.addAll({
      'theme_primary': _colorToHex(temaActual.primary),
      'theme_primary_dark': _colorToHex(temaActual.primaryDark),
      'theme_secondary': _colorToHex(temaActual.secondary),
      'theme_background': _colorToHex(temaActual.background),
      'theme_surface': _colorToHex(temaActual.surface),
      'theme_text_primary': _colorToHex(temaActual.textPrimary),
      'theme_text_secondary': _colorToHex(temaActual.textSecondary),
      'theme_border_soft': _colorToHex(temaActual.borderSoft),
    });

    for (final entry in _coloresEditando.entries) {
      _hexControllers[entry.key] = TextEditingController(text: entry.value.toString());
    }

    _cargarConfiguracionActual();
  }

  @override
  void dispose() {
    for (final c in _hexControllers.values) {
      (c as TextEditingController).dispose();
    }
    super.dispose();
  }

  String _colorToHex(Color c) {
    final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
    return '#${(r + g + b).toUpperCase()}';
  }

  Color _hexToColor(String hex, {Color fallback = const Color(0xFFC2186B)}) {
    var limpio = hex.trim().replaceAll('#', '');
    if (limpio.length == 3) {
      limpio = limpio.split('').map((ch) => '$ch$ch').join();
    }
    if (limpio.length == 6) {
      limpio = 'FF$limpio';
    }
    final valor = int.tryParse(limpio, radix: 16);
    if (valor == null) return fallback;
    return Color(valor);
  }

  bool _esHexValido(String hex) {
    final limpio = hex.trim().replaceAll('#', '');
    return RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(limpio);
  }

  Map<String, dynamic> _mapaStringDynamic() {
    final res = <String, dynamic>{};
    _coloresEditando.forEach((k, v) {
      res[k.toString()] = v.toString();
    });
    return res;
  }

  Future _cargarConfiguracionActual() async {
    if (_masterId <= 0) {
      setState(() => _cargando = false);
      return;
    }
    setState(() => _cargando = true);
    final res = await ApiService.obtenerConfiguracionMaster(_masterId);
    if (!mounted) return;

    if (res is Map && res['status'] == 'success') {
      final cfg = (res['configuracion'] is Map)
          ? res['configuracion'] as Map
          : (res['tema'] is Map ? res['tema'] as Map : res);

      setState(() {
        for (final key in _paletaDefault.keys) {
          final raw = (cfg[key] ?? '').toString().trim();
          if (_esHexValido(raw)) {
            final normalizado = raw.startsWith('#') ? raw.toUpperCase() : '#${raw.toUpperCase()}';
            _coloresEditando[key] = normalizado;
            final ctrl = _hexControllers[key] as TextEditingController?;
            if (ctrl != null) ctrl.text = normalizado;
          }
        }
        _cargando = false;
      });
    } else {
      setState(() => _cargando = false);
    }
  }

  void _actualizarColorLocal(String key, String nuevoHex, {bool aplicarEnVivo = true}) {
    final limpio = nuevoHex.trim().startsWith('#')
        ? nuevoHex.trim().toUpperCase()
        : '#${nuevoHex.trim().toUpperCase()}';
    if (!_esHexValido(limpio)) return;

    setState(() {
      _coloresEditando[key] = limpio;
      final ctrl = _hexControllers[key] as TextEditingController?;
      if (ctrl != null && ctrl.text != limpio) {
        ctrl.text = limpio;
      }
    });

    if (aplicarEnVivo) {
      AppThemeController.instance.aplicarTemaEnVivo(_mapaStringDynamic());
    }
  }

  void _aplicarPreset(Map coloresPreset) {
    setState(() {
      coloresPreset.forEach((k, v) {
        final hexVal = v.toString().toUpperCase();
        _coloresEditando[k.toString()] = hexVal;
        final ctrl = _hexControllers[k.toString()] as TextEditingController?;
        if (ctrl != null) ctrl.text = hexVal;
      });
    });
    AppThemeController.instance.aplicarTemaEnVivo(_mapaStringDynamic());
    _mostrarSnack('Vista previa aplicada. Pulsa "Guardar Paleta Global" para fijarla en toda la app.');
  }

  Future _guardarPaletaGlobal() async {
    if (_masterId <= 0) return;

    for (final entry in _coloresEditando.entries) {
      if (!_esHexValido(entry.value.toString())) {
        _mostrarSnack('El color de ${entry.key} no tiene un código Hexadecimal válido (#RRGGBB).', esError: true);
        return;
      }
    }

    setState(() => _guardando = true);

    final datosGuardar = _mapaStringDynamic();
    final res = await ApiService.guardarTemaMaster(_masterId, datosGuardar);
    if (!mounted) return;
    setState(() => _guardando = false);

    if (res is Map && res['status'] == 'success') {
      await AppThemeController.instance.aplicarTemaEnVivo(datosGuardar);
      _mostrarSnack(
        (res['mensaje'] ?? 'Paleta de colores guardada y aplicada en toda la plataforma.').toString(),
      );
    } else {
      _mostrarSnack(
        (res is Map ? (res['mensaje'] ?? 'No se pudo guardar la paleta.') : 'Error de conexión').toString(),
        esError: true,
      );
    }
  }

  void _mostrarSnack(String texto, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: esError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future _abrirSelectorColor(String key, String titulo) async {
    Color colorActual = _hexToColor((_coloresEditando[key] ?? '#C2186B').toString());
    double r = colorActual.r * 255;
    double g = colorActual.g * 255;
    double b = colorActual.b * 255;
    final modalHexCtrl = TextEditingController(text: _colorToHex(colorActual));

    const muestrasRapidas = [
      '#C2186B', '#4A0E2E', '#E91E63', '#AD1457', '#880E4F',
      '#0284C7', '#0C4A6E', '#2563EB', '#1E3A8A', '#0D9488',
      '#059669', '#064E3B', '#D97706', '#DC2626', '#7C3AED',
      '#FDF6F8', '#F8FAFC', '#FFFFFF', '#1E293B', '#2D1320',
      '#6E4B5B', '#64748B', '#F3D1DF', '#E2E8F0', '#CBD5E1',
    ];

    final seleccionado = await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final previewColor = Color.fromARGB(255, r.round(), g.round(), b.round());
            final hexActual = _colorToHex(previewColor);

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 360,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 64,
                        decoration: BoxDecoration(
                          color: previewColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.black12),
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            hexActual,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: modalHexCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Código Hexadecimal (#RRGGBB)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(7),
                        ],
                        onChanged: (val) {
                          if (_esHexValido(val)) {
                            final c = _hexToColor(val);
                            setModalState(() {
                              r = c.r * 255;
                              g = c.g * 255;
                              b = c.b * 255;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 14),
                      _sliderCanal('Rojo (R)', r, Colors.red, (v) {
                        setModalState(() {
                          r = v;
                          modalHexCtrl.text = _colorToHex(Color.fromARGB(255, r.round(), g.round(), b.round()));
                        });
                      }),
                      _sliderCanal('Verde (G)', g, Colors.green, (v) {
                        setModalState(() {
                          g = v;
                          modalHexCtrl.text = _colorToHex(Color.fromARGB(255, r.round(), g.round(), b.round()));
                        });
                      }),
                      _sliderCanal('Azul (B)', b, Colors.blue, (v) {
                        setModalState(() {
                          b = v;
                          modalHexCtrl.text = _colorToHex(Color.fromARGB(255, r.round(), g.round(), b.round()));
                        });
                      }),
                      const SizedBox(height: 10),
                      const Text(
                        'Muestras rápidas:',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: muestrasRapidas.map((hex) {
                          final c = _hexToColor(hex);
                          return InkWell(
                            onTap: () {
                              setModalState(() {
                                r = c.r * 255;
                                g = c.g * 255;
                                b = c.b * 255;
                                modalHexCtrl.text = hex;
                              });
                            },
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: c,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: hexActual == hex ? Colors.black : Colors.black26,
                                  width: hexActual == hex ? 2.5 : 1,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: previewColor,
                    foregroundColor: previewColor.computeLuminance() > 0.5 ? Colors.black87 : Colors.white,
                  ),
                  onPressed: () => Navigator.pop(ctx, hexActual),
                  child: const Text('Aplicar Color'),
                ),
              ],
            );
          },
        );
      },
    );

    modalHexCtrl.dispose();

    if (seleccionado is String && seleccionado.isNotEmpty) {
      _actualizarColorLocal(key, seleccionado);
    }
  }

  Widget _sliderCanal(String label, double valor, Color activeColor, ValueChanged onChanged) {
    return Row(
      children: [
        SizedBox(
          width: 68,
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ),
        Expanded(
          child: Slider(
            value: valor.clamp(0, 255),
            min: 0,
            max: 255,
            activeColor: activeColor,
            onChanged: (v) => onChanged(v),
          ),
        ),
        SizedBox(
          width: 32,
          child: Text(
            '${valor.round()}',
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esEscritorio = MediaQuery.of(context).size.width >= 960;

    if (_cargando) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 64),
        decoration: BoxDecoration(
          color: tema.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tema.borderSoft),
        ),
        child: Center(
          child: CircularProgressIndicator(color: tema.primary),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
            spacing: 16,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.palette_rounded, color: tema.primary, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        'Personalización Visual y Paleta del Sistema',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: tema.textPrimary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Los cambios se previsualizan al instante y se aplican a Médicos, Pacientes, Asistentes y Login al guardar.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tema.textPrimary,
                      side: BorderSide(color: tema.borderSoft),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    onPressed: _guardando ? null : () => _aplicarPreset(_paletaDefault),
                    icon: const Icon(Icons.restore_rounded, size: 18),
                    label: const Text('Restaurar por Defecto'),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _guardando ? null : _guardarPaletaGlobal,
                    icon: _guardando
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save_rounded, size: 18),
                    label: Text(_guardando ? 'Guardando...' : 'Guardar Paleta Global'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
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
              Text(
                'Combinaciones Rápidas Predefinidas',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: _presets.map((presetRaw) {
                  final preset = presetRaw as Map;
                  final colores = preset['colores'] as Map;
                  final cPrimario = _hexToColor(colores['theme_primary'].toString());
                  final cOscuro = _hexToColor(colores['theme_primary_dark'].toString());
                  final cFondo = _hexToColor(colores['theme_background'].toString());

                  return InkWell(
                    onTap: () => _aplicarPreset(colores),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: tema.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tema.borderSoft),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _circuloMuestra(cPrimario),
                          const SizedBox(width: 4),
                          _circuloMuestra(cOscuro),
                          const SizedBox(width: 4),
                          _circuloMuestra(cFondo),
                          const SizedBox(width: 10),
                          Text(
                            preset['nombre'].toString(),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tema.textPrimary),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (esEscritorio)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: _construirGridTokensColor(tema, columnas: 2)),
              const SizedBox(width: 20),
              Expanded(flex: 2, child: _construirVistaPreviaEnVivo(tema)),
            ],
          )
        else ...[
          _construirVistaPreviaEnVivo(tema),
          const SizedBox(height: 16),
          _construirGridTokensColor(tema, columnas: 1),
        ],
      ],
    );
  }

  Widget _circuloMuestra(Color c) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: c,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black26, width: 1),
      ),
    );
  }

  Widget _construirGridTokensColor(AppThemeController tema, {required int columnas}) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columnas,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        mainAxisExtent: 132,
      ),
      itemCount: _camposColor.length,
      itemBuilder: (_, index) {
        final item = _camposColor[index] as Map;
        final key = item['key'].toString();
        final titulo = item['titulo'].toString();
        final desc = item['desc'].toString();
        final hexActual = (_coloresEditando[key] ?? '#C2186B').toString();
        final colorObj = _hexToColor(hexActual);
        final ctrl = _hexControllers[key] as TextEditingController?;

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Row(
            children: [
              InkWell(
                onTap: () => _abrirSelectorColor(key, titulo),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: colorObj,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tema.borderSoft, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.colorize_rounded,
                    size: 20,
                    color: colorObj.computeLuminance() > 0.55 ? Colors.black87 : Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      titulo,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tema.textPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      desc,
                      style: TextStyle(fontSize: 11, color: tema.textSecondary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 34,
                      child: TextField(
                        controller: ctrl,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: tema.textPrimary,
                          letterSpacing: 0.8,
                        ),
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          filled: true,
                          fillColor: tema.background,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: tema.borderSoft),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: tema.borderSoft),
                          ),
                          suffixIcon: IconButton(
                            padding: EdgeInsets.zero,
                            icon: Icon(Icons.tune_rounded, size: 16, color: tema.primary),
                            tooltip: 'Abrir selector visual',
                            onPressed: () => _abrirSelectorColor(key, titulo),
                          ),
                        ),
                        onChanged: (val) {
                          if (_esHexValido(val)) {
                            _actualizarColorLocal(key, val);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _construirVistaPreviaEnVivo(AppThemeController tema) {
    final cPrimary = _hexToColor((_coloresEditando['theme_primary'] ?? '#C2186B').toString());
    final cPrimaryDark = _hexToColor((_coloresEditando['theme_primary_dark'] ?? '#4A0E2E').toString());
    final cSecondary = _hexToColor((_coloresEditando['theme_secondary'] ?? '#E91E63').toString());
    final cBg = _hexToColor((_coloresEditando['theme_background'] ?? '#FDF6F8').toString());
    final cSurface = _hexToColor((_coloresEditando['theme_surface'] ?? '#FFFFFF').toString());
    final cTextPrimary = _hexToColor((_coloresEditando['theme_text_primary'] ?? '#2D1320').toString());
    final cTextSecondary = _hexToColor((_coloresEditando['theme_text_secondary'] ?? '#6E4B5B').toString());
    final cBorder = _hexToColor((_coloresEditando['theme_border_soft'] ?? '#F3D1DF').toString());

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.visibility_outlined, color: tema.primary, size: 20),
              const SizedBox(width: 8),
              Text(
                'Vista Previa en Tiempo Real',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cBorder, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: cPrimaryDark,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: cPrimary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Inicio',
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Text('Mis Citas', style: TextStyle(color: Colors.white70, fontSize: 11)),
                      const SizedBox(width: 12),
                      const Text('Pacientes', style: TextStyle(color: Colors.white70, fontSize: 11)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: cBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Dra. María González',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: cTextPrimary),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: cSecondary.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Confirmada',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: cPrimary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Ginecología y Obstetricia • Consulta Control',
                        style: TextStyle(fontSize: 12, color: cTextSecondary),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: cPrimary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              onPressed: () {},
                              child: const Text('Agendar Cita', style: TextStyle(fontSize: 12)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: cPrimary,
                              side: BorderSide(color: cBorder),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: () {},
                            child: const Text('Ver Ficha', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}