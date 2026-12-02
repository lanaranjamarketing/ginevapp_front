import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/api_service.dart';
import '../../core/theme_service.dart';

class AjustesPacienteTab extends StatefulWidget {
  final Map usuario;
  final Function(Map usuarioActualizado) onPerfilActualizado;

  const AjustesPacienteTab({
    super.key,
    required this.usuario,
    required this.onPerfilActualizado,
  });

  @override
  State<AjustesPacienteTab> createState() => _AjustesPacienteTabState();
}

class _AjustesPacienteTabState extends State<AjustesPacienteTab> {
  final ImagePicker _picker = ImagePicker();

  bool _modoEdicion = false;
  bool _guardando = false;
  bool _subiendoAvatar = false;
  String? _mensaje;
  bool _esError = false;
  Uint8List? _avatarBytesLocal;

  late Map _datosPaciente;

  late TextEditingController _nombreCtrl;
  late TextEditingController _segundoNombreCtrl;
  late TextEditingController _apellidoCtrl;
  late TextEditingController _segundoApellidoCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _whatsappPrefijoCtrl;
  late TextEditingController _whatsappNumeroCtrl;
  late TextEditingController _fnacCtrl;
  late TextEditingController _ocupacionCtrl;
  late TextEditingController _pesoCtrl;
  late TextEditingController _estaturaCtrl;
  late TextEditingController _estadoCtrl;
  late TextEditingController _direccionCtrl;
  late TextEditingController _alergiasCtrl;

  String _sexoSeleccionado = '';
  String _paisSeleccionado = '';

  final List<String> _paises = const [
    'Argentina',
    'Bolivia',
    'Brasil',
    'Canadá',
    'Chile',
    'Colombia',
    'Costa Rica',
    'Ecuador',
    'El Salvador',
    'España',
    'Estados Unidos',
    'Guatemala',
    'Honduras',
    'México',
    'Nicaragua',
    'Panamá',
    'Paraguay',
    'Perú',
    'Portugal',
    'República Dominicana',
    'Uruguay',
    'Venezuela',
  ];

  @override
  void initState() {
    super.initState();
    _datosPaciente = Map.from(widget.usuario);
    _inicializarControladores();
    _refrescarPerfilDesdeApi();
  }

  void _inicializarControladores() {
    final waRaw = (_datosPaciente['whatsapp'] ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '');
    String pref = '58';
    String numWa = '';
    if (waRaw.length > 7) {
      pref = waRaw.startsWith('58') || waRaw.startsWith('57') || waRaw.startsWith('52') || waRaw.startsWith('34')
          ? waRaw.substring(0, 2)
          : (waRaw.length > 10 ? waRaw.substring(0, waRaw.length - 10) : '58');
      numWa = waRaw.length > pref.length ? waRaw.substring(pref.length) : waRaw;
    } else {
      numWa = waRaw;
    }

    _nombreCtrl = TextEditingController(text: (_datosPaciente['nombre'] ?? '').toString());
    _segundoNombreCtrl = TextEditingController(text: (_datosPaciente['segundo_nombre'] ?? '').toString());
    _apellidoCtrl = TextEditingController(text: (_datosPaciente['apellido'] ?? '').toString());
    _segundoApellidoCtrl = TextEditingController(text: (_datosPaciente['segundo_apellido'] ?? '').toString());
    _emailCtrl = TextEditingController(text: (_datosPaciente['email'] ?? '').toString());
    _whatsappPrefijoCtrl = TextEditingController(text: pref.isNotEmpty ? pref : '58');
    _whatsappNumeroCtrl = TextEditingController(text: numWa);
    _fnacCtrl = TextEditingController(text: (_datosPaciente['fecha_nacimiento'] ?? '').toString());
    _ocupacionCtrl = TextEditingController(
      text: (_datosPaciente['ocupacion'] ?? _datosPaciente['profesion'] ?? '').toString(),
    );
    _pesoCtrl = TextEditingController(text: (_datosPaciente['peso'] ?? '').toString());
    _estaturaCtrl = TextEditingController(text: (_datosPaciente['estatura'] ?? '').toString());
    _estadoCtrl = TextEditingController(text: (_datosPaciente['estado'] ?? '').toString());
    _direccionCtrl = TextEditingController(text: (_datosPaciente['direccion_detalle'] ?? '').toString());
    _alergiasCtrl = TextEditingController(text: (_datosPaciente['alergias'] ?? '').toString());

    _sexoSeleccionado = (_datosPaciente['sexo'] ?? '').toString();
    final paisActual = (_datosPaciente['pais'] ?? '').toString();
    _paisSeleccionado = _paises.contains(paisActual) ? paisActual : '';
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _segundoNombreCtrl.dispose();
    _apellidoCtrl.dispose();
    _segundoApellidoCtrl.dispose();
    _emailCtrl.dispose();
    _whatsappPrefijoCtrl.dispose();
    _whatsappNumeroCtrl.dispose();
    _fnacCtrl.dispose();
    _ocupacionCtrl.dispose();
    _pesoCtrl.dispose();
    _estaturaCtrl.dispose();
    _estadoCtrl.dispose();
    _direccionCtrl.dispose();
    _alergiasCtrl.dispose();
    super.dispose();
  }

