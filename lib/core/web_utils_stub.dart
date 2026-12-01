import 'dart:typed_data';
import 'package:url_launcher/url_launcher.dart';

/// En móvil abre la URL externa con el navegador / visor PDF del teléfono.
Future<void> abrirUrlExterna(String url, {String target = '_blank'}) async {
  final uri = Uri.tryParse(url);
  if (uri != null) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// Descarga un archivo binario en Web (en móvil puede conectarse a share_plus / path_provider si se requiere).
Future<void> descargarBytesArchivo(
  Uint8List bytes,
  String nombreArchivo, {
  String mimeType = 'application/octet-stream',
}) async {
  // En Android/iOS evita el fallo de compilación de dart:html / dart:js_interop
}

/// Descarga un texto o CSV en Web.
Future<void> descargarTextoArchivo(
  String contenido,
  String nombreArchivo, {
  String mimeType = 'text/csv;charset=utf-8;',
}) async {
  // En Android/iOS evita el fallo de compilación de dart:html / dart:js_interop
}