// Fechas civiles (sin hora), como las de nacimiento. Viven en core porque las usan tanto los
// campos de formulario compartidos como los módulos.

/// Formato que espera la base para una columna `date`: aaaa-mm-dd.
String fechaIso(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';

/// Formato que ve la persona: dd/mm/aaaa.
String formatearFecha(DateTime f) =>
    '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year.toString().padLeft(4, '0')}';

/// "dd/mm/aaaa" -> fecha, o nulo si no es una fecha real. Se comprueba que al reconstruirla salgan
/// los mismos números: así "31/02/2020" no se corre en silencio al 2 de marzo.
DateTime? leerFecha(String texto) {
  final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(texto.trim());
  if (m == null) return null;
  final d = int.parse(m.group(1)!);
  final mes = int.parse(m.group(2)!);
  final a = int.parse(m.group(3)!);
  final fecha = DateTime(a, mes, d);
  if (fecha.year != a || fecha.month != mes || fecha.day != d) return null;
  return fecha;
}

/// dd/mm/aaaa hh:mm en hora local. Para vencimientos y registros con hora.
String formatearFechaHora(DateTime f) {
  final l = f.toLocal();
  return '${formatearFecha(l)} ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// "hh:mm" (24 horas) -> minutos desde la medianoche, o nulo si no es una hora real.
int? leerHora(String texto) {
  final m = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(texto.trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return h * 60 + min;
}

/// Minutos desde la medianoche -> "hh:mm".
String formatearHora(int minutos) =>
    '${(minutos ~/ 60).toString().padLeft(2, '0')}:${(minutos % 60).toString().padLeft(2, '0')}';

const _diasSemana = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
const _meses = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// "miércoles 1 de octubre de 2026". A mano y no con intl para no depender de inicializar datos de idioma.
String formatearFechaLarga(DateTime f) =>
    '${_diasSemana[f.weekday - 1]} ${f.day} de ${_meses[f.month - 1]} de ${f.year}';

/// Medianoche local del día de [f].
DateTime inicioDelDia(DateTime f) => DateTime(f.year, f.month, f.day);

bool mismoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Hora local de un instante como "hh:mm".
String horaLocal(DateTime f) {
  final l = f.toLocal();
  return formatearHora(l.hour * 60 + l.minute);
}

/// Lunes de la semana de [f] (medianoche local). La semana va de lunes a domingo, igual que en Configuración.
DateTime inicioDeSemana(DateTime f) {
  final d = inicioDelDia(f);
  return DateTime(d.year, d.month, d.day - (d.weekday - 1));
}

/// "octubre de 2026".
String formatearMes(DateTime f) => '${_meses[f.month - 1]} de ${f.year}';

const _mesesCortos = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];
const diasCortos = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

/// "12 oct" (para ejes de gráficas y mensajes cortos).
String formatearDiaCorto(DateTime f) => '${f.day} ${_mesesCortos[f.month - 1]}';

/// "28 sep – 4 oct 2026" (o "5 – 11 oct 2026" si es el mismo mes).
String formatearSemana(DateTime lunes) {
  final fin = DateTime(lunes.year, lunes.month, lunes.day + 6);
  final ini = lunes.month == fin.month
      ? '${lunes.day}'
      : '${lunes.day} ${_mesesCortos[lunes.month - 1]}';
  final cierre = '${fin.day} ${_mesesCortos[fin.month - 1]} ${fin.year}';
  return '$ini – $cierre';
}