  int _resolverPacienteId() {
    final raw = _datosPaciente['user_id'] ?? _datosPaciente['paciente_id'] ?? _datosPaciente['id'] ?? 0;
    return int.tryParse(raw.toString()) ?? 0;
  }

  Future _refrescarPerfilDesdeApi() async {
    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) return;

    final res = await ApiService.obtenerPerfilPaciente(pacienteId);
    if (!mounted) return;
    if (res is Map && res['status'] == 'success' && res['data'] is Map) {
      final Map remoto = res['data'] as Map;
      setState(() {
        _datosPaciente = {..._datosPaciente, ...remoto};
      });
      _inicializarControladores();
      widget.onPerfilActualizado(_datosPaciente);
    }
  }

  Future _seleccionarYSubirAvatar() async {
    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) return;

    try {
      final XFile? archivo = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1024,
      );
      if (archivo == null) return;

      final bytes = await archivo.readAsBytes();
      setState(() {
        _avatarBytesLocal = bytes;
        _subiendoAvatar = true;
        _mensaje = null;
      });

      final res = await ApiService.subirAvatarPaciente(pacienteId, bytes, archivo.name);
      if (!mounted) return;

      if (res is Map && res['status'] == 'success') {
        final nuevaUrl = (res['avatar_url'] ?? '').toString().trim();
        setState(() {
          if (nuevaUrl.isNotEmpty) {
            _datosPaciente['avatar_url'] = nuevaUrl;
          }
          _subiendoAvatar = false;
          _mensaje = res['mensaje']?.toString() ?? 'Foto de perfil actualizada.';
          _esError = false;
        });
        widget.onPerfilActualizado(_datosPaciente);
      } else {
        setState(() {
          _subiendoAvatar = false;
          _mensaje = res['mensaje']?.toString() ?? 'No se pudo subir la imagen.';
          _esError = true;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _subiendoAvatar = false;
        _mensaje = 'Error al seleccionar imagen: $e';
        _esError = true;
      });
    }
  }

  Future _guardarPerfil() async {
    final pacienteId = _resolverPacienteId();
    if (pacienteId <= 0) return;

    setState(() {
      _guardando = true;
      _mensaje = null;
    });

    final pref = _whatsappPrefijoCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    final numWa = _whatsappNumeroCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');

    final payload = {
      'paciente_id': pacienteId,
      'nombre': _nombreCtrl.text.trim(),
      'segundo_nombre': _segundoNombreCtrl.text.trim(),
      'apellido': _apellidoCtrl.text.trim(),
      'segundo_apellido': _segundoApellidoCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      'whatsapp_prefijo': pref.isNotEmpty ? pref : '58',
      'whatsapp_numero': numWa,
      'whatsapp': '${pref.isNotEmpty ? pref : '58'}$numWa',
      'sexo': _sexoSeleccionado,
      'fecha_nacimiento': _fnacCtrl.text.trim(),
      'ocupacion': _ocupacionCtrl.text.trim(),
      'peso': _pesoCtrl.text.trim(),
      'estatura': _estaturaCtrl.text.trim(),
      'pais': _paisSeleccionado,
      'estado': _estadoCtrl.text.trim(),
      'direccion_detalle': _direccionCtrl.text.trim(),
      'alergias': _alergiasCtrl.text.trim(),
      'avatar_url': (_datosPaciente['avatar_url'] ?? '').toString(),
    };

    final res = await ApiService.guardarPerfilPaciente(payload);
    if (!mounted) return;

    if (res is Map && res['status'] == 'success') {
      final Map dataServer = res['data'] is Map ? (res['data'] as Map) : {};
      setState(() {
        _datosPaciente = {..._datosPaciente, ...payload, ...dataServer};
        _guardando = false;
        _modoEdicion = false;
        _mensaje = res['mensaje']?.toString() ?? '¡Perfil guardado con éxito!';
        _esError = false;
      });
      widget.onPerfilActualizado(_datosPaciente);
    } else {
      setState(() {
        _guardando = false;
        _mensaje = res['mensaje']?.toString() ?? 'Error al guardar los cambios.';
        _esError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = AppThemeController.instance;
    final esEscritorio = MediaQuery.of(context).size.width >= 900;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (esEscritorio)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.settings_outlined, color: tema.primary, size: 22),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Ajustes · Mi Perfil y Datos Clínicos',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: tema.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!_modoEdicion) ...[
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tema.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => setState(() => _modoEdicion = true),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar Mis Datos'),
                ),
              ],
            ],
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.settings_outlined, color: tema.primary, size: 22),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Ajustes · Mi Perfil y Datos Clínicos',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: tema.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              if (!_modoEdicion) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tema.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => setState(() => _modoEdicion = true),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text(
                      'Editar Mis Datos',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ],
          ),
        if (_mensaje != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: _esError ? const Color(0xFFFEE2E2) : const Color(0xFFD1FAE5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _esError ? const Color(0xFFFECACA) : const Color(0xFFA7F3D0),
              ),
            ),
            child: Text(
              _mensaje!,
              style: TextStyle(
                color: _esError ? const Color(0xFF991B1B) : const Color(0xFF065F46),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        _modoEdicion ? _construirFormularioEdicion(tema, esEscritorio) : _construirVistaResumen(tema, esEscritorio),
      ],
    );
  }

  Widget _construirVistaResumen(AppThemeController tema, bool esEscritorio) {
    final nombreCompleto = [
      _datosPaciente['nombre'],
      _datosPaciente['segundo_nombre'],
      _datosPaciente['apellido'],
      _datosPaciente['segundo_apellido'],
    ].where((e) => e != null && e.toString().trim().isNotEmpty).join(' ');

    final identificacion =
        '${_datosPaciente['tipo_identificacion'] ?? 'V'}: ${_datosPaciente['cedula'] ?? 'No especificada'}';
    final whatsapp = (_datosPaciente['whatsapp'] ?? '').toString().trim();
    final email = (_datosPaciente['email'] ?? '').toString().trim();
    final fnac = (_datosPaciente['fecha_nacimiento'] ?? '').toString().trim();
    final sexo = (_datosPaciente['sexo'] ?? '').toString().trim();
    final ocupacion = (_datosPaciente['ocupacion'] ?? _datosPaciente['profesion'] ?? '').toString().trim();
    final peso = (_datosPaciente['peso'] ?? '').toString().trim();
    final estatura = (_datosPaciente['estatura'] ?? '').toString().trim();
    final alergias = (_datosPaciente['alergias'] ?? '').toString().trim();
    final direccionPartes = [
      _datosPaciente['direccion_detalle'],
      _datosPaciente['estado'],
      _datosPaciente['pais'],
    ].where((e) => e != null && e.toString().trim().isNotEmpty).join(', ');

    final tarjetaAvatar = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        children: [
          _construirAvatarEditable(tema, radius: 48),
          const SizedBox(height: 14),
          Text(
            nombreCompleto.isNotEmpty ? nombreCompleto : 'Paciente',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: tema.textPrimary),
          ),
          if (email.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(email, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: tema.textSecondary)),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: tema.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tema.borderSoft),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(identificacion, style: TextStyle(fontSize: 13, color: tema.textPrimary)),
                Text('No modificable', style: TextStyle(fontSize: 11, color: tema.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );

    final tarjetasDetalle = Column(
      children: [
        _bloqueSeccion(tema, 'Información de Contacto', [
          _filaInfo(tema, 'WhatsApp / Teléfono:', whatsapp.isNotEmpty ? '+$whatsapp' : 'No especificado'),
          _filaInfo(tema, 'Correo Electrónico:', email.isNotEmpty ? email : 'No especificado'),
        ]),
        const SizedBox(height: 14),
        _bloqueSeccion(tema, 'Datos Demográficos y Ficha de Salud', [
          _filaInfo(
            tema,
            'Fecha de Nacimiento / Sexo:',
            '${fnac.isNotEmpty ? fnac : '—'} (${sexo.isNotEmpty ? sexo : 'No especificado'})',
          ),
          _filaInfo(tema, 'Profesión / Ocupación:', ocupacion.isNotEmpty ? ocupacion : 'No especificada'),
          _filaInfo(
            tema,
            'Peso / Estatura:',
            '${peso.isNotEmpty && peso != '0.00' ? '$peso kg' : '—'} / ${estatura.isNotEmpty ? '$estatura cm' : '—'}',
          ),
          _filaInfo(tema, 'Alergias Severas:', alergias.isNotEmpty ? alergias : 'Ninguna registrada'),
        ]),
        const SizedBox(height: 14),
        _bloqueSeccion(tema, 'Ubicación', [
          _filaInfo(tema, 'Dirección Completa:', direccionPartes.isNotEmpty ? direccionPartes : 'No especificada'),
        ]),
      ],
    );

    if (esEscritorio) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 310, child: tarjetaAvatar),
          const SizedBox(width: 20),
          Expanded(child: tarjetasDetalle),
        ],
      );
    }

    return Column(
      children: [
        tarjetaAvatar,
        const SizedBox(height: 16),
        tarjetasDetalle,
      ],
    );
  }

  Widget _construirFormularioEdicion(AppThemeController tema, bool esEscritorio) {
    return Container(
      padding: const EdgeInsets.all(20),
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
              _construirAvatarEditable(tema, radius: 36),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Foto de Perfil (carpeta pacientes/avatar en Easypanel)',
                      style: TextStyle(fontWeight: FontWeight.bold, color: tema.textPrimary),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tema.primary,
                        side: BorderSide(color: tema.primary),
                      ),
                      onPressed: _subiendoAvatar ? null : _seleccionarYSubirAvatar,
                      icon: _subiendoAvatar
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.upload_rounded, size: 18),
                      label: Text(_subiendoAvatar ? 'Subiendo...' : 'Seleccionar y Subir Foto'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 16,
            runSpacing: 14,
            children: [
              _campoTexto(tema, 'Primer Nombre *', _nombreCtrl, ancho: esEscritorio ? 360 : double.infinity),
              _campoTexto(tema, 'Segundo Nombre', _segundoNombreCtrl, ancho: esEscritorio ? 360 : double.infinity),
              _campoTexto(tema, 'Primer Apellido *', _apellidoCtrl, ancho: esEscritorio ? 360 : double.infinity),
              _campoTexto(tema, 'Segundo Apellido', _segundoApellidoCtrl, ancho: esEscritorio ? 360 : double.infinity),
              _campoTexto(tema, 'Correo Electrónico *', _emailCtrl, ancho: esEscritorio ? 360 : double.infinity),
              SizedBox(
                width: esEscritorio ? 360 : double.infinity,
                child: Row(
                  children: [
                    SizedBox(
                      width: 90,
                      child: _campoTexto(tema, 'Prefijo', _whatsappPrefijoCtrl, ancho: 90),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _campoTexto(tema, 'WhatsApp *', _whatsappNumeroCtrl, ancho: double.infinity),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: esEscritorio ? 360 : double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Sexo *', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tema.textPrimary)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: _sexoSeleccionado.isNotEmpty ? _sexoSeleccionado : null,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: tema.surface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Masculino', child: Text('Masculino')),
                        DropdownMenuItem(value: 'Femenino', child: Text('Femenino')),
                      ],
                      onChanged: (val) => setState(() => _sexoSeleccionado = val ?? ''),
                    ),
                  ],
                ),
              ),
              _campoTexto(tema, 'Fecha de Nacimiento (YYYY-MM-DD)', _fnacCtrl, ancho: esEscritorio ? 360 : double.infinity),
              _campoTexto(tema, 'Profesión / Ocupación', _ocupacionCtrl, ancho: esEscritorio ? 360 : double.infinity),
              _campoTexto(tema, 'Peso (kg)', _pesoCtrl, ancho: esEscritorio ? 172 : double.infinity),
              _campoTexto(tema, 'Estatura (cm)', _estaturaCtrl, ancho: esEscritorio ? 172 : double.infinity),
              SizedBox(
                width: esEscritorio ? 360 : double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('País *', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tema.textPrimary)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: _paisSeleccionado.isNotEmpty ? _paisSeleccionado : null,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: tema.surface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: _paises.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                      onChanged: (val) => setState(() => _paisSeleccionado = val ?? ''),
                    ),
                  ],
                ),
              ),
              _campoTexto(tema, 'Estado / Región', _estadoCtrl, ancho: esEscritorio ? 360 : double.infinity),
            ],
          ),
          const SizedBox(height: 14),
          _campoTexto(tema, 'Dirección Detallada', _direccionCtrl, ancho: double.infinity, maxLines: 2),
          const SizedBox(height: 14),
          _campoTexto(tema, 'Alergias Severas', _alergiasCtrl, ancho: double.infinity, maxLines: 2),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: tema.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _guardando ? null : _guardarPerfil,
                icon: _guardando
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_outlined, size: 18),
                label: Text(_guardando ? 'Guardando...' : 'Guardar Cambios'),
              ),
              OutlinedButton(
                onPressed: () {
                  _inicializarControladores();
                  setState(() {
                    _modoEdicion = false;
                    _mensaje = null;
                  });
                },
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _construirAvatarEditable(AppThemeController tema, {required double radius}) {
    final avatarUrl = (_datosPaciente['avatar_url'] ?? '').toString().trim();
    final inicial = (_datosPaciente['nombre'] ?? 'P').toString().trim().isNotEmpty
        ? (_datosPaciente['nombre'] ?? 'P').toString().trim()[0].toUpperCase()
        : 'P';

    ImageProvider? imagenProvider;
    if (_avatarBytesLocal != null) {
      imagenProvider = MemoryImage(_avatarBytesLocal!);
    } else if (avatarUrl.isNotEmpty) {
      imagenProvider = NetworkImage(avatarUrl);
    }

    return Stack(
      alignment: Alignment.bottomRight,
      children: [
        CircleAvatar(
          radius: radius,
          backgroundColor: tema.primary.withValues(alpha: 0.14),
          backgroundImage: imagenProvider,
          child: imagenProvider == null
              ? Text(
                  inicial,
                  style: TextStyle(fontSize: radius * 0.75, fontWeight: FontWeight.bold, color: tema.primary),
                )
              : null,
        ),
        InkWell(
          onTap: _subiendoAvatar ? null : _seleccionarYSubirAvatar,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: tema.primary,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: const Icon(Icons.camera_alt, color: Colors.white, size: 15),
          ),
        ),
      ],
    );
  }

  Widget _bloqueSeccion(AppThemeController tema, String titulo, List<Widget> hijos) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tema.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: tema.primary)),
          const SizedBox(height: 10),
          ...hijos,
        ],
      ),
    );
  }

  Widget _filaInfo(AppThemeController tema, String etiqueta, String valor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: RichText(
        text: TextSpan(
          style: TextStyle(fontSize: 14, color: tema.textPrimary),
          children: [
            TextSpan(text: '$etiqueta ', style: const TextStyle(fontWeight: FontWeight.bold)),
            TextSpan(text: valor, style: TextStyle(color: tema.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _campoTexto(
    AppThemeController tema,
    String label,
    TextEditingController controller, {
    required double ancho,
    int maxLines = 1,
  }) {
    return SizedBox(
      width: ancho,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tema.textPrimary)),
          const SizedBox(height: 6),
          TextFormField(
            controller: controller,
            maxLines: maxLines,
            decoration: InputDecoration(
              filled: true,
              fillColor: tema.surface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
        ],
      ),
    );
  }
}