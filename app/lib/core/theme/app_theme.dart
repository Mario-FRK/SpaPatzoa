import 'package:flutter/material.dart';

/// Tokens visuales de Patzoa. Siguen la receta de docs/referencia-guia-diseno-medicapp.md:
/// UN acento, DOS radios, opacidades fijas y colores semánticos aparte.
///
/// Ninguna pantalla debe escribir un color o un radio literal: todo sale de aquí o del
/// ThemeData. Así, cambiar el acento (o el radio) es tocar un solo archivo.
class Tokens {
  Tokens._();

  /// El único acento de la app: verde esmeralda, el favorito del dueño. Se eligió un tono
  /// profundo (emerald-700) y no el verde claro del logo porque con texto blanco encima
  /// da 5.5:1 de contraste; el verde del logo sobre blanco apenas llega a 2:1.
  /// El logo conserva su propio verde: es una imagen, no parte del tema.
  static const accent = Color(0xFF047857);

  /// Texto e íconos que van SOBRE el acento.
  static const onAccent = Color(0xFFFFFFFF);

  /// Versión clara del mismo esmeralda, solo para texto e íconos en tema OSCURO,
  /// donde el acento profundo no contrasta contra el fondo. No es un segundo color de marca.
  static const accentOnDark = Color(0xFF34D399);

  /// Radio general: tarjetas, campos, chips, diálogos y botones normales.
  static const radius = 12.0;

  /// Radio "pill", reservado SOLO para botones de acción tipo píldora o flotantes.
  static const radiusPill = 28.0;

  /// El acento casi nunca va plano: se usa a baja opacidad en rellenos y bordes.
  static const fillAlpha = 0.12;
  static const borderAlpha = 0.4;

  /// Colores semánticos. Solo para botones de acción puntuales (cancelar, confirmar,
  /// exportar, advertir), nunca como color base de la interfaz.
  static const semanticRed = Color(0xFFC62828);
  static const semanticGreen = Color(0xFF2E7D32);
  static const semanticAmber = Color(0xFFB26A00);
  static const semanticBlue = Color(0xFF1565C0);
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;

  // En claro el acento sirve como texto; en oscuro se usa su versión clara.
  final accentForText = dark ? Tokens.accentOnDark : Tokens.accent;

  // Neutros: grises sin matiz para que el acento sea lo único con color.
  final surface = dark ? const Color(0xFF16181B) : const Color(0xFFFFFFFF);
  final onSurface = dark ? const Color(0xFFE6E8EB) : const Color(0xFF1F2328);
  final onSurfaceVariant = dark
      ? const Color(0xFF9AA3AD)
      : const Color(0xFF6B7280);
  final field = dark ? const Color(0xFF23272C) : const Color(0xFFF1F3F5);
  final outline = dark ? const Color(0xFF3A4046) : const Color(0xFFC9CED4);

  final scheme = ColorScheme(
    brightness: brightness,
    primary: Tokens.accent,
    onPrimary: Tokens.onAccent,
    secondary: Tokens.accent,
    onSecondary: Tokens.onAccent,
    error: Tokens.semanticRed,
    onError: Colors.white,
    surface: surface,
    onSurface: onSurface,
    onSurfaceVariant: onSurfaceVariant,
    surfaceContainerHighest: field,
    outline: outline,
    outlineVariant: outline,
    // Sin tinte: Material 3 pinta las superficies con el primario si no se anula,
    // y eso rompería la regla de "acento solo a baja opacidad y en lo interactivo".
    surfaceTint: Colors.transparent,
  );

  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Tokens.radius),
  );
  final tintedSide = BorderSide(
    color: Tokens.accent.withValues(alpha: Tokens.borderAlpha),
  );

  OutlineInputBorder fieldBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(Tokens.radius),
        borderSide: BorderSide(color: color, width: width),
      );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: surface,
    visualDensity: VisualDensity.standard,
  );

  return base.copyWith(
    // Un solo estilo de campo para toda la app: mismo relleno neutro, borde en reposo
    // discreto y borde de foco en el acento. El ícono prefijo cambia a acento al enfocar.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: field,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: fieldBorder(outline),
      enabledBorder: fieldBorder(outline),
      focusedBorder: fieldBorder(accentForText, 2),
      errorBorder: fieldBorder(Tokens.semanticRed),
      focusedErrorBorder: fieldBorder(Tokens.semanticRed, 2),
      labelStyle: TextStyle(color: onSurfaceVariant),
      floatingLabelStyle: TextStyle(color: accentForText),
      prefixIconColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? accentForText
            : onSurfaceVariant,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Tokens.accent,
      foregroundColor: Tokens.onAccent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Tokens.accent.withValues(alpha: Tokens.fillAlpha),
      shape: shape.copyWith(side: tintedSide),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Tokens.accent.withValues(alpha: Tokens.fillAlpha),
      side: tintedSide,
      shape: shape,
      labelStyle: TextStyle(color: onSurface),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Tokens.accent,
        foregroundColor: Tokens.onAccent,
        minimumSize: const Size(64, 48),
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: accentForText,
        minimumSize: const Size(64, 48),
        side: BorderSide(color: accentForText),
        shape: shape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: accentForText, shape: shape),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Tokens.accent,
      foregroundColor: Tokens.onAccent,
      shape: StadiumBorder(),
    ),
    // Navegación: el acento solo a baja opacidad en el indicador y sólido en el ícono elegido.
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: Tokens.accent.withValues(alpha: 0.35),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? accentForText
              : onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w400,
          color: s.contains(WidgetState.selected)
              ? accentForText
              : onSurfaceVariant,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: surface,
      indicatorColor: Tokens.accent.withValues(alpha: 0.35),
      selectedIconTheme: IconThemeData(color: accentForText),
      unselectedIconTheme: IconThemeData(color: onSurfaceVariant),
      selectedLabelTextStyle: TextStyle(
        color: accentForText,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: TextStyle(color: onSurfaceVariant),
    ),
    dialogTheme: DialogThemeData(shape: shape),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: shape,
    ),
    dividerTheme: DividerThemeData(
      color: outline.withValues(alpha: 0.6),
      space: 1,
    ),
  );
}

/// Jerarquía tipográfica de dos niveles, sin fuentes nuevas: solo peso y tamaño del tema.
extension TypeScale on BuildContext {
  /// Título de sección: negrita y algo más grande.
  TextStyle get sectionTitle => Theme.of(
    this,
  ).textTheme.titleMedium!.copyWith(fontSize: 18, fontWeight: FontWeight.w700);

  /// Labels y metadatos: gris y pequeño.
  TextStyle get metaStyle => Theme.of(this).textTheme.bodySmall!.copyWith(
    color: Theme.of(this).colorScheme.onSurfaceVariant,
  );
}
