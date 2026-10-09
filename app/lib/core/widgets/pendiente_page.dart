import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Marcador de los módulos que aún no se construyen. Existe para que el menú y los permisos
/// por rol se puedan probar completos desde ahora; cada uno se reemplaza por su pantalla real.
class PendientePage extends StatelessWidget {
  const PendientePage({super.key, required this.titulo, required this.icono});

  final String titulo;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icono,
            size: 48,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(titulo, style: context.sectionTitle),
          const SizedBox(height: 4),
          Text(
            'Este módulo se construye en un paso próximo.',
            style: context.metaStyle,
          ),
        ],
      ),
    );
  }
}
