import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class OfflineDatabaseService {
  OfflineDatabaseService._();
  static final OfflineDatabaseService instance = OfflineDatabaseService._();

  Database? _db;

  Future get database async {
    if (kIsWeb) return null;
    if (_db != null) return _db!;
    _db = await _initDB();
    return _db!;
  }

  Future<void> _crearTablaArchivosLocales(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS archivos_locales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entidad_local_id TEXT NOT NULL,
        tipo_archivo TEXT NOT NULL DEFAULT 'imagen',
        nombre_archivo TEXT NOT NULL,
        ruta_local TEXT NOT NULL,
        sincronizado INTEGER NOT NULL DEFAULT 0,
        fecha_creacion TEXT NOT NULL
      )
    ''');
  }

  Future _initDB() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'ginevapp_offline_v1.db');

    return await openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        // 1. Caché de perfil multi-usuario (médico, asistente, paciente)
        await db.execute('''
          CREATE TABLE cache_perfil (
            usuario_id INTEGER PRIMARY KEY,
            rol TEXT NOT NULL,
            datos_json TEXT NOT NULL,
            avatar_local_path TEXT,
            firma_local_path TEXT,
            pendiente_sync INTEGER DEFAULT 0,
            ultima_actualizacion TEXT NOT NULL
          )
        ''');

        // 2. Snapshot del Home del médico hasta su última conexión
        await db.execute('''
          CREATE TABLE cache_home_medico (
            medico_id INTEGER PRIMARY KEY,
            datos_json TEXT NOT NULL,
            ultima_actualizacion TEXT NOT NULL
          )
        ''');

        // 3. Caché de citas (médico y paciente)
        await db.execute('''
          CREATE TABLE cache_citas (
            clave TEXT PRIMARY KEY,
            usuario_id INTEGER NOT NULL,
            rol TEXT NOT NULL,
            datos_json TEXT NOT NULL,
            ultima_actualizacion TEXT NOT NULL
          )
        ''');

        // 4. Cola de historias clínicas del día (con estatus y TTL de 24h)
        await db.execute('''
          CREATE TABLE cola_historias_dia (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            uuid_local TEXT UNIQUE NOT NULL,
            medico_id INTEGER NOT NULL,
            paciente_id INTEGER NOT NULL,
            paciente_nombre TEXT,
            cita_id INTEGER,
            payload_json TEXT NOT NULL,
            archivos_locales_json TEXT,
            audios_locales_json TEXT,
            estatus TEXT NOT NULL DEFAULT 'pendiente_sync',
            mensaje_error TEXT,
            fecha_creacion TEXT NOT NULL,
            fecha_sincronizacion TEXT
          )
        ''');

        // 5. Caché estructurada del portal del paciente
        await db.execute('''
          CREATE TABLE cache_paciente_datos (
            clave TEXT PRIMARY KEY,
            paciente_id INTEGER NOT NULL,
            categoria TEXT NOT NULL,
            datos_json TEXT NOT NULL,
            ultima_actualizacion TEXT NOT NULL
          )
        ''');

        // 6. Índice de PDFs e imágenes físicos almacenados en el teléfono
        await db.execute('''
          CREATE TABLE cache_archivos_paciente (
            url_remota TEXT PRIMARY KEY,
            paciente_id INTEGER NOT NULL,
            tipo_documento TEXT NOT NULL,
            referencia_id TEXT,
            nombre_archivo TEXT NOT NULL,
            ruta_local TEXT NOT NULL,
            estatus_descarga TEXT NOT NULL DEFAULT 'descargado',
            fecha_descarga TEXT NOT NULL
          )
        ''');

        // 7. Cola general para cambios menores offline (perfil, citas, finanzas, etc.)
        await db.execute('''
          CREATE TABLE cola_acciones_offline (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            uuid_local TEXT UNIQUE NOT NULL,
            tipo_accion TEXT NOT NULL,
            endpoint TEXT NOT NULL,
            metodo TEXT NOT NULL DEFAULT 'POST',
            payload_json TEXT NOT NULL,
            estatus TEXT NOT NULL DEFAULT 'pendiente_sync',
            mensaje_error TEXT,
            fecha_creacion TEXT NOT NULL,
            fecha_sincronizacion TEXT
          )
        ''');

        // 8. Tabla de adjuntos locales pendientes por subir en historias/exámenes
        await _crearTablaArchivosLocales(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _crearTablaArchivosLocales(db);
        }
      },
    );
  }

  Future inicializar() async {
    if (kIsWeb) return;
    await database;
    await purgarHistoriasSincronizadas24h();
  }

  Future guardarPerfilCache({
    required int usuarioId,
    required String rol,
    required Map datos,
    String? avatarLocalPath,
    String? firmaLocalPath,
    bool pendienteSync = false,
  }) async {
    final db = await database as Database?;
    if (db == null) return;

    await db.insert(
      'cache_perfil',
      {
        'usuario_id': usuarioId,
        'rol': rol,
        'datos_json': jsonEncode(datos),
        'avatar_local_path': avatarLocalPath,
        'firma_local_path': firmaLocalPath,
        'pendiente_sync': pendienteSync ? 1 : 0,
        'ultima_actualizacion': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future obtenerPerfilCache(int usuarioId) async {
    final db = await database as Database?;
    if (db == null) return null;

    final rows = await db.query(
      'cache_perfil',
      where: 'usuario_id = ?',
      whereArgs: [usuarioId],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final row = rows.first;
    return {
      'datos': Map.from(jsonDecode(row['datos_json'].toString())),
      'avatar_local_path': row['avatar_local_path'],
      'firma_local_path': row['firma_local_path'],
      'pendiente_sync': (row['pendiente_sync'] as int) == 1,
      'ultima_actualizacion': row['ultima_actualizacion'],
    };
  }

  Future guardarSnapshotGenerico({
    required String tabla,
    required Map registro,
  }) async {
    final db = await database as Database?;
    if (db == null) return;
    await db.insert(
      tabla,
      Map<String, Object?>.from(registro),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future obtenerSnapshotPorClave({
    required String tabla,
    required String columnaClave,
    required dynamic valorClave,
  }) async {
    final db = await database as Database?;
    if (db == null) return null;
    final rows = await db.query(
      tabla,
      where: '$columnaClave = ?',
      whereArgs: [valorClave],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Map.from(rows.first);
  }

  Future registrarArchivoLocalPendiente({
    required String entidadLocalId,
    required String nombreArchivo,
    required String rutaLocal,
    String tipoArchivo = 'imagen',
  }) async {
    final db = await database as Database?;
    if (db == null) return;
    await db.insert(
      'archivos_locales',
      {
        'entidad_local_id': entidadLocalId,
        'tipo_archivo': tipoArchivo,
        'nombre_archivo': nombreArchivo,
        'ruta_local': rutaLocal,
        'sincronizado': 0,
        'fecha_creacion': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future purgarHistoriasSincronizadas24h() async {
    final db = await database as Database?;
    if (db == null) return 0;

    final limite = DateTime.now().subtract(const Duration(hours: 24)).toIso8601String();
    return await db.delete(
      'cola_historias_dia',
      where: "estatus = 'sincronizado' AND fecha_sincronizacion IS NOT NULL AND fecha_sincronizacion <= ?",
      whereArgs: [limite],
    );
  }

  Future limpiarTodoAlCerrarSesion() async {
    final db = await database as Database?;
    if (db == null) return;
    await db.delete('cache_perfil');
    await db.delete('cache_home_medico');
    await db.delete('cache_citas');
    await db.delete('cache_paciente_datos');
    await db.delete('cache_archivos_paciente');
  }
}