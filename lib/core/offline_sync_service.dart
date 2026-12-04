import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import 'api_service.dart';
import 'connectivity_service.dart';
import 'offline_database_service.dart';

class OfflineSyncService extends ChangeNotifier {
  OfflineSyncService._();
  static final OfflineSyncService instance = OfflineSyncService._();

  bool _inicializado = false;
  bool _sincronizando = false;
  int _pendientesCount = 0;
  int _erroresCount = 0;
  int _conflictosCount = 0;
  String? _ultimaSincronizacionIso;
  String? _ultimoMensajeError;
  Timer? _timerPeriodico;

  final Map<int, int> _mapaPacientesReconciliados = {};

  bool get sincronizando => _sincronizando;
  int get pendientesCount => _pendientesCount;
  int get erroresCount => _erroresCount;
  int get conflictosCount => _conflictosCount;
  String? get ultimaSincronizacionIso => _ultimaSincronizacionIso;
  String? get ultimoMensajeError => _ultimoMensajeError;
  bool get tienePendientes =>
      _pendientesCount > 0 || _erroresCount > 0 || _conflictosCount > 0;

  Future<void> inicializar() => init();

  Future<void> init() async {
    if (_inicializado || kIsWeb) return;
    _inicializado = true;

    await actualizarContadorPendientes();

    ConnectivityService.instance.addListener(_onConnectivityChanged);

    _timerPeriodico?.cancel();
    _timerPeriodico = Timer.periodic(const Duration(minutes: 3), (_) {
      if (ConnectivityService.instance.isOnline &&
          (_pendientesCount > 0 || _erroresCount > 0)) {
        sincronizarTodoPendiente();
      }
    });

    if (ConnectivityService.instance.isOnline &&
        (_pendientesCount > 0 || _erroresCount > 0)) {
      unawaited(sincronizarTodoPendiente());
    }
  }

  void _onConnectivityChanged() {
    if (ConnectivityService.instance.isOnline) {
      unawaited(sincronizarTodoPendiente());
    }
  }

  Future<void> actualizarContadorPendientes() async {
    if (kIsWeb) return;
    final db = await OfflineDatabaseService.instance.database as Database?;
    if (db == null) return;

    try {
      final histPend = await db.rawQuery(
        "SELECT COUNT(*) FROM cola_historias_dia WHERE estatus = 'pendiente_sync'",
      );
      final histErr = await db.rawQuery(
        "SELECT COUNT(*) FROM cola_historias_dia WHERE estatus = 'error'",
      );
      final histConf = await db.rawQuery(
        "SELECT COUNT(*) FROM cola_historias_dia WHERE estatus = 'conflicto'",
      );
      final actPend = await db.rawQuery(
        "SELECT COUNT(*) FROM cola_acciones_offline WHERE estatus = 'pendiente_sync'",
      );
      final actErr = await db.rawQuery(
        "SELECT COUNT(*) FROM cola_acciones_offline WHERE estatus = 'error'",
      );
      final actConf = await db.rawQuery(
        "SELECT COUNT(*) FROM cola_acciones_offline WHERE estatus = 'conflicto'",
      );

      _pendientesCount = (Sqflite.firstIntValue(histPend) ?? 0) +
          (Sqflite.firstIntValue(actPend) ?? 0);
      _erroresCount = (Sqflite.firstIntValue(histErr) ?? 0) +
          (Sqflite.firstIntValue(actErr) ?? 0);
      _conflictosCount = (Sqflite.firstIntValue(histConf) ?? 0) +
          (Sqflite.firstIntValue(actConf) ?? 0);
      notifyListeners();
    } catch (_) {}
  }

