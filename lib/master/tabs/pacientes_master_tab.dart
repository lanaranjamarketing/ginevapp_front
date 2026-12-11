import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../../core/web_utils.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class PacientesMasterTab extends StatefulWidget {
  final Map usuario;
  final VoidCallback? onActualizado;

  const PacientesMasterTab({
    super.key,
    required this.usuario,
    this.onActualizado,
  });

  @override
  State<PacientesMasterTab> createState() => _PacientesMasterTabState();
}

class _PacientesMasterTabState extends State<PacientesMasterTab> {
  final TextEditingController _busquedaCtrl = TextEditingController();

  // Controladores y estado para Actualización Rápida de WhatsApp
  final TextEditingController _rapidoCedulaCtrl = TextEditingController();
  final TextEditingController _rapidoWhatsappCtrl = TextEditingController();
  final stt.SpeechToText _speechRapido = stt.SpeechToText();

  String _rapidoNacionalidad = 'V';
  String _rapidoPaisWaId = 'VE'; // Venezuela +58 por defecto
  String _rapidoCampoEscuchando = ''; // 'cedula' | 'whatsapp' | ''
  bool _rapidoBuscando = false;
  bool _rapidoGuardando = false;
  Map<String, dynamic>? _rapidoPacienteEncontrado;

  String _filtroEstatus = '';
  String _filtroPais = '';
  String _filtroCitas = 'todos'; // todos | con_citas | sin_citas
  String _orden =
      'recientes'; // recientes | nombre_asc | nombre_desc | ultima_cita_desc

  int _paginaActual = 1;
  int _porPagina = 25; // 15, 25, 50, 100, 0 (Todos)

  bool _cargando = true;
  List _pacientes = [];

  static const List<Map<String, String>> _kPrefijosMundiales = [
    {'id': 'VE', 'bandera': '🇻🇪', 'pais': 'Venezuela', 'prefijo': '58'},
    {'id': 'US', 'bandera': '🇺🇸', 'pais': 'Estados Unidos', 'prefijo': '1'},
    {'id': 'CO', 'bandera': '🇨🇴', 'pais': 'Colombia', 'prefijo': '57'},
    {'id': 'ES', 'bandera': '🇪🇸', 'pais': 'España', 'prefijo': '34'},
    {'id': 'CL', 'bandera': '🇨🇱', 'pais': 'Chile', 'prefijo': '56'},
    {'id': 'AR', 'bandera': '🇦🇷', 'pais': 'Argentina', 'prefijo': '54'},
    {'id': 'PE', 'bandera': '🇵🇪', 'pais': 'Perú', 'prefijo': '51'},
    {'id': 'EC', 'bandera': '🇪🇨', 'pais': 'Ecuador', 'prefijo': '593'},
    {'id': 'MX', 'bandera': '🇲🇽', 'pais': 'México', 'prefijo': '52'},
    {'id': 'PA', 'bandera': '🇵🇦', 'pais': 'Panamá', 'prefijo': '507'},
    {'id': 'BR', 'bandera': '🇧🇷', 'pais': 'Brasil', 'prefijo': '55'},
    {'id': 'UY', 'bandera': '🇺🇾', 'pais': 'Uruguay', 'prefijo': '598'},
    {'id': 'PY', 'bandera': '🇵🇾', 'pais': 'Paraguay', 'prefijo': '595'},
    {'id': 'BO', 'bandera': '🇧🇴', 'pais': 'Bolivia', 'prefijo': '591'},
    {'id': 'CR', 'bandera': '🇨🇷', 'pais': 'Costa Rica', 'prefijo': '506'},
    {
      'id': 'DO',
      'bandera': '🇩🇴',
      'pais': 'Rep. Dominicana',
      'prefijo': '1809'
    },
    {'id': 'PR', 'bandera': '🇵🇷', 'pais': 'Puerto Rico', 'prefijo': '1787'},
    {'id': 'GT', 'bandera': '🇬🇹', 'pais': 'Guatemala', 'prefijo': '502'},
    {'id': 'HN', 'bandera': '🇭🇳', 'pais': 'Honduras', 'prefijo': '504'},
    {'id': 'SV', 'bandera': '🇸🇻', 'pais': 'El Salvador', 'prefijo': '503'},
    {'id': 'NI', 'bandera': '🇳🇮', 'pais': 'Nicaragua', 'prefijo': '505'},
    {'id': 'CU', 'bandera': '🇨🇺', 'pais': 'Cuba', 'prefijo': '53'},
    {'id': 'CA', 'bandera': '🇨🇦', 'pais': 'Canadá', 'prefijo': '1'},
    {'id': 'PT', 'bandera': '🇵🇹', 'pais': 'Portugal', 'prefijo': '351'},
    {'id': 'IT', 'bandera': '🇮🇹', 'pais': 'Italia', 'prefijo': '39'},
    {'id': 'FR', 'bandera': '🇫🇷', 'pais': 'Francia', 'prefijo': '33'},
    {'id': 'DE', 'bandera': '🇩🇪', 'pais': 'Alemania', 'prefijo': '49'},
    {'id': 'GB', 'bandera': '🇬🇧', 'pais': 'Reino Unido', 'prefijo': '44'},
    {'id': 'CH', 'bandera': '🇨🇭', 'pais': 'Suiza', 'prefijo': '41'},
    {'id': 'NL', 'bandera': '🇳🇱', 'pais': 'Países Bajos', 'prefijo': '31'},
    {'id': 'BE', 'bandera': '🇧🇪', 'pais': 'Bélgica', 'prefijo': '32'},
    {'id': 'AT', 'bandera': '🇦🇹', 'pais': 'Austria', 'prefijo': '43'},
    {'id': 'SE', 'bandera': '🇸🇪', 'pais': 'Suecia', 'prefijo': '46'},
    {'id': 'NO', 'bandera': '🇳🇴', 'pais': 'Noruega', 'prefijo': '47'},
    {'id': 'DK', 'bandera': '🇩🇰', 'pais': 'Dinamarca', 'prefijo': '45'},
    {'id': 'FI', 'bandera': '🇫🇮', 'pais': 'Finlandia', 'prefijo': '358'},
    {'id': 'IE', 'bandera': '🇮🇪', 'pais': 'Irlanda', 'prefijo': '353'},
    {'id': 'PL', 'bandera': '🇵🇱', 'pais': 'Polonia', 'prefijo': '48'},
    {'id': 'GR', 'bandera': '🇬🇷', 'pais': 'Grecia', 'prefijo': '30'},
    {'id': 'TR', 'bandera': '🇹🇷', 'pais': 'Turquía', 'prefijo': '90'},
    {'id': 'RU', 'bandera': '🇷🇺', 'pais': 'Rusia', 'prefijo': '7'},
    {'id': 'UA', 'bandera': '🇺🇦', 'pais': 'Ucrania', 'prefijo': '380'},
    {'id': 'RO', 'bandera': '🇷🇴', 'pais': 'Rumania', 'prefijo': '40'},
    {'id': 'CZ', 'bandera': '🇨🇿', 'pais': 'Rep. Checa', 'prefijo': '420'},
    {'id': 'HU', 'bandera': '🇭🇺', 'pais': 'Hungría', 'prefijo': '36'},
    {'id': 'AU', 'bandera': '🇦🇺', 'pais': 'Australia', 'prefijo': '61'},
    {'id': 'NZ', 'bandera': '🇳🇿', 'pais': 'Nueva Zelanda', 'prefijo': '64'},
    {'id': 'JP', 'bandera': '🇯🇵', 'pais': 'Japón', 'prefijo': '81'},
    {'id': 'KR', 'bandera': '🇰🇷', 'pais': 'Corea del Sur', 'prefijo': '82'},
    {'id': 'CN', 'bandera': '🇨🇳', 'pais': 'China', 'prefijo': '86'},
    {'id': 'IN', 'bandera': '🇮🇳', 'pais': 'India', 'prefijo': '91'},
    {
      'id': 'AE',
      'bandera': '🇦🇪',
      'pais': 'Emiratos Árabes',
      'prefijo': '971'
    },
    {'id': 'SA', 'bandera': '🇸🇦', 'pais': 'Arabia Saudita', 'prefijo': '966'},
    {'id': 'IL', 'bandera': '🇮🇱', 'pais': 'Israel', 'prefijo': '972'},
    {'id': 'EG', 'bandera': '🇪🇬', 'pais': 'Egipto', 'prefijo': '20'},
    {'id': 'ZA', 'bandera': '🇿🇦', 'pais': 'Sudáfrica', 'prefijo': '27'},
    {'id': 'AW', 'bandera': '🇦🇼', 'pais': 'Aruba', 'prefijo': '297'},
    {'id': 'CW', 'bandera': '🇨🇼', 'pais': 'Curazao', 'prefijo': '599'},
    {
      'id': 'TT',
      'bandera': '🇹🇹',
      'pais': 'Trinidad y Tobago',
      'prefijo': '1868'
    },
  ];

  static const List _codigosPais = [
    {'codigo': '58', 'pais': 'Venezuela', 'bandera': '🇻🇪'},
    {'codigo': '57', 'pais': 'Colombia', 'bandera': '🇨🇴'},
    {'codigo': '34', 'pais': 'España', 'bandera': '🇪🇸'},
    {'codigo': '1', 'pais': 'Estados Unidos', 'bandera': '🇺🇸'},
    {'codigo': '52', 'pais': 'México', 'bandera': '🇲🇽'},
    {'codigo': '54', 'pais': 'Argentina', 'bandera': '🇦🇷'},
    {'codigo': '56', 'pais': 'Chile', 'bandera': '🇨🇱'},
    {'codigo': '51', 'pais': 'Perú', 'bandera': '🇵🇪'},
    {'codigo': '593', 'pais': 'Ecuador', 'bandera': '🇪🇨'},
    {'codigo': '507', 'pais': 'Panamá', 'bandera': '🇵🇦'},
  ];

  static const Map _estadosPorPais = {
    'Venezuela': [
      'Amazonas',
      'Anzoátegui',
      'Apure',
      'Aragua',
      'Barinas',
      'Bolívar',
      'Carabobo',
      'Cojedes',
      'Delta Amacuro',
      'Distrito Capital',
      'Falcón',
      'Guárico',
      'La Guaira',
      'Lara',
      'Mérida',
      'Miranda',
      'Monagas',
      'Nueva Esparta',
      'Portuguesa',
      'Sucre',
      'Táchira',
      'Trujillo',
      'Yaracuy',
      'Zulia',
    ],
    'Colombia': [
      'Antioquia',
      'Atlántico',
      'Bogotá D.C.',
      'Bolívar',
      'Boyacá',
      'Caldas',
      'Cundinamarca',
      'Huila',
      'Magdalena',
      'Meta',
      'Nariño',
      'Norte de Santander',
      'Quindío',
      'Risaralda',
      'Santander',
      'Tolima',
      'Valle del Cauca',
    ],
    'España': [
      'Andalucía',
      'Aragón',
      'Asturias',
      'Baleares',
      'Canarias',
      'Cantabria',
      'Castilla-La Mancha',
      'Castilla y León',
      'Cataluña',
      'Comunidad Valenciana',
      'Extremadura',
      'Galicia',
      'La Rioja',
      'Madrid',
      'Murcia',
      'Navarra',
      'País Vasco',
    ],
    'Estados Unidos': [
      'California',
      'Florida',
      'Georgia',
      'Illinois',
      'Massachusetts',
      'New Jersey',
      'New York',
      'North Carolina',
      'Pennsylvania',
      'Texas',
      'Virginia',
      'Washington',
    ],
  };

