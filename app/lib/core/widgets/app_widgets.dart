import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../fechas.dart';
import '../theme/app_theme.dart';

/// Campo de formulario único de la app. Todo `TextField` pasa por aquí para que el relleno,
/// el ícono prefijo y los bordes (reposo/foco) no se inventen en cada pantalla.
/// El ícono prefijo es obligatorio por la misma razón.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.label,
    required this.icon,
    this.controller,
    this.validator,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.suffix,
    this.autofillHints,
    this.onSubmitted,
    this.onChanged,
    this.enabled = true,
    this.maxLines = 1,
    this.minLines,
    this.inputFormatters,
  });

  final String label;
  final IconData icon;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final Widget? suffix;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  /// Para textos largos (notas): más de una línea y que crezca al escribir.
  final int maxLines;
  final int? minLines;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      obscureText: obscureText,
      autofillHints: autofillHints,
      onFieldSubmitted: onSubmitted,
      onChanged: onChanged,
      enabled: enabled,
      inputFormatters: inputFormatters,
      maxLines: obscureText ? 1 : maxLines,
      minLines: obscureText ? 1 : minLines,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        suffixIcon: suffix,
      ),
    );
  }
}

/// Tarjeta única: relleno con el acento a baja opacidad y borde del mismo tono
/// (los define el tema). Si recibe `onTap`, se vuelve interactiva.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.selected = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// Marca la tarjeta elegida en una lista: relleno más fuerte y borde del acento sólido.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return Card(
      clipBehavior: Clip.antiAlias,
      color: selected ? Tokens.accent.withValues(alpha: 0.3) : null,
      shape: selected
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Tokens.radius),
              side: const BorderSide(color: Tokens.accent, width: 1.5),
            )
          : null,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

/// Rol del color en un botón de acción. `primary` usa el acento; el resto son semánticos
/// y solo se usan en acciones puntuales.
enum ActionTone { primary, confirm, cancel, warn, export }

/// Botón de acción tipo píldora: el único lugar donde se usa el segundo radio.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.tone = ActionTone.primary,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final ActionTone tone;
  final bool loading;

  Color get _color => switch (tone) {
    ActionTone.primary => Tokens.accent,
    ActionTone.confirm => Tokens.semanticGreen,
    ActionTone.cancel => Tokens.semanticRed,
    ActionTone.warn => Tokens.semanticAmber,
    ActionTone.export => Tokens.semanticBlue,
  };

  // Sobre el acento (verde claro) el texto va oscuro; sobre los semánticos, blanco.
  Color get _onColor =>
      tone == ActionTone.primary ? Tokens.onAccent : Colors.white;

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: _onColor),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20),
                const SizedBox(width: 8),
              ],
              Text(label),
            ],
          );
    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: _color,
        foregroundColor: _onColor,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tokens.radiusPill),
        ),
      ),
      child: child,
    );
  }
}

/// Panel centrado cuyo ancho es una FRACCIÓN de la pantalla (no un tamaño fijo): ocupa casi
/// todo en teléfono y se estrecha en tablet y escritorio.
class FractionalPanel extends StatelessWidget {
  const FractionalPanel({
    super.key,
    required this.child,
    this.factorAnchoGrande = 0.38,
  });

  final Widget child;

  /// Fracción del ancho que ocupa en pantallas grandes (≥ 1000 px). Los formularios cortos van
  /// angostos; las pantallas con listas largas piden más.
  final double factorAnchoGrande;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final factor = width >= 1000
        ? factorAnchoGrande
        : (width >= 600 ? 0.6 : 0.92);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: FractionallySizedBox(widthFactor: factor, child: child),
      ),
    );
  }
}

/// Selector de una opción, con el mismo estilo de campo que AppTextField.
class AppDropdownField<T> extends StatelessWidget {
  const AppDropdownField({
    super.key,
    required this.label,
    required this.icon,
    required this.items,
    required this.onChanged,
    this.value,
    this.validator,
  });

  final String label;
  final IconData icon;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String? Function(T?)? validator;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      items: items,
      onChanged: onChanged,
      validator: validator,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
    );
  }
}

/// Marco común de los diálogos de captura: título, contenido que se desplaza si no cabe (por
/// ejemplo con el teclado abierto en la tablet) y los dos botones de siempre.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.titulo,
    required this.child,
    required this.etiquetaGuardar,
    required this.onGuardar,
    this.tono = ActionTone.primary,
  });

  final String titulo;
  final Widget child;
  final String etiquetaGuardar;
  final VoidCallback onGuardar;
  final ActionTone tono;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(titulo),
      scrollable: true,
      content: child,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        PillButton(label: etiquetaGuardar, tone: tono, onPressed: onGuardar),
      ],
    );
  }
}

