/// Deja solo caracteres que las fuentes estándar de un PDF saben dibujar (Latin-1: acentos, ñ, ü...).
/// Lo demás (rayas largas, comillas curvas, viñetas) se cambia por su equivalente simple o por "?".
/// Sin esto el PDF sale con huecos si alguien pega un texto con comillas tipográficas.
String textoPdf(String texto) {
  const reemplazos = {
    '–': '-',
    '—': '-',
    '‘': "'",
    '’': "'",
    '“': '"',
    '”': '"',
    '…': '...',
    '•': '*',
  };
  final b = StringBuffer();
  for (final r in texto.runes) {
    final c = String.fromCharCode(r);
    if (reemplazos.containsKey(c)) {
      b.write(reemplazos[c]);
    } else if (r == 9 || r == 10 || (r >= 32 && r <= 255)) {
      b.write(c);
    } else {
      b.write('?');
    }
  }
  return b.toString();
}
