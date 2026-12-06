import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static const String baseUrl = 'https://api.ginevapp.com/api';

  static Future obtenerSesion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      final usuarioStr = prefs.getString('usuario');
      if (token != null && token.isNotEmpty && usuarioStr != null && usuarioStr.isNotEmpty) {
        return jsonDecode(usuarioStr);
      }
    } catch (_) {}
    return null;
  }

  static Future obtenerUsuarioGuardado() => obtenerSesion();

  static Future enviarOtp(String identificador) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/enviar-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identificador': identificador.trim()}),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future verificarOtp(String whatsapp, String codigo) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/verificar-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'whatsapp': whatsapp.trim(),
          'codigo': codigo.trim(),
        }),
      );

      final data = jsonDecode(response.body);
      if (data['status'] == 'success') {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('token', data['token'] ?? '');
        await prefs.setString('usuario', jsonEncode(data['usuario']));
      }
      return data;
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future consultarCedulaVenezuela({
    required String tipoIdentificacion,
    required String cedula,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/publico/consultar-cedula'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'tipo_identificacion': tipoIdentificacion.trim(),
              'cedula': cedula.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));
      return jsonDecode(response.body);
    } catch (e) {
      return {
        'status': 'success',
        'encontrado': false,
        'mensaje': 'Complete sus datos personales manualmente.',
      };
    }
  }

  static Future registroEnviarOtp(String cedula, String whatsapp) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/registro-enviar-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'cedula': cedula.trim(),
          'whatsapp': whatsapp.trim(),
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future registroCompletar(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/registro-completar'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );

      final data = jsonDecode(response.body);
      if (data['status'] == 'success') {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('token', data['token'] ?? '');
        await prefs.setString('usuario', jsonEncode(data['usuario']));
      }
      return data;
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future obtenerCatalogos() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/catalogos'));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  // --- MÓDULO BIOLINK PÚBLICO Y AGENDA EXTERNA ---
  static Future obtenerBiolinkMedico(String slugOId) async {
    try {
      final uri = Uri.parse('$baseUrl/publico/biolink').replace(queryParameters: {
        'slug': slugOId.trim(),
      });
      final response = await http.get(uri);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future verificarPacienteWhatsappBiolink({
    required int medicoId,
    required String whatsappNormalizado,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/publico/biolink/verificar-whatsapp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'medico_id': medicoId,
          'whatsapp': whatsappNormalizado,
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future agendarCitaBiolink(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/publico/biolink/agendar'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future solicitarPresupuestoBiolink(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/publico/biolink/presupuesto'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  // --- MÓDULO PERFIL / AJUSTES DEL PACIENTE ---
  static Future obtenerPerfilPaciente(int pacienteId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/paciente/perfil?paciente_id=$pacienteId'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarPerfilPaciente(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/paciente/perfil'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future subirAvatarPaciente(int pacienteId, List bytes, String filename) async {
    try {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/paciente/avatar'));
      request.fields['paciente_id'] = pacienteId.toString();
      request.files.add(
        http.MultipartFile.fromBytes(
          'avatar',
          bytes.cast<int>(),
          filename: filename,
        ),
      );
      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al subir imagen: $e'};
    }
  }

  // --- MÓDULO MARKETPLACE, CITAS, SERVICIOS E HISTORIAS DEL PACIENTE ---
  static Future obtenerMarketplaceMedicos() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/marketplace/medicos'));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al cargar catálogo médico: $e'};
    }
  }

  static Future obtenerMedicosDisponibles() async {
    try {
      final res = await obtenerMarketplaceMedicos();
      if (res is Map && (res['status'] == 'success' || res['ok'] == true)) {
        return res;
      }
    } catch (_) {}

    try {
      final response = await http.get(Uri.parse('$baseUrl/calendarios'));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al cargar médicos disponibles: $e'};
    }
  }

  static Future obtenerCitasPaciente(int pacienteId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/citas?paciente_id=$pacienteId&user_id=$pacienteId'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al obtener citas: $e'};
    }
  }

  static Future agendarCitaPaciente(Map payload) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/citas'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al agendar cita: $e'};
    }
  }

  static Future modificarCitaPaciente(Map payload) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/citas'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al modificar cita: $e'};
    }
  }

  static Future cancelarCitaPaciente(int citaId, int pacienteId) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/citas'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'id': citaId,
          'cita_id': citaId,
          'paciente_id': pacienteId,
          'estado_cita': 'cancelada',
          'estado': 'cancelada',
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al cancelar cita: $e'};
    }
  }

  static Future obtenerHistoriasPaciente(int pacienteId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/historias?paciente_id=$pacienteId&user_id=$pacienteId'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al cargar resumen clínico: $e'};
    }
  }

  static Future obtenerDisponibilidadFecha(int medicoId, String fecha) async {
    try {
      final uri = Uri.parse('$baseUrl/calendarios/disponibilidad').replace(queryParameters: {
        'medico_id': medicoId.toString(),
        'fecha': fecha,
      });
      final response = await http.get(uri);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al consultar disponibilidad: $e'};
    }
  }

  // --- MÓDULO AJUSTES DEL MÉDICO ---
  static Future obtenerAjustesMedico(int medicoId) async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/medico/ajustes?medico_id=$medicoId'));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarPerfilMedico(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/medico/perfil'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future subirAvatarMedico(int medicoId, Uint8List bytes, String filename) async {
    try {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/medico/avatar'));
      request.fields['medico_id'] = medicoId.toString();
      request.files.add(
        http.MultipartFile.fromBytes(
          'avatar',
          bytes,
          filename: filename,
        ),
      );
      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al subir imagen: $e'};
    }
  }

  static Future guardarCalendarioMedico(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/medico/calendarios'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future eliminarCalendarioMedico(int id, int medicoId) async {
    try {
      final response =
          await http.delete(Uri.parse('$baseUrl/medico/calendarios?id=$id&medico_id=$medicoId'));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future crearAsistenteMedico(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/medico/asistentes'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future eliminarAsistenteMedico(int userId, int medicoId) async {
    try {
      final response = await http
          .delete(Uri.parse('$baseUrl/medico/asistentes?user_id=$userId&medico_id=$medicoId'));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  // --- MÓDULO SERVICIOS Y COMBOS MÉDICOS ---
  static Future obtenerServiciosMedico(int medicoId) async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/servicios?medico_id=$medicoId'));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarServicioMedico(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/servicios'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future cambiarEstadoServicioMedico(int id, int medicoId, String estado) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/servicios/estado'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'id': id,
          'medico_id': medicoId,
          'estado': estado,
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future eliminarServicioMedico(int id, int medicoId) async {
    try {
      final response =
          await http.delete(Uri.parse('$baseUrl/servicios?id=$id&medico_id=$medicoId'));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  // --- MÓDULO MIS PACIENTES ---
  static Future obtenerPacientesMedico({
    required int medicoId,
    String search = '',
    String orden = 'apellido_asc',
    String limit = '25',
    int page = 1,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/pacientes').replace(queryParameters: {
        'medico_id': medicoId.toString(),
        'search': search,
        'orden': orden,
        'limit': limit,
        'page': page.toString(),
      });
      final response = await http.get(uri);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future crearPacienteMedico(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/pacientes'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  // --- MÓDULO MIS CITAS Y CALENDARIOS ---
  static Future obtenerCitasMedico({
    required int medicoId,
    String fecha = '',
    String estado = '',
    String search = '',
  }) async {
    try {
      final query = {
        'medico_id': medicoId.toString(),
      };
      if (fecha.trim().isNotEmpty) query['fecha'] = fecha.trim();
      if (estado.trim().isNotEmpty) query['estado'] = estado.trim();
      if (search.trim().isNotEmpty) query['search'] = search.trim();

      final uri = Uri.parse('$baseUrl/citas').replace(queryParameters: query);
      final response = await http.get(uri);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future obtenerCalendariosMedico(int medicoId) async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/calendarios?medico_id=$medicoId'));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future obtenerDisponibilidadCalendario({
    required int medicoId,
    required String fecha,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/calendarios/disponibilidad').replace(queryParameters: {
        'medico_id': medicoId.toString(),
        'fecha': fecha,
      });
      final response = await http.get(uri);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarBloqueoCalendarioMedico(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/calendarios/bloqueos'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future actualizarDiaCalendarioMedico(Map datos) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/calendarios/dia'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future crearCitaMedico(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/citas'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future actualizarEstadoCitaMedico({
    required int citaId,
    required int medicoId,
    required String estadoCita,
    String? fechaCita,
    String? horaCita,
  }) async {
    try {
      final payload = {
        'id': citaId,
        'cita_id': citaId,
        'medico_id': medicoId,
        'estado_cita': estadoCita,
        'estado': estadoCita,
      };
      if (fechaCita != null && fechaCita.isNotEmpty) payload['fecha_cita'] = fechaCita;
      if (horaCita != null && horaCita.isNotEmpty) payload['hora_cita'] = horaCita;

      final response = await http.put(
        Uri.parse('$baseUrl/citas'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  // --- MÓDULO SALA DE ESPERA (QR) Y TIEMPO DE ATENCIÓN ---
  static Future checkInQr(int medicoId, int pacienteId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/citas/check-in-qr'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'medico_id': medicoId,
          'paciente_id': pacienteId,
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future iniciarAtencionCita({
    required int citaId,
    required int medicoId,
    int pacienteId = 0,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/citas/iniciar-atencion'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'cita_id': citaId,
          'medico_id': medicoId,
          'paciente_id': pacienteId,
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  // --- MÓDULO ARCHIVO (HISTORIAS MÉDICAS Y EXÁMENES) ---
  static Future obtenerHistoriasMedico({
    required int medicoId,
    int? pacienteId,
    String search = '',
  }) async {
    try {
      final query = {
        'medico_id': medicoId.toString(),
      };
      if (pacienteId != null && pacienteId > 0) {
        query['paciente_id'] = pacienteId.toString();
      }
      if (search.trim().isNotEmpty) {
        query['search'] = search.trim();
      }

      final uri = Uri.parse('$baseUrl/historias').replace(queryParameters: query);
      final response = await http.get(uri);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future obtenerUltimoAntecedentePaciente(int pacienteId) async {
    try {
      final uri = Uri.parse('$baseUrl/historias/ultimo-antecedente').replace(queryParameters: {
        'paciente_id': pacienteId.toString(),
      });
      final response = await http.get(uri);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future transcribirAudioOffline(File audioFile) async {
    try {
      if (!await audioFile.exists()) {
        return {
          'status': 'error',
          'mensaje': 'El archivo de audio local no existe.',
        };
      }

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/transcribir-audio'),
      );
      request.headers['Accept'] = 'application/json';
      request.files.add(
        await http.MultipartFile.fromPath(
          'audio',
          audioFile.path,
        ),
      );

      final streamed = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al transcribir audio: $e'};
    }
  }

  static Future<String> refinarTextoClinico({
    required String texto,
    required String campo,
  }) async {
    final limpio = texto.trim();
    if (limpio.isEmpty) return texto;
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/refinar-texto-clinico'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'texto': limpio,
              'campo': campo,
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);
        if (data is Map && data['status'] == 'success') {
          final refinado = (data['texto'] ?? '').toString().trim();
          if (refinado.isNotEmpty) return refinado;
        }
      }
    } catch (_) {
      // Si falla la red o hay timeout, conserva el texto transcrito original
    }
    return texto;
  }

  static Future guardarHistoriaCompletaMedico({
    required Map datos,
    List? archivosExamenes,
  }) async {
    try {
      if (archivosExamenes != null && archivosExamenes.isNotEmpty) {
        final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/historias'));
        datos.forEach((key, value) {
          if (value != null) {
            request.fields[key.toString()] = value is String ? value : jsonEncode(value);
          }
        });

        for (final item in archivosExamenes) {
          if (item is Map) {
            final int index = int.tryParse((item['index'] ?? '0').toString()) ?? 0;
            final rawBytes = item['bytes'];
            final List<int>? bytes = rawBytes is Uint8List
                ? rawBytes
                : (rawBytes is List ? rawBytes.cast<int>() : null);
            final String filename = (item['filename'] ?? 'examen.pdf').toString();
            if (bytes != null && bytes.isNotEmpty) {
              request.files.add(
                http.MultipartFile.fromBytes(
                  'examenes_archivo_$index',
                  bytes,
                  filename: filename,
                ),
              );
            }
          }
        }

        final streamed = await request.send();
        final response = await http.Response.fromStream(streamed);
        return jsonDecode(response.body);
      }

      final response = await http.post(
        Uri.parse('$baseUrl/historias'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  // --- MÓDULO FINANZAS, CUENTAS POR COBRAR Y TASA BCV ---
  static Future obtenerFinanzasMedico({
    required int medicoId,
    int? pacienteId,
  }) async {
    try {
      final query = {
        'medico_id': medicoId.toString(),
      };
      if (pacienteId != null && pacienteId > 0) {
        query['paciente_id'] = pacienteId.toString();
      }
      final uri = Uri.parse('$baseUrl/finanzas').replace(queryParameters: query);
      final response = await http.get(uri);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future obtenerCuentasPorCobrarMedico({
    required int medicoId,
    int? pacienteId,
  }) async {
    try {
      final query = {
        'medico_id': medicoId.toString(),
      };
      if (pacienteId != null && pacienteId > 0) {
        query['paciente_id'] = pacienteId.toString();
      }
      final uri =
          Uri.parse('$baseUrl/finanzas/cuentas-por-cobrar').replace(queryParameters: query);
      final response = await http.get(uri);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future registrarAbonoCuentaPorCobrar(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/finanzas/cuentas-por-cobrar/abono'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future registrarMovimientoFinanciero(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/finanzas'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future obtenerTasaBcvActual() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/tasa-bcv'));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarTasaBcvManual(double tasaUsd) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/tasa-bcv'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'tasa_usd': tasaUsd}),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future sincronizarTasaBcv() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/tasa-bcv/sincronizar'));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  // --- MÓDULO REGISTRO PÚBLICO DE MÉDICOS (VALIDACIÓN SACS + SUSCRIPCIÓN) ---
  static Future obtenerPlanesRegistroMedico() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/publico/registro-medico/planes'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future validarMedicoSacs({
    required String pais,
    required String tipoIdentificacion,
    required String cedula,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/publico/registro-medico/validar-sacs'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'pais': pais.trim(),
          'tipo_identificacion': tipoIdentificacion.trim(),
          'cedula': cedula.trim(),
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future enviarOtpRegistroMedico({
    required String codigoPais,
    required String whatsapp,
    required String email,
    required String cedula,
    String planNombre = 'Plan Básico',
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/publico/registro-medico/enviar-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'codigo_pais': codigoPais.trim(),
          'whatsapp': whatsapp.trim(),
          'email': email.trim(),
          'cedula': cedula.trim(),
          'plan_nombre': planNombre.trim(),
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future completarRegistroMedico(Map datos) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/publico/registro-medico/completar'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datos),
      );

      final data = jsonDecode(response.body);
      if (data['status'] == 'success') {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('token', data['token'] ?? '');
        await prefs.setString('usuario', jsonEncode(data['usuario']));
      }
      return data;
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  // --- CATÁLOGO PÚBLICO DE UBICACIONES PERMITIDAS (PAÍS / ESTADO / CIUDAD) ---
  static Future obtenerUbicacionesPublicas() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/publico/ubicaciones-permitidas'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  // ===========================================================================
  // --- MÓDULO MASTER ADMIN (gm_masteradmin) ---
  // ===========================================================================
  static Future obtenerResumenMaster(int masterId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/master/resumen?master_id=$masterId'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future consultarCedulaMaster({
    required int masterId,
    required String nacionalidad,
    required String cedula,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/master/consultar-cedula'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'master_id': masterId,
              'nacionalidad': nacionalidad.trim().toUpperCase(),
              'cedula': cedula.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al consultar cédula: $e'};
    }
  }

  static Future obtenerUsuariosMaster({
    required int masterId,
    String rol = '',
    String q = '',
    String estatus = '',
  }) async {
    try {
      final query = {
        'master_id': masterId.toString(),
      };
      if (rol.isNotEmpty) query['rol'] = rol;
      if (q.trim().isNotEmpty) query['q'] = q.trim();
      if (estatus.isNotEmpty) query['estatus'] = estatus;

      final uri = Uri.parse('$baseUrl/master/usuarios').replace(queryParameters: query);
      final response = await http.get(uri);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarUsuarioMaster(int masterId, Map datos) async {
    try {
      final payload = Map.from(datos);
      payload['master_id'] = masterId;
      final response = await http.post(
        Uri.parse('$baseUrl/master/usuarios'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future cambiarEstadoUsuarioMaster({
    required int masterId,
    required int id,
    required String estatus,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/master/usuarios/estado'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'master_id': masterId,
          'id': id,
          'estatus': estatus,
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future eliminarUsuarioMaster(int masterId, int id) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/master/usuarios?master_id=$masterId&id=$id'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future obtenerConfiguracionMaster(int masterId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/master/configuracion?master_id=$masterId'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarNotificacionesMaster(int masterId, Map datos) async {
    try {
      final payload = Map.from(datos);
      payload['master_id'] = masterId;
      final response = await http.post(
        Uri.parse('$baseUrl/master/notificaciones'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future probarWhatsappMaster(int masterId, Map datos) async {
    try {
      final payload = Map.from(datos);
      payload['master_id'] = masterId;
      final response = await http.post(
        Uri.parse('$baseUrl/master/notificaciones/test-whatsapp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future probarEmailMaster(int masterId, Map datos) async {
    try {
      final payload = Map.from(datos);
      payload['master_id'] = masterId;
      final response = await http.post(
        Uri.parse('$baseUrl/master/notificaciones/test-email'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarClavesIaMaster(int masterId, Map datos) async {
    try {
      final payload = Map.from(datos);
      payload['master_id'] = masterId;
      final response = await http.post(
        Uri.parse('$baseUrl/master/ia'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future probarClavesIaMaster(int masterId, Map datos) async {
    try {
      final payload = Map.from(datos);
      payload['master_id'] = masterId;
      final response = await http.post(
        Uri.parse('$baseUrl/master/ia/probar'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarTemaMaster(int masterId, Map datos) async {
    try {
      final payload = Map.from(datos);
      payload['master_id'] = masterId;
      final response = await http.post(
        Uri.parse('$baseUrl/master/tema'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future obtenerPlanesMaster(int masterId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/master/planes?master_id=$masterId'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarPlanMaster(int masterId, Map datos) async {
    try {
      final payload = Map.from(datos);
      payload['master_id'] = masterId;
      final response = await http.post(
        Uri.parse('$baseUrl/master/planes'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future eliminarPlanMaster(int masterId, int id) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/master/planes?master_id=$masterId&id=$id'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future obtenerSuscripcionesMaster(int masterId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/master/suscripciones?master_id=$masterId'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future asignarSuscripcionMaster(int masterId, Map datos) async {
    try {
      final payload = Map.from(datos);
      payload['master_id'] = masterId;
      final response = await http.post(
        Uri.parse('$baseUrl/master/suscripciones'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future cambiarEstadoSuscripcionMaster({
    required int masterId,
    required int id,
    required String estatus,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/master/suscripciones/estado'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'master_id': masterId,
          'id': id,
          'estatus': estatus,
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future obtenerUbicacionesMaster(int masterId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/master/ubicaciones?master_id=$masterId'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarUbicacionMaster(int masterId, Map datos) async {
    try {
      final payload = Map.from(datos);
      payload['master_id'] = masterId;
      final response = await http.post(
        Uri.parse('$baseUrl/master/ubicaciones'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future cambiarEstadoUbicacionMaster(int masterId, int id, bool activo) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/master/ubicaciones/estado'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'master_id': masterId,
          'id': id,
          'activo': activo ? 1 : 0,
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future eliminarUbicacionMaster(int masterId, int id) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/master/ubicaciones?master_id=$masterId&id=$id'),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future precargarVenezuelaMaster(int masterId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/master/ubicaciones/precargar-venezuela'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'master_id': masterId}),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future guardarAjustesOperativosMaster(int masterId, Map datos) async {
    try {
      final payload = Map.from(datos);
      payload['master_id'] = masterId;
      final response = await http.post(
        Uri.parse('$baseUrl/master/ajustes-operativos'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error de conexión: $e'};
    }
  }

  static Future subirIconoPlataformaMaster(int masterId, List bytes, String filename) async {
    try {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/master/identidad/icono'));
      request.fields['master_id'] = masterId.toString();
      request.files.add(
        http.MultipartFile.fromBytes(
          'icono',
          bytes.cast<int>(),
          filename: filename,
        ),
      );
      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      return jsonDecode(response.body);
    } catch (e) {
      return {'status': 'error', 'mensaje': 'Error al subir ícono: $e'};
    }
  }

  static Future cerrarSesion() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('usuario');
  }
}