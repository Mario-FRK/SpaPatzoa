import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/refrescable.dart';

import '../../core/formato.dart';

/// Una cabina doble del spa. Cada reserva ocupa una completa (no se comparte entre clientes);
/// una pareja usa una, o dos si pide cabinas separadas.
class Cabina {
  const Cabina({
    required this.id,
    required this.nombre,
    this.notas = '',
    this.activa = true,
  });

  final String id;
  final String nombre;
  final String notas;

  /// No se borra: las reservas pasadas la referencian. Una inactiva (en mantenimiento, por
  /// ejemplo) simplemente no se ofrece al reservar.
  final bool activa;

  Cabina copyWith({String? nombre, String? notas, bool? activa}) => Cabina(
    id: id,
    nombre: nombre ?? this.nombre,
    notas: notas ?? this.notas,
    activa: activa ?? this.activa,
  );
}

class CabinaDuplicada implements Exception {
  const CabinaDuplicada(this.nombre);
  final String nombre;
  @override
  String toString() => 'Ya existe una cabina llamada "$nombre"';
}

abstract class CabinasRepository {
  Future<List<Cabina>> listar();

  /// Crea o actualiza (por `id`). Lanza [CabinaDuplicada] si otro ya usa el nombre.
  Future<void> guardar(Cabina cabina);
}

/// Las 4 cabinas dobles de Patzoa, numeradas (aún sin nombres propios ni fotos).
List<Cabina> cabinasIniciales() {
  const uuid = Uuid();
  return [
    for (var i = 1; i <= 4; i++)
      Cabina(id: uuid.v7(), nombre: 'Cabina $i', notas: 'Cabina doble'),
  ];
}

class CabinasRepositoryFalso implements CabinasRepository {
  CabinasRepositoryFalso([List<Cabina>? iniciales])
    : _items = [...(iniciales ?? cabinasIniciales())];
  final List<Cabina> _items;

  @override
  Future<List<Cabina>> listar() async => List.unmodifiable(_items);

  @override
  Future<void> guardar(Cabina cabina) async {
    final clave = sinAcentos(cabina.nombre.trim());
    if (_items.any(
      (x) => x.id != cabina.id && sinAcentos(x.nombre.trim()) == clave,
    )) {
      throw CabinaDuplicada(cabina.nombre.trim());
    }
    final i = _items.indexWhere((x) => x.id == cabina.id);
    i < 0 ? _items.add(cabina) : _items[i] = cabina;
  }
}

final cabinasRepositoryProvider = Provider<CabinasRepository>(
  (ref) => CabinasRepositoryFalso(),
);

class CabinasNotifier extends AsyncNotifier<List<Cabina>> with Refrescable<List<Cabina>> {
  @override
  Future<List<Cabina>> build() => leer();

  @override
  Future<List<Cabina>> leer() => ref.read(cabinasRepositoryProvider).listar();

  Future<void> guardar(Cabina cabina) async {
    final repo = ref.read(cabinasRepositoryProvider);
    await repo.guardar(cabina);
    state = AsyncData(await repo.listar());
  }
}

final cabinasProvider = AsyncNotifierProvider<CabinasNotifier, List<Cabina>>(
  CabinasNotifier.new,
);
