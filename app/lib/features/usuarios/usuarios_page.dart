import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/auth_repository.dart';
import '../auth/modelos_auth.dart';
import 'usuarios.dart';

/// Administración de cuentas (solo administrador; el router lo protege además de ocultarlo del menú).
class UsuariosPage extends ConsumerStatefulWidget {
  const UsuariosPage({super.key});

  @override
  ConsumerState<UsuariosPage> createState() => _UsuariosPageState();
}

class _UsuariosPageState extends ConsumerState<UsuariosPage> {
  void _aviso(String texto) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));

  Future<void> _ejecutar(Future<void> Function() accion, String exito) async {
    try {
      await accion();
      if (mounted) _aviso(exito);
    } on UsuarioInvalido catch (e) {
      if (mounted) _aviso(e.mensaje);
    } catch (e) {
      // Un fallo de red u otro error inesperado no debe dejar la pantalla "como si hubiera funcionado".
      if (mounted) _aviso('No se pudo completar: $e');
    }
  }

  /// El alta se hace DENTRO del diálogo: si falla (correo repetido, sin red), el error se ve ahí y lo
  /// escrito se conserva, en vez de cerrar y obligar a empezar de nuevo.
  Future<String?> _crear(_DatosNuevo d) async {
    try {
      await ref.read(usuariosProvider.notifier).crear(nombre: d.nombre, correo: d.correo, rol: d.rol, contrasena: d.contrasena);
      return null;
    } on UsuarioInvalido catch (e) {
      return e.mensaje;
    } catch (e) {
      return 'No se pudo crear la cuenta: $e';
    }
  }

  Future<void> _nuevo() async {
    final nombre = await showDialog<String>(context: context, builder: (_) => _NuevoDialogo(crear: _crear));
    if (nombre != null && mounted) _aviso('Cuenta de $nombre creada');
  }

  Future<void> _editar(Usuario u, {required bool esUnoMismo}) async {
    final nuevo = await showDialog<Usuario>(
      context: context,
      builder: (_) => _EditarDialogo(usuario: u, esUnoMismo: esUnoMismo),
    );
    if (nuevo == null || !mounted) return;
    await _ejecutar(() => ref.read(usuariosProvider.notifier).actualizar(nuevo), 'Cambios guardados');
  }

  Future<void> _restablecer(Usuario u) async {
    final clave = await showDialog<String>(context: context, builder: (_) => _ContrasenaDialogo(nombre: u.nombre));
    if (clave == null || !mounted) return;
    await _ejecutar(
      () => ref.read(usuariosProvider.notifier).restablecerContrasena(u.id, clave),
      'Contraseña de ${u.nombre} cambiada',
    );
  }

  @override
  Widget build(BuildContext context) {
    final yo = ref.watch(sesionProvider)?.id;
    final usuarios = ref.watch(usuariosProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevo,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Nuevo usuario'),
      ),
      body: usuarios.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('No se pudieron cargar los usuarios: $e')),
        data: (lista) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Text('Usuarios', style: context.sectionTitle),
            const SizedBox(height: 4),
            const Text(
              'Quién puede entrar a la app. Las masajistas no necesitan cuenta: se administran en "Masajistas".',
            ),
            const SizedBox(height: 16),
            for (final u in lista)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _TarjetaUsuario(
                  usuario: u,
                  esUnoMismo: u.id == yo,
                  onEditar: () => _editar(u, esUnoMismo: u.id == yo),
                  onRestablecer: () => _restablecer(u),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TarjetaUsuario extends StatelessWidget {
  const _TarjetaUsuario({
    required this.usuario,
    required this.esUnoMismo,
    required this.onEditar,
    required this.onRestablecer,
  });

  final Usuario usuario;
  final bool esUnoMismo;
  final VoidCallback onEditar;
  final VoidCallback onRestablecer;

  @override
  Widget build(BuildContext context) {
    final u = usuario;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(u.rol == Rol.administrador ? Icons.admin_panel_settings_outlined : Icons.support_agent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(esUnoMismo ? '${u.nombre} (tú)' : u.nombre, style: Theme.of(context).textTheme.titleMedium),
                    Text(u.correo, style: context.metaStyle),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // El estado se dice con icono y texto, no solo con color.
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(u.rol.etiqueta),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(u.activo ? Icons.check_circle_outline : Icons.block, size: 16),
                  const SizedBox(width: 4),
                  Text(u.activo ? 'Activa' : 'Desactivada'),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                key: ValueKey('editar-${u.id}'),
                onPressed: onEditar,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar'),
              ),
              OutlinedButton.icon(
                key: ValueKey('clave-${u.id}'),
                onPressed: onRestablecer,
                icon: const Icon(Icons.lock_reset),
                label: const Text('Nueva contraseña'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DatosNuevo {
  const _DatosNuevo(this.nombre, this.correo, this.rol, this.contrasena);
  final String nombre;
  final String correo;
  final Rol rol;
  final String contrasena;
}

/// Campo de contraseña con ojo para verla: quien la inventa necesita comprobar lo que escribió.
class _CampoContrasena extends StatefulWidget {
  const _CampoContrasena({required this.controller, this.label = 'Contraseña'});
  final TextEditingController controller;
  final String label;

  @override
  State<_CampoContrasena> createState() => _CampoContrasenaState();
}

class _CampoContrasenaState extends State<_CampoContrasena> {
  bool _oculta = true;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      label: widget.label,
      icon: Icons.lock_outline,
      controller: widget.controller,
      obscureText: _oculta,
      validator: validarContrasena,
      suffix: IconButton(
        tooltip: _oculta ? 'Mostrar contraseña' : 'Ocultar contraseña',
        icon: Icon(_oculta ? Icons.visibility_outlined : Icons.visibility_off_outlined),
        onPressed: () => setState(() => _oculta = !_oculta),
      ),
    );
  }
}

class _NuevoDialogo extends StatefulWidget {
  const _NuevoDialogo({required this.crear});

  /// Intenta crear la cuenta; devuelve el mensaje de error, o null si salió bien.
  final Future<String?> Function(_DatosNuevo) crear;

  @override
  State<_NuevoDialogo> createState() => _NuevoDialogoState();
}

class _NuevoDialogoState extends State<_NuevoDialogo> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _correo = TextEditingController();
  final _clave = TextEditingController();
  Rol _rol = Rol.recepcionista;
  String? _error;
  bool _creando = false;

  Future<void> _guardar() async {
    if (_creando || !_form.currentState!.validate()) return;
    setState(() {
      _creando = true;
      _error = null;
    });
    final nombre = _nombre.text.trim();
    final error = await widget.crear(_DatosNuevo(nombre, _correo.text.trim(), _rol, _clave.text));
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, nombre);
    } else {
      setState(() {
        _creando = false;
        _error = error;
      });
    }
  }

  @override
  void dispose() {
    _nombre.dispose();
    _correo.dispose();
    _clave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: 'Nuevo usuario',
      etiquetaGuardar: 'Crear cuenta',
      onGuardar: _guardar,
      child: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Nombre',
                icon: Icons.person_outline,
                controller: _nombre,
                textInputAction: TextInputAction.next,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Obligatorio' : null,
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Correo',
                icon: Icons.mail_outline,
                controller: _correo,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: validarCorreo,
              ),
              const SizedBox(height: 12),
              AppDropdownField<Rol>(
                label: 'Rol',
                icon: Icons.badge_outlined,
                value: _rol,
                items: [for (final r in Rol.values) DropdownMenuItem(value: r, child: Text(r.etiqueta))],
                onChanged: (v) => setState(() => _rol = v ?? _rol),
              ),
              const SizedBox(height: 12),
              _CampoContrasena(controller: _clave, label: 'Contraseña inicial'),
              const SizedBox(height: 8),
              const Text('Díselas a la persona. Mínimo 8 caracteres. Más adelante podrá cambiarla.'),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_error!, key: const ValueKey('error-alta'))),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EditarDialogo extends StatefulWidget {
  const _EditarDialogo({required this.usuario, required this.esUnoMismo});
  final Usuario usuario;
  final bool esUnoMismo;

  @override
  State<_EditarDialogo> createState() => _EditarDialogoState();
}

