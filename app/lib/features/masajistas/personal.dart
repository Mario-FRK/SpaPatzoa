import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/refrescable.dart';

import '../../core/formato.dart';

/// Qué hace la persona. El temazcal lo dirige alguien distinto a las masajistas.
enum TipoPersonal {
  masajista('Masajista'),
  temazcalero('Temazcalero');

  const TipoPersonal(this.etiqueta);
  final String etiqueta;
}

/// Personal que da servicios. NO usa el sistema (no tiene cuenta ni agenda propia): solo es
/// alguien a quien recepción asigna reservas. Todas están siempre disponibles para agendar,
/// aunque no vayan todos los días.
class Personal {
  const Personal({
    required this.id,
    required this.nombre,
    this.tipo = TipoPersonal.masajista,
    this.notas = '',
    this.activo = true,
  });

  final String id;
  final String nombre;
  final TipoPersonal tipo;
  final String notas;

  /// No se borra: sus reservas pasadas la referencian. Inactiva = ya no se le asignan reservas nuevas.
  final bool activo;

  Personal copyWith({
    String? nombre,
    TipoPersonal? tipo,
    String? notas,
    bool? activo,
  }) => Personal(
    id: id,
    nombre: nombre ?? this.nombre,
    tipo: tipo ?? this.tipo,
    notas: notas ?? this.notas,
    activo: activo ?? this.activo,
  );
}

/// Cómo mostrar a una persona YA asignada a una reserva en un selector. El selector solo ofrece a
/// quien está activo, pero la reserva puede tener asignada a alguien que se desactivó después, o la
/// lista del equipo puede no haber cargado todavía; sin esta opción el selector se rompe porque su
/// valor no está entre sus opciones.
String nombreDeAsignada(Iterable<Personal> todos, String id) {
  final p = todos.where((x) => x.id == id).firstOrNull;
  if (p == null) return 'Asignada';
  return p.activo ? p.nombre : '${p.nombre} (inactivo)';
}

class PersonalDuplicado implements Exception {
  const PersonalDuplicado(this.nombre);
  final String nombre;
  @override
  String toString() => 'Ya existe una persona llamada "$nombre"';
}

abstract class PersonalRepository {
  Future<List<Personal>> listar();

  /// Crea o actualiza (por `id`). Lanza [PersonalDuplicado] si otra persona ya usa el nombre.
  Future<void> guardar(Personal persona);
}

/// Datos de PRUEBA para el demo (nombres inventados): 5 masajistas y 1 temazcalero.
/// Se reemplazan por el personal real de Patzoa cuando lo den.
List<Personal> personalInicial() {
  const uuid = Uuid();
  Personal p(String nombre, [TipoPersonal tipo = TipoPersonal.masajista]) =>
      Personal(id: uuid.v7(), nombre: nombre, tipo: tipo);
  return [
    p('Ana Torres'),
    p('Beatriz Salgado'),
    p('Carmen Ruiz'),
    p('Daniela Ortega'),
    p('Elena Vargas'),
    p('Fernando Cuevas', TipoPersonal.temazcalero),
  ];
}

class PersonalRepositoryFalso implements PersonalRepository {
  PersonalRepositoryFalso([List<Personal>? iniciales])
    : _items = [...(iniciales ?? personalInicial())];
  final List<Personal> _items;

  @override
  Future<List<Personal>> listar() async => List.unmodifiable(_items);

  @override
  Future<void> guardar(Personal persona) async {
    final clave = sinAcentos(persona.nombre.trim());
    if (_items.any(
      (x) => x.id != persona.id && sinAcentos(x.nombre.trim()) == clave,
    )) {
      throw PersonalDuplicado(persona.nombre.trim());
    }
    final i = _items.indexWhere((x) => x.id == persona.id);
    i < 0 ? _items.add(persona) : _items[i] = persona;
  }
}

final personalRepositoryProvider = Provider<PersonalRepository>(
  (ref) => PersonalRepositoryFalso(),
);

class PersonalNotifier extends AsyncNotifier<List<Personal>> with Refrescable<List<Personal>> {
  @override
  Future<List<Personal>> build() => leer();

  @override
  Future<List<Personal>> leer() => ref.read(personalRepositoryProvider).listar();

  Future<void> guardar(Personal persona) async {
    final repo = ref.read(personalRepositoryProvider);
    await repo.guardar(persona);
    state = AsyncData(await repo.listar());
  }
}

final personalProvider =
    AsyncNotifierProvider<PersonalNotifier, List<Personal>>(
      PersonalNotifier.new,
    );
