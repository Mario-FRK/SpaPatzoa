import '../servicios/modelos_servicio.dart';

/// Ciclo de vida de una reserva. Mismo patrón que las citas de MedicApp: los estados finales no
/// se editan, y cancelar exige un motivo.
enum EstadoReserva {
  programada('Programada'),
  confirmada('Confirmada'),
  llego('Llegó'),
  enServicio('En servicio'),
  atendida('Atendida'),
  cancelada('Cancelada'),
  noAsistio('No asistió');

  const EstadoReserva(this.etiqueta);
  final String etiqueta;

  /// Cancelada y "no asistió" liberan la cabina; el resto la ocupa (la atendida también:
  /// ya ocurrió y no debe poder pisarse con otra).
  bool get ocupa => this != cancelada && this != noAsistio;

  bool get esFinal => this == atendida || this == cancelada || this == noAsistio;

  /// A qué estados se puede pasar desde este.
  Set<EstadoReserva> get siguientes => switch (this) {
    programada => {confirmada, llego, enServicio, cancelada, noAsistio},
    confirmada => {llego, enServicio, cancelada, noAsistio},
    llego => {enServicio, cancelada, noAsistio},
    enServicio => {atendida, cancelada},
    atendida || cancelada || noAsistio => const {},
  };
}

class TransicionInvalida implements Exception {
  const TransicionInvalida(this.mensaje);
  final String mensaje;
  @override
  String toString() => mensaje;
}

/// Una pieza de la reserva: un servicio, en un lugar, a una hora. Una reserva puede tener
/// varias (masaje y luego facial); hoy la pantalla crea una sola, pero el modelo ya lo admite.
///
/// Guarda una COPIA de la duración, la limpieza y el precio del servicio al momento de reservar:
/// si el catálogo cambia después, las reservas ya hechas no se mueven ni se recalculan.
class Partida {
  const Partida({
    required this.id,
    required this.servicioId,
    required this.servicioNombre,
    required this.inicio,
    required this.duracionMin,
    required this.limpiezaMin,
    required this.lugar,
    required this.grupal,
    required this.capacidad,
    required this.terapeutasRequeridos,
    required this.precioCentavos,
    this.cabinaIds = const [],
    this.personalIds = const [],
    this.personas = 1,
    this.zonas,
    this.terapeutasMin = 1,
  });

  /// Arma una partida copiando del [servicio] lo que debe quedar fijo.
  factory Partida.deServicio(
    Servicio servicio, {
    required String id,
    required DateTime inicio,
    List<String> cabinaIds = const [],
    List<String> personalIds = const [],
    int personas = 1,
    int? zonas,
  }) => Partida(
    id: id,
    servicioId: servicio.id,
    servicioNombre: servicio.nombre,
    inicio: inicio,
    duracionMin: servicio.duracionMin,
    limpiezaMin: servicio.limpiezaMin,
    lugar: servicio.lugar,
    grupal: servicio.grupal,
    capacidad: servicio.personasMax,
    terapeutasRequeridos: servicio.terapeutas,
    terapeutasMin: servicio.terapeutasMin,
    precioCentavos: calcularPrecio(servicio, personas: personas, zonas: zonas),
    cabinaIds: cabinaIds,
    personalIds: personalIds,
    personas: personas,
    zonas: zonas,
  );

  final String id;
  final String servicioId;
  final String servicioNombre;
  final DateTime inicio;
  final int duracionMin;
  final int limpiezaMin;
  final Lugar lugar;
  final bool grupal;

  /// Personas que caben a la vez en este servicio (cupo del temazcal; 2 en parejas).
  final int capacidad;
  /// Máximo de masajistas que admite la partida.
  final int terapeutasRequeridos;

  /// Mínimo para no considerarla "sin masajista".
  final int terapeutasMin;

  /// Total de la partida en centavos, ya calculado con personas y zonas. Cero si el precio es "según valoración".
  final int precioCentavos;

  /// Cabinas que ocupa: una normalmente, dos si una pareja pidió cabinas separadas, ninguna en el temazcal.
  final List<String> cabinaIds;

  /// Masajistas asignadas. Puede haber menos de las requeridas (o ninguna): se asignan después.
  final List<String> personalIds;
  final int personas;