class _EditarDialogoState extends State<_EditarDialogo> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _nombre = TextEditingController(text: widget.usuario.nombre);
  late Rol _rol = widget.usuario.rol;
  late bool _activo = widget.usuario.activo;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: 'Editar usuario',
      etiquetaGuardar: 'Guardar',
      onGuardar: () {
        if (!_form.currentState!.validate()) return;
        Navigator.pop(context, widget.usuario.copyWith(nombre: _nombre.text.trim(), rol: _rol, activo: _activo));
      },
      child: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.usuario.correo),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Nombre',
                icon: Icons.person_outline,
                controller: _nombre,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Obligatorio' : null,
              ),
              const SizedBox(height: 12),
              AppDropdownField<Rol>(
                label: 'Rol',
                icon: Icons.badge_outlined,
                value: _rol,
                items: [for (final r in Rol.values) DropdownMenuItem(value: r, child: Text(r.etiqueta))],
                // Quitarse el rol a uno mismo es la forma más fácil de quedarse fuera: se pide a otra administradora.
                onChanged: widget.esUnoMismo ? null : (v) => setState(() => _rol = v ?? _rol),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Activa'),
                subtitle: Text(
                  widget.esUnoMismo
                      ? 'No puedes desactivar ni cambiar el rol de tu propia cuenta: pídeselo a otra administradora.'
                      : 'Una cuenta desactivada ya no puede entrar. Sus reservas y cobros se conservan.',
                ),
                value: _activo,
                onChanged: widget.esUnoMismo ? null : (v) => setState(() => _activo = v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContrasenaDialogo extends StatefulWidget {
  const _ContrasenaDialogo({required this.nombre});
  final String nombre;

  @override
  State<_ContrasenaDialogo> createState() => _ContrasenaDialogoState();
}

class _ContrasenaDialogoState extends State<_ContrasenaDialogo> {
  final _form = GlobalKey<FormState>();
  final _clave = TextEditingController();

  @override
  void dispose() {
    _clave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      titulo: 'Nueva contraseña',
      etiquetaGuardar: 'Cambiar',
      onGuardar: () {
        if (!_form.currentState!.validate()) return;
        Navigator.pop(context, _clave.text);
      },
      child: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Para ${widget.nombre}. Díselas en persona; la app no la guarda.'),
              const SizedBox(height: 12),
              _CampoContrasena(controller: _clave, label: 'Contraseña nueva'),
            ],
          ),
        ),
      ),
    );
  }
}
