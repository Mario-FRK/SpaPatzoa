import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/widgets/app_widgets.dart';
import 'cabinas.dart';

/// Alta o edición de una cabina. Devuelve la cabina lista, o null si se cancela.
Future<Cabina?> pedirCabina(BuildContext context, {Cabina? existente}) {
  return showDialog<Cabina>(
    context: context,
    builder: (_) => _CabinaDialogo(existente: existente),
  );
}

class _CabinaDialogo extends StatefulWidget {
  const _CabinaDialogo({this.existente});
  final Cabina? existente;

  @override
  State<_CabinaDialogo> createState() => _CabinaDialogoState();
}

class _CabinaDialogoState extends State<_CabinaDialogo> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombre;
  late final TextEditingController _notas;
  late bool _activa;

  @override
  void initState() {
    super.initState();
    _nombre = TextEditingController(text: widget.existente?.nombre ?? '');
    _notas = TextEditingController(text: widget.existente?.notas ?? '');
    _activa = widget.existente?.activa ?? true;
  }

  @override
  void dispose() {
    _nombre.dispose();
    _notas.dispose();
    super.dispose();
  }

  void _guardar() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      Cabina(
        id: widget.existente?.id ?? const Uuid().v7(),
        nombre: _nombre.text.trim(),
        notas: _notas.text.trim(),
        activa: _activa,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: widget.existente == null ? 'Nueva cabina' : 'Editar cabina',
      etiquetaGuardar: 'Guardar',
      onGuardar: _guardar,
      child: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Nombre',
                icon: Icons.meeting_room_outlined,
                controller: _nombre,
                textInputAction: TextInputAction.next,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Obligatorio' : null,
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Notas (opcional)',
                icon: Icons.info_outline,
                controller: _notas,
                minLines: 1,
                maxLines: 3,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Activa'),
                subtitle: const Text(
                  'Una cabina inactiva (en mantenimiento, por ejemplo) no se ofrece al reservar.',
                ),
                value: _activa,
                onChanged: (v) => setState(() => _activa = v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
