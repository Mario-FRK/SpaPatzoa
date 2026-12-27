import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../datos.dart';

/// Envuelve cada pantalla con sesión: mientras no haya datos confiables NO se dibuja la pantalla,
/// porque un tablero en ceros por falta de internet se lee como "hoy no hay citas".
class EstadoDatos extends ConsumerWidget {
  const EstadoDatos({super.key, required this.sinConexion, required this.onReintentar, required this.child});

  /// El último refresco falló: lo que se ve sirve, pero puede estar atrasado.
  final bool sinConexion;
  final VoidCallback onReintentar;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final datos = vigilarDatos(ref);
    final cargando = datos.any((d) => d.isLoading);

    if (datos.any((d) => d.hasError)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 48),
              const SizedBox(height: 12),
              const Text('No se pudo cargar la información. Revisa tu internet.', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                // Siempre activo: Riverpod reintenta solo un rato y no conviene dejar el botón muerto mientras tanto.
                onPressed: () => recargarDatos(ref.invalidate),
                icon: const Icon(Icons.refresh),
                label: Text(cargando ? 'Reintentando…' : 'Reintentar'),
              ),
            ],
          ),
        ),
      );
    }
    if (cargando) return const Center(child: CircularProgressIndicator());

    return Column(
      children: [
        if (sinConexion)
          MaterialBanner(
            leading: const Icon(Icons.cloud_off_outlined),
            content: const Text('Sin conexión: lo que ves puede estar atrasado.'),
            actions: [TextButton(onPressed: onReintentar, child: const Text('Reintentar'))],
          ),
        Expanded(child: child),
      ],
    );
  }
}
