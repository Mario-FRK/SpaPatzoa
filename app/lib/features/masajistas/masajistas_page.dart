import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/auth_repository.dart';
import '../servicios/imagenes.dart';
import 'itinerario_dialogo.dart';
import 'personal.dart';
import 'personal_dialogo.dart';

/// Equipo que da los servicios (masajistas y temazcalero). Todos lo consultan; solo el
/// administrador lo edita. Esta gente no usa el sistema: aquí solo se les lleva el registro.
class MasajistasPage extends ConsumerStatefulWidget {
  const MasajistasPage({super.key});

  @override
  ConsumerState<MasajistasPage> createState() => _MasajistasPageState();
}

class _MasajistasPageState extends ConsumerState<MasajistasPage> {
  final _busqueda = TextEditingController();
  TipoPersonal? _tipo;
  bool _verInactivos = false;

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _editar(Personal? existente) async {
    final nueva = await pedirPersonal(context, existente: existente);
    if (nueva == null || !mounted) return;
    try {
      await ref.read(personalProvider.notifier).guardar(nueva);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('"${nueva.nombre}" guardado')));
    } on PersonalDuplicado catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final esAdmin = ref.watch(sesionProvider)?.esAdministrador ?? false;
    final personal = ref.watch(personalProvider);
    final fotos = ref.watch(fotosDisponiblesProvider).value ?? const <String>{};

    return Scaffold(
      floatingActionButton: esAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _editar(null),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Nueva persona'),
            )
          : null,
      body: personal.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('No se pudo cargar el equipo: $e')),
        data: (todos) {
          final q = sinAcentos(_busqueda.text.trim());
          final visibles = [
            for (final p in todos)
              if ((_verInactivos || p.activo) &&
                  (_tipo == null || p.tipo == _tipo) &&
                  (q.isEmpty || sinAcentos(p.nombre).contains(q)))
                p,
          ];
          final sinFoto = todos
              .where(
                (p) =>
                    p.activo &&
                    rutaFoto(fotos, CarpetaFotos.masajistas, p.nombre) == null,
              )
              .length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              AppTextField(
                label: 'Buscar por nombre',
                icon: Icons.search,
                controller: _busqueda,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Todos'),
                    selected: _tipo == null,
                    onSelected: (_) => setState(() => _tipo = null),
                  ),
                  for (final t in TipoPersonal.values)
                    ChoiceChip(
                      label: Text(t.etiqueta),
                      selected: _tipo == t,
                      onSelected: (_) => setState(() => _tipo = t),
                    ),
                  FilterChip(
                    label: const Text('Ver inactivos'),
                    selected: _verInactivos,
                    onSelected: (v) => setState(() => _verInactivos = v),
                  ),
                ],
              ),
              if (sinFoto > 0) ...[
                const SizedBox(height: 8),
                Text(
                  '$sinFoto persona${sinFoto == 1 ? '' : 's'} sin foto (pendiente).',
                  style: context.metaStyle,
                ),
              ],
              const SizedBox(height: 16),
              if (visibles.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      'No hay personas con ese filtro.',
                      style: context.metaStyle,
                    ),
                  ),
                ),
              LayoutBuilder(
                builder: (context, c) {
                  final cols = c.maxWidth >= 1000
                      ? 3
                      : (c.maxWidth >= 640 ? 2 : 1);
                  const hueco = 12.0;
                  final ancho = (c.maxWidth - hueco * (cols - 1)) / cols;
                  return Wrap(
                    spacing: hueco,
                    runSpacing: hueco,
                    children: [
                      for (final p in visibles)
                        SizedBox(
                          width: ancho,
                          child: _TarjetaPersona(
                            persona: p,
                            foto: rutaFoto(
                              fotos,
                              CarpetaFotos.masajistas,
                              p.nombre,
                            ),
                            pista: esAdmin ? nombreArchivoFoto(p.nombre) : null,
                            onTap: esAdmin ? () => _editar(p) : null,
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

class _TarjetaPersona extends StatelessWidget {
  const _TarjetaPersona({
    required this.persona,
    required this.foto,
    required this.pista,
    this.onTap,
  });

  final Personal persona;
  final String? foto;

  /// Nombre de archivo esperado para la foto; solo se muestra a quien puede agregarla.
  final String? pista;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: persona.activo ? 1 : 0.55,
      child: AppCard(
        onTap: onTap,
        child: Row(
          children: [
            AvatarOIniciales(nombre: persona.nombre, ruta: foto, radio: 32),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    persona.nombre,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    persona.activo
                        ? persona.tipo.etiqueta
                        : '${persona.tipo.etiqueta} · Inactivo',
                    style: context.metaStyle,
                  ),
                  if (persona.notas.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(persona.notas, style: context.metaStyle),
                  ],
                  if (foto == null && pista != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Foto pendiente: $pista',
                      style: context.metaStyle.copyWith(fontSize: 10),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: 'Ver itinerario',
              icon: const Icon(Icons.event_note_outlined),
              onPressed: () => verItinerario(context, persona),
            ),
          ],
        ),
      ),
    );
  }
}
