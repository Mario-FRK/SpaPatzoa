import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fechas.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../servicios/imagenes.dart';
import 'cliente_dialogo.dart';
import 'clientes.dart';

/// Cartera de clientes. Recepción y administración pueden registrar y editar: es quien está
/// con la persona al momento de reservar. Nadie borra; se archiva.
class ClientesPage extends ConsumerStatefulWidget {
  const ClientesPage({super.key});

  @override
  ConsumerState<ClientesPage> createState() => _ClientesPageState();
}

class _ClientesPageState extends ConsumerState<ClientesPage> {
  final _busqueda = TextEditingController();
  bool _soloCumpleMes = false;
  bool _soloMensajes = false;
  bool _verArchivados = false;

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _editar(Cliente? existente) async {
    final ahora = ref.read(ahoraProvider);
    final nuevo = await pedirCliente(
      context,
      existente: existente,
      ahora: ahora,
    );
    if (nuevo == null || !mounted) return;
    try {
      await ref.read(clientesProvider.notifier).guardar(nuevo);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('"${nuevo.nombre}" guardado')));
    } on ClienteDuplicado catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final clientes = ref.watch(clientesProvider);
    final ahora = ref.watch(ahoraProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editar(null),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Nuevo cliente'),
      ),
      body: clientes.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            Center(child: Text('No se pudo cargar la cartera: $e')),
        data: (todos) {
          final visibles = [
            for (final c in todos)
              if ((_verArchivados || c.activo) &&
                  coincideBusqueda(c, _busqueda.text) &&
                  (!_soloCumpleMes || c.cumpleMes == ahora.month) &&
                  (!_soloMensajes || c.aceptaMensajes))
                c,
          ]..sort((a, b) => a.nombre.compareTo(b.nombre));
          final activos = todos.where((c) => c.activo).length;
          final cumplenMes = todos
              .where((c) => c.activo && c.cumpleMes == ahora.month)
              .length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              AppTextField(
                label: 'Buscar por nombre o teléfono',
                icon: Icons.search,
                controller: _busqueda,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    avatar: const Icon(Icons.cake_outlined, size: 16),
                    label: Text(
                      'Cumpleaños de ${formatearMes(ahora).split(' ').first} ($cumplenMes)',
                    ),
                    selected: _soloCumpleMes,
                    onSelected: (v) => setState(() => _soloCumpleMes = v),
                  ),
                  FilterChip(
                    avatar: const Icon(Icons.chat_outlined, size: 16),
                    label: const Text('Autorizan mensajes'),
                    selected: _soloMensajes,
                    onSelected: (v) => setState(() => _soloMensajes = v),
                  ),
                  FilterChip(
                    label: const Text('Ver archivados'),
                    selected: _verArchivados,
                    onSelected: (v) => setState(() => _verArchivados = v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '$activos cliente${activos == 1 ? '' : 's'} en la cartera.',
                style: context.metaStyle,
              ),
              const SizedBox(height: 16),
              if (visibles.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      'No hay clientes con ese filtro.',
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
                      for (final cl in visibles)
                        SizedBox(
                          width: ancho,
                          child: _TarjetaCliente(
                            cliente: cl,
                            onTap: () => _editar(cl),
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

class _TarjetaCliente extends StatelessWidget {
  const _TarjetaCliente({required this.cliente, required this.onTap});

  final Cliente cliente;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = cliente;
    return Opacity(
      opacity: c.activo ? 1 : 0.55,
      child: AppCard(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AvatarOIniciales(nombre: c.nombre, ruta: null, radio: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.nombre,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(formatearTelefono(c.telefono), style: context.metaStyle),
                  Text(
                    'Cliente desde ${formatearMes(c.creadoEn)}',
                    style: context.metaStyle,
                  ),
                  if (c.notas.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(c.notas, style: context.metaStyle),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (!c.activo)
                        const _Etiqueta('Archivado', Icons.archive_outlined),
                      if (c.tieneCumple)
                        _Etiqueta(
                          'Cumple ${formatearDiaMes(c.cumpleDia!, c.cumpleMes!)}',
                          Icons.cake_outlined,
                        ),
                      if (c.origen != null)
                        _Etiqueta(c.origen!.etiqueta, Icons.campaign_outlined),
                      if (c.aceptaMensajes)
                        const _Etiqueta('Acepta mensajes', Icons.chat_outlined),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dato corto del cliente. Siempre lleva texto además del ícono.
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