/// Fecha escrita como día/mes/año, con las barras puestas automáticamente, y un calendario opcional.
/// Se puede teclear porque en el mostrador es más rápido que navegar el calendario.
class AppDateField extends StatelessWidget {
  const AppDateField({
    super.key,
    required this.label,
    required this.controller,
    this.validator,
    this.textInputAction,
    this.onChanged,
    this.primeraFecha,
    this.ultimaFecha,
  });

  final String label;
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final TextInputAction? textInputAction;
  final ValueChanged<DateTime>? onChanged;

  /// Límites del calendario. Para reservas: un año atrás (se registran citas de hoy ya pasadas) y uno adelante.
  final DateTime? primeraFecha;
  final DateTime? ultimaFecha;

  Future<void> _elegir(BuildContext context) async {
    final hoy = DateTime.now();
    final elegida = await showDatePicker(
      context: context,
      initialDate: leerFecha(controller.text) ?? hoy,
      firstDate: primeraFecha ?? DateTime(hoy.year - 1, hoy.month, hoy.day),
      lastDate: ultimaFecha ?? DateTime(hoy.year + 1, hoy.month, hoy.day),
    );
    if (elegida == null) return;
    controller.text = formatearFecha(elegida);
    onChanged?.call(elegida);
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: TextInputType.number,
      textInputAction: textInputAction,
      inputFormatters: [_FormatoFecha()],
      onChanged: (t) {
        final f = leerFecha(t);
        if (f != null) onChanged?.call(f);
      },
      decoration: InputDecoration(
        labelText: label,
        hintText: 'dd/mm/aaaa',
        prefixIcon: const Icon(Icons.event_outlined),
        suffixIcon: IconButton(
          tooltip: 'Elegir en el calendario',
          icon: const Icon(Icons.calendar_month_outlined),
          onPressed: () => _elegir(context),
        ),
      ),
    );
  }
}

/// Deja solo dígitos (máximo 8) y pone las barras de dd/mm/aaaa mientras se escribe.
class _FormatoFecha extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) {
    final d = nuevo.text.replaceAll(RegExp(r'\D'), '');
    final dig = d.length > 8 ? d.substring(0, 8) : d;
    final b = StringBuffer();
    for (var i = 0; i < dig.length; i++) {
      if (i == 2 || i == 4) b.write('/');
      b.write(dig[i]);
    }
    final texto = b.toString();
    return TextEditingValue(text: texto, selection: TextSelection.collapsed(offset: texto.length));
  }
}

/// Hora en formato de 24 horas escrita como hh:mm, con los dos puntos puestos solos, y un reloj opcional.
class AppTimeField extends StatelessWidget {
  const AppTimeField({
    super.key,
    required this.label,
    required this.controller,
    this.validator,
    this.textInputAction,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final TextInputAction? textInputAction;
  final ValueChanged<int>? onChanged;

  Future<void> _elegir(BuildContext context) async {
    final actual = leerHora(controller.text) ?? 10 * 60;
    final elegida = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: actual ~/ 60, minute: actual % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (elegida == null) return;
    final min = elegida.hour * 60 + elegida.minute;
    controller.text = formatearHora(min);
    onChanged?.call(min);
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: TextInputType.number,
      textInputAction: textInputAction,
      inputFormatters: [_FormatoHora()],
      onChanged: (t) {
        final m = leerHora(t);
        if (m != null) onChanged?.call(m);
      },
      decoration: InputDecoration(
        labelText: label,
        hintText: 'hh:mm',
        prefixIcon: const Icon(Icons.schedule_outlined),
        suffixIcon: IconButton(
          tooltip: 'Elegir en el reloj',
          icon: const Icon(Icons.access_time),
          onPressed: () => _elegir(context),
        ),
      ),
    );
  }
}

/// Deja solo dígitos (máximo 4) y pone los dos puntos de hh:mm mientras se escribe.
class _FormatoHora extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) {
    final d = nuevo.text.replaceAll(RegExp(r'\D'), '');
    final dig = d.length > 4 ? d.substring(0, 4) : d;
    final texto = dig.length <= 2 ? dig : '${dig.substring(0, 2)}:${dig.substring(2)}';
    return TextEditingValue(text: texto, selection: TextSelection.collapsed(offset: texto.length));
  }
}
