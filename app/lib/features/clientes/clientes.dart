import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/refrescable.dart';

import '../../core/formato.dart';

/// Cómo se enteró del spa. Sirve para saber qué canales traen clientes.
enum OrigenCliente {
  recomendacion('Recomendación'),
  redes('Redes sociales'),
  buscador('Búsqueda en internet'),
  local('Pasó por el local'),
  hotel('Hotel o convenio'),
  otro('Otro');

  const OrigenCliente(this.etiqueta);
  final String etiqueta;
}

/// Una persona que ha reservado o podría reservar. Se guarda lo mínimo útil para atenderla y
/// darle seguimiento; NO es un expediente: nada de datos médicos (los avisos de salud se
/// resuelven aparte, con consentimiento, cuando el negocio defina qué pregunta).
class Cliente {
  const Cliente({
    required this.id,
    required this.nombre,
    required this.telefono,
    required this.creadoEn,
    this.correo = '',
    this.cumpleDia,
    this.cumpleMes,
    this.origen,
    this.notas = '',
    this.aceptaMensajes = false,
    this.activo = true,
  });

  final String id;
  final String nombre;

  /// Solo dígitos (sin espacios ni guiones); es la llave para no duplicar clientes.
  final String telefono;
  final DateTime creadoEn;
  final String correo;

  /// Cumpleaños SIN año: basta para felicitar y es un dato menos que cuidar.
  final int? cumpleDia;
  final int? cumpleMes;
  final OrigenCliente? origen;

  /// Preferencias de trato (aceite favorito, presión del masaje...). No datos médicos.
  final String notas;

  /// Si autorizó recibir mensajes (recordatorios y avisos). Por omisión no: lo marca recepción
  /// cuando la persona lo acepta, no se da por hecho.
  final bool aceptaMensajes;

  /// No se borra: sus reservas pasadas la referencian. Inactivo = archivado.
  final bool activo;

  bool get tieneCumple => cumpleDia != null && cumpleMes != null;

  Cliente copyWith({
    String? nombre,
    String? telefono,
    String? correo,
    int? Function()? cumpleDia,
    int? Function()? cumpleMes,
    OrigenCliente? Function()? origen,
    String? notas,
    bool? aceptaMensajes,
    bool? activo,
  }) => Cliente(
    id: id,
    creadoEn: creadoEn,
    nombre: nombre ?? this.nombre,
    telefono: telefono ?? this.telefono,
    correo: correo ?? this.correo,
    cumpleDia: cumpleDia != null ? cumpleDia() : this.cumpleDia,
    cumpleMes: cumpleMes != null ? cumpleMes() : this.cumpleMes,
    origen: origen != null ? origen() : this.origen,
    notas: notas ?? this.notas,
    aceptaMensajes: aceptaMensajes ?? this.aceptaMensajes,
    activo: activo ?? this.activo,
  );
}

/// Deja solo los dígitos: "(777) 341-3529" -> "7773413529".
String soloDigitos(String s) => s.replaceAll(RegExp(r'\D'), '');

/// Un teléfono válido tiene entre 10 y 15 dígitos: 10 es el número mexicano; hasta 15 caben
/// los turistas con código de país. Devuelve el mensaje de error, o null si está bien.
String? validarTelefono(String? v) {
  final d = soloDigitos(v ?? '');
  if (d.isEmpty) return 'Obligatorio';
  if (d.length < 10) return 'Debe tener al menos 10 dígitos';
  if (d.length > 15) return 'Demasiados dígitos';
  return null;
}

/// "7773413529" -> "777 341 3529". Los números que no son de 10 dígitos se dejan como están.
String formatearTelefono(String digitos) {
  if (digitos.length != 10) return digitos;
  return '${digitos.substring(0, 3)} ${digitos.substring(3, 6)} ${digitos.substring(6)}';
}

/// Lee "dd/mm" y devuelve (día, mes), o null si no es una fecha real. Se valida contra un año
/// bisiesto (2000) para aceptar el 29 de febrero sin aceptar el 31 de abril.
(int, int)? leerDiaMes(String texto) {
  final m = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(texto.trim());
  if (m == null) return null;
  final d = int.parse(m.group(1)!);
  final mes = int.parse(m.group(2)!);
  final f = DateTime(2000, mes, d);
  if (f.month != mes || f.day != d) return null;
  return (d, mes);
}

String formatearDiaMes(int dia, int mes) =>
    '${dia.toString().padLeft(2, '0')}/${mes.toString().padLeft(2, '0')}';

