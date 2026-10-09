import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';

/// Carpetas de fotos dentro de `assets/`.
abstract class CarpetaFotos {
  static const servicios = 'assets/servicios';
  static const cabinas = 'assets/cabinas';
  static const masajistas = 'assets/masajistas';
}

const _extensiones = ['jpg', 'jpeg', 'png', 'webp'];

/// Ruta de la foto de algo (`assets/servicios/masaje-con-bambu.jpg`) si ya está en la carpeta, o null.
/// Se busca por nombre y no por una lista guardada: copiar el archivo basta para que aparezca.
/// [existentes] es el conjunto de archivos que la app trae empaquetados.
String? rutaFoto(Set<String> existentes, String carpeta, String nombre) {
  final base = '$carpeta/${slug(nombre)}';
  for (final ext in _extensiones) {
    if (existentes.contains('$base.$ext')) return '$base.$ext';
  }
  return null;
}

/// Nombre con el que hay que guardar la foto de algo, para mostrárselo a quien la va a copiar.
String nombreArchivoFoto(String nombre) => '${slug(nombre)}.jpg';

/// Archivos de imagen que trae la app. Las fotos son estáticas por ahora (demo); cuando
/// exista Supabase se subirán a Storage y este proveedor se reemplaza.
final fotosDisponiblesProvider = FutureProvider<Set<String>>((ref) async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  return manifest.listAssets().toSet();
});

/// Foto con proporción fija, o un recuadro de relleno si falta (pendiente). El relleno nunca
/// se ve roto: lleva el ícono de la categoría y, si [pista] viene, el nombre de archivo esperado.
class FotoOMarcador extends StatelessWidget {
  const FotoOMarcador({
    super.key,
    required this.ruta,
    required this.icono,
    this.pista,
    this.proporcion = 16 / 9,
  });

  final String? ruta;
  final IconData icono;

  /// Texto pequeño del relleno (nombre de archivo esperado); solo se pasa a quien puede agregar fotos.
  final String? pista;
  final double proporcion;

  @override
  Widget build(BuildContext context) {
    final marcador = Container(
      color: Tokens.accent.withValues(alpha: Tokens.fillAlpha),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icono,
            size: 36,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          if (pista != null) ...[
            const SizedBox(height: 4),
            Text('Foto pendiente', style: context.metaStyle),
            Text(pista!, style: context.metaStyle.copyWith(fontSize: 10)),
          ],
        ],
      ),
    );
    return AspectRatio(
      aspectRatio: proporcion,
      child: ruta == null
          ? marcador
          : Image.asset(
              ruta!,
              fit: BoxFit.cover,
              // Un archivo dañado o con extensión engañosa no debe dejar un recuadro rojo.
              errorBuilder: (_, _, _) => marcador,
              semanticLabel: 'Foto',
            ),
    );
  }
}

/// Foto redonda de una persona; si falta, sus iniciales. Una persona sin foto no debe verse "rota".
class AvatarOIniciales extends StatelessWidget {
  const AvatarOIniciales({
    super.key,
    required this.nombre,
    required this.ruta,
    this.radio = 28,
  });

  final String nombre;
  final String? ruta;
  final double radio;

  String get _iniciales {
    final partes = nombre
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (partes.isEmpty) return '?';
    return (partes.first[0] + (partes.length > 1 ? partes[1][0] : ''))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final relleno = CircleAvatar(
      radius: radio,
      backgroundColor: Tokens.accent.withValues(alpha: 0.25),
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      child: Text(
        _iniciales,
        style: TextStyle(fontSize: radio * 0.7, fontWeight: FontWeight.w700),
      ),
    );
    if (ruta == null) return relleno;
    return ClipOval(
      child: SizedBox(
        width: radio * 2,
        height: radio * 2,
        child: Image.asset(
          ruta!,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => relleno,
          semanticLabel: nombre,
        ),
      ),
    );
  }
}
