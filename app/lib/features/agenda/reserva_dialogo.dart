import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/fechas.dart';
import '../../core/formato.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/auth_repository.dart';
import '../cabinas/cabinas.dart';
import '../clientes/cliente_dialogo.dart';
import '../clientes/clientes.dart';
import '../masajistas/personal.dart';
import '../servicios/imagenes.dart';
import '../servicios/modelos_servicio.dart';
import '../servicios/servicios_page.dart' show IconoCategoria;
import '../servicios/servicios_repository.dart';
import 'modelos_reserva.dart';
import 'motor_reservas.dart';
import 'reservas_repository.dart';
import 'selector_servicio.dart';

/// Alta o edición de una reserva, con uno o VARIOS servicios seguidos (masaje y luego facial).
/// Devuelve true si se guardó.
///
/// Al editar, los servicios que ya estaban se quedan como se contrataron (servicio, personas y
/// zonas): solo se pueden mover la hora, la cabina y las masajistas. Sí se pueden AGREGAR más
/// servicios a la visita. Si el cliente cambia de servicio, se cancela y se crea otra reserva.
Future<bool?> pedirReserva(
  BuildContext context, {
  Reserva? existente,
  DateTime? dia,
  int? minutoInicial,
  String? cabinaId,
  String? servicioId,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _ReservaDialogo(
      existente: existente,
      dia: dia,
      minutoInicial: minutoInicial,
      cabinaId: cabinaId,
      servicioId: servicioId,
    ),
  );
}

/// Una fila del formulario: un servicio de la visita con su cabina, sus personas y su equipo.
class _Fila {
  _Fila({this.original}) : id = original?.id ?? const Uuid().v7();

  /// Identificador de la partida: el de la existente, o uno nuevo.
  final String id;
  Servicio? servicio;

  /// La partida que ya existía (al editar). Nula si el servicio se agregó en este formulario.
  final Partida? original;
  String? cab1;
  String? cab2;
  bool separadas = false;
  int personas = 1;
  int? zonas;
  List<String?> equipo = [null];

  /// Minutos de pausa después del servicio anterior (solo filas 2 en adelante).
  int pausaMin = 0;

  bool get esNueva => original == null;
}

/// Llave de un campo: la primera fila conserva las llaves de siempre; las demás llevan "f2-", "f3-"...
ValueKey<String> _llave(int k, String nombre) => ValueKey(k == 0 ? nombre : 'f${k + 1}-$nombre');

class _ReservaDialogo extends ConsumerStatefulWidget {
  const _ReservaDialogo({this.existente, this.dia, this.minutoInicial, this.cabinaId, this.servicioId});
  final Reserva? existente;
  final DateTime? dia;
  final int? minutoInicial;
  final String? cabinaId;

  /// Servicio ya elegido (por ejemplo, al agregar a alguien a una sesión de temazcal).
  final String? servicioId;

  @override
  ConsumerState<_ReservaDialogo> createState() => _ReservaDialogoState();
}

class _ReservaDialogoState extends ConsumerState<_ReservaDialogo> {
  final _formKey = GlobalKey<FormState>();
  final _fecha = TextEditingController();
  final _hora = TextEditingController();
  final _notas = TextEditingController();
  final _buscaCliente = TextEditingController();

  Cliente? _cliente;
  final List<_Fila> _filas = [];
  String? _error;
  bool _guardando = false;

  bool get _editando => widget.existente != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existente;
    if (e == null) {
      _fecha.text = formatearFecha(widget.dia ?? ref.read(ahoraProvider));
      if (widget.minutoInicial != null) _hora.text = formatearHora(widget.minutoInicial!);
      final f = _Fila()..cab1 = widget.cabinaId;
      _filas.add(f);
      final previo = widget.servicioId;
      if (previo != null) {
        // El catálogo puede no estar cargado todavía: se espera a que llegue y entonces se elige.
        ref.read(serviciosProvider.future).then((lista) {
          final elegido = lista.where((x) => x.id == previo).firstOrNull;
          if (mounted && elegido != null && f.servicio == null) setState(() => _aplicarServicio(f, elegido));
        });
      }
      return;
    }

