import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'offline_database_service.dart';

class LocalFileStorageService {
  LocalFileStorageService._();
  static final LocalFileStorageService instance = LocalFileStorageService._();

  Future<Directory?> _obtenerDirectorioPaciente(int pacienteId, String subcarpeta) async {
    if (kIsWeb) return null;
    final baseDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(baseDir.path, 'ginevapp_offline', 'paciente_$pacienteId', subcarpeta));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _extraerExtensionSegura(String url, String? contentType) {
    final uri = Uri.tryParse(url);
    final pathSegment = uri?.path ?? url;
    final ext = p.extension(pathSegment).toLowerCase();
    if (ext.isNotEmpty && ext.length <= 5) return ext;

    final ct = (contentType ?? '').toLowerCase();
    if (ct.contains('pdf')) return '.pdf';
    if (ct.contains('png')) return '.png';
    if (ct.contains('jpeg') || ct.contains('jpg')) return '.jpg';
    if (ct.contains('webp')) return '.webp';
    if (ct.contains('html')) return '.html';
    return '.pdf';
  }

  /// Verifica si el archivo ya está guardado físicamente en el teléfono
  Future<String?> obtenerRutaLocalSiExiste(String urlRemota) async {
    if (kIsWeb || urlRemota.trim().isEmpty) return null;
    final db = await OfflineDatabaseService.instance.database;
    if (db == null) return null;

    final rows = await db.query(
      'cache_archivos_paciente',
      where: 'url_remota = ?',
      whereArgs: [urlRemota.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final ruta = rows.first['ruta_local'] as String? ?? '';
    if (ruta.isNotEmpty && await File(ruta).exists()) {
      return ruta;
    }
    return null;
  }

  /// Descarga y almacena en el teléfono un PDF, imagen o informe
  Future<String?> descargarYGuardarArchivo({
    required int pacienteId,
    required String urlRemota,
    required String tipoDocumento, // 'informe' | 'examen' | 'factura' | 'archivo'
    String? referenciaId,
    Map<String, String>? headers,
  }) async {
    if (kIsWeb || urlRemota.trim().isEmpty) return null;

    final urlLimpia = urlRemota.trim();
    final yaExiste = await obtenerRutaLocalSiExiste(urlLimpia);
    if (yaExiste != null) return yaExiste;

    try {
      final response = await http
          .get(Uri.parse(urlLimpia), headers: headers)
          .timeout(const Duration(seconds: 20));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final dir = await _obtenerDirectorioPaciente(pacienteId, '${tipoDocumento}s');
      if (dir == null) return null;

      final ext = _extraerExtensionSegura(urlLimpia, response.headers['content-type']);
      final hashNombre = urlLimpia.hashCode.abs().toString();
      final nombreArchivo = '${tipoDocumento}_${referenciaId ?? hashNombre}_$hashNombre$ext';
      final archivoLocal = File(p.join(dir.path, nombreArchivo));

      await archivoLocal.writeAsBytes(response.bodyBytes, flush: true);

      final db = await OfflineDatabaseService.instance.database;
      if (db != null) {
        await db.insert(
          'cache_archivos_paciente',
          {
            'url_remota': urlLimpia,
            'paciente_id': pacienteId,
            'tipo_documento': tipoDocumento,
            'referencia_id': referenciaId ?? '',
            'nombre_archivo': nombreArchivo,
            'ruta_local': archivoLocal.path,
            'estatus_descarga': 'descargado',
            'fecha_descarga': DateTime.now().toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      return archivoLocal.path;
    } catch (_) {
      return null;
    }
  }

  /// Abre el archivo directamente desde el teléfono (funciona 100% offline)
  Future<bool> abrirArchivoLocal(String rutaLocal) async {
    if (kIsWeb || rutaLocal.isEmpty) return false;
    final file = File(rutaLocal);
    if (!await file.exists()) return false;
    final result = await OpenFilex.open(rutaLocal);
    return result.type == ResultType.done;
  }

  /// Borra archivos físicos al cerrar sesión
  Future<void> eliminarArchivosAlCerrarSesion() async {
    if (kIsWeb) return;
    final baseDir = await getApplicationDocumentsDirectory();
    final rootDir = Directory(p.join(baseDir.path, 'ginevapp_offline'));
    if (await rootDir.exists()) {
      await rootDir.delete(recursive: true);
    }
  }
}