  int get _masterId {
    final uid =
        int.tryParse((widget.usuario['user_id'] ?? '0').toString()) ?? 0;
    if (uid > 0) return uid;
    return int.tryParse((widget.usuario['id'] ?? '0').toString()) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _cargarPacientes();
  }

  @override
  void dispose() {
    _speechRapido.stop();
    _rapidoCedulaCtrl.dispose();
    _rapidoWhatsappCtrl.dispose();
    _busquedaCtrl.dispose();
    super.dispose();
  }

  // --- LÓGICA DE ACTUALIZACIÓN RÁPIDA DE WHATSAPP CON VOZ ---

  String _obtenerPrefijoRapidoActual() {
    final item = _kPrefijosMundiales.firstWhere(
      (e) => e['id'] == _rapidoPaisWaId,
      orElse: () => {'prefijo': '58'},
    );
    return item['prefijo'] ?? '58';
  }

  String _normalizarWhatsappPorPaisId(String paisId, String numeroLocal) {
    final item = _kPrefijosMundiales.firstWhere(
      (e) => e['id'] == paisId,
      orElse: () => {'prefijo': '58'},
    );
    final cod = (item['prefijo'] ?? '58').replaceAll(RegExp(r'[^0-9]'), '');
    var numLimpio = numeroLocal.replaceAll(RegExp(r'[^0-9]'), '');

    if (numLimpio.isEmpty) return '';

    // Si es Venezuela (+58) y empieza por 0 (ej. 04126543212 -> 4126543212)
    if (numLimpio.startsWith('0')) {
      numLimpio = numLimpio.replaceFirst(RegExp(r'^0+'), '');
    }

    // Evita duplicar el prefijo si ya viene con código de país
    if (cod.isNotEmpty &&
        numLimpio.startsWith(cod) &&
        numLimpio.length >= cod.length + 9) {
      final resto =
          numLimpio.substring(cod.length).replaceFirst(RegExp(r'^0+'), '');
      return '$cod$resto';
    }

    return '$cod$numLimpio';
  }

  Map<String, String> _descomponerWhatsappMundial(String rawWa) {
    final limpio = rawWa.replaceAll(RegExp(r'[^0-9]'), '');
    if (limpio.isEmpty) {
      return {'paisId': 'VE', 'numero': ''};
    }

    final ordenados = List<Map<String, String>>.from(_kPrefijosMundiales)
      ..sort(
        (a, b) =>
            (b['prefijo'] ?? '').length.compareTo((a['prefijo'] ?? '').length),
      );

    for (final item in ordenados) {
      final pref = item['prefijo'] ?? '';
      if (limpio.startsWith(pref) && limpio.length > pref.length + 5) {
        return {
          'paisId': item['id'] ?? 'VE',
          'numero': limpio.substring(pref.length),
        };
      }
    }

    return {'paisId': 'VE', 'numero': limpio};
  }

  Future<void> _alternarDictadoVozRapido({
    required String campo,
    required TextEditingController controller,
    required bool soloDigitos,
  }) async {
    if (_rapidoCampoEscuchando == campo) {
      await _speechRapido.stop();
      if (mounted) setState(() => _rapidoCampoEscuchando = '');
      return;
    }

    final disponible = await _speechRapido.initialize(
      onStatus: (status) {
        if ((status == 'done' || status == 'notListening') && mounted) {
          setState(() => _rapidoCampoEscuchando = '');
        }
      },
      onError: (_) {
        if (mounted) setState(() => _rapidoCampoEscuchando = '');
      },
    );

    if (!disponible) {
      _notificar('El micrófono o reconocimiento de voz no está disponible.',
          esError: true);
      return;
    }

    setState(() => _rapidoCampoEscuchando = campo);

    await _speechRapido.listen(
      localeId: 'es_VE',
      listenMode: stt.ListenMode.dictation,
      onResult: (result) {
        var texto = result.recognizedWords.trim();
        if (soloDigitos) {
          texto = texto.replaceAll(RegExp(r'[^0-9]'), '');
        } else {
          texto = texto.replaceAll(RegExp(r'[^0-9A-Za-z]'), '').toUpperCase();
        }

        if (texto.isNotEmpty && mounted) {
          setState(() {
            controller.text = texto;
            controller.selection = TextSelection.fromPosition(
              TextPosition(offset: controller.text.length),
            );
          });
        }
      },
    );
  }

Future<void> _buscarPacienteRapido() async {
    final doc = _rapidoCedulaCtrl.text
        .trim()
        .replaceAll(RegExp(r'[^0-9A-Za-z]'), '')
        .toUpperCase();

    if (doc.isEmpty) {
      _notificar('Ingresa o dicta el documento de identidad del paciente.', esError: true);
      return;
    }

    if (_rapidoCampoEscuchando.isNotEmpty) {
      await _speechRapido.stop();
      _rapidoCampoEscuchando = '';
    }

    setState(() {
      _rapidoBuscando = true;
      _rapidoPacienteEncontrado = null;
    });

    Map<String, dynamic>? buscarEnLista(List lista) {
      Map<String, dynamic>? coincidenciaSinTipo;
      for (final item in lista) {
        if (item is Map) {
          final cedItem = (item['cedula'] ?? '')
              .toString()
              .trim()
              .replaceAll(RegExp(r'[^0-9A-Za-z]'), '')
              .toUpperCase();
          final tipoRaw = (item['tipo_identificacion'] ?? '')
              .toString()
              .trim()
              .toUpperCase();
          final tipoItem = tipoRaw.isEmpty ? 'V' : tipoRaw;

          if (cedItem == doc) {
            if (tipoItem == _rapidoNacionalidad) {
              return Map<String, dynamic>.from(item);
            }
            coincidenciaSinTipo ??= Map<String, dynamic>.from(item);
          }
        }
      }
      return coincidenciaSinTipo;
    }

    // 1. Buscar primero en los pacientes ya cargados en el directorio
    Map<String, dynamic>? coincidencia = buscarEnLista(_pacientes);

    // 2. Si no está en memoria, consultar al backend
    if (coincidencia == null) {
      try {
        final res = await ApiService.obtenerUsuariosMaster(
          masterId: _masterId,
          rol: 'gm_paciente',
          q: doc,
        );
        if (res is Map && res['status'] == 'success' && res['usuarios'] is List) {
          coincidencia = buscarEnLista(res['usuarios'] as List);
        }
      } catch (_) {}
    }

    if (!mounted) return;

    if (coincidencia == null) {
      setState(() => _rapidoBuscando = false);
      _notificar(
        'No se encontró ningún paciente registrado con $_rapidoNacionalidad-$doc.',
        esError: true,
      );
      return;
    }

    final waActual = (coincidencia['whatsapp'] ?? '').toString();
    final descompuesto = _descomponerWhatsappMundial(waActual);

    setState(() {
      _rapidoPacienteEncontrado = coincidencia;
      _rapidoPaisWaId = descompuesto['paisId'] ?? 'VE';
      _rapidoWhatsappCtrl.text = descompuesto['numero'] ?? '';
      _rapidoBuscando = false;
    });
  }

  Future<void> _guardarWhatsappRapido() async {
    if (_rapidoPacienteEncontrado == null) return;

    final waNormalizado = _normalizarWhatsappPorPaisId(
        _rapidoPaisWaId, _rapidoWhatsappCtrl.text.trim());
    if (waNormalizado.length < 10) {
      _notificar('Ingresa un número de WhatsApp válido.', esError: true);
      return;
    }

    if (_rapidoCampoEscuchando.isNotEmpty) {
      await _speechRapido.stop();
      _rapidoCampoEscuchando = '';
    }

    setState(() => _rapidoGuardando = true);

    try {
      final payload = Map<String, dynamic>.from(_rapidoPacienteEncontrado!)
        ..['rol_medico'] = 'gm_paciente'
        ..['whatsapp'] = waNormalizado;

      final res = await ApiService.guardarUsuarioMaster(_masterId, payload);
      if (!mounted) return;
      setState(() => _rapidoGuardando = false);

      if (res is Map && res['status'] == 'success') {
        final descompuesto = _descomponerWhatsappMundial(waNormalizado);
        setState(() {
          _rapidoPacienteEncontrado!['whatsapp'] = waNormalizado;
          _rapidoPaisWaId = descompuesto['paisId'] ?? _rapidoPaisWaId;
          _rapidoWhatsappCtrl.text =
              descompuesto['numero'] ?? _rapidoWhatsappCtrl.text;
        });
        _notificar('WhatsApp actualizado correctamente a $waNormalizado.');
        await _cargarPacientes();
        widget.onActualizado?.call();
      } else {
        _notificar(
          (res is Map ? res['mensaje'] : null)?.toString() ??
              'No se pudo actualizar el WhatsApp.',
          esError: true,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _rapidoGuardando = false);
        _notificar('Error al guardar el nuevo WhatsApp.', esError: true);
      }
    }
  }

  Widget _construirBuscadorRapidoWhatsapp(AppThemeController tema) {
    final waVistaPrevia =
        _normalizarWhatsappPorPaisId(_rapidoPaisWaId, _rapidoWhatsappCtrl.text);

    return Container(
      padding: const EdgeInsets.all(20),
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
              Icon(Icons.phone_android_outlined, color: tema.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Actualización Rápida de WhatsApp de Paciente',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary,
                      ),
                    ),
                    Text(
                      'Busca por nacionalidad y documento (escrito o dictado por voz) para editar el número de WhatsApp registrado.',
                      style: TextStyle(fontSize: 12, color: tema.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final esAncho = constraints.maxWidth >= 600;
              final selectorNac = SizedBox(
                width: 96,
                child: DropdownButtonFormField<String>(
                  value: _rapidoNacionalidad,
                  decoration: InputDecoration(
                    labelText: 'Nac.',
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'V', child: Text('V')),
                    DropdownMenuItem(value: 'E', child: Text('E')),
                    DropdownMenuItem(value: 'P', child: Text('P')),
                    DropdownMenuItem(value: 'J', child: Text('J')),
                  ],
                  onChanged: _rapidoBuscando
                      ? null
                      : (v) => setState(() => _rapidoNacionalidad = v ?? 'V'),
                ),
              );

              final campoDocumento = TextField(
                controller: _rapidoCedulaCtrl,
                enabled: !_rapidoBuscando,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9A-Za-z]')),
                ],
                onSubmitted: (_) =>
                    _rapidoBuscando ? null : _buscarPacienteRapido(),
                decoration: InputDecoration(
                  labelText: 'Documento de Identidad',
                  hintText: 'Ej: 12345678',
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                  suffixIcon: IconButton(
                    tooltip: _rapidoCampoEscuchando == 'cedula'
                        ? 'Detener dictado'
                        : 'Dictar documento por voz',
                    onPressed: _rapidoBuscando
                        ? null
                        : () => _alternarDictadoVozRapido(
                              campo: 'cedula',
                              controller: _rapidoCedulaCtrl,
                              soloDigitos: _rapidoNacionalidad == 'V' ||
                                  _rapidoNacionalidad == 'E',
                            ),
                    icon: Icon(
                      _rapidoCampoEscuchando == 'cedula'
                          ? Icons.mic
                          : Icons.mic_none,
                      color: _rapidoCampoEscuchando == 'cedula'
                          ? Colors.red.shade700
                          : tema.primary,
                    ),
                  ),
                ),
              );

