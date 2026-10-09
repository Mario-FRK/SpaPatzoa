import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../core/widgets/app_widgets.dart';
import 'clientes.dart';

/// Alta o edición de un cliente. Devuelve el cliente listo, o null si se cancela.
/// El guardado (y el aviso de teléfono repetido) lo hace quien lo abre.
Future<Cliente?> pedirCliente(
  BuildContext context, {
  Cliente? existente,
  required DateTime ahora,
}) {
  return showDialog<Cliente>(
    context: context,
    builder: (_) => _ClienteDialogo(existente: existente, ahora: ahora),
  );
}

class _ClienteDialogo extends StatefulWidget {
  const _ClienteDialogo({this.existente, required this.ahora});
  final Cliente? existente;
  final DateTime ahora;

  @override
  State<_ClienteDialogo> createState() => _ClienteDialogoState();
}

class _ClienteDialogoState extends State<_ClienteDialogo> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombre;
  late final TextEditingController _telefono;
  late final TextEditingController _correo;
  late final TextEditingController _cumple;
  late final TextEditingController _notas;
  late OrigenCliente? _origen;
  late bool _aceptaMensajes;
  late bool _activo;

  @override
  void initState() {
    super.initState();
    final e = widget.existente;
    _nombre = TextEditingController(text: e?.nombre ?? '');
    _telefono = TextEditingController(
      text: e == null ? '' : formatearTelefono(e.telefono),
    );
    _correo = TextEditingController(text: e?.correo ?? '');
    _cumple = TextEditingController(
      text: e != null && e.tieneCumple
          ? formatearDiaMes(e.cumpleDia!, e.cumpleMes!)
          : '',
    );
    _notas = TextEditingController(text: e?.notas ?? '');
    _origen = e?.origen;
    _aceptaMensajes = e?.aceptaMensajes ?? false;
    _activo = e?.activo ?? true;
  }

  @override
  void dispose() {
    for (final c in [_nombre, _telefono, _correo, _cumple, _notas]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _validarCorreo(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null; // opcional
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)
        ? null
        : 'Correo no válido';
  }

  String? _validarCumple(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null; // opcional
    return leerDiaMes(t) == null ? 'Usa día/mes, por ejemplo 18/10' : null;
  }

  void _guardar() {
    if (!_formKey.currentState!.validate()) return;
    final e = widget.existente;
    final cumple = leerDiaMes(_cumple.text);
    Navigator.pop(
      context,
      Cliente(
        id: e?.id ?? const Uuid().v7(),
        creadoEn: e?.creadoEn ?? widget.ahora,
        nombre: _nombre.text.trim(),
        telefono: soloDigitos(_telefono.text),
        correo: _correo.text.trim(),
        cumpleDia: cumple?.$1,
        cumpleMes: cumple?.$2,
        origen: _origen,
        notas: _notas.text.trim(),
        aceptaMensajes: _aceptaMensajes,
        activo: _activo,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: widget.existente == null ? 'Nuevo cliente' : 'Editar cliente',
      etiquetaGuardar: 'Guardar',
      onGuardar: _guardar,
      child: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Nombre',
                icon: Icons.person_outline,
                controller: _nombre,
                textInputAction: TextInputAction.next,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Obligatorio' : null,
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Teléfono',
                icon: Icons.phone_outlined,
                controller: _telefono,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                validator: validarTelefono,
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Correo (opcional)',
                icon: Icons.mail_outline,
                controller: _correo,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: _validarCorreo,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Cumpleaños (día/mes)',
                      icon: Icons.cake_outlined,
                      controller: _cumple,
                      keyboardType: TextInputType.number,
                      inputFormatters: [_FormatoDiaMes()],
                      validator: _validarCumple,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppDropdownField<OrigenCliente?>(
                      label: 'Cómo se enteró',
                      icon: Icons.campaign_outlined,
                      value: _origen,
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('Sin dato'),
                        ),
                        for (final o in OrigenCliente.values)
                          DropdownMenuItem(value: o, child: Text(o.etiqueta)),
                      ],
                      onChanged: (v) => setState(() => _origen = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Preferencias o notas (opcional)',
                icon: Icons.sticky_note_2_outlined,
                controller: _notas,
                minLines: 1,
                maxLines: 4,
              ),
              const SizedBox(height: 4),
              const Text(
                'Solo preferencias de trato. No anotes aquí datos médicos.',
                style: TextStyle(fontSize: 12),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Autoriza recibir mensajes'),
                subtitle: const Text(
                  'Recordatorios y avisos. Márcalo solo si la persona lo aceptó.',
                ),
                value: _aceptaMensajes,
                onChanged: (v) => setState(() => _aceptaMensajes = v),
              ),
              if (widget.existente != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Activo'),
                  subtitle: const Text(
                    'Un cliente archivado no aparece en las búsquedas, pero conserva su historial.',
                  ),
                  value: _activo,
                  onChanged: (v) => setState(() => _activo = v),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Deja solo dígitos (máximo 4) y pone la barra de dd/mm mientras se escribe.
class _FormatoDiaMes extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue anterior,
    TextEditingValue nuevo,
  ) {
    final d = nuevo.text.replaceAll(RegExp(r'\D'), '');
    final dig = d.length > 4 ? d.substring(0, 4) : d;
    final texto = dig.length <= 2
        ? dig
        : '${dig.substring(0, 2)}/${dig.substring(2)}';
    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}
