import 'package:flutter/material.dart';
import '../../core/web_utils.dart';

class VisorDocumentoPdf {
  /// Abre un documento PDF o archivo adjunto en el navegador o visor externo del dispositivo.
  static Future<void> abrirDocumento(
    BuildContext context,
    String url, {
    String? nombreDescarga,
  }) async {
    final limpio = url.trim();
    if (limpio.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('El documento aún no está disponible para descarga.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    await abrirUrlExterna(limpio);
  }
}