              final botonBuscar = SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _rapidoBuscando ? null : _buscarPacienteRapido,
                  icon: _rapidoBuscando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.search, size: 20),
                  label: Text(
                    _rapidoBuscando ? 'Buscando...' : 'Buscar',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              );

              if (esAncho) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    selectorNac,
                    const SizedBox(width: 10),
                    Expanded(child: campoDocumento),
                    const SizedBox(width: 10),
                    botonBuscar,
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      selectorNac,
                      const SizedBox(width: 10),
                      Expanded(child: campoDocumento),
                    ],
                  ),
                  const SizedBox(height: 10),
                  botonBuscar,
                ],
              );
            },
          ),
          if (_rapidoPacienteEncontrado != null) ...[
            const SizedBox(height: 16),
            Divider(color: tema.borderSoft),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tema.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tema.primary.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    child: const Icon(Icons.person_outline),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_rapidoPacienteEncontrado!['nombre'] ?? ''} ${_rapidoPacienteEncontrado!['segundo_nombre'] ?? ''} ${_rapidoPacienteEncontrado!['apellido'] ?? ''} ${_rapidoPacienteEncontrado!['segundo_apellido'] ?? ''}'
                              .replaceAll(RegExp(r'\s+'), ' ')
                              .trim(),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: tema.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Doc: ${_rapidoPacienteEncontrado!['tipo_identificacion'] ?? 'V'}-${_rapidoPacienteEncontrado!['cedula'] ?? ''}  •  WhatsApp registrado: +${_rapidoPacienteEncontrado!['whatsapp'] ?? 'Sin registrar'}',
                          style: TextStyle(
                              fontSize: 12, color: tema.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar búsqueda',
                    onPressed: _rapidoGuardando
                        ? null
                        : () => setState(() {
                              _rapidoPacienteEncontrado = null;
                              _rapidoWhatsappCtrl.clear();
                              _rapidoPaisWaId = 'VE';
                            }),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final esAncho = constraints.maxWidth >= 600;
                final selectorPais = SizedBox(
                  width: 145,
                  child: DropdownButtonFormField<String>(
                    value: _rapidoPaisWaId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'País / Prefijo',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 14),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    items: _kPrefijosMundiales
                        .map(
                          (c) => DropdownMenuItem<String>(
                            value: c['id'],
                            child: Text(
                              '${c['bandera']} +${c['prefijo']}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 14),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _rapidoGuardando
                        ? null
                        : (v) {
                            if (v != null) setState(() => _rapidoPaisWaId = v);
                          },
                  ),
                );

                final campoWhatsapp = TextField(
                  controller: _rapidoWhatsappCtrl,
                  enabled: !_rapidoGuardando,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Número de WhatsApp *',
                    hintText: _obtenerPrefijoRapidoActual() == '58'
                        ? 'Ej: 04126543212 o 4126543212'
                        : 'Número telefónico',
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    suffixIcon: IconButton(
                      tooltip: _rapidoCampoEscuchando == 'whatsapp'
                          ? 'Detener dictado'
                          : 'Dictar número por voz',
                      onPressed: _rapidoGuardando
                          ? null
                          : () => _alternarDictadoVozRapido(
                                campo: 'whatsapp',
                                controller: _rapidoWhatsappCtrl,
                                soloDigitos: true,
                              ),
                      icon: Icon(
                        _rapidoCampoEscuchando == 'whatsapp'
                            ? Icons.mic
                            : Icons.mic_none,
                        color: _rapidoCampoEscuchando == 'whatsapp'
                            ? Colors.red.shade700
                            : tema.primary,
                      ),
                    ),
                  ),
                );

                final botonActualizar = SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _rapidoGuardando ? null : _guardarWhatsappRapido,
                    icon: _rapidoGuardando
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save_outlined, size: 20),
                    label: Text(
                      _rapidoGuardando ? 'Guardando...' : 'Actualizar WhatsApp',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                );

                if (esAncho) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      selectorPais,
                      const SizedBox(width: 10),
                      Expanded(child: campoWhatsapp),
                      const SizedBox(width: 10),
                      botonActualizar,
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        selectorPais,
                        const SizedBox(width: 10),
                        Expanded(child: campoWhatsapp),
                      ],
                    ),
                    const SizedBox(height: 10),
                    botonActualizar,
                  ],
                );
              },
            ),
            if (_rapidoWhatsappCtrl.text.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Formato normalizado que se guardará: $waVistaPrevia',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: tema.primary,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  // --- LÓGICA EXISTENTE DEL DIRECTORIO GLOBAL DE PACIENTES ---

  Future _cargarPacientes() async {
    if (mounted) setState(() => _cargando = true);
    try {
      final res = await ApiService.obtenerUsuariosMaster(
        masterId: _masterId,
        rol: 'gm_paciente',
        q: _busquedaCtrl.text.trim(),
        estatus: _filtroEstatus,
      );

      if (!mounted) return;

      List lista = [];
      if (res is Map && res['status'] == 'success' && res['usuarios'] is List) {
        lista = res['usuarios'] as List;
      }

      setState(() {
        _pacientes = lista;
        _paginaActual = 1;
        _cargando = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _pacientes = [];
          _cargando = false;
        });
      }
    }
  }

  String _detectarPais(Map p) {
    final raw = (p['pais'] ?? '').toString().trim();
    if (raw.isNotEmpty) return raw;
    final wa =
        (p['whatsapp'] ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '');
    if (wa.startsWith('58')) return 'Venezuela';
    if (wa.startsWith('57')) return 'Colombia';
    if (wa.startsWith('34')) return 'España';
    if (wa.startsWith('1')) return 'Estados Unidos';
    if (wa.startsWith('52')) return 'México';
    if (wa.startsWith('54')) return 'Argentina';
    if (wa.startsWith('56')) return 'Chile';
    if (wa.startsWith('51')) return 'Perú';
    if (wa.startsWith('593')) return 'Ecuador';
    if (wa.startsWith('507')) return 'Panamá';
    return 'Venezuela';
  }

  String _banderaPais(String pais) {
    final l = pais.toLowerCase();
    if (l.contains('venezuela')) return '🇻🇪';
    if (l.contains('colombia')) return '🇨🇴';
    if (l.contains('españa') || l.contains('espana')) return '🇪🇸';
    if (l.contains('estados unidos') || l.contains('usa') || l.contains('eeuu'))
      return '🇺🇸';
    if (l.contains('méxico') || l.contains('mexico')) return '🇲🇽';
    if (l.contains('argentina')) return '🇦🇷';
    if (l.contains('chile')) return '🇨🇱';
    if (l.contains('perú') || l.contains('peru')) return '🇵🇪';
    if (l.contains('ecuador')) return '🇪🇨';
    if (l.contains('panamá') || l.contains('panama')) return '🇵🇦';
    return '🌎';
  }

  DateTime? _parsearFechaApi(String raw) {
    final limpio = raw.trim();
    if (limpio.isEmpty || limpio == '0000-00-00' || limpio == 'null')
      return null;

    final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(limpio);
    if (isoMatch != null) {
      final y = int.tryParse(isoMatch.group(1)!);
      final m = int.tryParse(isoMatch.group(2)!);
      final d = int.tryParse(isoMatch.group(3)!);
      if (y != null &&
          m != null &&
          d != null &&
          y >= 1920 &&
          y <= DateTime.now().year) {
        return DateTime(y, m, d);
      }
    }

    final latMatch =
        RegExp(r'^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})').firstMatch(limpio);
    if (latMatch != null) {
      final d = int.tryParse(latMatch.group(1)!);
      final m = int.tryParse(latMatch.group(2)!);
      final y = int.tryParse(latMatch.group(3)!);
      if (y != null &&
          m != null &&
          d != null &&
          y >= 1920 &&
          y <= DateTime.now().year) {
        return DateTime(y, m, d);
      }
    }

    return null;
  }

  int _calcularEdad(DateTime? fechaNac) {
    if (fechaNac == null) return 0;
    final hoy = DateTime.now();
    var edad = hoy.year - fechaNac.year;
    if (hoy.month < fechaNac.month ||
        (hoy.month == fechaNac.month && hoy.day < fechaNac.day)) {
      edad--;
    }
    return edad >= 0 ? edad : 0;
  }

  String _normalizarWhatsapp(String codigoPais, String numeroLocal) {
    final cod = codigoPais.replaceAll(RegExp(r'[^0-9]'), '');
    var numLimpio = numeroLocal.replaceAll(RegExp(r'[^0-9]'), '');
    if (numLimpio.startsWith('0')) {
      numLimpio = numLimpio.substring(1);
    }
    if (cod.isNotEmpty && numLimpio.startsWith(cod) && numLimpio.length > 9) {
      return numLimpio;
    }
    return '$cod$numLimpio';
  }

  Map _descomponerWhatsapp(String rawWa) {
    final limpio = rawWa.replaceAll(RegExp(r'[^0-9]'), '');
    if (limpio.isEmpty) {
      return {'codigo': '58', 'numero': ''};
    }
    final ordenados = List.from(_codigosPais)
      ..sort((a, b) => (b['codigo'] ?? '')
          .toString()
          .length
          .compareTo((a['codigo'] ?? '').toString().length));

    for (final item in ordenados) {
      final c = (item['codigo'] ?? '').toString();
      if (limpio.startsWith(c) && limpio.length > c.length + 5) {
        return {'codigo': c, 'numero': limpio.substring(c.length)};
      }
    }
    return {'codigo': '58', 'numero': limpio};
  }

  List get _paisesDisponibles {
    final listaPaises = [];
    for (final item in _pacientes) {
      if (item is Map) {
        final pais = _detectarPais(item);
        if (!listaPaises.contains(pais)) {
          listaPaises.add(pais);
        }
      }
    }
    final list = listaPaises.map((e) => e.toString()).toList()..sort();
    return list;
  }

  List get _pacientesFiltradosYOrdenados {
    final q = _busquedaCtrl.text.trim().toLowerCase();

    final filtrados = _pacientes
        .where((item) => item is Map)
        .map((item) => item as Map)
        .where((p) {
      if (_filtroEstatus.isNotEmpty) {
        final est = (p['estatus'] ?? 'activo').toString().toLowerCase();
        if (est != _filtroEstatus) return false;
      }

      if (_filtroPais.isNotEmpty) {
        if (_detectarPais(p).toLowerCase() != _filtroPais.toLowerCase())
          return false;
      }

      final ultCita = (p['ultima_cita'] ?? '').toString().trim();
      final tieneCita =
          ultCita.isNotEmpty && ultCita != '0000-00-00' && ultCita != 'null';
      if (_filtroCitas == 'con_citas' && !tieneCita) return false;
      if (_filtroCitas == 'sin_citas' && tieneCita) return false;

      if (q.isNotEmpty) {
        final nom =
            '${p['nombre'] ?? ''} ${p['segundo_nombre'] ?? ''} ${p['apellido'] ?? ''} ${p['segundo_apellido'] ?? ''}'
                .toLowerCase();
        final ced = '${p['tipo_identificacion'] ?? ''}${p['cedula'] ?? ''}'
            .toLowerCase();
        final wa = (p['whatsapp'] ?? '').toString().toLowerCase();
        final em = (p['email'] ?? '').toString().toLowerCase();
        final estGeo = (p['estado'] ?? '').toString().toLowerCase();
        if (!nom.contains(q) &&
            !ced.contains(q) &&
            !wa.contains(q) &&
            !em.contains(q) &&
            !estGeo.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    filtrados.sort((a, b) {
      if (_orden == 'nombre_asc') {
        final na =
            '${a['nombre'] ?? ''} ${a['apellido'] ?? ''}'.trim().toLowerCase();
        final nb =
            '${b['nombre'] ?? ''} ${b['apellido'] ?? ''}'.trim().toLowerCase();
        return na.compareTo(nb);
      }
      if (_orden == 'nombre_desc') {
        final na =
            '${a['nombre'] ?? ''} ${a['apellido'] ?? ''}'.trim().toLowerCase();
        final nb =
            '${b['nombre'] ?? ''} ${b['apellido'] ?? ''}'.trim().toLowerCase();
        return nb.compareTo(na);
      }
      if (_orden == 'ultima_cita_desc') {
        final ca = (a['ultima_cita'] ?? '').toString();
        final cb = (b['ultima_cita'] ?? '').toString();
        return cb.compareTo(ca);
      }
      final ia = int.tryParse((a['id'] ?? '0').toString()) ?? 0;
      final ib = int.tryParse((b['id'] ?? '0').toString()) ?? 0;
      return ib.compareTo(ia);
    });

    return filtrados;
  }

  List get _pacientesPaginados {
    final lista = _pacientesFiltradosYOrdenados;
    if (_porPagina <= 0 || lista.length <= _porPagina) return lista;
    final inicio = (_paginaActual - 1) * _porPagina;
    if (inicio >= lista.length) return [];
    final fin = (inicio + _porPagina).clamp(0, lista.length);
    return lista.sublist(inicio, fin);
  }

  int get _totalPaginas {
    final total = _pacientesFiltradosYOrdenados.length;
    if (_porPagina <= 0 || total == 0) return 1;
    return (total / _porPagina).ceil();
  }

  String _formatearFecha(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty || clean == '0000-00-00' || clean == 'null') {
      return 'Sin citas';
    }
    final soloFecha = clean.split(' ').first;
    final partes = soloFecha.split('-');
    if (partes.length == 3) {
      return '${partes[2]}/${partes[1]}/${partes[0]}';
    }
    return soloFecha;
  }

  void _notificar(String mensaje, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  Future _exportarCsv() async {
    final datos = _pacientesFiltradosYOrdenados;
    if (datos.isEmpty) {
      _notificar('No hay pacientes filtrados para exportar.', esError: true);
      return;
    }

    String escapar(dynamic val) {
      final s = (val ?? '')
          .toString()
          .replaceAll('\r', ' ')
          .replaceAll('\n', ' ')
          .trim();
      return '"${s.replaceAll('"', '""')}"';
    }

    final buffer = StringBuffer();
    buffer.writeln(
      'ID;Identificacion;Nombre;Segundo Nombre;Apellido;Segundo Apellido;Fecha Nacimiento;Edad;Genero;WhatsApp;Correo;Pais;Estado;Total Citas;Fecha Ultima Cita;Estatus',
    );

    for (final p in datos) {
      final uid = (p['user_id'] ?? p['id'] ?? '').toString();
      final doc = '${p['tipo_identificacion'] ?? 'V'}-${p['cedula'] ?? ''}';
      final nom = (p['nombre'] ?? '').toString();
      final sNom = (p['segundo_nombre'] ?? '').toString();
      final ape = (p['apellido'] ?? '').toString();
      final sApe = (p['segundo_apellido'] ?? '').toString();
      final fNac = (p['fecha_nacimiento'] ?? '').toString();
      final edad = (p['edad'] ?? '').toString();
      final sexo = (p['sexo'] ?? '').toString();
      final wa = (p['whatsapp'] ?? '').toString();
      final email = (p['email'] ?? '').toString();
      final pais = _detectarPais(p);
      final estado = (p['estado'] ?? '').toString();
      final totCitas = (p['total_citas'] ?? '0').toString();
      final ultCita = _formatearFecha((p['ultima_cita'] ?? '').toString());
      final estatus = (p['estatus'] ?? 'activo').toString().toUpperCase();

      buffer.writeln([
        escapar(uid),
        escapar(doc),
        escapar(nom),
        escapar(sNom),
        escapar(ape),
        escapar(sApe),
        escapar(fNac),
        escapar(edad),
        escapar(sexo),
        escapar(wa),
        escapar(email),
        escapar(pais),
        escapar(estado),
        escapar(totCitas),
        escapar(ultCita),
        escapar(estatus),
      ].join(';'));
    }

    final bom = [0xEF, 0xBB, 0xBF];
    final bytes =
        Uint8List.fromList([...bom, ...utf8.encode(buffer.toString())]);
    final fechaArchivo = DateTime.now().toIso8601String().split('T').first;
    await descargarBytesArchivo(
      bytes,
      'pacientes_ginevapp_$fechaArchivo.csv',
      mimeType: 'text/csv;charset=utf-8;',
    );
    _notificar('CSV exportado (${datos.length} pacientes).');
  }

  Future _exportarPdfHorizontal() async {
    final datos = _pacientesFiltradosYOrdenados;
    if (datos.isEmpty) {
      _notificar('No hay pacientes filtrados para exportar.', esError: true);
      return;
    }

    String limpiarPdf(String texto, {int maxLen = 36}) {
      const acentos = 'áéíóúÁÉÍÓÚñÑüÜ°';
      const sinAcentos = 'aeiouAEIOUnNuUo';
      var out = texto;
      for (int i = 0; i < acentos.length; i++) {
        out = out.replaceAll(acentos[i], sinAcentos[i]);
      }
      out = out.replaceAll(RegExp(r'[^\x20-\x7E]'), ' ');
      out = out
          .replaceAll(r'\', r'\\')
          .replaceAll('(', r'\(')
          .replaceAll(')', r'\)');
      if (out.length > maxLen) {
        out = '${out.substring(0, maxLen - 2)}..';
      }
      return out;
    }

    const int filasPorPagina = 22;
    final totalPaginas = (datos.length / filasPorPagina).ceil();
    final ahora = DateTime.now();
    final fechaGen =
        '${ahora.day.toString().padLeft(2, '0')}/${ahora.month.toString().padLeft(2, '0')}/${ahora.year} ${ahora.hour.toString().padLeft(2, '0')}:${ahora.minute.toString().padLeft(2, '0')}';

    final objetos = [];
    objetos.add('<< /Type /Catalog /Pages 2 0 R >>');
    objetos.add('');
    objetos.add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
    objetos.add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>');

    final pageIds = [];

    for (int pag = 0; pag < totalPaginas; pag++) {
      final inicio = pag * filasPorPagina;
      final fin = (inicio + filasPorPagina).clamp(0, datos.length);
      final slice = datos.sublist(inicio, fin);

      final sb = StringBuffer();
      sb.writeln('0.11 0.22 0.35 rg');
      sb.writeln('28 532 786 40 re f');

      sb.writeln('1 1 1 rg');
      sb.writeln(
          'BT /F2 13 Tf 40 554 Td (GINEVAPP - DIRECTORIO GLOBAL DE PACIENTES) Tj ET');
      sb.writeln(
          'BT /F1 9 Tf 40 540 Td (Reporte Administrativo Horizontal | Generado: $fechaGen | Total registros: ${datos.length}) Tj ET');

      sb.writeln('0.91 0.94 0.97 rg');
      sb.writeln('28 504 786 22 re f');
      sb.writeln('0.12 0.16 0.22 rg');
      sb.writeln('BT /F2 8.5 Tf');
      sb.writeln('34 512 Td (N) Tj');
      sb.writeln('26 0 Td (CEDULA) Tj');
      sb.writeln('82 0 Td (PACIENTE) Tj');
      sb.writeln('168 0 Td (EDAD/SEXO) Tj');
      sb.writeln('72 0 Td (WHATSAPP) Tj');
      sb.writeln('92 0 Td (CORREO ELECTRONICO) Tj');
      sb.writeln('146 0 Td (PAIS / ESTADO) Tj');
      sb.writeln('108 0 Td (ULTIMA CITA) Tj');
      sb.writeln('62 0 Td (ESTATUS) Tj');
      sb.writeln('ET');

      double y = 486;
      for (int i = 0; i < slice.length; i++) {
        final p = slice[i];
        final numFila = inicio + i + 1;
        if (i.isOdd) {
          sb.writeln('0.97 0.98 0.99 rg');
          sb.writeln('28 ${y - 5} 786 19 re f');
        }
        sb.writeln('0.88 0.90 0.93 RG 0.4 w');
        sb.writeln('28 ${y - 5} m 814 ${y - 5} l S');

        final doc = limpiarPdf(
            '${p['tipo_identificacion'] ?? 'V'}-${p['cedula'] ?? ''}',
            maxLen: 15);
        final nom = limpiarPdf(
            '${p['nombre'] ?? ''} ${p['apellido'] ?? ''}'.trim(),
            maxLen: 30);
        final edadVal = (p['edad'] ?? '').toString();
        final sexoVal = (p['sexo'] ?? '').toString();
        final edadSexo = limpiarPdf(
            '${edadVal.isNotEmpty && edadVal != '0' ? '$edadVal a' : '-'} / ${sexoVal.isNotEmpty ? sexoVal[0] : '-'}',
            maxLen: 12);
        final wa = limpiarPdf('+${p['whatsapp'] ?? ''}', maxLen: 16);
        final email = limpiarPdf((p['email'] ?? '-').toString(), maxLen: 26);
        final paisEst = limpiarPdf(
            '${_detectarPais(p)}${(p['estado'] ?? '').toString().isNotEmpty ? ' - ${p['estado']}' : ''}',
            maxLen: 20);
        final totC = (p['total_citas'] ?? '0').toString();
        final ultCita = limpiarPdf(
            '${_formatearFecha((p['ultima_cita'] ?? '').toString())} ($totC)',
            maxLen: 16);
        final est = limpiarPdf(
            (p['estatus'] ?? 'activo').toString().toUpperCase(),
            maxLen: 11);

        sb.writeln('0.15 0.18 0.22 rg');
        sb.writeln('BT /F1 8 Tf');
        sb.writeln('34 $y Td ($numFila) Tj');
        sb.writeln('26 0 Td ($doc) Tj');
        sb.writeln('82 0 Td ($nom) Tj');
        sb.writeln('168 0 Td ($edadSexo) Tj');
        sb.writeln('72 0 Td ($wa) Tj');
        sb.writeln('92 0 Td ($email) Tj');
        sb.writeln('146 0 Td ($paisEst) Tj');
        sb.writeln('108 0 Td ($ultCita) Tj');
        sb.writeln('62 0 Td ($est) Tj');
        sb.writeln('ET');

        y -= 19.5;
      }

      sb.writeln('0.45 0.50 0.56 rg');
      sb.writeln(
          'BT /F1 8 Tf 28 22 Td (GinevApp Master Admin - Documento generado automaticamente) Tj ET');
      sb.writeln(
          'BT /F2 8 Tf 740 22 Td (Pagina ${pag + 1} de $totalPaginas) Tj ET');

      final streamStr = sb.toString();
      final contentObjNum = objetos.length + 1;
      objetos.add(
          '<< /Length ${streamStr.length} >>\nstream\n$streamStr\nendstream');

      final pageObjNum = objetos.length + 1;
      pageIds.add(pageObjNum);
      objetos.add(
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 842 595] /Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents $contentObjNum 0 R >>',
      );
    }

    final kidsStr = pageIds.map((id) => '$id 0 R').join(' ');
    objetos[1] = '<< /Type /Pages /Kids [$kidsStr] /Count ${pageIds.length} >>';

    final pdfBuffer = StringBuffer();
    pdfBuffer.writeln('%PDF-1.4');
    final offsets = [0];

    for (int i = 0; i < objetos.length; i++) {
      offsets.add(pdfBuffer.length);
      pdfBuffer.writeln('${i + 1} 0 obj');
      pdfBuffer.writeln(objetos[i]);
      pdfBuffer.writeln('endobj');
    }

    final xrefOffset = pdfBuffer.length;
    pdfBuffer.writeln('xref');
    pdfBuffer.writeln('0 ${objetos.length + 1}');
    pdfBuffer.writeln('0000000000 65535 f ');
    for (int i = 1; i <= objetos.length; i++) {
      pdfBuffer.writeln('${offsets[i].toString().padLeft(10, '0')} 00000 n ');
    }
    pdfBuffer.writeln('trailer');
    pdfBuffer.writeln('<< /Size ${objetos.length + 1} /Root 1 0 R >>');
    pdfBuffer.writeln('startxref');
    pdfBuffer.writeln('$xrefOffset');
    pdfBuffer.writeln('%%EOF');

    final pdfBytes = Uint8List.fromList(latin1.encode(pdfBuffer.toString()));
    final fechaArchivo = DateTime.now().toIso8601String().split('T').first;
    await descargarBytesArchivo(
      pdfBytes,
      'pacientes_ginevapp_horizontal_$fechaArchivo.pdf',
      mimeType: 'application/pdf',
    );
    _notificar('PDF Horizontal exportado (${datos.length} pacientes).');
  }

  Future _cambiarEstatus(Map pac, String nuevoEstatus) async {
    final id = int.tryParse((pac['id'] ?? '0').toString()) ?? 0;
    if (id <= 0) return;

    final res = await ApiService.cambiarEstadoUsuarioMaster(
      masterId: _masterId,
      id: id,
      estatus: nuevoEstatus,
    );

    if (!mounted) return;
    if (res is Map && res['status'] == 'success') {
      _notificar(res['mensaje'] ?? 'Estado actualizado.');
      await _cargarPacientes();
      widget.onActualizado?.call();
    } else {
      _notificar(
        (res is Map ? res['mensaje'] : null) ?? 'No se pudo cambiar el estado.',
        esError: true,
      );
    }
  }

  Future _confirmarEliminar(Map pac) async {
    final tema = AppThemeController.instance;
    final nombre = '${pac['nombre'] ?? ''} ${pac['apellido'] ?? ''}'.trim();
    final confirmar = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tema.surface,
        title: Text('Eliminar Paciente',
            style: TextStyle(
                color: tema.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(
          '¿Seguro que deseas eliminar permanentemente al paciente $nombre del sistema?',
          style: TextStyle(color: tema.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child:
                Text('Cancelar', style: TextStyle(color: tema.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;
    final id = int.tryParse((pac['id'] ?? '0').toString()) ?? 0;
    final res = await ApiService.eliminarUsuarioMaster(_masterId, id);

    if (!mounted) return;
    if (res is Map && res['status'] == 'success') {
      _notificar(res['mensaje'] ?? 'Paciente eliminado.');
      await _cargarPacientes();
      widget.onActualizado?.call();
    } else {
      _notificar(
        (res is Map ? res['mensaje'] : null) ?? 'Error al eliminar paciente.',
        esError: true,
      );
    }
  }

  InputDecoration _decoracionModal(
    AppThemeController tema, {
    required String label,
    String? hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: tema.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      labelStyle: TextStyle(color: tema.textSecondary, fontSize: 13),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: tema.borderSoft),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: tema.primary, width: 1.6),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
      ),
    );
  }

  void _abrirModalPaciente({Map? paciente}) {
    final tema = AppThemeController.instance;
    final esEdicion = paciente != null;

    String tipoId =
        (paciente?['tipo_identificacion'] ?? 'V').toString().toUpperCase();
    if (!['V', 'E', 'P', 'J'].contains(tipoId)) tipoId = 'V';

    String sexo = (paciente?['sexo'] ?? 'Femenino').toString();
    if (!['Femenino', 'Masculino'].contains(sexo)) sexo = 'Femenino';

    String estatus =
        (paciente?['estatus'] ?? 'activo').toString().toLowerCase();
    if (!['activo', 'pendiente', 'suspendido', 'inactivo'].contains(estatus))
      estatus = 'activo';

    final waDescompuesto =
        _descomponerWhatsapp((paciente?['whatsapp'] ?? '').toString());
    String codigoPais = (waDescompuesto['codigo'] ?? '58').toString();

    final cedulaCtrl =
        TextEditingController(text: (paciente?['cedula'] ?? '').toString());
    final nombreCtrl =
        TextEditingController(text: (paciente?['nombre'] ?? '').toString());
    final segundoNombreCtrl = TextEditingController(
        text: (paciente?['segundo_nombre'] ?? '').toString());
    final apellidoCtrl =
        TextEditingController(text: (paciente?['apellido'] ?? '').toString());
    final segundoApellidoCtrl = TextEditingController(
        text: (paciente?['segundo_apellido'] ?? '').toString());
    final whatsappCtrl = TextEditingController(
        text: (waDescompuesto['numero'] ?? '').toString());
    final emailCtrl =
        TextEditingController(text: (paciente?['email'] ?? '').toString());
    final dirCtrl = TextEditingController(
        text: (paciente?['direccion_detalle'] ?? '').toString());

    DateTime? fechaNacimiento =
        _parsearFechaApi((paciente?['fecha_nacimiento'] ?? '').toString());
    final int edadInicial =
        int.tryParse((paciente?['edad'] ?? '0').toString()) ?? 0;

    final paisesCatalogo = [
      'Venezuela',
      'Colombia',
      'España',
      'Estados Unidos',
      'México',
      'Argentina',
      'Chile',
      'Perú',
      'Ecuador',
      'Panamá',
    ];

    String paisSeleccionado =
        (paciente?['pais'] ?? 'Venezuela').toString().trim();
    if (paisSeleccionado.isEmpty) paisSeleccionado = 'Venezuela';
    if (!paisesCatalogo.contains(paisSeleccionado)) {
      paisesCatalogo.insert(0, paisSeleccionado);
    }

    String estadoSeleccionado = (paciente?['estado'] ?? '').toString().trim();
    final estadoLibreCtrl = TextEditingController(text: estadoSeleccionado);

    bool guardando = false;
    bool consultandoCedula = false;
    String? mensajeConsulta;
    bool consultaEsError = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final rawEstados = _estadosPorPais[paisSeleccionado];
            final estadosDisponibles = rawEstados is List
                ? rawEstados.map((e) => e.toString()).toList()
                : <String>[];

            if (estadoSeleccionado.isNotEmpty &&
                estadosDisponibles.isNotEmpty &&
                !estadosDisponibles.contains(estadoSeleccionado)) {
              estadosDisponibles.insert(0, estadoSeleccionado);
            }

            final edadCalculada = fechaNacimiento != null
                ? _calcularEdad(fechaNacimiento)
                : edadInicial;
            final textoFechaNac = fechaNacimiento == null
                ? 'Seleccionar fecha'
                : '${fechaNacimiento!.day.toString().padLeft(2, '0')}/${fechaNacimiento!.month.toString().padLeft(2, '0')}/${fechaNacimiento!.year} ($edadCalculada años)';

            Future<void> seleccionarFecha() async {
              final seleccionada = await showDatePicker(
                context: ctx,
                initialDate: fechaNacimiento ?? DateTime(1995, 1, 1),
                firstDate: DateTime(1920),
                lastDate: DateTime.now(),
                builder: (context, child) {
                  return Theme(
                    data: Theme.of(context).copyWith(
                      colorScheme: ColorScheme.light(
                        primary: tema.primary,
                        onPrimary: Colors.white,
                        onSurface: tema.textPrimary,
                      ),
                    ),
                    child: child!,
                  );
                },
              );
              if (seleccionada != null) {
                setModalState(() => fechaNacimiento = seleccionada);
              }
            }

            Future<void> consultarCedulaWeb() async {
              final cedulaIngresada = cedulaCtrl.text.trim();
              if (cedulaIngresada.isEmpty) {
                setModalState(() {
                  mensajeConsulta =
                      'Ingrese el número de cédula antes de buscar.';
                  consultaEsError = true;
                });
                return;
              }

              if (tipoId != 'V' && tipoId != 'E') {
                setModalState(() {
                  mensajeConsulta =
                      'La búsqueda automática solo aplica para cédulas V o E.';
                  consultaEsError = true;
                });
                return;
              }

              final cedulaNumerica =
                  cedulaIngresada.replaceAll(RegExp(r'[^0-9]'), '');
              if (cedulaNumerica.length < 5) {
                setModalState(() {
                  mensajeConsulta =
                      'Ingrese una cédula válida de al menos 5 dígitos.';
                  consultaEsError = true;
                });
                return;
              }

              setModalState(() {
                consultandoCedula = true;
                mensajeConsulta = null;
                consultaEsError = false;
              });

              final res = await ApiService.consultarCedulaVenezuela(
                tipoIdentificacion: tipoId,
                cedula: cedulaNumerica,
              );

              if (!ctx.mounted) return;

              if (res is Map && res['ya_existe'] == true) {
                setModalState(() {
                  consultandoCedula = false;
                  mensajeConsulta = (res['mensaje'] ??
                          'Este número de cédula ya se encuentra registrado en el sistema.')
                      .toString();
                  consultaEsError = true;
                });
                return;
              }

              if (res is Map && res['encontrado'] == true) {
                final rawDatos = res['data'] is Map
                    ? res['data'] as Map
                    : (res['datos'] is Map ? res['datos'] as Map : res);

                final pNombre =
                    (rawDatos['nombre'] ?? rawDatos['primer_nombre'] ?? '')
                        .toString()
                        .trim();
                final sNombre =
                    (rawDatos['segundo_nombre'] ?? '').toString().trim();
                final pApellido =
                    (rawDatos['apellido'] ?? rawDatos['primer_apellido'] ?? '')
                        .toString()
                        .trim();
                final sApellido =
                    (rawDatos['segundo_apellido'] ?? '').toString().trim();
                final sexoApi = (rawDatos['sexo'] ?? '').toString().trim();
                final fnacApi =
                    (rawDatos['fecha_nacimiento'] ?? '').toString().trim();
                final emailApi = (rawDatos['email'] ?? '').toString().trim();

                if (pNombre.isNotEmpty) nombreCtrl.text = pNombre;
                if (sNombre.isNotEmpty) segundoNombreCtrl.text = sNombre;
                if (pApellido.isNotEmpty) apellidoCtrl.text = pApellido;
                if (sApellido.isNotEmpty) segundoApellidoCtrl.text = sApellido;
                if (emailApi.isNotEmpty && emailCtrl.text.trim().isEmpty) {
                  emailCtrl.text = emailApi;
                }

                final fechaParsed = _parsearFechaApi(fnacApi);

                setModalState(() {
                  consultandoCedula = false;
                  if (fechaParsed != null) {
                    fechaNacimiento = fechaParsed;
                  }
                  if (sexoApi.toLowerCase().startsWith('m')) {
                    sexo = 'Masculino';
                  } else if (sexoApi.toLowerCase().startsWith('f')) {
                    sexo = 'Femenino';
                  }
                  paisSeleccionado = 'Venezuela';
                  codigoPais = '58';
                  mensajeConsulta =
                      'Datos cargados automáticamente. Completa WhatsApp y guarda el paciente.';
                  consultaEsError = false;
                });
                return;
              }

              setModalState(() {
                consultandoCedula = false;
                mensajeConsulta = (res is Map ? res['mensaje'] : null)
                        ?.toString() ??
                    'No se encontraron datos automáticos para esta cédula. Complétalos manualmente.';
                consultaEsError = true;
              });
            }

            return AlertDialog(
              backgroundColor: tema.surface,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(Icons.person_add_alt_1_outlined, color: tema.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      esEdicion
                          ? 'Editar Ficha de Paciente'
                          : 'Registrar Nuevo Paciente',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: tema.textPrimary),
                    ),
                  ),
                  IconButton(
                    onPressed: guardando ? null : () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              content: SizedBox(
                width: 860,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // FILA 1: Tipo ID | Cédula (con lupa dentro) | Nombre * | Segundo Nombre | Apellido * | Segundo Apellido
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final esAncho = constraints.maxWidth >= 680;
                          if (esAncho) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 82,
                                  child: DropdownButtonFormField<String>(
                                    value: tipoId,
                                    decoration: _decoracionModal(tema,
                                        label: 'Tipo ID'),
                                    items: ['V', 'E', 'P', 'J']
                                        .map((t) => DropdownMenuItem(
                                            value: t, child: Text(t)))
                                        .toList(),
                                    onChanged: consultandoCedula
                                        ? null
                                        : (v) => setModalState(
                                            () => tipoId = v ?? 'V'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 3,
                                  child: TextField(
                                    controller: cedulaCtrl,
                                    enabled: !consultandoCedula,
                                    keyboardType: TextInputType.text,
                                    textCapitalization:
                                        TextCapitalization.characters,
                                    onSubmitted: (_) => consultandoCedula
                                        ? null
                                        : consultarCedulaWeb(),
                                    decoration: _decoracionModal(
                                      tema,
                                      label: 'Cédula / Identificación *',
                                      suffixIcon: IconButton(
                                        tooltip: 'Buscar cédula',
                                        onPressed:
                                            (consultandoCedula || guardando)
                                                ? null
                                                : consultarCedulaWeb,
                                        icon: consultandoCedula
                                            ? SizedBox(
                                                width: 16,
                                                height: 16,
                                                child:
                                                    CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: tema.primary),
                                              )
                                            : Icon(Icons.search,
                                                color: tema.primary, size: 20),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: nombreCtrl,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: _decoracionModal(tema,
                                        label: 'Nombre *'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: segundoNombreCtrl,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: _decoracionModal(tema,
                                        label: 'Segundo Nombre'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: apellidoCtrl,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: _decoracionModal(tema,
                                        label: 'Apellido *'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: segundoApellidoCtrl,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: _decoracionModal(tema,
                                        label: 'Segundo Apellido'),
                                  ),
                                ),
                              ],
                            );
                          }

                          return Column(
                            children: [
                              Row(
                                children: [
                                  SizedBox(
                                    width: 82,
                                    child: DropdownButtonFormField<String>(
                                      value: tipoId,
                                      decoration: _decoracionModal(tema,
                                          label: 'Tipo ID'),
                                      items: ['V', 'E', 'P', 'J']
                                          .map((t) => DropdownMenuItem(
                                              value: t, child: Text(t)))
                                          .toList(),
                                      onChanged: consultandoCedula
                                          ? null
                                          : (v) => setModalState(
                                              () => tipoId = v ?? 'V'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: cedulaCtrl,
                                      enabled: !consultandoCedula,
                                      textCapitalization:
                                          TextCapitalization.characters,
                                      onSubmitted: (_) => consultandoCedula
                                          ? null
                                          : consultarCedulaWeb(),
                                      decoration: _decoracionModal(
                                        tema,
                                        label: 'Cédula / Identificación *',
                                        suffixIcon: IconButton(
                                          tooltip: 'Buscar cédula',
                                          onPressed:
                                              (consultandoCedula || guardando)
                                                  ? null
                                                  : consultarCedulaWeb,
                                          icon: consultandoCedula
                                              ? SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                          color: tema.primary),
                                                )
                                              : Icon(Icons.search,
                                                  color: tema.primary,
                                                  size: 20),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: nombreCtrl,
                                      textCapitalization:
                                          TextCapitalization.words,
                                      decoration: _decoracionModal(tema,
                                          label: 'Nombre *'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: segundoNombreCtrl,
                                      textCapitalization:
                                          TextCapitalization.words,
                                      decoration: _decoracionModal(tema,
                                          label: 'Segundo Nombre'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: apellidoCtrl,
                                      textCapitalization:
                                          TextCapitalization.words,
                                      decoration: _decoracionModal(tema,
                                          label: 'Apellido *'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: segundoApellidoCtrl,
                                      textCapitalization:
                                          TextCapitalization.words,
                                      decoration: _decoracionModal(tema,
                                          label: 'Segundo Apellido'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),

                      if (mensajeConsulta != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: consultaEsError
                                ? Colors.amber.shade50
                                : Colors.green.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: consultaEsError
                                  ? Colors.amber.shade300
                                  : Colors.green.shade300,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                consultaEsError
                                    ? Icons.info_outline
                                    : Icons.verified_user_outlined,
                                size: 17,
                                color: consultaEsError
                                    ? Colors.amber.shade900
                                    : Colors.green.shade800,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  mensajeConsulta!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: consultaEsError
                                        ? Colors.amber.shade900
                                        : Colors.green.shade900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // FILA 2: País (+58) | WhatsApp | Correo Electrónico | Fecha de Nacimiento | Sexo
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final esAncho = constraints.maxWidth >= 680;
                          if (esAncho) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 112,
                                  child: DropdownButtonFormField<String>(
                                    value: codigoPais,
                                    decoration:
                                        _decoracionModal(tema, label: 'País'),
                                    items: _codigosPais
                                        .map(
                                          (c) => DropdownMenuItem(
                                            value: (c['codigo'] ?? '58')
                                                .toString(),
                                            child: Text(
                                                '${c['bandera']} +${c['codigo']}'),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (v) {
                                      final nuevoCod = v ?? '58';
                                      setModalState(() {
                                        codigoPais = nuevoCod;
                                        for (final c in _codigosPais) {
                                          if ((c['codigo'] ?? '').toString() ==
                                              nuevoCod) {
                                            paisSeleccionado =
                                                (c['pais'] ?? paisSeleccionado)
                                                    .toString();
                                            estadoSeleccionado = '';
                                            estadoLibreCtrl.clear();
                                            break;
                                          }
                                        }
                                      });
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: whatsappCtrl,
                                    keyboardType: TextInputType.phone,
                                    decoration: _decoracionModal(tema,
                                        label: 'WhatsApp *', hint: '412...'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 3,
                                  child: TextField(
                                    controller: emailCtrl,
                                    keyboardType: TextInputType.emailAddress,
                                    decoration: _decoracionModal(tema,
                                        label: 'Correo Electrónico'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 3,
                                  child: InkWell(
                                    onTap: seleccionarFecha,
                                    borderRadius: BorderRadius.circular(10),
                                    child: InputDecorator(
                                      decoration: _decoracionModal(
                                        tema,
                                        label: 'Fecha de Nacimiento',
                                        suffixIcon: Icon(
                                            Icons.calendar_today_outlined,
                                            size: 18,
                                            color: tema.primary),
                                      ),
                                      child: Text(
                                        textoFechaNac,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: fechaNacimiento == null
                                              ? tema.textSecondary
                                              : tema.textPrimary,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 135,
                                  child: DropdownButtonFormField<String>(
                                    value: sexo,
                                    decoration:
                                        _decoracionModal(tema, label: 'Sexo'),
                                    items: ['Femenino', 'Masculino']
                                        .map((s) => DropdownMenuItem(
                                            value: s, child: Text(s)))
                                        .toList(),
                                    onChanged: (v) => setModalState(
                                        () => sexo = v ?? 'Femenino'),
                                  ),
                                ),
                              ],
                            );
                          }

                          return Column(
                            children: [
                              Row(
                                children: [
                                  SizedBox(
                                    width: 112,
                                    child: DropdownButtonFormField<String>(
                                      value: codigoPais,
                                      decoration:
                                          _decoracionModal(tema, label: 'País'),
                                      items: _codigosPais
                                          .map(
                                            (c) => DropdownMenuItem(
                                              value: (c['codigo'] ?? '58')
                                                  .toString(),
                                              child: Text(
                                                  '${c['bandera']} +${c['codigo']}'),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: (v) => setModalState(
                                          () => codigoPais = v ?? '58'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: whatsappCtrl,
                                      keyboardType: TextInputType.phone,
                                      decoration: _decoracionModal(tema,
                                          label: 'WhatsApp *', hint: '412...'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: emailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                decoration: _decoracionModal(tema,
                                    label: 'Correo Electrónico'),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      onTap: seleccionarFecha,
                                      borderRadius: BorderRadius.circular(10),
                                      child: InputDecorator(
                                        decoration: _decoracionModal(
                                          tema,
                                          label: 'Fecha de Nacimiento',
                                          suffixIcon: Icon(
                                              Icons.calendar_today_outlined,
                                              size: 18,
                                              color: tema.primary),
                                        ),
                                        child: Text(
                                          textoFechaNac,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: fechaNacimiento == null
                                                ? tema.textSecondary
                                                : tema.textPrimary,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: 135,
                                    child: DropdownButtonFormField<String>(
                                      value: sexo,
                                      decoration:
                                          _decoracionModal(tema, label: 'Sexo'),
                                      items: ['Femenino', 'Masculino']
                                          .map((s) => DropdownMenuItem(
                                              value: s, child: Text(s)))
                                          .toList(),
                                      onChanged: (v) => setModalState(
                                          () => sexo = v ?? 'Femenino'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 12),

                      // FILA 3: Estatus Cuenta | Estado / Región | Dirección de habitación
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final esAncho = constraints.maxWidth >= 680;
                          if (esAncho) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 150,
                                  child: DropdownButtonFormField<String>(
                                    value: estatus,
                                    decoration: _decoracionModal(tema,
                                        label: 'Estatus Cuenta'),
                                    items: const [
                                      DropdownMenuItem(
                                          value: 'activo',
                                          child: Text('Activo')),
                                      DropdownMenuItem(
                                          value: 'pendiente',
                                          child: Text('Pendiente')),
                                      DropdownMenuItem(
                                          value: 'suspendido',
                                          child: Text('Suspendido')),
                                      DropdownMenuItem(
                                          value: 'inactivo',
                                          child: Text('Inactivo')),
                                    ],
                                    onChanged: (v) => setModalState(
                                        () => estatus = v ?? 'activo'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: estadosDisponibles.isNotEmpty
                                      ? DropdownButtonFormField<String>(
                                          value: estadoSeleccionado.isEmpty
                                              ? null
                                              : estadoSeleccionado,
                                          decoration: _decoracionModal(tema,
                                              label: 'Estado / Región'),
                                          items: [
                                            const DropdownMenuItem(
                                                value: '',
                                                child: Text(
                                                    'Seleccionar estado...')),
                                            ...estadosDisponibles.map(
                                              (e) => DropdownMenuItem(
                                                  value: e.toString(),
                                                  child: Text(e.toString())),
                                            ),
                                          ],
                                          onChanged: (v) => setModalState(() =>
                                              estadoSeleccionado = v ?? ''),
                                        )
                                      : TextField(
                                          controller: estadoLibreCtrl,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          decoration: _decoracionModal(tema,
                                              label: 'Estado / Región'),
                                        ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 3,
                                  child: TextField(
                                    controller: dirCtrl,
                                    decoration: _decoracionModal(tema,
                                        label: 'Dirección de habitación'),
                                  ),
                                ),
                              ],
                            );
                          }

                          return Column(
                            children: [
                              DropdownButtonFormField<String>(
                                value: estatus,
                                decoration: _decoracionModal(tema,
                                    label: 'Estatus Cuenta'),
                                items: const [
                                  DropdownMenuItem(
                                      value: 'activo', child: Text('Activo')),
                                  DropdownMenuItem(
                                      value: 'pendiente',
                                      child: Text('Pendiente')),
                                  DropdownMenuItem(
                                      value: 'suspendido',
                                      child: Text('Suspendido')),
                                  DropdownMenuItem(
                                      value: 'inactivo',
                                      child: Text('Inactivo')),
                                ],
                                onChanged: (v) => setModalState(
                                    () => estatus = v ?? 'activo'),
                              ),
                              const SizedBox(height: 10),
                              estadosDisponibles.isNotEmpty
                                  ? DropdownButtonFormField<String>(
                                      value: estadoSeleccionado.isEmpty
                                          ? null
                                          : estadoSeleccionado,
                                      decoration: _decoracionModal(tema,
                                          label: 'Estado / Región'),
                                      items: [
                                        const DropdownMenuItem(
                                            value: '',
                                            child:
                                                Text('Seleccionar estado...')),
                                        ...estadosDisponibles.map(
                                          (e) => DropdownMenuItem(
                                              value: e.toString(),
                                              child: Text(e.toString())),
                                        ),
                                      ],
                                      onChanged: (v) => setModalState(
                                          () => estadoSeleccionado = v ?? ''),
                                    )
                                  : TextField(
                                      controller: estadoLibreCtrl,
                                      textCapitalization:
                                          TextCapitalization.words,
                                      decoration: _decoracionModal(tema,
                                          label: 'Estado / Región'),
                                    ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: dirCtrl,
                                decoration: _decoracionModal(tema,
                                    label: 'Dirección de habitación'),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              actions: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 13),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24)),
                  ),
                  onPressed: guardando
                      ? null
                      : () async {
                          final cedulaLimpia = cedulaCtrl.text.trim();
                          final nombreLimpio = nombreCtrl.text.trim();
                          final segundoNombreLimpio =
                              segundoNombreCtrl.text.trim();
                          final apellidoLimpio = apellidoCtrl.text.trim();
                          final segundoApellidoLimpio =
                              segundoApellidoCtrl.text.trim();
                          final waNormalizado = _normalizarWhatsapp(
                              codigoPais, whatsappCtrl.text.trim());
                          final emailLimpio = emailCtrl.text.trim();
                          final estadoFinal = estadosDisponibles.isNotEmpty
                              ? estadoSeleccionado.trim()
                              : estadoLibreCtrl.text.trim();

                          if (cedulaLimpia.isEmpty ||
                              nombreLimpio.isEmpty ||
                              apellidoLimpio.isEmpty ||
                              whatsappCtrl.text.trim().isEmpty) {
                            _notificar(
                                'Cédula, nombre, apellido y WhatsApp son obligatorios.',
                                esError: true);
                            return;
                          }

                          if (waNormalizado.length < 10) {
                            _notificar('Ingresa un número de WhatsApp válido.',
                                esError: true);
                            return;
                          }

                          if (emailLimpio.isNotEmpty &&
                              !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                  .hasMatch(emailLimpio)) {
                            _notificar(
                                'El correo electrónico no tiene un formato válido.',
                                esError: true);
                            return;
                          }

                          final String fNacStr = fechaNacimiento != null
                              ? '${fechaNacimiento!.year}-${fechaNacimiento!.month.toString().padLeft(2, '0')}-${fechaNacimiento!.day.toString().padLeft(2, '0')}'
                              : '';
                          final int edadFinal = fechaNacimiento != null
                              ? _calcularEdad(fechaNacimiento)
                              : edadInicial;

                          setModalState(() => guardando = true);

                          final payload = {
                            if (esEdicion) 'id': paciente['id'],
                            'rol_medico': 'gm_paciente',
                            'tipo_identificacion': tipoId,
                            'cedula': cedulaLimpia,
                            'fecha_nacimiento': fNacStr,
                            'edad': edadFinal,
                            'sexo': sexo,
                            'nombre': nombreLimpio,
                            'segundo_nombre': segundoNombreLimpio,
                            'apellido': apellidoLimpio,
                            'segundo_apellido': segundoApellidoLimpio,
                            'whatsapp': waNormalizado,
                            'email': emailLimpio,
                            'pais': paisSeleccionado,
                            'estado': estadoFinal,
                            'direccion_detalle': dirCtrl.text.trim(),
                            'estatus': estatus,
                          };

                          final res = await ApiService.guardarUsuarioMaster(
                              _masterId, payload);
                          if (!ctx.mounted) return;
                          setModalState(() => guardando = false);

                          if (res is Map && res['status'] == 'success') {
                            Navigator.pop(ctx);
                            _notificar(res['mensaje'] ?? 'Paciente guardado.');
                            await _cargarPacientes();
                            widget.onActualizado?.call();
                          } else {
                            _notificar(
                              (res is Map ? res['mensaje'] : null) ??
                                  'Error al guardar paciente.',
                              esError: true,
                            );
                          }
                        },
                  icon: guardando
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_outlined, size: 18),
                  label: Text(
                    esEdicion ? 'Guardar Cambios' : 'Guardar Paciente',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tema.textSecondary,
                    side: BorderSide(color: tema.borderSoft),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 13),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24)),
                  ),
                  onPressed: guardando ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _badgeEstatus(String estatus) {
    final est = estatus.toLowerCase().trim();
    Color bg = Colors.green.shade100;
    Color fg = Colors.green.shade900;
    String texto = 'ACTIVO';

    if (est == 'pendiente') {
      bg = Colors.amber.shade100;
      fg = Colors.amber.shade900;
      texto = 'PENDIENTE';
    } else if (est == 'suspendido') {
      bg = Colors.red.shade100;
      fg = Colors.red.shade900;
      texto = 'SUSPENDIDO';
    } else if (est == 'inactivo') {
      bg = Colors.grey.shade200;
      fg = Colors.grey.shade800;
      texto = 'INACTIVO';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(texto,
          style:
              TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: fg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esEscritorio = MediaQuery.of(context).size.width >= 900;

    final pacientesMaps =
        _pacientes.where((p) => p is Map).map((p) => p as Map).toList();
    final activosCount = pacientesMaps
        .where((p) => (p['estatus'] ?? 'activo') == 'activo')
        .length;
    final pendientesCount =
        pacientesMaps.where((p) => (p['estatus'] ?? '') == 'pendiente').length;
    final suspendidosCount =
        pacientesMaps.where((p) => (p['estatus'] ?? '') == 'suspendido').length;

    final filtrados = _pacientesFiltradosYOrdenados;
    final paginados = _pacientesPaginados;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Formulario rápido de búsqueda por nacionalidad + documento por voz y actualización de WhatsApp
        _construirBuscadorRapidoWhatsapp(tema),
        const SizedBox(height: 16),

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
            spacing: 12,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Directorio Global de Pacientes',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Consulta, filtra y exporta los pacientes registrados en toda la plataforma junto con su última visita médica.',
                    style: TextStyle(fontSize: 13, color: tema.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.teal.shade800,
                      side: BorderSide(color: Colors.teal.shade300),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: filtrados.isEmpty ? null : _exportarCsv,
                    icon: const Icon(Icons.table_view_outlined, size: 18),
                    label: const Text('Exportar CSV',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade800,
                      side: BorderSide(color: Colors.red.shade300),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed:
                        filtrados.isEmpty ? null : _exportarPdfHorizontal,
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: const Text('PDF Horizontal',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _abrirModalPaciente(),
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                    label: const Text('Nuevo Paciente',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _chipFiltro(tema, 'Todos (${pacientesMaps.length})', ''),
            _chipFiltro(tema, 'Activos ($activosCount)', 'activo'),
            _chipFiltro(tema, 'Pendientes ($pendientesCount)', 'pendiente'),
            _chipFiltro(tema, 'Suspendidos ($suspendidosCount)', 'suspendido'),
          ],
        ),
        const SizedBox(height: 14),

        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tema.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tema.borderSoft),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _busquedaCtrl,
                      onChanged: (_) => setState(() => _paginaActual = 1),
                      onSubmitted: (_) => _cargarPacientes(),
                      decoration: InputDecoration(
                        hintText:
                            'Buscar por nombre, apellido, cédula, WhatsApp, correo o estado...',
                        prefixIcon: Icon(Icons.search, color: tema.primary),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                    ),
                    onPressed: _cargarPacientes,
                    child: const Text('Actualizar'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<String>(
                      value: _paisesDisponibles.contains(_filtroPais)
                          ? _filtroPais
                          : '',
                      isDense: true,
                      decoration: InputDecoration(
                        labelText: 'País',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      items: [
                        const DropdownMenuItem(
                            value: '', child: Text('Todos los países')),
                        ..._paisesDisponibles.map(
                          (p) => DropdownMenuItem(
                              value: p.toString(),
                              child: Text('${_banderaPais(p.toString())} $p')),
                        ),
                      ],
                      onChanged: (v) => setState(() {
                        _filtroPais = v ?? '';
                        _paginaActual = 1;
                      }),
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<String>(
                      value: _filtroCitas,
                      isDense: true,
                      decoration: InputDecoration(
                        labelText: 'Historial de Citas',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'todos', child: Text('Todos los pacientes')),
                        DropdownMenuItem(
                            value: 'con_citas',
                            child: Text('Con citas registradas')),
                        DropdownMenuItem(
                            value: 'sin_citas', child: Text('Sin citas aún')),
                      ],
                      onChanged: (v) => setState(() {
                        _filtroCitas = v ?? 'todos';
                        _paginaActual = 1;
                      }),
                    ),
                  ),
                  SizedBox(
                    width: 235,
                    child: DropdownButtonFormField<String>(
                      value: _orden,
                      isDense: true,
                      decoration: InputDecoration(
                        labelText: 'Ordenar por',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'recientes',
                            child: Text('Registro más reciente')),
                        DropdownMenuItem(
                            value: 'ultima_cita_desc',
                            child: Text('Última cita más reciente')),
                        DropdownMenuItem(
                            value: 'nombre_asc', child: Text('Nombre (A - Z)')),
                        DropdownMenuItem(
                            value: 'nombre_desc',
                            child: Text('Nombre (Z - A)')),
                      ],
                      onChanged: (v) => setState(() {
                        _orden = v ?? 'recientes';
                        _paginaActual = 1;
                      }),
                    ),
                  ),
                  if (_busquedaCtrl.text.isNotEmpty ||
                      _filtroEstatus.isNotEmpty ||
                      _filtroPais.isNotEmpty ||
                      _filtroCitas != 'todos')
                    TextButton.icon(
                      onPressed: () {
                        _busquedaCtrl.clear();
                        setState(() {
                          _filtroEstatus = '';
                          _filtroPais = '';
                          _filtroCitas = 'todos';
                          _orden = 'recientes';
                          _paginaActual = 1;
                        });
                        _cargarPacientes();
                      },
                      icon: Icon(Icons.filter_alt_off_outlined,
                          size: 18, color: tema.primary),
                      label: Text('Limpiar filtros',
                          style: TextStyle(color: tema.primary)),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_cargando)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(36),
              child: CircularProgressIndicator(color: tema.primary),
            ),
          )
        else if (filtrados.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Column(
              children: [
                Icon(Icons.people_outline, size: 42, color: tema.textSecondary),
                const SizedBox(height: 10),
                Text(
                  'No se encontraron pacientes con los filtros seleccionados.',
                  style: TextStyle(fontSize: 14, color: tema.textSecondary),
                ),
              ],
            ),
          )
        else ...[
          if (esEscritorio)
            _construirTablaAnchoCompleto(tema, paginados)
          else
            _construirListaMovil(tema, paginados),
          const SizedBox(height: 14),
          _construirPaginador(tema, filtrados.length),
        ],
      ],
    );
  }

  Widget _chipFiltro(AppThemeController tema, String label, String valor) {
    final seleccionado = _filtroEstatus == valor;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 12,
          color: seleccionado ? Colors.white : tema.textPrimary,
        ),
      ),
      selected: seleccionado,
      selectedColor: tema.primary,
      backgroundColor: tema.surface,
      onSelected: (_) {
        setState(() {
          _filtroEstatus = valor;
          _paginaActual = 1;
        });
        _cargarPacientes();
      },
    );
  }

  Widget _construirTablaAnchoCompleto(AppThemeController tema, List filas) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tema.borderSoft),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              color: tema.primary.withValues(alpha: 0.08),
              child: Row(
                children: [
                  Expanded(
                      flex: 3,
                      child: Text('Paciente',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: tema.textPrimary))),
                  Expanded(
                      flex: 2,
                      child: Text('Identificación',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: tema.textPrimary))),
                  Expanded(
                      flex: 2,
                      child: Text('Edad / Género',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: tema.textPrimary))),
                  Expanded(
                      flex: 3,
                      child: Text('Contacto',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: tema.textPrimary))),
                  Expanded(
                      flex: 2,
                      child: Text('Ubicación',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: tema.textPrimary))),
                  Expanded(
                      flex: 2,
                      child: Text('Última Cita',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: tema.textPrimary))),
                  Expanded(
                      flex: 2,
                      child: Text('Estatus',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: tema.textPrimary))),
                  const SizedBox(
                      width: 125,
                      child: Text('Acciones',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12))),
                ],
              ),
            ),
            ...filas.map((p) {
              final nombre =
                  '${p['nombre'] ?? ''} ${p['segundo_nombre'] ?? ''} ${p['apellido'] ?? ''} ${p['segundo_apellido'] ?? ''}'
                      .replaceAll(RegExp(r'\s+'), ' ')
                      .trim();
              final cedula =
                  '${p['tipo_identificacion'] ?? 'V'}-${p['cedula'] ?? ''}';
              final edad = int.tryParse((p['edad'] ?? '0').toString()) ?? 0;
              final sexo = (p['sexo'] ?? '-').toString();
              final wa = (p['whatsapp'] ?? '').toString();
              final email = (p['email'] ?? '').toString();
              final pais = _detectarPais(p);
              final estadoGeo = (p['estado'] ?? '').toString();
              final ultCita =
                  _formatearFecha((p['ultima_cita'] ?? '').toString());
              final totCitas =
                  int.tryParse((p['total_citas'] ?? '0').toString()) ?? 0;
              final estatus = (p['estatus'] ?? 'activo').toString();

              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: tema.borderSoft)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(nombre,
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: tema.textPrimary)),
                          Text('ID: ${p['user_id'] ?? p['id']}',
                              style: TextStyle(
                                  fontSize: 11, color: tema.textSecondary)),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(cedula,
                          style:
                              TextStyle(fontSize: 13, color: tema.textPrimary)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(edad > 0 ? '$edad años' : 'Sin edad',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: tema.textPrimary)),
                          Text(sexo,
                              style: TextStyle(
                                  fontSize: 11, color: tema.textSecondary)),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('+$wa',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: tema.textPrimary)),
                          if (email.isNotEmpty)
                            Text(email,
                                style: TextStyle(
                                    fontSize: 11, color: tema.textSecondary),
                                overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: InkWell(
                        onTap: () => setState(() {
                          _filtroPais = _filtroPais == pais ? '' : pais;
                          _paginaActual = 1;
                        }),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${_banderaPais(pais)} $pais',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: tema.textPrimary)),
                            if (estadoGeo.isNotEmpty)
                              Text(estadoGeo,
                                  style: TextStyle(
                                      fontSize: 11, color: tema.textSecondary),
                                  overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ultCita,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: ultCita == 'Sin citas'
                                  ? tema.textSecondary
                                  : tema.primary,
                            ),
                          ),
                          Text(
                            '$totCitas cita(s) total',
                            style: TextStyle(
                                fontSize: 11, color: tema.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Align(
                          alignment: Alignment.centerLeft,
                          child: _badgeEstatus(estatus)),
                    ),
                    SizedBox(
                      width: 125,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (estatus != 'activo')
                            IconButton(
                              tooltip: 'Activar Paciente',
                              onPressed: () => _cambiarEstatus(p, 'activo'),
                              icon: Icon(Icons.check_circle_outline,
                                  color: Colors.green.shade700, size: 19),
                            )
                          else
                            IconButton(
                              tooltip: 'Suspender Acceso',
                              onPressed: () => _cambiarEstatus(p, 'suspendido'),
                              icon: Icon(Icons.block_outlined,
                                  color: Colors.orange.shade800, size: 19),
                            ),
                          IconButton(
                            tooltip: 'Editar Ficha',
                            onPressed: () => _abrirModalPaciente(paciente: p),
                            icon: Icon(Icons.edit_outlined,
                                color: Colors.blue.shade700, size: 19),
                          ),
                          IconButton(
                            tooltip: 'Eliminar',
                            onPressed: () => _confirmarEliminar(p),
                            icon: Icon(Icons.delete_outline,
                                color: Colors.red.shade700, size: 19),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _construirListaMovil(AppThemeController tema, List filas) {
    return Column(
      children: filas.map((p) {
        final nombre =
            '${p['nombre'] ?? ''} ${p['segundo_nombre'] ?? ''} ${p['apellido'] ?? ''} ${p['segundo_apellido'] ?? ''}'
                .replaceAll(RegExp(r'\s+'), ' ')
                .trim();
        final cedula =
            '${p['tipo_identificacion'] ?? 'V'}-${p['cedula'] ?? ''}';
        final pais = _detectarPais(p);
        final ultCita = _formatearFecha((p['ultima_cita'] ?? '').toString());
        final totCitas =
            int.tryParse((p['total_citas'] ?? '0').toString()) ?? 0;
        final estatus = (p['estatus'] ?? 'activo').toString();

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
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
                  Expanded(
                    child: Text(nombre,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: tema.textPrimary)),
                  ),
                  _badgeEstatus(estatus),
                ],
              ),
              const SizedBox(height: 6),
              Text('$cedula • ${_banderaPais(pais)} $pais',
                  style: TextStyle(fontSize: 12, color: tema.textSecondary)),
              const SizedBox(height: 4),
              Text('WhatsApp: +${p['whatsapp'] ?? ''}',
                  style: TextStyle(fontSize: 12, color: tema.textPrimary)),
              const SizedBox(height: 4),
              Text(
                'Última cita: $ultCita ($totCitas en total)',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tema.primary),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (estatus != 'activo')
                    OutlinedButton.icon(
                      onPressed: () => _cambiarEstatus(p, 'activo'),
                      icon: const Icon(Icons.check_circle_outline, size: 16),
                      label: const Text('Activar'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _abrirModalPaciente(paciente: p),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Editar'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _confirmarEliminar(p),
                    icon: Icon(Icons.delete_outline,
                        size: 16, color: Colors.red.shade700),
                    label: Text('Eliminar',
                        style: TextStyle(color: Colors.red.shade700)),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _construirPaginador(AppThemeController tema, int totalRegistros) {
    final totalPags = _totalPaginas;
    final inicio = totalRegistros == 0
        ? 0
        : (_porPagina <= 0 ? 1 : ((_paginaActual - 1) * _porPagina) + 1);
    final fin = _porPagina <= 0
        ? totalRegistros
        : (_paginaActual * _porPagina).clamp(0, totalRegistros);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: tema.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Mostrar:',
                  style: TextStyle(fontSize: 12, color: tema.textSecondary)),
              const SizedBox(width: 8),
              DropdownButton<int>(
                value: _porPagina,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 15, child: Text('15')),
                  DropdownMenuItem(value: 25, child: Text('25')),
                  DropdownMenuItem(value: 50, child: Text('50')),
                  DropdownMenuItem(value: 100, child: Text('100')),
                  DropdownMenuItem(value: 0, child: Text('Todos')),
                ],
                onChanged: (v) {
                  setState(() {
                    _porPagina = v ?? 25;
                    _paginaActual = 1;
                  });
                },
              ),
              const SizedBox(width: 14),
              Text(
                'Mostrando $inicio - $fin de $totalRegistros pacientes',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tema.textPrimary),
              ),
            ],
          ),
          if (_porPagina > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: _paginaActual > 1
                      ? () => setState(() => _paginaActual--)
                      : null,
                  icon: const Icon(Icons.chevron_left, size: 18),
                  label: const Text('Anterior'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'Página $_paginaActual de $totalPags',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _paginaActual < totalPags
                      ? () => setState(() => _paginaActual++)
                      : null,
                  icon: const Icon(Icons.chevron_right, size: 18),
                  label: const Text('Siguiente'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
