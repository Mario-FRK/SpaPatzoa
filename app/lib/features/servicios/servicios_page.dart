import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/auth_repository.dart';
import 'imagenes.dart';
import 'modelos_servicio.dart';
import 'servicio_dialogo.dart';
import 'servicios_repository.dart';

/// Catálogo de servicios. Todos lo consultan; solo el administrador lo edita.
class ServiciosPage extends ConsumerStatefulWidget {
  const ServiciosPage({super.key});

  @override
  ConsumerState<ServiciosPage> createState() => _ServiciosPageState();
}

class _ServiciosPageState extends ConsumerState<ServiciosPage> {
  final _busqueda = TextEditingController();
  CategoriaServicio? _categoria;
  bool _verInactivos = false;

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _editar(Servicio? existente) async {
    final nuevo = await pedirServicio(context, existente: existente);
    if (nuevo == null || !mounted) return;
    try {
      await ref.read(serviciosProvider.notifier).guardar(nuevo);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('"${nuevo.nombre}" guardado')));
    } on ServicioDuplicado catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final esAdmin = ref.watch(sesionProvider)?.esAdministrador ?? false;
    final servicios = ref.watch(serviciosProvider);
    final fotos = ref.watch(fotosDisponiblesProvider).value ?? const <String>{};

    return Scaffold(
      floatingActionButton: esAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _editar(null),
              icon: const Icon(Icons.add),
              label: const Text('Nuevo servicio'),
            )
          : null,
      body: servicios.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            Center(child: Text('No se pudo cargar el catálogo: $e')),
        data: (todos) {
          final q = sinAcentos(_busqueda.text.trim());
          final visibles = [
            for (final s in todos)
              if ((_verInactivos || s.activo) &&
                  (_categoria == null || s.categoria == _categoria) &&
                  (q.isEmpty || sinAcentos(s.nombre).contains(q)))
                s,
          ];
          final porConfirmar = todos
              .where((s) => s.activo && s.duracionPorConfirmar)
              .length;
          final sinFoto = todos
              .where(
                (s) =>
                    s.activo &&
                    rutaFoto(fotos, CarpetaFotos.servicios, s.nombre) == null,
              )
              .length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              AppTextField(
                label: 'Buscar servicio',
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
                    selected: _categoria == null,
                    onSelected: (_) => setState(() => _categoria = null),
                  ),
                  for (final c in CategoriaServicio.values)
                    ChoiceChip(
                      label: Text(c.etiqueta),
                      selected: _categoria == c,
                      onSelected: (_) => setState(() => _categoria = c),
                    ),
                  FilterChip(
                    label: const Text('Ver inactivos'),
                    selected: _verInactivos,
                    onSelected: (v) => setState(() => _verInactivos = v),
                  ),
                ],
              ),
              if (porConfirmar > 0) ...[
                const SizedBox(height: 12),
                Text(
                  '$porConfirmar servicio${porConfirmar == 1 ? '' : 's'} con duración por confirmar con el negocio.',
                  style: context.metaStyle,
                ),
              ],
              if (sinFoto > 0) ...[
                const SizedBox(height: 4),
                Text(
                  '$sinFoto servicio${sinFoto == 1 ? '' : 's'} sin foto (pendiente).',
                  style: context.metaStyle,
                ),
              ],
              const SizedBox(height: 16),
              if (visibles.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      'No hay servicios con ese filtro.',
                      style: context.metaStyle,
                    ),
                  ),
                ),
              for (final cat in CategoriaServicio.values)
                ..._seccion(
                  context,
                  cat,
                  [
                    for (final s in visibles)
                      if (s.categoria == cat) s,
                  ],
                  esAdmin,
                  fotos,
                ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _seccion(
    BuildContext context,
    CategoriaServicio cat,
    List<Servicio> items,
    bool esAdmin,
    Set<String> fotos,
  ) {
    if (items.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Text(cat.etiqueta, style: context.sectionTitle),
      ),
      LayoutBuilder(
        builder: (context, c) {
          // Columnas por fracción del ancho disponible, no por tamaño de dispositivo.
          final cols = c.maxWidth >= 1000 ? 3 : (c.maxWidth >= 640 ? 2 : 1);
          const hueco = 12.0;
          final ancho = (c.maxWidth - hueco * (cols - 1)) / cols;
          return Wrap(
            spacing: hueco,
            runSpacing: hueco,
            children: [
              for (final s in items)
                SizedBox(
                  width: ancho,
                  child: _TarjetaServicio(
                    servicio: s,
                    foto: rutaFoto(fotos, CarpetaFotos.servicios, s.nombre),
                    mostrarPista: esAdmin,
                    onTap: esAdmin ? () => _editar(s) : null,
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 8),
    ];
  }
}

class _TarjetaServicio extends StatelessWidget {
  const _TarjetaServicio({
    required this.servicio,
    required this.foto,
    required this.mostrarPista,
    this.onTap,
  });

  final Servicio servicio;
  final String? foto;

  /// Solo quien puede agregar fotos (el administrador) ve el nombre de archivo esperado.
  final bool mostrarPista;
  final VoidCallback? onTap;

  String get _precio {
    final s = servicio;
    if (s.tipoPrecio == TipoPrecio.segunValoracion) return 'Según valoración';
    final base = formatearPesos(s.precioCentavos ?? 0);
    final texto = s.tipoPrecio == TipoPrecio.porPersona
        ? '$base por persona'
        : base;
    return s.precioZonaCentavos == null
        ? texto
        : '$texto · ${formatearPesos(s.precioZonaCentavos!)} por zona';
  }

  @override
  Widget build(BuildContext context) {
    final s = servicio;
    return Opacity(
      opacity: s.activo ? 1 : 0.55,
      child: AppCard(
        onTap: onTap,
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FotoOMarcador(
              ruta: foto,
              icono: s.categoria.icono,
              pista: mostrarPista ? nombreArchivoFoto(s.nombre) : null,
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.nombre,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${s.duracionMin} min${s.limpiezaMin > 0 ? ' + ${s.limpiezaMin} de limpieza' : ''}',
                    style: context.metaStyle,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _precio,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (!s.activo)
                        const _Etiqueta(
                          'Inactivo',
                          Icons.visibility_off_outlined,
                        ),
                      if (s.duracionPorConfirmar)
                        const _Etiqueta(
                          'Duración por confirmar',
                          Icons.help_outline,
                        ),
                      if (s.lugar == Lugar.temazcal)
                        const _Etiqueta(
                          'Temazcal',
                          Icons.local_fire_department_outlined,
                        ),
                      if (s.personasMax > 1)
                        _Etiqueta(
                          'Hasta ${s.personasMax} personas',
                          Icons.people_outline,
                        ),
                      if (s.terapeutas > 1)
                        _Etiqueta(
                          '${s.terapeutas} masajistas',
                          Icons.groups_outlined,
                        ),
                    ],
                  ),
                  if (s.notas.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(s.notas, style: context.metaStyle),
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

/// Dato corto de un servicio. Siempre lleva texto además del ícono: el color o el ícono solos no bastan.
class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.texto, this.icono);
  final String texto;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icono, size: 16),
      label: Text(texto, style: const TextStyle(fontSize: 12)),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
    );
  }
}

/// Ícono de cada categoría: es el relleno de las fotos que faltan.
extension IconoCategoria on CategoriaServicio {
  IconData get icono => switch (this) {
    CategoriaServicio.masajeIndividual => Icons.spa_outlined,
    CategoriaServicio.masajePareja => Icons.favorite_border,
    CategoriaServicio.diaDeSpa => Icons.self_improvement,
    CategoriaServicio.facial => Icons.face_retouching_natural,
    CategoriaServicio.ritual => Icons.local_fire_department_outlined,
  };
}
