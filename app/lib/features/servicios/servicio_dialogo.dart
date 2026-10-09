import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../core/formato.dart';
import '../../core/widgets/app_widgets.dart';
import 'modelos_servicio.dart';

/// Alta o edición de un servicio. Devuelve el servicio listo, o null si se cancela.
/// El guardado real (y el aviso de nombre repetido) lo hace quien lo abre.
Future<Servicio?> pedirServicio(BuildContext context, {Servicio? existente}) {
  return showDialog<Servicio>(
    context: context,
    builder: (_) => _ServicioDialogo(existente: existente),
  );
}

class _ServicioDialogo extends StatefulWidget {
  const _ServicioDialogo({this.existente});
  final Servicio? existente;

  @override
  State<_ServicioDialogo> createState() => _ServicioDialogoState();
}

class _ServicioDialogoState extends State<_ServicioDialogo> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombre;
  late final TextEditingController _duracion;
  late final TextEditingController _limpieza;
  late final TextEditingController _precio;
  late final TextEditingController _precioZona;
  late final TextEditingController _personas;
  late final TextEditingController _notas;
  late CategoriaServicio _categoria;
  late TipoPrecio _tipoPrecio;
  late Lugar _lugar;
  late int _terapeutas;
  late int _terapeutasMin;
  late bool _grupal;
  late bool _activo;

  @override
  void initState() {
    super.initState();
    final e = widget.existente;
    _nombre = TextEditingController(text: e?.nombre ?? '');
    _duracion = TextEditingController(text: '${e?.duracionMin ?? 60}');
    _limpieza = TextEditingController(text: '${e?.limpiezaMin ?? 10}');
    _precio = TextEditingController(
      text: e?.precioCentavos == null ? '' : _comoPesos(e!.precioCentavos!),
    );
    _precioZona = TextEditingController(
      text: e?.precioZonaCentavos == null
          ? ''
          : _comoPesos(e!.precioZonaCentavos!),
    );
    _personas = TextEditingController(text: '${e?.personasMax ?? 1}');
    _notas = TextEditingController(text: e?.notas ?? '');
    _categoria = e?.categoria ?? CategoriaServicio.masajeIndividual;
    _tipoPrecio = e?.tipoPrecio ?? TipoPrecio.fijo;
    _lugar = e?.lugar ?? Lugar.cabina;
    _terapeutas = e?.terapeutas ?? 1;
    _terapeutasMin = e?.terapeutasMin ?? 1;
    _grupal = e?.grupal ?? false;
    _activo = e?.activo ?? true;
  }

  @override
  void dispose() {
    for (final c in [
      _nombre,
      _duracion,
      _limpieza,
      _precio,
      _precioZona,
      _personas,
      _notas,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // Sin ceros de más para editar cómodo: "1100" y no "$1,100".
  static String _comoPesos(int centavos) => centavos % 100 == 0
      ? '${centavos ~/ 100}'
      : (centavos / 100).toStringAsFixed(2);

  String? _entero(
    String? v, {
    required int min,
    required int max,
    required String unidad,
  }) {
    final n = int.tryParse((v ?? '').trim());
    if (n == null) return 'Obligatorio';
    if (n < min || n > max) return 'Entre $min y $max $unidad';
    return null;
  }

  void _guardar() {
    if (!_formKey.currentState!.validate()) return;
    final e = widget.existente;
    final conPrecio = _tipoPrecio != TipoPrecio.segunValoracion;
    final zonaTexto = _precioZona.text.trim();
    final duracion = int.parse(_duracion.text.trim());
    Navigator.pop(
      context,
      Servicio(
        id: e?.id ?? const Uuid().v7(),
        nombre: _nombre.text.trim(),
        categoria: _categoria,
        duracionMin: duracion,
        tipoPrecio: _tipoPrecio,
        precioCentavos: conPrecio ? leerPesos(_precio.text) : null,
        precioZonaCentavos: conPrecio && zonaTexto.isNotEmpty
            ? leerPesos(zonaTexto)
            : null,
        limpiezaMin: int.parse(_limpieza.text.trim()),
        personasMax: int.parse(_personas.text.trim()),
        terapeutas: _terapeutas,
        // El mínimo nunca puede pasar del máximo, aunque se haya bajado el máximo después.
        terapeutasMin: _terapeutasMin > _terapeutas ? _terapeutas : _terapeutasMin,
        lugar: _lugar,
        // Solo el temazcal se comparte; en una cabina la reserva siempre va sola.
        grupal: _lugar == Lugar.temazcal && _grupal,
        // Si alguien edita la duración se da por revisada; si no la toca, la marca sigue.
        duracionPorConfirmar:
            e != null && e.duracionPorConfirmar && e.duracionMin == duracion,
        notas: _notas.text.trim(),
        activo: _activo,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final soloDigitos = [FilteringTextInputFormatter.digitsOnly];
    final conPrecio = _tipoPrecio != TipoPrecio.segunValoracion;
    return AppDialog(
      titulo: widget.existente == null ? 'Nuevo servicio' : 'Editar servicio',
      etiquetaGuardar: 'Guardar',
      onGuardar: _guardar,
      child: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Nombre',
                icon: Icons.spa_outlined,
                controller: _nombre,
                textInputAction: TextInputAction.next,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Obligatorio' : null,
              ),
              const SizedBox(height: 12),
              AppDropdownField<CategoriaServicio>(
                label: 'Categoría',
                icon: Icons.category_outlined,
                value: _categoria,
                items: [
                  for (final c in CategoriaServicio.values)
                    DropdownMenuItem(value: c, child: Text(c.etiqueta)),
                ],
                onChanged: (v) => setState(() => _categoria = v ?? _categoria),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Duración (min)',
                      icon: Icons.timer_outlined,
                      controller: _duracion,
                      keyboardType: TextInputType.number,
                      inputFormatters: soloDigitos,
                      validator: (v) =>
                          _entero(v, min: 5, max: 480, unidad: 'min'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppTextField(
                      label: 'Limpieza (min)',
                      icon: Icons.cleaning_services_outlined,
                      controller: _limpieza,
                      keyboardType: TextInputType.number,
                      inputFormatters: soloDigitos,
                      validator: (v) =>
                          _entero(v, min: 0, max: 60, unidad: 'min'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppDropdownField<TipoPrecio>(
                label: 'Cómo se cobra',
                icon: Icons.payments_outlined,
                value: _tipoPrecio,
                items: [
                  for (final t in TipoPrecio.values)
                    DropdownMenuItem(value: t, child: Text(t.etiqueta)),
                ],
                onChanged: (v) =>
                    setState(() => _tipoPrecio = v ?? _tipoPrecio),
              ),
              if (conPrecio) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: _tipoPrecio == TipoPrecio.porPersona
                            ? 'Precio por persona'
                            : 'Precio',
                        icon: Icons.attach_money,
                        controller: _precio,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: (v) => leerPesos(v ?? '') == null
                            ? 'Monto no válido'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppTextField(
                        label: 'Precio por zona',
                        icon: Icons.attach_money,
                        controller: _precioZona,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        // Opcional: solo lo llevan el drenaje y el masaje reductivo.
                        validator: (v) =>
                            (v ?? '').trim().isEmpty || leerPesos(v!) != null
                            ? null
                            : 'Monto no válido',
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              AppDropdownField<Lugar>(
                label: 'Dónde se da',
                icon: Icons.meeting_room_outlined,
                value: _lugar,
                items: [
                  for (final l in Lugar.values)
                    DropdownMenuItem(value: l, child: Text(l.etiqueta)),
                ],
                onChanged: (v) => setState(() => _lugar = v ?? _lugar),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Personas (máx.)',
                      icon: Icons.people_outline,
                      controller: _personas,
                      keyboardType: TextInputType.number,
                      inputFormatters: soloDigitos,
                      validator: (v) {
                        final base = _entero(
                          v,
                          min: 1,
                          max: 20,
                          unidad: 'personas',
                        );
                        if (base != null) return base;
                        // Las cabinas son dobles: caben dos personas como máximo.
                        if (_lugar == Lugar.cabina && int.parse(v!.trim()) > 2) {
                          return 'Una cabina admite 2';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppDropdownField<int>(
                      key: ValueKey('max-$_terapeutas'),
                      label: 'Masajistas (máx.)',
                      icon: Icons.groups_outlined,
                      value: _terapeutas,
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('1')),
                        DropdownMenuItem(value: 2, child: Text('2')),
                      ],
                      onChanged: (v) => setState(() {
                        _terapeutas = v ?? _terapeutas;
                        if (_terapeutasMin > _terapeutas) _terapeutasMin = _terapeutas;
                      }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppDropdownField<int>(
                      key: ValueKey('min-$_terapeutasMin-$_terapeutas'),
                      label: 'Mínimo',
                      icon: Icons.group_outlined,
                      value: _terapeutasMin > _terapeutas ? _terapeutas : _terapeutasMin,
                      items: [
                        for (var i = 1; i <= _terapeutas; i++) DropdownMenuItem(value: i, child: Text('$i')),
                      ],
                      onChanged: (v) => setState(() => _terapeutasMin = v ?? _terapeutasMin),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Avisos o notas (opcional)',
                icon: Icons.info_outline,
                controller: _notas,
                minLines: 1,
                maxLines: 3,
              ),
              if (_lugar == Lugar.temazcal)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sesión grupal'),
                  subtitle: const Text(
                    'Varias reservas entran juntas si empiezan a la misma hora, hasta llenar el cupo.',
                  ),
                  value: _grupal,
                  onChanged: (v) => setState(() => _grupal = v),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Activo'),
                subtitle: const Text(
                  'Un servicio inactivo no se ofrece al reservar, pero no se pierde su historial.',
                ),
                value: _activo,
                onChanged: (v) => setState(() => _activo = v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
