enum CategoriaServicio {
  masajeIndividual('Masajes individuales'),
  masajePareja('Masajes en pareja'),
  diaDeSpa('Días de spa'),
  facial('Faciales y estéticos'),
  ritual('Rituales');

  const CategoriaServicio(this.etiqueta);
  final String etiqueta;
}

/// Cómo se cobra el servicio.
enum TipoPrecio {
  /// Un precio por el servicio completo (incluye parejas: el precio es por las dos personas).
  fijo('Precio fijo'),

  /// Se multiplica por el número de personas (Temazcal comunitario).
  porPersona('Por persona'),

  /// Sin precio hasta que se valora al cliente (verrugas y lunares).
  segunValoracion('Según valoración');

  const TipoPrecio(this.etiqueta);
  final String etiqueta;
}

/// Dónde se da. El temazcal es un espacio aparte de las cabinas.
enum Lugar {
  cabina('Cabina'),
  temazcal('Temazcal');

  const Lugar(this.etiqueta);
  final String etiqueta;
}

class Servicio {
  const Servicio({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.duracionMin,
    required this.tipoPrecio,
    this.precioCentavos,
    this.precioZonaCentavos,
    this.limpiezaMin = 10,
    this.personasMax = 1,
    this.terapeutas = 1,
    this.terapeutasMin = 1,
    this.lugar = Lugar.cabina,
    this.grupal = false,
    this.duracionPorConfirmar = false,
    this.notas = '',
    this.activo = true,
  });

  final String id;
  final String nombre;
  final CategoriaServicio categoria;
  final int duracionMin;
  final TipoPrecio tipoPrecio;

  /// En centavos. Nulo solo cuando el precio es "según valoración".
  final int? precioCentavos;

  /// Precio por zona (Drenaje Linfático, Masaje Reductivo); nulo si el servicio no se vende por zonas.
  final int? precioZonaCentavos;

  /// Minutos que la cabina queda ocupada después del servicio (limpieza y preparación).
  /// Cuenta como ocupación de la cabina, pero no de la masajista.
  final int limpiezaMin;

  /// Máximo de personas atendidas a la vez: 1 individual, 2 pareja, hasta 10 en el temazcal comunitario.
  final int personasMax;

  /// Máximo de masajistas a la vez (Danza 4 Manos y las parejas admiten 2).
  final int terapeutas;

  /// Mínimo con el que la reserva se considera atendida: una pareja puede llevar 1 o 2 (abierto, por
  /// decisión de Mario); Danza 4 Manos exige las 2. Por debajo del mínimo la agenda marca "sin masajista".
  final int terapeutasMin;
  final Lugar lugar;

  /// Sesión que se comparte: varias reservas distintas entran juntas si empiezan a la misma hora,
  /// hasta llenar [personasMax] (Temazcal comunitario). Si es falsa, la reserva usa el espacio sola.
  final bool grupal;

  /// La duración es un supuesto que nadie ha confirmado con el negocio; se muestra para no darla por buena.
  final bool duracionPorConfirmar;

  /// Avisos y contraindicaciones, por ejemplo "prenatal: a partir del 4.º mes".
  final String notas;

  /// Un servicio no se borra: se desactiva, porque las reservas pasadas lo referencian.
  final bool activo;

  Servicio copyWith({
    String? nombre,
    CategoriaServicio? categoria,
    int? duracionMin,
    TipoPrecio? tipoPrecio,
    int? Function()? precioCentavos,
    int? Function()? precioZonaCentavos,
    int? limpiezaMin,
    int? personasMax,
    int? terapeutas,
    int? terapeutasMin,
    Lugar? lugar,
    bool? grupal,
    bool? duracionPorConfirmar,
    String? notas,
    bool? activo,
  }) => Servicio(
    id: id,
    nombre: nombre ?? this.nombre,
    categoria: categoria ?? this.categoria,
    duracionMin: duracionMin ?? this.duracionMin,
    tipoPrecio: tipoPrecio ?? this.tipoPrecio,
    // Los precios admiten "poner en nulo", por eso se pasan como función.
    precioCentavos: precioCentavos != null
        ? precioCentavos()
        : this.precioCentavos,
    precioZonaCentavos: precioZonaCentavos != null
        ? precioZonaCentavos()
        : this.precioZonaCentavos,
    limpiezaMin: limpiezaMin ?? this.limpiezaMin,
    personasMax: personasMax ?? this.personasMax,
    terapeutas: terapeutas ?? this.terapeutas,
    terapeutasMin: terapeutasMin ?? this.terapeutasMin,
    lugar: lugar ?? this.lugar,
    grupal: grupal ?? this.grupal,
    duracionPorConfirmar: duracionPorConfirmar ?? this.duracionPorConfirmar,
    notas: notas ?? this.notas,
    activo: activo ?? this.activo,
  );

  /// Minutos totales que ocupa el espacio: servicio más limpieza.
  int get ocupacionMin => duracionMin + limpiezaMin;
}
