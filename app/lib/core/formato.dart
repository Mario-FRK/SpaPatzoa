/// Pesos mexicanos desde centavos enteros: `110000` -> `$1,100`, `35050` -> `$350.50`.
/// El dinero viaja siempre en centavos enteros: con decimales binarios, sumar muchas
/// ventas puede dejar centavos de diferencia en el registro contable.
String formatearPesos(int centavos) {
  final pesos = centavos ~/ 100;
  final cent = centavos % 100;
  final miles = pesos.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return cent == 0 ? '\$$miles' : '\$$miles.${cent.toString().padLeft(2, '0')}';
}

/// Lee lo que escribe una persona (`1100`, `1,100`, `$1,100.50`) y lo pasa a centavos.
/// Devuelve null si no es un monto válido o es negativo.
int? leerPesos(String texto) {
  final limpio = texto.replaceAll(RegExp(r'[\s\$,]'), '');
  if (limpio.isEmpty) return null;
  // Se valida el formato a mano: double.tryParse acepta cosas como "1e3" o "NaN".
  final m = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(limpio);
  if (m == null) return null;
  final pesos = int.parse(m.group(1)!);
  final cent = m.group(2) == null ? 0 : int.parse(m.group(2)!.padRight(2, '0'));
  return pesos * 100 + cent;
}

/// Minúsculas y sin acentos, para que "reflexologia" encuentre "Reflexología".
String sinAcentos(String s) {
  const de = 'áàäâéèëêíìïîóòöôúùüûñÁÀÄÂÉÈËÊÍÌÏÎÓÒÖÔÚÙÜÛÑ';
  const a = 'aaaaeeeeiiiioooouuuunAAAAEEEEIIIIOOOOUUUUN';
  final b = StringBuffer();
  for (final c in s.split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : a[i]);
  }
  return b.toString().toLowerCase();
}

/// Nombre de archivo seguro a partir de un nombre: "Masaje con Bambú" -> "masaje-con-bambu".
/// Las fotos se encuentran por este nombre, así que quien las copia no necesita registrarlas en ningún lado.
String slug(String s) {
  final base = sinAcentos(s).replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  return base.replaceAll(RegExp(r'^-+|-+$'), '');
}
