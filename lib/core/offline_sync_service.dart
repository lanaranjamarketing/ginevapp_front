import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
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

  final Map _mapaPacientesReconciliados = {};

  bool get sincronizando => _sincronizando;
  int get pendientesCount => _pendientesCount;
  int get erroresCount => _erroresCount;
  int get conflictosCount => _conflictosCount;
  String? get ultimaSincronizacionIso => _ultimaSincronizacionIso;
  String? get ultimoMensajeError => _ultimoMensajeError;
  bool get tienePendientes =>
      _pendientesCount > 0 || _erroresCount > 0 || _conflictosCount > 0;

  Future inicializar() => init();

  Future init() async {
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

  Future actualizarContadorPendientes() async {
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

  Future encolarOperacion({
    required String tipoAccion,
    required Map payload,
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

  Future encolarHistoriaClinicaOffline({
    required int medicoId,
    required int pacienteId,
    String? pacienteNombre,
    int? citaId,
    Map? datos,
    Map? payload,
    List? archivosExamenes,
    List? archivosLocales,
    dynamic audiosLocales,
  }) async {
    if (kIsWeb) return null;
    final db = await OfflineDatabaseService.instance.database as Database?;
    if (db == null) return null;

    final baseDatos = Map<String, dynamic>.from(
      datos ?? payload ?? {},
    );

    final medPayload = int.tryParse((baseDatos['medico_id'] ?? '0').toString()) ?? 0;
    if (medPayload <= 0 && medicoId > 0) {
      baseDatos['medico_id'] = medicoId;
    }

    final pacPayload = int.tryParse((baseDatos['paciente_id'] ?? '0').toString()) ?? 0;
    if (pacPayload == 0 && pacienteId != 0) {
      baseDatos['paciente_id'] = pacienteId;
    }

    if (citaId != null && citaId > 0 && (baseDatos['cita_id'] == null)) {
      baseDatos['cita_id'] = citaId;
    }

    final uuidLocal =
        'hist_${medicoId}_${pacienteId}_${DateTime.now().microsecondsSinceEpoch}';
    baseDatos['client_uuid'] = uuidLocal;
    baseDatos['uuid_offline'] = uuidLocal;

    final archivosGuardados = [];
    final fuenteArchivos = archivosExamenes ?? archivosLocales ?? const [];
    if (fuenteArchivos.isNotEmpty) {
      final baseDir = await getApplicationDocumentsDirectory();
      final adjuntosDir = Directory(
        p.join(baseDir.path, 'ginevapp_offline', 'cola_historias', uuidLocal),
      );
      if (!await adjuntosDir.exists()) {
        await adjuntosDir.create(recursive: true);
      }

      for (final item in fuenteArchivos) {
        if (item is Map) {
          final int index = int.tryParse((item['index'] ?? '0').toString()) ?? 0;
          final String filename =
              (item['filename'] ?? 'examen_$index.pdf').toString();
          final existingPath =
              (item['local_path'] ?? item['path'] ?? '').toString();

          if (existingPath.isNotEmpty && await File(existingPath).exists()) {
            archivosGuardados.add({
              'index': index,
              'filename': filename,
              'local_path': existingPath,
            });
            continue;
          }

          Uint8List? bytes;
          final rawBytes = item['bytes'];
          if (rawBytes is Uint8List) {
            bytes = rawBytes;
          } else if (rawBytes is List) {
            bytes = Uint8List.fromList(rawBytes.cast<int>());
          } else if (item['base64'] is String &&
              (item['base64'] as String).isNotEmpty) {
            try {
              bytes = base64Decode(item['base64'] as String);
            } catch (_) {}
          }

          if (bytes != null && bytes.isNotEmpty) {
            final archivoFisico =
                File(p.join(adjuntosDir.path, '${index}_$filename'));
            await archivoFisico.writeAsBytes(bytes, flush: true);
            archivosGuardados.add({
              'index': index,
              'filename': filename,
              'local_path': archivoFisico.path,
            });
          }
        }
      }
    }

    final dynamic audiosNormalizados = audiosLocales is Map
        ? Map<String, dynamic>.from(audiosLocales)
        : (audiosLocales is List ? List.from(audiosLocales) : {});

    await db.insert(
      'cola_historias_dia',
      {
        'uuid_local': uuidLocal,
        'medico_id': medicoId,
        'paciente_id': pacienteId,
        'paciente_nombre':
            pacienteNombre ?? baseDatos['paciente_nombre'] ?? '',
        'cita_id': citaId,
        'payload_json': jsonEncode(baseDatos),
        'archivos_locales_json': jsonEncode(archivosGuardados),
        'audios_locales_json': jsonEncode(audiosNormalizados),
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
      return int.tryParse(_mapaPacientesReconciliados[id].toString()) ?? id;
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

  Map _parsearMapaAudiosLocales(String rawJson) {
    final salida = {};
    if (rawJson.trim().isEmpty) return salida;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map) {
        decoded.forEach((key, value) {
          final k = key.toString().trim();
          final v = value is Map
              ? (value['local_path'] ?? value['path'] ?? '').toString().trim()
              : (value ?? '').toString().trim();
          if (k.isNotEmpty && v.isNotEmpty) {
            salida[k] = v;
          }
        });
      } else if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            final k = (item['field_key'] ?? item['campo'] ?? item['key'] ?? '')
                .toString()
                .trim();
            final v = (item['local_path'] ?? item['path'] ?? '')
                .toString()
                .trim();
            if (k.isNotEmpty && v.isNotEmpty) {
              salida[k] = v;
            }
          }
        }
      }
    } catch (_) {}
    return salida;
  }

  void _inyectarTextoTranscritoEnPayload(
    Map payload,
    String fieldKey,
    String textoTranscrito,
  ) {
    final limpio = textoTranscrito.trim();
    if (limpio.isEmpty) return;

    final matchExamen =
        RegExp(r'^examenes\.(\d+)\.observaciones$').firstMatch(fieldKey);
    if (matchExamen != null) {
      final idx = int.tryParse(matchExamen.group(1) ?? '-1') ?? -1;
      if (idx >= 0 &&
          payload['examenes'] is List &&
          idx < (payload['examenes'] as List).length) {
        final listaEx = payload['examenes'] as List;
        if (listaEx[idx] is Map) {
          final exMap = Map<String, dynamic>.from(listaEx[idx] as Map);
          final actual = (exMap['observaciones'] ?? '').toString().trim();
          exMap['observaciones'] =
              actual.isEmpty ? limpio : '$actual\n$limpio';
          listaEx[idx] = exMap;
        }
      }
      return;
    }

    final actual = (payload[fieldKey] ?? '').toString().trim();
    payload[fieldKey] = actual.isEmpty ? limpio : '$actual\n$limpio';

    final keyLower = fieldKey.toLowerCase();
    if (keyLower != 'diagnostico' &&
        (keyLower.contains('diagnostico') || keyLower.contains('diagnóstico'))) {
      final diagActual = (payload['diagnostico'] ?? '').toString().trim();
      payload['diagnostico'] =
          diagActual.isEmpty ? limpio : '$diagActual\n$limpio';
    }
  }

  Future _procesarAudiosDeHistoria({
    required Database db,
    required int idLocal,
    required String rawAudiosJson,
    required Map payload,
  }) async {
    final mapaAudios = _parsearMapaAudiosLocales(rawAudiosJson);
    if (mapaAudios.isEmpty) {
      return {'ok': true, 'error': null, 'audiosPurgar': []};
    }

    final audiosPendientes = Map<String, dynamic>.from(mapaAudios);
    final audiosPurgar = [];

    for (final entry in mapaAudios.entries) {
      final fieldKey = entry.key.toString();
      final audioPath = entry.value.toString();
      final audioFile = File(audioPath);

      if (!await audioFile.exists()) {
        audiosPendientes.remove(fieldKey);
        continue;
      }

      final resAudio = await ApiService.transcribirAudioOffline(audioFile);
      if (resAudio is Map && resAudio['status'] == 'success') {
        final texto = (resAudio['texto'] ?? resAudio['text'] ?? '')
            .toString()
            .trim();
        if (texto.isNotEmpty) {
          _inyectarTextoTranscritoEnPayload(payload, fieldKey, texto);
        }
        audiosPendientes.remove(fieldKey);
        audiosPurgar.add(audioPath);

        await db.update(
          'cola_historias_dia',
          {
            'payload_json': jsonEncode(payload),
            'audios_locales_json': jsonEncode(audiosPendientes),
          },
          where: 'id = ?',
          whereArgs: [idLocal],
        );
      } else {
        final msg = (resAudio is Map ? resAudio['mensaje'] : null)?.toString() ??
            'No se pudo transcribir el audio del campo $fieldKey';
        return {'ok': false, 'error': msg, 'audiosPurgar': audiosPurgar};
      }
    }

    return {'ok': true, 'error': null, 'audiosPurgar': audiosPurgar};
  }

  Future _cargarArchivosExamenesLocales(String rawArchivosJson) async {
    final archivosExamenes = [];
    if (rawArchivosJson.trim().isEmpty) return archivosExamenes;

    try {
      final decoded = jsonDecode(rawArchivosJson);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            final path =
                (item['local_path'] ?? item['path'] ?? '').toString().trim();
            if (path.isNotEmpty && await File(path).exists()) {
              final bytes = await File(path).readAsBytes();
              archivosExamenes.add({
                'index': int.tryParse((item['index'] ?? '0').toString()) ?? 0,
                'bytes': bytes,
                'filename': (item['filename'] ?? p.basename(path)).toString(),
              });
            }
          }
        }
      }
    } catch (_) {}

    return archivosExamenes;
  }

  Future sincronizarTodoPendiente({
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
    final Set medicosConPerfilSincronizado = {};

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
          final payload =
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
        final audiosRaw = (fila['audios_locales_json'] ?? '{}').toString();
        final archivosRaw = (fila['archivos_locales_json'] ?? '[]').toString();

        try {
          final decodedPayload =
              Map<String, dynamic>.from(jsonDecode(payloadRaw) as Map);

          final datosHistoria = decodedPayload['datos'] is Map
              ? Map<String, dynamic>.from(decodedPayload['datos'] as Map)
              : decodedPayload;

          datosHistoria['uuid_offline'] = uuidLocal;
          datosHistoria['client_uuid'] = datosHistoria['client_uuid'] ?? uuidLocal;

          final medFila = int.tryParse((fila['medico_id'] ?? '0').toString()) ?? 0;
          final medPayload =
              int.tryParse((datosHistoria['medico_id'] ?? '0').toString()) ?? 0;
          if (medPayload <= 0 && medFila > 0) {
            datosHistoria['medico_id'] = medFila;
          }

          final pacFila = int.tryParse((fila['paciente_id'] ?? '0').toString()) ?? 0;
          final pacPayload =
              int.tryParse((datosHistoria['paciente_id'] ?? '0').toString()) ?? 0;
          final pacReconciliado =
              _reconciliarPacienteId(pacPayload != 0 ? pacPayload : pacFila);
          if (pacReconciliado > 0) {
            datosHistoria['paciente_id'] = pacReconciliado;
          } else if (pacFila > 0) {
            datosHistoria['paciente_id'] = pacFila;
          }

          if (datosHistoria['cita_id'] == null && fila['cita_id'] != null) {
            datosHistoria['cita_id'] = fila['cita_id'];
          }

          // PASO A: Transcribir audios locales vía API e inyectarlos en datosHistoria
          final resAudios = await _procesarAudiosDeHistoria(
            db: db,
            idLocal: idLocal,
            rawAudiosJson: audiosRaw,
            payload: datosHistoria,
          ) as Map;

          if (resAudios['ok'] != true) {
            final errAudio = (resAudios['error'] ?? 'Error transcribiendo audio offline').toString();
            await db.update(
              'cola_historias_dia',
              {
                'estatus': 'error',
                'mensaje_error': errAudio,
              },
              where: 'id = ?',
              whereArgs: [idLocal],
            );
            _ultimoMensajeError = errAudio;
            fallidos++;
            continue;
          }

          // PASO B: Cargar adjuntos locales de exámenes y enviar historia completa
          final archivosExamenes =
              await _cargarArchivosExamenesLocales(archivosRaw) as List;

          final res = await ApiService.guardarHistoriaCompletaMedico(
            datos: datosHistoria,
            archivosExamenes: archivosExamenes,
          );

          if (res is Map && res['status'] == 'success') {
            final historiaIdServidor = int.tryParse(
                  (res['historia_id'] ?? res['id'] ?? '0').toString(),
                ) ??
                0;

            await db.update(
              'cola_historias_dia',
              {
                'estatus': 'sincronizado',
                'audios_locales_json': jsonEncode({}),
                'mensaje_error': null,
                'fecha_sincronizacion': DateTime.now().toIso8601String(),
              },
              where: 'id = ?',
              whereArgs: [idLocal],
            );

            // PASO C: Eliminar archivos .m4a temporales tras sincronizar exitosamente
            final listaPurgar = resAudios['audiosPurgar'] is List
                ? resAudios['audiosPurgar'] as List
                : const [];
            for (final rutaAudio in listaPurgar) {
              try {
                final fAudio = File(rutaAudio.toString());
                if (await fAudio.exists()) {
                  await fAudio.delete();
                }
              } catch (_) {}
            }

            try {
              final baseDir = await getApplicationDocumentsDirectory();
              final adjuntosDir = Directory(
                p.join(baseDir.path, 'ginevapp_offline', 'cola_historias', uuidLocal),
              );
              if (await adjuntosDir.exists()) {
                await adjuntosDir.delete(recursive: true);
              }
            } catch (_) {}

            await _subirAdjuntosPendientesDeHistoria(
              db: db,
              filaHistoria: fila,
              uuidHistoriaLocal: uuidLocal,
              historiaIdServidor: historiaIdServidor,
              pacienteId: pacReconciliado > 0 ? pacReconciliado : pacFila,
              medicoId: medFila > 0
                  ? medFila
                  : (int.tryParse((datosHistoria['medico_id'] ?? '0').toString()) ?? 0),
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

  Future obtenerDetalleColaPendiente() async {
    if (kIsWeb) return [];
    final db = await OfflineDatabaseService.instance.database as Database?;
    if (db == null) return [];

    final salida = [];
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

  Future descartarItemCola({
    required String tabla,
    required int id,
  }) async {
    if (kIsWeb) return;
    final db = await OfflineDatabaseService.instance.database as Database?;
    if (db == null) return;
    await db.delete(tabla, where: 'id = ?', whereArgs: [id]);
    await actualizarContadorPendientes();
  }

  Future _ejecutarAccionOffline({
    required String tipoAccion,
    required Map payload,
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
            ? List.from(cleanPayload['rutas_locales'] as List)
            : [];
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

  Future _subirAdjuntosPendientesDeHistoria({
    required Database db,
    required Map filaHistoria,
    required String uuidHistoriaLocal,
    required int historiaIdServidor,
    required int pacienteId,
    required int medicoId,
  }) async {
    if (historiaIdServidor <= 0) return;

    final archivosParaSubir = [];
    final Set rutasAgregadas = {};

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
      if (item['bytes'] is List) {
        req.files.add(
          http.MultipartFile.fromBytes(
            'archivos[]',
            (item['bytes'] as List).cast<int>(),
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