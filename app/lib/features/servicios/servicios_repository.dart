import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/refrescable.dart';

import '../../core/formato.dart';
import 'modelos_servicio.dart';
import 'servicios_iniciales.dart';

/// Ya existe otro servicio con ese nombre.
class ServicioDuplicado implements Exception {
  const ServicioDuplicado(this.nombre);
  final String nombre;
  @override
  String toString() => 'Ya existe un servicio llamado "$nombre"';
}

/// Contrato del catálogo. La app solo conoce esta interfaz; hoy la cumple un repositorio en
/// memoria y después se escribe la de Supabase sin tocar las pantallas.
abstract class ServiciosRepository {
  Future<List<Servicio>> listar();

  /// Crea o actualiza (por `id`). Lanza [ServicioDuplicado] si el nombre ya lo usa otro servicio.
  Future<void> guardar(Servicio servicio);
}

class ServiciosRepositoryFalso implements ServiciosRepository {
  ServiciosRepositoryFalso([List<Servicio>? iniciales])
    : _items = [...(iniciales ?? serviciosIniciales())];

  final List<Servicio> _items;

  @override
  Future<List<Servicio>> listar() async => List.unmodifiable(_items);

  @override
  Future<void> guardar(Servicio servicio) async {
    // Sin distinguir mayúsculas ni acentos: "Reflexologia" y "Reflexología" son el mismo servicio.
    final clave = sinAcentos(servicio.nombre.trim());
    final repetido = _items.any(
      (x) => x.id != servicio.id && sinAcentos(x.nombre.trim()) == clave,
    );
    if (repetido) throw ServicioDuplicado(servicio.nombre.trim());

    final i = _items.indexWhere((x) => x.id == servicio.id);
    if (i < 0) {
      _items.add(servicio);
    } else {
      _items[i] = servicio;
    }
  }
}

final serviciosRepositoryProvider = Provider<ServiciosRepository>(
  (ref) => ServiciosRepositoryFalso(),
);

class ServiciosNotifier extends AsyncNotifier<List<Servicio>> with Refrescable<List<Servicio>> {
  @override
  Future<List<Servicio>> build() => leer();

  @override
  Future<List<Servicio>> leer() => ref.read(serviciosRepositoryProvider).listar();

  Future<void> guardar(Servicio servicio) async {
    final repo = ref.read(serviciosRepositoryProvider);
    await repo.guardar(servicio);
    state = AsyncData(await repo.listar());
  }
}

final serviciosProvider =
    AsyncNotifierProvider<ServiciosNotifier, List<Servicio>>(
      ServiciosNotifier.new,
    );