/// Teléfono ya registrado a nombre de otro cliente.
class ClienteDuplicado implements Exception {
  const ClienteDuplicado(this.nombreExistente);
  final String nombreExistente;
  @override
  String toString() =>
      'Ese teléfono ya está registrado a nombre de $nombreExistente';
}

abstract class ClientesRepository {
  Future<List<Cliente>> listar();

  /// Crea o actualiza (por `id`). Lanza [ClienteDuplicado] si otro cliente tiene el mismo teléfono.
  Future<void> guardar(Cliente cliente);
}

/// Clientes de DEMOSTRACIÓN (nombres y teléfonos inventados, con la terminación 000 para que
/// nadie los confunda con reales). Los cumpleaños se calculan respecto a [ahora] para que el
/// filtro "cumpleaños de este mes" tenga algo que mostrar.
List<Cliente> clientesDemo(DateTime ahora) {
  const uuid = Uuid();
  Cliente c(
    String nombre,
    String tel,
    int mesesAtras, {
    int? dia,
    int? mes,
    OrigenCliente? origen,
    bool mensajes = false,
    String notas = '',
  }) => Cliente(
    id: uuid.v7(),
    nombre: nombre,
    telefono: tel,
    creadoEn: DateTime(ahora.year, ahora.month - mesesAtras, 1),
    cumpleDia: dia,
    cumpleMes: mes,
    origen: origen,
    aceptaMensajes: mensajes,
    notas: notas,
  );
  return [
    c(
      'Lucía Hernández',
      '7770000001',
      14,
      dia: 18,
      mes: ahora.month,
      origen: OrigenCliente.recomendacion,
      mensajes: true,
      notas: 'Prefiere presión suave.',
    ),
    c(
      'Marco Aguilar',
      '7770000002',
      9,
      dia: 2,
      mes: (ahora.month % 12) + 1,
      origen: OrigenCliente.redes,
    ),
    c(
      'Sofía Ramírez',
      '7770000003',
      6,
      origen: OrigenCliente.hotel,
      mensajes: true,
    ),
    c(
      'Jorge Medina',
      '7770000004',
      4,
      dia: 25,
      mes: ahora.month,
      origen: OrigenCliente.buscador,
    ),
    c(
      'Paola Díaz',
      '7770000005',
      3,
      origen: OrigenCliente.local,
      mensajes: true,
      notas: 'Prefiere aromas cítricos.',
    ),
    c('Ricardo Solís', '7770000006', 1, origen: OrigenCliente.recomendacion),
  ];
}

class ClientesRepositoryFalso implements ClientesRepository {
  ClientesRepositoryFalso([List<Cliente>? iniciales])
    : _items = [...(iniciales ?? clientesDemo(DateTime.now()))];
  final List<Cliente> _items;

  @override
  Future<List<Cliente>> listar() async => List.unmodifiable(_items);

  @override
  Future<void> guardar(Cliente cliente) async {
    final otro = _items.where(
      (x) => x.id != cliente.id && x.telefono == cliente.telefono,
    );
    if (otro.isNotEmpty) throw ClienteDuplicado(otro.first.nombre);
    final i = _items.indexWhere((x) => x.id == cliente.id);
    i < 0 ? _items.add(cliente) : _items[i] = cliente;
  }
}

final clientesRepositoryProvider = Provider<ClientesRepository>(
  (ref) => ClientesRepositoryFalso(),
);

/// "Ahora" como proveedor para poder fijarlo en las pruebas (filtro de cumpleaños del mes).
final ahoraProvider = Provider<DateTime>((ref) => DateTime.now());

class ClientesNotifier extends AsyncNotifier<List<Cliente>> with Refrescable<List<Cliente>> {
  @override
  Future<List<Cliente>> build() => leer();

  @override
  Future<List<Cliente>> leer() => ref.read(clientesRepositoryProvider).listar();

  Future<void> guardar(Cliente cliente) async {
    final repo = ref.read(clientesRepositoryProvider);
    await repo.guardar(cliente);
    state = AsyncData(await repo.listar());
  }
}

final clientesProvider = AsyncNotifierProvider<ClientesNotifier, List<Cliente>>(
  ClientesNotifier.new,
);

/// ¿El nombre o el teléfono coinciden con lo buscado? Sin acentos ni mayúsculas; los dígitos
/// se comparan aparte para que "341 35" encuentre "7773413529".
bool coincideBusqueda(Cliente c, String consulta) {
  final q = consulta.trim();
  if (q.isEmpty) return true;
  if (sinAcentos(c.nombre).contains(sinAcentos(q))) return true;
  final d = soloDigitos(q);
  return d.length >= 3 && c.telefono.contains(d);
}
