import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/auth_repository.dart';
import '../servicios/imagenes.dart';
import 'cabina_dialogo.dart';
import 'cabinas.dart';

/// Cabinas del spa. Todos las consultan; solo el administrador las crea y edita.
class CabinasPage extends ConsumerStatefulWidget {
  const CabinasPage({super.key});

  @override
  ConsumerState<CabinasPage> createState() => _CabinasPageState();
}

class _CabinasPageState extends ConsumerState<CabinasPage> {
  bool _verInactivas = false;

  Future<void> _editar(Cabina? existente) async {
    final nueva = await pedirCabina(context, existente: existente);
    if (nueva == null || !mounted) return;
    try {
      await ref.read(cabinasProvider.notifier).guardar(nueva);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('"${nueva.nombre}" guardada')));
    } on CabinaDuplicada catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final esAdmin = ref.watch(sesionProvider)?.esAdministrador ?? false;
    final cabinas = ref.watch(cabinasProvider);
    final fotos = ref.watch(fotosDisponiblesProvider).value ?? const <String>{};

    return Scaffold(
      floatingActionButton: esAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _editar(null),
              icon: const Icon(Icons.add),
              label: const Text('Nueva cabina'),
            )
          : null,
      body: cabinas.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            Center(child: Text('No se pudieron cargar las cabinas: $e')),
        data: (todas) {
          final visibles = [
            for (final c in todas)
              if (_verInactivas || c.activa) c,
          ];
          final sinFoto = todas
              .where(
                (c) =>
                    c.activa &&
                    rutaFoto(fotos, CarpetaFotos.cabinas, c.nombre) == null,
              )
              .length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Text('Cabinas', style: context.sectionTitle),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilterChip(
                    label: const Text('Ver inactivas'),
                    selected: _verInactivas,
                    onSelected: (v) => setState(() => _verInactivas = v),
                  ),
                ],
              ),
              if (sinFoto > 0) ...[
                const SizedBox(height: 8),
                Text(
                  '$sinFoto cabina${sinFoto == 1 ? '' : 's'} sin foto (pendiente).',
                  style: context.metaStyle,
                ),
              ],
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, c) {
                  final cols = c.maxWidth >= 1000
                      ? 4
                      : (c.maxWidth >= 640 ? 2 : 1);
                  const hueco = 12.0;
                  final ancho = (c.maxWidth - hueco * (cols - 1)) / cols;
                  return Wrap(
                    spacing: hueco,
                    runSpacing: hueco,
                    children: [
                      for (final cab in visibles)
                        SizedBox(
                          width: ancho,
                          child: _TarjetaCabina(
                            cabina: cab,
                            foto: rutaFoto(
                              fotos,
                              CarpetaFotos.cabinas,
                              cab.nombre,
                            ),
                            mostrarPista: esAdmin,
                            onTap: esAdmin ? () => _editar(cab) : null,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TarjetaCabina extends StatelessWidget {
  const _TarjetaCabina({
    required this.cabina,
    required this.foto,
    required this.mostrarPista,
    this.onTap,
  });

  final Cabina cabina;
  final String? foto;
  final bool mostrarPista;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: cabina.activa ? 1 : 0.55,
      child: AppCard(
        onTap: onTap,
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FotoOMarcador(
              ruta: foto,
              icono: Icons.meeting_room_outlined,
              pista: mostrarPista ? nombreArchivoFoto(cabina.nombre) : null,
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cabina.nombre,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (cabina.notas.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(cabina.notas, style: context.metaStyle),
                  ],
                  if (!cabina.activa) ...[
                    const SizedBox(height: 8),
                    const Chip(
                      avatar: Icon(Icons.visibility_off_outlined, size: 16),
                      label: Text('Inactiva', style: TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