  Future<String?> encolarOperacion({
    required String tipoAccion,
    required Map<String, dynamic> payload,
    String endpoint = '',
    String metodo = 'POST',
  }) async {
    if (kIsWeb) return null;
    final db = await OfflineDatabaseService.instance.database as Database?;
    if (db == null) return null;

    final uuidLocal = '${tipoAccion}_${DateTime.now().microsecondsSinceEpoch}';
    final payloadConUuid = Map<String, dynamic>.from(payload);
    payloadConUuid['client_uuid'] = uuidLocal;

    await db.insert(
      'cola_acciones_offline',
      {
        'uuid_local': uuidLocal,
        'tipo_accion': tipoAccion,
        'endpoint': endpoint,
        'metodo': metodo,
        'payload_json': jsonEncode(payloadConUuid),
        'estatus': 'pendiente_sync',
        'fecha_creacion': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await actualizarContadorPendientes();
    return uuidLocal;
  }

  Future<String?> encolarHistoriaClinicaOffline({
    required int medicoId,
    required int pacienteId,
    String? pacienteNombre,
    int? citaId,
    required Map<String, dynamic> payload,
    List<dynamic>? archivosLocales,
    List<dynamic>? audiosLocales,
  }) async {
    if (kIsWeb) return null;
    final db = await OfflineDatabaseService.instance.database as Database?;
    if (db == null) return null;

    final uuidLocal =
        'hist_${medicoId}_${pacienteId}_${DateTime.now().microsecondsSinceEpoch}';
    final payloadConUuid = Map<String, dynamic>.from(payload);
    payloadConUuid['client_uuid'] = uuidLocal;
    payloadConUuid['uuid_offline'] = uuidLocal;

    await db.insert(
      'cola_historias_dia',
      {
        'uuid_local': uuidLocal,
        'medico_id': medicoId,
        'paciente_id': pacienteId,
        'paciente_nombre': pacienteNombre ?? payload['paciente_nombre'] ?? '',
        'cita_id': citaId,
        'payload_json': jsonEncode(payloadConUuid),
        'archivos_locales_json': jsonEncode(archivosLocales ?? []),
        'audios_locales_json': jsonEncode(audiosLocales ?? []),
        'estatus': 'pendiente_sync',
        'fecha_creacion': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await actualizarContadorPendientes();
    return uuidLocal;
  }

  int _reconciliarPacienteId(dynamic rawId) {
    final id = int.tryParse((rawId ?? '0').toString()) ?? 0;
    if (id < 0 && _mapaPacientesReconciliados.containsKey(id)) {
      return _mapaPacientesReconciliados[id]!;
    }
    return id;
  }

  bool _esErrorDeConflictoNegocio(dynamic res) {
    if (res is! Map) return false;
    final status = (res['status'] ?? '').toString().toLowerCase();
    final code = int.tryParse((res['status_code'] ?? '0').toString()) ?? 0;
    final msg = (res['mensaje'] ?? res['detail'] ?? '').toString().toLowerCase();
    if (status == 'conflict' || code == 409 || code == 422) return true;
    return msg.contains('ya existe') ||
        msg.contains('horario ocupado') ||
        msg.contains('no disponible') ||
        msg.contains('duplicad');
  }

  Future<Map<String, dynamic>> sincronizarTodoPendiente({
    bool incluirErroresPrevios = false,
  }) async {
    if (kIsWeb) {
      return {
        'status': 'ok',
        'sincronizados': 0,
        'fallidos': 0,
        'mensaje': 'Modo Web online activo',
      };
    }

    if (_sincronizando) {
      return {
        'status': 'busy',
        'sincronizados': 0,
        'fallidos': 0,
        'mensaje': 'Sincronización en curso...',
      };
    }

    final hayRed = await ConnectivityService.instance.verificarConexionReal();
    if (!hayRed) {
      return {
        'status': 'offline',
        'sincronizados': 0,
        'fallidos': _pendientesCount,
        'mensaje': 'Sin conexión a internet. Los datos siguen protegidos localmente.',
      };
    }

    final db = await OfflineDatabaseService.instance.database as Database?;
    if (db == null) {
      return {
        'status': 'error',
        'sincronizados': 0,
        'fallidos': 0,
        'mensaje': 'Base de datos local no disponible.',
      };
    }

    _sincronizando = true;
    _ultimoMensajeError = null;
    notifyListeners();

    int sincronizados = 0;
    int fallidos = 0;
    final Set<int> medicosConPerfilSincronizado = {};

    try {
      final filtroEstatus = incluirErroresPrevios
          ? "estatus IN ('pendiente_sync', 'error')"
          : "estatus = 'pendiente_sync'";

      // 1. PROCESAR COLA DE ACCIONES GENERALES PRIMERO
      final pendientesAcciones = await db.query(
        'cola_acciones_offline',
        where: filtroEstatus,
        orderBy: 'fecha_creacion ASC, id ASC',
      );

      for (final accion in pendientesAcciones) {
        final sigueOnline = await ConnectivityService.instance.verificarConexionReal();
        if (!sigueOnline) break;

        final idAccion = accion['id'] as int;
        final uuidLocal = (accion['uuid_local'] ?? '').toString();
        final tipoAccion = (accion['tipo_accion'] ?? '').toString();
        final payloadRaw = (accion['payload_json'] ?? '{}').toString();

        try {
          final Map<String, dynamic> payload =
              Map<String, dynamic>.from(jsonDecode(payloadRaw) as Map);
          payload['client_uuid'] = payload['client_uuid'] ?? uuidLocal;

          final pacienteIdOriginal =
              int.tryParse((payload['paciente_id'] ?? '0').toString()) ?? 0;
          if (pacienteIdOriginal < 0) {
            final realId = _reconciliarPacienteId(pacienteIdOriginal);
            if (realId > 0) {
              payload['paciente_id'] = realId;
            }
          }

          final medicoId =
              int.tryParse((payload['medico_id'] ?? '0').toString()) ?? 0;

          final res = await _ejecutarAccionOffline(
            tipoAccion: tipoAccion,
            payload: payload,
            db: db,
          );

          if (res is Map && (res['status'] == 'success' || res['ok'] == true)) {
            if ((tipoAccion == 'crear_paciente' ||
                    tipoAccion == 'guardar_paciente') &&
                pacienteIdOriginal < 0) {
              final idServidor = int.tryParse(
                    (res['paciente_id'] ??
                            res['id'] ??
                            (res['data'] is Map ? res['data']['id'] : '0'))
                        .toString(),
                  ) ??
                  0;
              if (idServidor > 0) {
                _mapaPacientesReconciliados[pacienteIdOriginal] = idServidor;
              }
            }

            await db.update(
              'cola_acciones_offline',
              {
                'estatus': 'sincronizado',
                'mensaje_error': null,
                'fecha_sincronizacion': DateTime.now().toIso8601String(),
              },
              where: 'id = ?',
              whereArgs: [idAccion],
            );

            if (medicoId > 0) {
              medicosConPerfilSincronizado.add(medicoId);
            }
            sincronizados++;
          } else {
            final msgErr = (res is Map ? res['mensaje'] : null)?.toString() ??
                'No se pudo sincronizar la acción ($tipoAccion)';
            final esConflicto = _esErrorDeConflictoNegocio(res);
            await db.update(
              'cola_acciones_offline',
              {
                'estatus': esConflicto ? 'conflicto' : 'error',
                'mensaje_error': msgErr,
              },
              where: 'id = ?',
              whereArgs: [idAccion],
            );
            _ultimoMensajeError = msgErr;
            fallidos++;
          }
        } catch (e) {
          await db.update(
            'cola_acciones_offline',
            {
              'estatus': 'error',
              'mensaje_error': e.toString(),
            },
            where: 'id = ?',
            whereArgs: [idAccion],
          );
          _ultimoMensajeError = e.toString();
          fallidos++;
        }
      }

      // 2. PROCESAR COLA CLÍNICA (cola_historias_dia)
      final pendientesHistorias = await db.query(
        'cola_historias_dia',
        where: filtroEstatus,
        orderBy: 'fecha_creacion ASC, id ASC',
      );

      for (final fila in pendientesHistorias) {
        final sigueOnline = await ConnectivityService.instance.verificarConexionReal();
        if (!sigueOnline) break;

        final idLocal = fila['id'] as int;
        final uuidLocal = (fila['uuid_local'] ?? '').toString();
        final payloadRaw = (fila['payload_json'] ?? '{}').toString();

        try {
          final Map<String, dynamic> payload =
              Map<String, dynamic>.from(jsonDecode(payloadRaw) as Map);
          payload['uuid_offline'] = uuidLocal;
          payload['client_uuid'] = payload['client_uuid'] ?? uuidLocal;

          final pacFila = int.tryParse((fila['paciente_id'] ?? '0').toString()) ?? 0;
          final pacPayload =
              int.tryParse((payload['paciente_id'] ?? '0').toString()) ?? 0;
          final pacReconciliado =
              _reconciliarPacienteId(pacPayload != 0 ? pacPayload : pacFila);
          if (pacReconciliado > 0) {
            payload['paciente_id'] = pacReconciliado;
          }

          final res = await _enviarHistoriaServidor(payload);

          if (res is Map && res['status'] == 'success') {
            final historiaIdServidor = int.tryParse(
                  (res['historia_id'] ?? res['id'] ?? '0').toString(),
                ) ??
                0;

            await db.update(
              'cola_historias_dia',
              {
                'estatus': 'sincronizado',
                'mensaje_error': null,
                'fecha_sincronizacion': DateTime.now().toIso8601String(),
              },
              where: 'id = ?',
              whereArgs: [idLocal],
            );

            await _subirAdjuntosPendientesDeHistoria(
              db: db,
              filaHistoria: fila,
              uuidHistoriaLocal: uuidLocal,
              historiaIdServidor: historiaIdServidor,
              pacienteId: pacReconciliado > 0 ? pacReconciliado : pacFila,
              medicoId: int.tryParse((fila['medico_id'] ?? '0').toString()) ?? 0,
            );

            sincronizados++;
          } else {
            final msgErr = (res is Map ? res['mensaje'] : null)?.toString() ??
                'Error desconocido del servidor';
            final esConflicto = _esErrorDeConflictoNegocio(res);
            await db.update(
              'cola_historias_dia',
              {
                'estatus': esConflicto ? 'conflicto' : 'error',
                'mensaje_error': msgErr,
              },
              where: 'id = ?',
              whereArgs: [idLocal],
            );
            _ultimoMensajeError = msgErr;
            fallidos++;
          }
        } catch (e) {
          await db.update(
            'cola_historias_dia',
            {
              'estatus': 'error',
              'mensaje_error': e.toString(),
            },
            where: 'id = ?',
            whereArgs: [idLocal],
          );
          _ultimoMensajeError = e.toString();
          fallidos++;
        }
      }

      // 3. LIMPIAR BANDERA pendiente_sync EN cache_perfil SI YA NO QUEDAN
      if (medicosConPerfilSincronizado.isNotEmpty) {
        final restantes = await db.rawQuery(
          "SELECT COUNT(*) FROM cola_acciones_offline WHERE estatus IN ('pendiente_sync', 'error')",
        );
        final cantRestante = Sqflite.firstIntValue(restantes) ?? 0;
        if (cantRestante == 0) {
          for (final medId in medicosConPerfilSincronizado) {
            await db.update(
              'cache_perfil',
              {
                'pendiente_sync': 0,
                'ultima_actualizacion': DateTime.now().toIso8601String(),
              },
              where: 'usuario_id = ?',
              whereArgs: [medId],
            );
          }
        }
      }

      _ultimaSincronizacionIso = DateTime.now().toIso8601String();
    } finally {
      _sincronizando = false;
      await actualizarContadorPendientes();
    }

    return {
      'status': fallidos == 0 ? 'success' : 'partial',
      'sincronizados': sincronizados,
      'fallidos': fallidos,
      'mensaje': sincronizados > 0
          ? 'Se sincronizaron $sincronizados registro(s) con el servidor.'
          : (_ultimoMensajeError ?? 'No hubo registros nuevos por sincronizar.'),
    };
  }

  Future<List<Map<String, dynamic>>> obtenerDetalleColaPendiente() async {
    if (kIsWeb) return [];
    final db = await OfflineDatabaseService.instance.database as Database?;
    if (db == null) return [];

    final List<Map<String, dynamic>> salida = [];
    final acciones = await db.query(
      'cola_acciones_offline',
      where: "estatus IN ('pendiente_sync', 'error', 'conflicto')",
      orderBy: 'fecha_creacion DESC',
    );
    for (final a in acciones) {
      salida.add({
        'tabla': 'cola_acciones_offline',
        'id': a['id'],
        'uuid_local': a['uuid_local'],
        'titulo': a['tipo_accion'],
        'estatus': a['estatus'],
        'mensaje_error': a['mensaje_error'],
        'fecha_creacion': a['fecha_creacion'],
      });
    }

    final historias = await db.query(
      'cola_historias_dia',
      where: "estatus IN ('pendiente_sync', 'error', 'conflicto')",
      orderBy: 'fecha_creacion DESC',
    );
    for (final h in historias) {
      salida.add({
        'tabla': 'cola_historias_dia',
        'id': h['id'],
        'uuid_local': h['uuid_local'],
        'titulo': 'Historia clínica · ${h['paciente_nombre'] ?? 'Paciente'}',
        'estatus': h['estatus'],
        'mensaje_error': h['mensaje_error'],
        'fecha_creacion': h['fecha_creacion'],
      });
    }
    return salida;
  }

  Future<void> descartarItemCola({
    required String tabla,
    required int id,
  }) async {
    if (kIsWeb) return;
    final db = await OfflineDatabaseService.instance.database as Database?;
    if (db == null) return;
    await db.delete(tabla, where: 'id = ?', whereArgs: [id]);
    await actualizarContadorPendientes();
  }

  Future<dynamic> _enviarHistoriaServidor(Map<String, dynamic> payload) async {
    try {
      final uri = Uri.parse('${ApiService.baseUrl}/historias');
      final resp = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 20));
      final decoded = jsonDecode(resp.body);
      if (decoded is Map) {
        decoded['status_code'] = resp.statusCode;
      }
      return decoded;
    } catch (e) {
      return {'status': 'error', 'mensaje': e.toString()};
    }
  }

  Future<dynamic> _ejecutarAccionOffline({
    required String tipoAccion,
    required Map<String, dynamic> payload,
    required Database db,
  }) async {
    final cleanPayload = Map<String, dynamic>.from(payload)..remove('uuid_offline');

    switch (tipoAccion) {
      case 'perfil_publico':
      case 'perfil_personales':
      case 'perfil_profesionales':
      case 'perfil_fiscales':
      case 'perfil_bancarios':
      case 'perfil_sedes':
      case 'perfil_biolink':
        return await ApiService.guardarPerfilMedico(cleanPayload);

      case 'subir_avatar_medico':
        final medicoId =
            int.tryParse((cleanPayload['medico_id'] ?? '0').toString()) ?? 0;
        final localPath = (cleanPayload['local_path'] ?? '').toString();
        final filename =
            (cleanPayload['filename'] ?? 'avatar_medico.jpg').toString();
        if (localPath.isEmpty) {
          return {'status': 'error', 'mensaje': 'Ruta local de avatar vacía'};
        }
        final archivo = File(localPath);
        if (!await archivo.exists()) {
          return {
            'status': 'error',
            'mensaje': 'El archivo local de avatar no existe en el dispositivo'
          };
        }
        final bytes = await archivo.readAsBytes();
        final resAvatar =
            await ApiService.subirAvatarMedico(medicoId, bytes, filename);
        if (resAvatar is Map &&
            resAvatar['status'] == 'success' &&
            resAvatar['avatar_url'] != null) {
          final cachePerfil =
              await OfflineDatabaseService.instance.obtenerPerfilCache(medicoId);
          if (cachePerfil is Map && cachePerfil['datos'] is Map) {
            final datos = Map<String, dynamic>.from(cachePerfil['datos'] as Map);
            datos['avatar_url'] = resAvatar['avatar_url'].toString();
            await OfflineDatabaseService.instance.guardarPerfilCache(
              usuarioId: medicoId,
              rol: 'medico',
              datos: datos,
              avatarLocalPath: localPath,
              pendienteSync: false,
            );
          }
        }
        return resAvatar;

      case 'subir_firma_medico':
        final medicoId =
            int.tryParse((cleanPayload['medico_id'] ?? '0').toString()) ?? 0;
        final localPath = (cleanPayload['local_path'] ?? '').toString();
        final filename =
            (cleanPayload['filename'] ?? 'firma_medico.png').toString();
        final archivo = File(localPath);
        if (!await archivo.exists()) {
          return {
            'status': 'error',
            'mensaje': 'El archivo local de firma no existe en el dispositivo'
          };
        }
        final reqFirma = http.MultipartRequest(
          'POST',
          Uri.parse('${ApiService.baseUrl}/medicos/firma'),
        );
        reqFirma.fields['medico_id'] = medicoId.toString();
        reqFirma.files.add(
          await http.MultipartFile.fromPath('firma', localPath, filename: filename),
        );
        final streamedFirma = await reqFirma.send();
        final respFirma = await http.Response.fromStream(streamedFirma);
        return jsonDecode(respFirma.body);

      case 'guardar_calendario_medico':
        return await ApiService.guardarCalendarioMedico(cleanPayload);

      case 'eliminar_calendario_medico':
        final calId = int.tryParse((cleanPayload['id'] ?? '0').toString()) ?? 0;
        final medId = int.tryParse((cleanPayload['medico_id'] ?? '0').toString()) ?? 0;
        return await ApiService.eliminarCalendarioMedico(calId, medId);

      case 'crear_asistente_medico':
        return await ApiService.crearAsistenteMedico(cleanPayload);

      case 'eliminar_asistente_medico':
        final userId = int.tryParse((cleanPayload['user_id'] ?? '0').toString()) ?? 0;
        final medId = int.tryParse((cleanPayload['medico_id'] ?? '0').toString()) ?? 0;
        return await ApiService.eliminarAsistenteMedico(userId, medId);

      case 'crear_paciente':
      case 'editar_paciente':
      case 'guardar_paciente':
        return await ApiService.crearPacienteMedico(cleanPayload);

      case 'crear_cita':
      case 'crear_cita_medico':
        return await ApiService.crearCitaMedico(cleanPayload);

      case 'actualizar_estado_cita':
        final citaId = int.tryParse(
              (cleanPayload['cita_id'] ?? cleanPayload['id'] ?? '0').toString(),
            ) ??
            0;
        final medId = int.tryParse((cleanPayload['medico_id'] ?? '0').toString()) ?? 0;
        final estadoCita =
            (cleanPayload['estado_cita'] ?? cleanPayload['estado'] ?? '').toString();
        final fechaCita = cleanPayload['fecha_cita']?.toString();
        final horaCita = cleanPayload['hora_cita']?.toString();
        return await ApiService.actualizarEstadoCitaMedico(
          citaId: citaId,
          medicoId: medId,
          estadoCita: estadoCita,
          fechaCita: fechaCita,
          horaCita: horaCita,
        );

      case 'guardar_bloqueo_calendario':
        return await ApiService.guardarBloqueoCalendarioMedico(cleanPayload);

      case 'actualizar_dia_calendario':
        return await ApiService.actualizarDiaCalendarioMedico(cleanPayload);

      case 'iniciar_atencion_cita':
        return await ApiService.iniciarAtencionCita(
          citaId: int.tryParse((cleanPayload['cita_id'] ?? '0').toString()) ?? 0,
          medicoId: int.tryParse((cleanPayload['medico_id'] ?? '0').toString()) ?? 0,
          pacienteId: int.tryParse((cleanPayload['paciente_id'] ?? '0').toString()) ?? 0,
        );

      case 'guardar_servicio':
      case 'guardar_servicio_medico':
        return await ApiService.guardarServicioMedico(cleanPayload);

      case 'cambiar_estado_servicio':
        return await ApiService.cambiarEstadoServicioMedico(
          int.tryParse((cleanPayload['id'] ?? '0').toString()) ?? 0,
          int.tryParse((cleanPayload['medico_id'] ?? '0').toString()) ?? 0,
          (cleanPayload['estado'] ?? 'activo').toString(),
        );

      case 'eliminar_servicio':
      case 'eliminar_servicio_medico':
        return await ApiService.eliminarServicioMedico(
          int.tryParse((cleanPayload['id'] ?? '0').toString()) ?? 0,
          int.tryParse((cleanPayload['medico_id'] ?? '0').toString()) ?? 0,
        );

      case 'registrar_movimiento_financiero':
      case 'guardar_presupuesto':
        return await ApiService.registrarMovimientoFinanciero(cleanPayload);

      case 'registrar_egreso':
        final respEgreso = await http.post(
          Uri.parse('${ApiService.baseUrl}/finanzas/egreso'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(cleanPayload),
        );
        return jsonDecode(respEgreso.body);

      case 'eliminar_egresos':
        final respDelEgresos = await http.post(
          Uri.parse('${ApiService.baseUrl}/finanzas/eliminar-egresos'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(cleanPayload),
        );
        return jsonDecode(respDelEgresos.body);

      case 'registrar_cuenta_por_pagar':
        try {
          final respCxp = await http.post(
            Uri.parse('${ApiService.baseUrl}/finanzas/cuentas-por-pagar'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(cleanPayload),
          );
          if (respCxp.statusCode == 200) {
            final decoded = jsonDecode(respCxp.body);
            if (decoded is Map &&
                (decoded['status'] == 'success' || decoded['ok'] == true)) {
              return decoded;
            }
          }
        } catch (_) {}
        return await ApiService.registrarMovimientoFinanciero({
          'medico_id': cleanPayload['medico_id'],
          'concepto':
              '[CXP] ${cleanPayload['proveedor'] ?? ''} - ${cleanPayload['descripcion'] ?? ''} (Vence: ${cleanPayload['fecha_vencimiento'] ?? ''})',
          'debe': 0.0,
          'haber': 0.0,
          'debe_bs': 0.0,
          'haber_bs': 0.0,
          'monto_total_usd': cleanPayload['monto_total_usd'] ?? 0.0,
          'saldo_pendiente_usd': cleanPayload['saldo_pendiente_usd'] ?? 0.0,
          'fecha': cleanPayload['fecha_credito'],
          'fecha_vencimiento': cleanPayload['fecha_vencimiento'],
          if (cleanPayload['client_uuid'] != null)
            'client_uuid': cleanPayload['client_uuid'],
        });

      case 'registrar_abono_cxc':
        return await ApiService.registrarAbonoCuentaPorCobrar(cleanPayload);

      case 'guardar_tasa_bcv':
        final tasa =
            double.tryParse((cleanPayload['tasa_usd'] ?? '0').toString()) ?? 0.0;
        return await ApiService.guardarTasaBcvManual(tasa);

      case 'subir_examen_archivo':
        final rutas = cleanPayload['rutas_locales'] is List
            ? List<dynamic>.from(cleanPayload['rutas_locales'] as List)
            : <dynamic>[];
        if (rutas.isEmpty) {
          return {'status': 'error', 'mensaje': 'Sin archivos locales para subir'};
        }
        final reqEx = http.MultipartRequest(
          'POST',
          Uri.parse('${ApiService.baseUrl}/archivo/examenes'),
        );
        reqEx.fields['medico_id'] = (cleanPayload['medico_id'] ?? '0').toString();
        reqEx.fields['paciente_id'] =
            (cleanPayload['paciente_id'] ?? '0').toString();
        if (cleanPayload['historia_id'] != null) {
          reqEx.fields['historia_id'] = cleanPayload['historia_id'].toString();
        }
        reqEx.fields['tipo_examen'] =
            (cleanPayload['tipo_examen'] ?? 'Estudio / Examen').toString();
        reqEx.fields['estatus'] =
            (cleanPayload['estatus'] ?? 'Realizado / Completado').toString();
        reqEx.fields['observaciones'] =
            (cleanPayload['observaciones'] ?? '').toString();
        if (cleanPayload['client_uuid'] != null) {
          reqEx.fields['client_uuid'] = cleanPayload['client_uuid'].toString();
        }
        for (final rutaRaw in rutas) {
          final f = File(rutaRaw.toString());
          if (await f.exists()) {
            reqEx.files.add(
              await http.MultipartFile.fromPath('archivos[]', f.path),
            );
          }
        }
        final streamedEx = await reqEx.send();
        final respEx = await http.Response.fromStream(streamedEx);
        return jsonDecode(respEx.body);

      case 'eliminar_examen_archivo':
        final exId = int.tryParse((cleanPayload['examen_id'] ?? '0').toString()) ?? 0;
        final medId = int.tryParse((cleanPayload['medico_id'] ?? '0').toString()) ?? 0;
        final uri = Uri.parse(
            '${ApiService.baseUrl}/archivo/examenes/$exId?medico_id=$medId');
        final resp = await http.delete(uri, headers: {'Accept': 'application/json'});
        return jsonDecode(resp.body);

      case 'guardar_perfil_paciente':
        return await ApiService.guardarPerfilPaciente(cleanPayload);

      case 'agendar_cita_paciente':
        return await ApiService.agendarCitaPaciente(cleanPayload);

      case 'modificar_cita_paciente':
        return await ApiService.modificarCitaPaciente(cleanPayload);

      case 'cancelar_cita_paciente':
        return await ApiService.cancelarCitaPaciente(
          int.tryParse(
                  (cleanPayload['cita_id'] ?? cleanPayload['id'] ?? '0').toString()) ??
              0,
          int.tryParse((cleanPayload['paciente_id'] ?? '0').toString()) ?? 0,
        );

      default:
        return {
          'status': 'error',
          'mensaje': 'Tipo de acción offline no soportado: $tipoAccion',
        };
    }
  }

  Future<void> _subirAdjuntosPendientesDeHistoria({
    required Database db,
    required Map<String, Object?> filaHistoria,
    required String uuidHistoriaLocal,
    required int historiaIdServidor,
    required int pacienteId,
    required int medicoId,
  }) async {
    if (historiaIdServidor <= 0) return;

    final List<Map<String, dynamic>> archivosParaSubir = [];
    final Set<String> rutasAgregadas = {};

    try {
      final adjuntosTabla = await db.query(
        'archivos_locales',
        where: 'entidad_local_id = ? AND sincronizado = 0',
        whereArgs: [uuidHistoriaLocal],
      );
      for (final adj in adjuntosTabla) {
        final ruta = (adj['ruta_local'] ?? '').toString();
        if (ruta.isEmpty || rutasAgregadas.contains(ruta)) continue;
        final file = File(ruta);
        if (!await file.exists()) continue;
        rutasAgregadas.add(ruta);
        archivosParaSubir.add({
          'name': (adj['nombre_archivo'] ?? 'adjunto.jpg').toString(),
          'bytes': await file.readAsBytes(),
        });
      }
    } catch (_) {}

    for (final col in ['archivos_locales_json', 'audios_locales_json']) {
      try {
        final rawJson = (filaHistoria[col] ?? '[]').toString();
        final decoded = jsonDecode(rawJson);
        if (decoded is List) {
          for (final item in decoded) {
            final ruta = item is Map
                ? (item['ruta_local'] ?? item['path'] ?? '').toString()
                : item.toString();
            if (ruta.isEmpty || rutasAgregadas.contains(ruta)) continue;
            final file = File(ruta);
            if (!await file.exists()) continue;
            rutasAgregadas.add(ruta);
            final nombre = item is Map && item['nombre'] != null
                ? item['nombre'].toString()
                : file.uri.pathSegments.last;
            archivosParaSubir.add({
              'name': nombre,
              'bytes': await file.readAsBytes(),
            });
          }
        }
      } catch (_) {}
    }

    if (archivosParaSubir.isEmpty) return;

    final req = http.MultipartRequest(
      'POST',
      Uri.parse('${ApiService.baseUrl}/archivo/examenes'),
    );
    req.fields['medico_id'] = medicoId.toString();
    req.fields['paciente_id'] = pacienteId.toString();
    req.fields['historia_id'] = historiaIdServidor.toString();
    req.fields['tipo_examen'] = 'Adjunto Clínico Offline';
    req.fields['estatus'] = 'Realizado / Completado';
    req.fields['observaciones'] = 'Sincronizado automáticamente desde modo offline';

    for (final item in archivosParaSubir) {
      if (item['bytes'] is List<int>) {
        req.files.add(
          http.MultipartFile.fromBytes(
            'archivos[]',
            item['bytes'] as List<int>,
            filename: (item['name'] ?? 'adjunto.jpg').toString(),
          ),
        );
      }
    }

    final streamed = await req.send();
    final resp = await http.Response.fromStream(streamed);
    final res = jsonDecode(resp.body);

    if (res is Map && res['status'] == 'success') {
      try {
        await db.update(
          'archivos_locales',
          {'sincronizado': 1},
          where: 'entidad_local_id = ?',
          whereArgs: [uuidHistoriaLocal],
        );
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _timerPeriodico?.cancel();
    ConnectivityService.instance.removeListener(_onConnectivityChanged);
    super.dispose();
  }
}