  /// Zonas contratadas (solo servicios que se venden por zona); nulo = servicio completo.
  final int? zonas;

  DateTime get fin => inicio.add(Duration(minutes: duracionMin));

  /// La cabina (o el temazcal) sigue ocupada durante la limpieza. La masajista no: para ella termina en [fin].
  DateTime get finOcupacion => fin.add(Duration(minutes: limpiezaMin));

  Partida copyWith({
    DateTime? inicio,
    List<String>? cabinaIds,
    List<String>? personalIds,
    int? personas,
    int? zonas,
    int? precioCentavos,
  }) => Partida(
    id: id,
    servicioId: servicioId,
    servicioNombre: servicioNombre,
    inicio: inicio ?? this.inicio,
    duracionMin: duracionMin,
    limpiezaMin: limpiezaMin,
    lugar: lugar,
    grupal: grupal,
    capacidad: capacidad,
    terapeutasRequeridos: terapeutasRequeridos,
    terapeutasMin: terapeutasMin,
    precioCentavos: precioCentavos ?? this.precioCentavos,
    cabinaIds: cabinaIds ?? this.cabinaIds,
    personalIds: personalIds ?? this.personalIds,
    personas: personas ?? this.personas,
    zonas: zonas ?? this.zonas,
  );
}

/// Cuánto cuesta un servicio para [personas] y [zonas]. Es una función aparte para que la
/// pantalla y la reserva calculen igual.
int calcularPrecio(Servicio s, {int personas = 1, int? zonas}) {
  if (s.tipoPrecio == TipoPrecio.segunValoracion) return 0;
  if (zonas != null && s.precioZonaCentavos != null) return zonas * s.precioZonaCentavos!;
  final base = s.precioCentavos ?? 0;
  return s.tipoPrecio == TipoPrecio.porPersona ? base * personas : base;
}

class Reserva {
  const Reserva({
    required this.id,
    required this.clienteId,
    required this.partidas,
    required this.creadaEn,
    required this.creadaPor,
    this.estado = EstadoReserva.programada,
    this.notas = '',
    this.motivoCancelacion = '',
  });

  final String id;
  final String clienteId;
  final List<Partida> partidas;
  final DateTime creadaEn;

  /// Quién la capturó (nombre del usuario). Importa saber quién tomó cada reserva.
  final String creadaPor;
  final EstadoReserva estado;
  final String notas;
  final String motivoCancelacion;

  DateTime get inicio => partidas.map((p) => p.inicio).reduce((a, b) => a.isBefore(b) ? a : b);
  DateTime get fin => partidas.map((p) => p.fin).reduce((a, b) => a.isAfter(b) ? a : b);

  /// Lo que se cobrará: suma de las partidas. La app no cobra; este total alimenta el registro contable.
  int get totalCentavos => partidas.fold(0, (a, p) => a + p.precioCentavos);

  Reserva copyWith({List<Partida>? partidas, EstadoReserva? estado, String? notas, String? motivoCancelacion}) =>
      Reserva(
        id: id,
        clienteId: clienteId,
        creadaEn: creadaEn,
        creadaPor: creadaPor,
        partidas: partidas ?? this.partidas,
        estado: estado ?? this.estado,
        notas: notas ?? this.notas,
        motivoCancelacion: motivoCancelacion ?? this.motivoCancelacion,
      );

  /// Cambia de estado respetando el ciclo de vida. Cancelar exige motivo.
  Reserva conEstado(EstadoReserva nuevo, {String motivo = ''}) {
    if (estado.esFinal) {
      throw TransicionInvalida('La reserva ya está ${estado.etiqueta.toLowerCase()} y no se modifica');
    }
    if (nuevo != estado && !estado.siguientes.contains(nuevo)) {
      throw TransicionInvalida('No se puede pasar de ${estado.etiqueta} a ${nuevo.etiqueta}');
    }
    if (nuevo == EstadoReserva.cancelada && motivo.trim().isEmpty) {
      throw const TransicionInvalida('Para cancelar hay que escribir el motivo');
    }
    return copyWith(estado: nuevo, motivoCancelacion: nuevo == EstadoReserva.cancelada ? motivo.trim() : null);
  }
}
