import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../servicios/imagenes.dart';
import '../servicios/modelos_servicio.dart';
import '../servicios/servicios_page.dart' show IconoCategoria;
import '../servicios/servicios_repository.dart';

/// Elegir un servicio viendo su foto, duración y precio. Es lo que recepción usa para "ofrecer":
/// con la foto delante, el cliente reconoce lo que está pidiendo.
/// Devuelve el servicio elegido, o null si se cierra sin elegir.
Future<Servicio?> elegirServicio(BuildContext context) {
  return showDialog<Servicio>(context: context, builder: (_) => const _SelectorServicio());
}

class _SelectorServicio extends ConsumerStatefulWidget {
  const _SelectorServicio();

  @override
  ConsumerState<_SelectorServicio> createState() => _SelectorServicioState();
}

class _SelectorServicioState extends ConsumerState<_SelectorServicio> {
  final _busqueda = TextEditingController();
  CategoriaServicio? _categoria;

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  String _precio(Servicio s) {
    if (s.tipoPrecio == TipoPrecio.segunValoracion) return 'Según valoración';
    final base = formatearPesos(s.precioCentavos ?? 0);
    return s.tipoPrecio == TipoPrecio.porPersona ? '$base por persona' : base;
  }

  @override
  Widget build(BuildContext context) {
    final todos = ref.watch(serviciosProvider).value ?? const <Servicio>[];
    final fotos = ref.watch(fotosDisponiblesProvider).value ?? const <String>{};
    final q = sinAcentos(_busqueda.text.trim());
    final visibles = [
      for (final s in todos)
        if (s.activo &&
            (_categoria == null || s.categoria == _categoria) &&
            (q.isEmpty || sinAcentos(s.nombre).contains(q)))
          s,
    ];

    return AlertDialog(
      title: const Text('Elegir servicio'),
      content: SizedBox(
        width: 560,
        height: 480,
        child: Column(
          children: [
            AppTextField(
              label: 'Buscar servicio',
              icon: Icons.search,
              controller: _busqueda,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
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
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visibles.isEmpty
                  ? Center(child: Text('No hay servicios con ese filtro.', style: context.metaStyle))
                  : ListView.separated(
                      itemCount: visibles.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final s = visibles[i];
                        return AppCard(
                          padding: EdgeInsets.zero,
                          onTap: () => Navigator.pop(context, s),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 84,
                                height: 84,
                                child: FotoOMarcador(
                                  ruta: rutaFoto(fotos, CarpetaFotos.servicios, s.nombre),
                                  icono: s.categoria.icono,
                                  proporcion: 1,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(s.nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${s.duracionMin} min${s.personasMax == 2 && s.lugar == Lugar.cabina ? ' · 2 personas' : ''}'
                                        '${s.lugar == Lugar.temazcal ? ' · Temazcal' : ''}',
                                        style: context.metaStyle,
                                      ),
                                      Text(_precio(s), style: const TextStyle(fontWeight: FontWeight.w700)),
                                    ],
                                  ),
                                ),
                              ),
                              const Padding(padding: EdgeInsets.only(right: 12), child: Icon(Icons.chevron_right)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar'))],
    );
  }
}
