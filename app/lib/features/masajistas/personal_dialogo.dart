import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/widgets/app_widgets.dart';
import 'personal.dart';

/// Alta o edición de una persona del equipo. Devuelve la persona lista, o null si se cancela.
Future<Personal?> pedirPersonal(BuildContext context, {Personal? existente}) {
  return showDialog<Personal>(
    context: context,
    builder: (_) => _PersonalDialogo(existente: existente),
  );
}

class _PersonalDialogo extends StatefulWidget {
  const _PersonalDialogo({this.existente});
  final Personal? existente;

  @override
  State<_PersonalDialogo> createState() => _PersonalDialogoState();
}

class _PersonalDialogoState extends State<_PersonalDialogo> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombre;
  late final TextEditingController _notas;
  late TipoPersonal _tipo;
  late bool _activo;

  @override
  void initState() {
    super.initState();
    final e = widget.existente;
    _nombre = TextEditingController(text: e?.nombre ?? '');
    _notas = TextEditingController(text: e?.notas ?? '');
    _tipo = e?.tipo ?? TipoPersonal.masajista;
    _activo = e?.activo ?? true;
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
      Personal(
        id: widget.existente?.id ?? const Uuid().v7(),
        nombre: _nombre.text.trim(),
        tipo: _tipo,
        notas: _notas.text.trim(),
        activo: _activo,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: widget.existente == null ? 'Nueva persona' : 'Editar persona',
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
                icon: Icons.person_outline,
                controller: _nombre,
                textInputAction: TextInputAction.next,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Obligatorio' : null,
              ),
              const SizedBox(height: 12),
              AppDropdownField<TipoPersonal>(
                label: 'Puesto',
                icon: Icons.badge_outlined,
                value: _tipo,
                items: [
                  for (final t in TipoPersonal.values)
                    DropdownMenuItem(value: t, child: Text(t.etiqueta)),
                ],
                onChanged: (v) => setState(() => _tipo = v ?? _tipo),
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
                title: const Text('Activo'),
                subtitle: const Text(
                  'Una persona inactiva no recibe reservas nuevas, pero conserva su historial.',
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