    // Edición: una fila por servicio de la visita, en orden de hora.
    final partidas = [...e.partidas]..sort((a, b) => a.inicio.compareTo(b.inicio));
    final primera = partidas.first;
    _fecha.text = formatearFecha(primera.inicio);
    _hora.text = formatearHora(Horario.minutosDelDia(primera.inicio));
    _notas.text = e.notas;
    for (var k = 0; k < partidas.length; k++) {
      final p = partidas[k];
      final f = _Fila(original: p)
        ..cab1 = p.cabinaIds.isNotEmpty ? p.cabinaIds[0] : null
        ..cab2 = p.cabinaIds.length > 1 ? p.cabinaIds[1] : null
        ..separadas = p.cabinaIds.length > 1
        ..personas = p.personas
        ..zonas = p.zonas
        ..equipo = [for (var i = 0; i < p.terapeutasRequeridos; i++) i < p.personalIds.length ? p.personalIds[i] : null];
      // La pausa que ya tenían entre un servicio y el siguiente se conserva.
      if (k > 0) f.pausaMin = p.inicio.difference(partidas[k - 1].fin).inMinutes.clamp(0, 600);
      _filas.add(f);
    }
  }

  @override
  void dispose() {
    for (final c in [_fecha, _hora, _notas, _buscaCliente]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---- datos derivados -------------------------------------------------------------------

  bool _esPareja(_Fila f) {
    final o = f.original;
    if (o != null) return o.lugar == Lugar.cabina && o.capacidad == 2;
    final s = f.servicio;
    return s != null && s.lugar == Lugar.cabina && s.personasMax == 2;
  }

  int? _duracionDe(_Fila f) => f.original?.duracionMin ?? f.servicio?.duracionMin;

  DateTime? get _inicio {
    final f = leerFecha(_fecha.text);
    final m = leerHora(_hora.text);
    if (f == null || m == null) return null;
    return DateTime(f.year, f.month, f.day).add(Duration(minutes: m));
  }

  /// Hora de inicio de cada servicio: el primero, la que se escribió; los demás, justo al terminar
  /// el anterior más su pausa. Así, mover el primero mueve toda la visita.
  List<DateTime?> _inicios() {
    final res = <DateTime?>[];
    for (var k = 0; k < _filas.length; k++) {
      if (k == 0) {
        res.add(_inicio);
        continue;
      }
      final anterior = res[k - 1];
      final dur = _duracionDe(_filas[k - 1]);
      res.add(anterior == null || dur == null ? null : anterior.add(Duration(minutes: dur + _filas[k].pausaMin)));
    }
    return res;
  }

  /// Lo que se guardaría con los datos actuales; null si aún falta algo para poder revisarlo.
  Partida? _candidata(int k, DateTime? inicio) {
    final f = _filas[k];
    if (inicio == null) return null;
    final equipo = [for (final id in f.equipo) ?id];
    final o = f.original;
    if (o != null) {
      final cabinas = o.lugar == Lugar.cabina ? [?f.cab1, if (f.separadas && _esPareja(f)) ?f.cab2] : const <String>[];
      return o.copyWith(inicio: inicio, cabinaIds: cabinas, personalIds: equipo);
    }
    final s = f.servicio;
    if (s == null) return null;
    final cabinas = s.lugar == Lugar.cabina ? [?f.cab1, if (f.separadas && _esPareja(f)) ?f.cab2] : const <String>[];
    return Partida.deServicio(
      s,
      id: f.id,
      inicio: inicio,
      cabinaIds: cabinas,
      personalIds: equipo,
      personas: f.personas,
      zonas: f.zonas,
    );
  }

  /// Pone un servicio en una fila y deja sus campos en valores por omisión.
  void _aplicarServicio(_Fila f, Servicio s) {
    f.servicio = s;
    f.separadas = false;
    f.cab2 = null;
    f.zonas = null;
    f.personas = s.lugar == Lugar.cabina ? (s.personasMax == 2 ? 2 : 1) : 1;
    f.equipo = List<String?>.filled(s.terapeutas, null);
    _error = null;
  }

  Future<void> _agregarServicio() async {
    final elegido = await elegirServicio(context);
    if (elegido == null || !mounted) return;
    setState(() {
      final f = _Fila();
      _aplicarServicio(f, elegido);
      // El cliente se queda donde está: el servicio siguiente va, por omisión, en la misma cabina.
      if (elegido.lugar == Lugar.cabina) f.cab1 = _filas.last.cab1;
      _filas.add(f);
    });
  }

  /// Lo que se guardaría y lo que lo impediría, calculado con lo que hay escrito en este instante:
  /// las candidatas (una por servicio) y los conflictos de cada una. Cada servicio se revisa contra
  /// los demás clientes Y contra los otros servicios de esta misma visita.
  ({List<Partida?> candidatas, List<List<Conflicto>> porFila}) _evaluar(
    List<Partida> otras,
    String Function(String) nombreCabina,
    String Function(String) nombrePersonal,
  ) {
    final inicios = _inicios();
    final candidatas = [for (var k = 0; k < _filas.length; k++) _candidata(k, inicios[k])];
    final porFila = [
      for (var k = 0; k < _filas.length; k++)
        candidatas[k] == null
            ? const <Conflicto>[]
            : validarPartida(
                candidatas[k]!,
                otras,
                hermanas: [for (var j = 0; j < candidatas.length; j++) if (j != k) ?candidatas[j]],
                nombreCabina: nombreCabina,
                nombrePersonal: nombrePersonal,
              ),
    ];
    return (candidatas: candidatas, porFila: porFila);
  }

  // ---- guardar ---------------------------------------------------------------------------

  /// Al guardar se vuelve a calcular todo desde cero con lo escrito en ese momento, y no se usa lo
  /// que se dibujó la última vez: si se pulsa "Guardar" justo después de teclear la hora, la
  /// pantalla aún no se redibujó y se guardaría la hora anterior.
  Future<void> _guardar() async {
    final cabinas = ref.read(cabinasProvider).value ?? const <Cabina>[];
    final personal = ref.read(personalProvider).value ?? const <Personal>[];
    final otras = [
      for (final r in ref.read(reservasProvider).value ?? const <Reserva>[])
        if (r.estado.ocupa && r.id != widget.existente?.id) ...r.partidas,
    ];
    final ev = _evaluar(
      otras,
      (id) => cabinas.where((c) => c.id == id).firstOrNull?.nombre ?? 'Cabina',
      (id) => personal.where((p) => p.id == id).firstOrNull?.nombre ?? 'La masajista',
    );
    final candidatas = ev.candidatas;
    final conflictos = [for (final c in ev.porFila) ...c];

    if (_filas.any((f) => f.servicio == null && f.original == null)) {
      return setState(() => _error = 'Elige el servicio');
    }
    if (!_editando && _cliente == null) return setState(() => _error = 'Elige o registra al cliente');
    if (!_formKey.currentState!.validate()) return;
    if (candidatas.any((c) => c == null)) return setState(() => _error = 'Revisa la fecha y la hora');
    if (conflictos.any((c) => c.esDuro)) return setState(() => _error = 'Corrige los conflictos marcados antes de guardar');

    // Pasarse un poco del cierre se permite, pero hay que confirmarlo DOS veces: la segunda
    // pregunta es distinta a propósito, para que no se acepte por reflejo con el mismo botón.
    final avisos = conflictos.where((c) => c.requiereDobleConfirmacion).toList();
    if (avisos.isNotEmpty) {
      final primera = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Se pasa del horario de cierre'),
          content: Text(avisos.map((a) => a.mensaje).join('\n')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Volver')),
            PillButton(label: 'Continuar', tone: ActionTone.warn, onPressed: () => Navigator.pop(ctx, true)),
          ],
        ),
      );
      if (primera != true || !mounted) return;
      final segunda = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Segunda confirmación'),
          content: const Text('¿Seguro que el spa atenderá esta reserva después de la hora de cierre?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No, cancelar')),
            PillButton(label: 'Sí, agendar', tone: ActionTone.warn, onPressed: () => Navigator.pop(ctx, true)),
          ],
        ),
      );
      if (segunda != true || !mounted) return;
    }

    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final partidas = [for (final c in candidatas) c!];
      final e = widget.existente;
      final reserva = e != null
          ? e.copyWith(partidas: partidas, notas: _notas.text.trim())
          : Reserva(
              id: const Uuid().v7(),
              clienteId: _cliente!.id,
              creadaEn: ref.read(ahoraProvider),
              creadaPor: ref.read(sesionProvider)?.nombre ?? '',
              notas: _notas.text.trim(),
              partidas: partidas,
            );
      await ref.read(reservasProvider.notifier).guardar(reserva);
      if (mounted) Navigator.pop(context, true);
    } on ReservaConConflicto catch (e) {
      // Alguien más pudo reservar mientras se llenaba el formulario: la base manda.
      if (mounted) setState(() => _error = e.toString());
    } on TransicionInvalida catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  // ---- interfaz --------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final usadas = {for (final f in _filas) ...[f.cab1, f.cab2]};
    final cabinas = [for (final c in ref.watch(cabinasProvider).value ?? const <Cabina>[]) if (c.activa || usadas.contains(c.id)) c];
    final todoElEquipo = ref.watch(personalProvider).value ?? const <Personal>[];
    final personal = [for (final p in todoElEquipo) if (p.activo) p];
    final reservas = ref.watch(reservasProvider).value ?? const <Reserva>[];
    final otras = [
      for (final r in reservas)
        if (r.estado.ocupa && r.id != widget.existente?.id) ...r.partidas,
    ];
    String nombreCabina(String id) => cabinas.where((c) => c.id == id).firstOrNull?.nombre ?? 'Cabina';
    String nombrePersonal(String id) => personal.where((p) => p.id == id).firstOrNull?.nombre ?? 'La masajista';

    final inicios = _inicios();
    final ev = _evaluar(otras, nombreCabina, nombrePersonal);
    final candidatas = ev.candidatas;
    final conflictosPorFila = ev.porFila;
    final conflictos = [for (final c in conflictosPorFila) ...c];

    final e = widget.existente;
    final servicios = ref.watch(serviciosProvider).value ?? const <Servicio>[];
    final clientes = ref.watch(clientesProvider).value ?? const <Cliente>[];
    final cliente = _cliente ?? (e == null ? null : clientes.where((x) => x.id == e.clienteId).firstOrNull);

    final total = candidatas.fold<int>(0, (a, c) => a + (c?.precioCentavos ?? 0));
    final porCotizar = total == 0 && _filas.any((f) => (f.servicio ?? servicios.where((s) => s.id == f.original?.servicioId).firstOrNull)?.tipoPrecio == TipoPrecio.segunValoracion);
    final hayCandidata = candidatas.any((c) => c != null);

    return AppDialog(
      titulo: _editando ? 'Editar reserva' : 'Nueva reserva',
      etiquetaGuardar: _guardando ? 'Guardando…' : 'Guardar',
      onGuardar: () => _guardando ? null : _guardar(),
      child: SizedBox(
        width: 540,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _tarjetaServicio(0, servicios),
              const SizedBox(height: 12),
              _seccionCliente(cliente),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppDateField(
                      label: 'Fecha',
                      controller: _fecha,
                      onChanged: (_) => setState(() {}),
                      validator: (v) => leerFecha(v ?? '') == null ? 'Fecha no válida' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppTimeField(
                      label: 'Hora',
                      controller: _hora,
                      onChanged: (_) => setState(() {}),
                      validator: (v) => leerHora(v ?? '') == null ? 'Hora no válida' : null,
                    ),
                  ),
                ],
              ),
              ..._contenidoDeFila(0, cabinas, personal, todoElEquipo, candidatas[0], otras, nombreCabina),
              for (var k = 1; k < _filas.length; k++) ...[
                const Divider(height: 28),
                _encabezadoFila(k, inicios[k]),
                const SizedBox(height: 8),
                _tarjetaServicio(k, servicios),
                ..._contenidoDeFila(k, cabinas, personal, todoElEquipo, candidatas[k], otras, nombreCabina),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar otro servicio'),
                  onPressed: _agregarServicio,
                ),
              ),
              const SizedBox(height: 12),
              AppTextField(label: 'Notas (opcional)', icon: Icons.sticky_note_2_outlined, controller: _notas, minLines: 1, maxLines: 3),
              if (conflictos.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (var k = 0; k < conflictosPorFila.length; k++)
                  for (final c in conflictosPorFila[k]) _AvisoConflicto(c, prefijo: _filas.length > 1 ? 'Servicio ${k + 1}: ' : ''),
              ],
              if (hayCandidata) ...[
                const SizedBox(height: 12),
                Text(porCotizar ? 'Total: según valoración' : 'Total: ${formatearPesos(total)}', style: context.sectionTitle),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: Tokens.semanticRed)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Encabezado de un servicio adicional: su número, cuándo empieza, la pausa y el botón de quitarlo.
  Widget _encabezadoFila(int k, DateTime? inicio) {
    final f = _filas[k];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Servicio ${k + 1}', style: context.sectionTitle)),
            // Solo se quitan los que se agregaron en este formulario; uno ya guardado se cancela con la reserva.
            if (f.esNueva)
              IconButton(
                tooltip: 'Quitar el servicio ${k + 1}',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _filas.removeAt(k)),
              ),
          ],
        ),
        AppDropdownField<int>(
          key: _llave(k, 'pausa-${f.pausaMin}'),
          label: 'Pausa después del servicio anterior',
          icon: Icons.hourglass_empty,
          value: f.pausaMin,
          items: [
            for (final m in const [0, 5, 10, 15, 20, 30, 45, 60]) DropdownMenuItem(value: m, child: Text(m == 0 ? 'Sin pausa' : '$m min')),
            // Una pausa que ya traía la reserva y no está en la lista se conserva tal cual.
            if (!const [0, 5, 10, 15, 20, 30, 45, 60].contains(f.pausaMin)) DropdownMenuItem(value: f.pausaMin, child: Text('${f.pausaMin} min')),
          ],
          onChanged: (v) => setState(() => f.pausaMin = v ?? 0),
        ),
        if (inicio != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Empieza a las ${horaLocal(inicio)}', style: context.metaStyle)),
      ],
    );
  }

  /// Todo lo que se pide de un servicio una vez elegido: horas libres (el primero), lugar,
  /// personas, zonas y masajistas.
  List<Widget> _contenidoDeFila(
    int k,
    List<Cabina> cabinas,
    List<Personal> personal,
    List<Personal> todoElEquipo,
    Partida? candidata,
    List<Partida> otras,
    String Function(String) nombreCabina,
  ) {
    final f = _filas[k];
    final s = f.servicio ?? (widget.existente == null ? null : ref.watch(serviciosProvider).value?.where((x) => x.id == f.original?.servicioId).firstOrNull);
    if (s == null) return const [];
    return [
      if (k == 0) ..._sugerencias(f, s, cabinas, otras),
      ..._lugarYPersonas(k, f, s, cabinas, candidata, otras, nombreCabina),
      ..._equipoCampos(k, f, s, personal, candidata, otras, todoElEquipo),
    ];
  }

  Widget _tarjetaServicio(int k, List<Servicio> servicios) {
    final f = _filas[k];
    final fotos = ref.watch(fotosDisponiblesProvider).value ?? const <String>{};
    final s = f.servicio ?? (f.original == null ? null : servicios.where((x) => x.id == f.original!.servicioId).firstOrNull);
    final fija = f.original != null; // un servicio ya guardado no se cambia
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: fija
          ? null
          : () async {
              final elegido = await elegirServicio(context);
              if (elegido == null || !mounted) return;
              setState(() {
                _aplicarServicio(f, elegido);
                if (k > 0 && elegido.lugar == Lugar.cabina) f.cab1 ??= _filas[k - 1].cab1;
              });
            },
      child: Row(
        children: [
          SizedBox(
            width: 84,
            height: 84,
            child: FotoOMarcador(
              ruta: s == null ? null : rutaFoto(fotos, CarpetaFotos.servicios, s.nombre),
              icono: s?.categoria.icono ?? Icons.spa_outlined,
              proporcion: 1,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: s == null
                ? Text(f.original != null ? f.original!.servicioNombre : 'Elegir servicio', style: context.sectionTitle)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${s.duracionMin} min + ${s.limpiezaMin} de limpieza', style: context.metaStyle),
                    ],
                  ),
          ),
          if (!fija) const Padding(padding: EdgeInsets.only(right: 12), child: Icon(Icons.swap_horiz)),
        ],
      ),
    );
  }

  Widget _seccionCliente(Cliente? c) {
    if (c != null) {
      return Row(
        children: [
          Expanded(
            child: Chip(
              avatar: const Icon(Icons.person_outline, size: 18),
              label: Text('${c.nombre} · ${formatearTelefono(c.telefono)}'),
            ),
          ),
          if (!_editando)
            IconButton(
              tooltip: 'Cambiar cliente',
              icon: const Icon(Icons.close),
              onPressed: () => setState(() {
                _cliente = null;
                _buscaCliente.clear();
              }),
            ),
        ],
      );
    }
    final todos = ref.watch(clientesProvider).value ?? const <Cliente>[];
    final q = _buscaCliente.text;
    final resultados = q.trim().isEmpty ? const <Cliente>[] : [for (final x in todos) if (x.activo && coincideBusqueda(x, q)) x].take(4).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: 'Cliente: buscar por nombre o teléfono',
          icon: Icons.person_search_outlined,
          controller: _buscaCliente,
          onChanged: (_) => setState(() {}),
        ),
        for (final r in resultados)
          ListTile(
            dense: true,
            leading: const Icon(Icons.person_outline),
            title: Text(r.nombre),
            subtitle: Text(formatearTelefono(r.telefono)),
            onTap: () => setState(() {
              _cliente = r;
              _error = null;
            }),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Cliente nuevo'),
            onPressed: () async {
              final nuevo = await pedirCliente(context, ahora: ref.read(ahoraProvider));
              if (nuevo == null || !mounted) return;
              try {
                await ref.read(clientesProvider.notifier).guardar(nuevo);
                if (mounted) setState(() => _cliente = nuevo);
              } on ClienteDuplicado catch (e) {
                if (mounted) setState(() => _error = e.toString());
              }
            },
          ),
        ),
      ],
    );
  }

  /// Horas en que el PRIMER servicio cabe, las más cercanas a la que se está pidiendo. Es solo una
  /// sugerencia: los demás servicios de la visita se revisan en vivo y se marcan si chocan.
  List<Widget> _sugerencias(_Fila f, Servicio s, List<Cabina> cabinas, List<Partida> otras) {
    final dia = leerFecha(_fecha.text);
    if (dia == null || _editando) return const [];
    final huecos = huecosDelDia(
      s,
      dia,
      cabinasActivas: [for (final c in cabinas) if (c.activa) c.id],
      existentes: otras,
      personas: s.lugar == Lugar.temazcal ? f.personas : 1,
      cabinasNecesarias: f.separadas && _esPareja(f) ? 2 : 1,
    );
    if (huecos.isEmpty) {
      return [
        const SizedBox(height: 8),
        Text(
          Horario.diasAbiertos.contains(dia.weekday) ? 'No quedan horas libres ese día para este servicio.' : 'El spa está cerrado ese día.',
          style: context.metaStyle,
        ),
      ];
    }
    final pedida = leerHora(_hora.text) ?? 12 * 60;
    final cercanas = [...huecos]..sort((a, b) => (Horario.minutosDelDia(a.inicio) - pedida).abs().compareTo((Horario.minutosDelDia(b.inicio) - pedida).abs()));
    final mostrar = cercanas.take(8).toList()..sort((a, b) => a.inicio.compareTo(b.inicio));
    return [
      const SizedBox(height: 8),
      Text('Horas libres cercanas', style: context.metaStyle),
      const SizedBox(height: 4),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final h in mostrar)
            ActionChip(
              label: Text(formatearHora(Horario.minutosDelDia(h.inicio))),
              onPressed: () => setState(() {
                _hora.text = formatearHora(Horario.minutosDelDia(h.inicio));
                // Si la cabina elegida no está libre a esa hora, se pasa a una que sí.
                if (s.lugar == Lugar.cabina) {
                  if (f.cab1 == null || !h.cabinasLibres.contains(f.cab1)) f.cab1 = h.cabinasLibres.first;
                  if (f.separadas && _esPareja(f) && (f.cab2 == null || !h.cabinasLibres.contains(f.cab2) || f.cab2 == f.cab1)) {
                    f.cab2 = h.cabinasLibres.firstWhere((c) => c != f.cab1, orElse: () => h.cabinasLibres.first);
                  }
                }
              }),
            ),
        ],
      ),
    ];
  }

  List<Widget> _lugarYPersonas(
    int k,
    _Fila f,
    Servicio s,
    List<Cabina> cabinas,
    Partida? candidata,
    List<Partida> otras,
    String Function(String) nombreCabina,
  ) {
    final fijo = f.original != null;
    if (s.lugar == Lugar.temazcal) {
      // Cupo restante de la sesión a esa hora (solo si se junta con otras reservas).
      final inicio = candidata?.inicio;
      final ocupados = (!s.grupal || inicio == null)
          ? 0
          : otras.where((o) => o.grupal && o.servicioId == s.id && o.inicio == inicio).fold<int>(0, (a, o) => a + o.personas);
      final maximo = s.grupal ? (s.personasMax - ocupados).clamp(1, s.personasMax) : s.personasMax;
      final valor = f.personas.clamp(1, maximo);
      return [
        const SizedBox(height: 12),
        AppDropdownField<int>(
          key: _llave(k, 'personas-$maximo-$valor'),
          label: 'Personas',
          icon: Icons.groups_outlined,
          value: valor,
          items: [for (var i = 1; i <= maximo; i++) DropdownMenuItem(value: i, child: Text('$i'))],
          onChanged: fijo ? null : (v) => setState(() => f.personas = v ?? 1),
        ),
        if (s.grupal && inicio != null) ...[
          const SizedBox(height: 4),
          Text('Sesión de ${formatearHora(Horario.minutosDelDia(inicio))}: $ocupados de ${s.personasMax} lugares ocupados.', style: context.metaStyle),
        ],
      ];
    }

    String estadoCabina(String id) {
      if (candidata == null) return '';
      final prueba = candidata.copyWith(cabinaIds: [id]);
      final choca = validarPartida(prueba, otras).any((c) => c.tipo == TipoConflicto.cabinaOcupada);
      return choca ? ' (ocupada)' : ' (libre)';
    }

    DropdownMenuItem<String> item(Cabina c) => DropdownMenuItem(value: c.id, child: Text('${c.nombre}${estadoCabina(c.id)}'));
    final esPareja = _esPareja(f);
    final widgets = <Widget>[
      const SizedBox(height: 12),
      AppDropdownField<String>(
        key: _llave(k, 'cab1-${f.cab1}'),
        label: f.separadas ? 'Cabina (primera persona)' : 'Cabina',
        icon: Icons.meeting_room_outlined,
        value: f.cab1,
        items: [for (final c in cabinas) item(c)],
        onChanged: (v) => setState(() => f.cab1 = v),
      ),
    ];
    if (esPareja) {
      widgets.add(
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Cabinas separadas'),
          subtitle: const Text('La pareja pidió estar cada quien en su cabina.'),
          value: f.separadas,
          onChanged: fijo
              ? null
              : (v) => setState(() {
                  f.separadas = v;
                  if (!v) f.cab2 = null;
                }),
        ),
      );
      if (f.separadas) {
        widgets.add(
          AppDropdownField<String>(
            key: _llave(k, 'cab2-${f.cab2}'),
            label: 'Cabina (segunda persona)',
            icon: Icons.meeting_room_outlined,
            value: f.cab2,
            items: [for (final c in cabinas) if (c.id != f.cab1) item(c)],
            onChanged: (v) => setState(() => f.cab2 = v),
          ),
        );
      }
    }
    if (s.precioZonaCentavos != null && !fijo) {
      widgets.addAll([
        const SizedBox(height: 12),
        AppDropdownField<int?>(
          key: _llave(k, 'zonas-${f.zonas}'),
          label: 'Cómo se contrata',
          icon: Icons.accessibility_new_outlined,
          value: f.zonas,
          items: [
            DropdownMenuItem(value: null, child: Text('Servicio completo (${formatearPesos(s.precioCentavos ?? 0)})')),
            for (var z = 1; z <= 4; z++) DropdownMenuItem(value: z, child: Text('$z zona${z == 1 ? '' : 's'} (${formatearPesos(z * s.precioZonaCentavos!)})')),
          ],
          onChanged: (v) => setState(() => f.zonas = v),
        ),
      ]);
    }
    return widgets;
  }

  List<Widget> _equipoCampos(
    int k,
    _Fila f,
    Servicio s,
    List<Personal> personal,
    Partida? candidata,
    List<Partida> otras,
    List<Personal> todoElEquipo,
  ) {
    final tipo = s.lugar == Lugar.temazcal ? TipoPersonal.temazcalero : TipoPersonal.masajista;
    final elegibles = [for (final p in personal) if (p.tipo == tipo) p];
    final n = f.equipo.length;

    String ocupada(String id) {
      if (candidata == null) return '';
      final prueba = candidata.copyWith(personalIds: [id]);
      return validarPartida(prueba, otras).any((c) => c.tipo == TipoConflicto.masajistaOcupada) ? ' (ocupada a esa hora)' : '';
    }

    return [
      const SizedBox(height: 12),
      for (var i = 0; i < n; i++) ...[
        if (i > 0) const SizedBox(height: 8),
        AppDropdownField<String?>(
          key: _llave(k, 'equipo$i-${f.equipo[i]}'),
          label: n == 1 ? tipo.etiqueta : '${tipo.etiqueta} ${i + 1}',
          icon: Icons.person_outline,
          value: f.equipo[i],
          items: [
            const DropdownMenuItem(value: null, child: Text('Sin asignar (se asigna después)')),
            for (final p in elegibles)
              // La misma persona no puede ir en dos lugares del mismo servicio.
              if (!f.equipo.indexed.any((e) => e.$1 != i && e.$2 == p.id))
                DropdownMenuItem(value: p.id, child: Text('${p.nombre}${ocupada(p.id)}')),
            // Quien ya está asignado siempre debe poder mostrarse, aunque se haya desactivado después.
            if (f.equipo[i] != null && !elegibles.any((p) => p.id == f.equipo[i]))
              DropdownMenuItem(value: f.equipo[i], child: Text(nombreDeAsignada(todoElEquipo, f.equipo[i]!))),
          ],
          onChanged: (v) => setState(() => f.equipo[i] = v),
        ),
      ],
    ];
  }
}

class _AvisoConflicto extends StatelessWidget {
  const _AvisoConflicto(this.conflicto, {this.prefijo = ''});
  final Conflicto conflicto;

  /// "Servicio 2: " cuando la visita tiene varios, para saber a cuál se refiere el aviso.
  final String prefijo;

  @override
  Widget build(BuildContext context) {
    final duro = conflicto.esDuro;
    // Siempre ícono y texto: el color solo no basta (accesibilidad).
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(duro ? Icons.block : Icons.warning_amber_rounded, size: 18, color: duro ? Tokens.semanticRed : Tokens.semanticAmber),
          const SizedBox(width: 6),
          Expanded(child: Text('$prefijo${conflicto.mensaje}', style: TextStyle(color: duro ? Tokens.semanticRed : Tokens.semanticAmber))),
        ],
      ),
    );
  }
}
