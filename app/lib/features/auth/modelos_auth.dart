/// Quién puede entrar y con qué permisos. Por ahora solo dos roles, como pidió Mario;
/// las masajistas NO usan el sistema (no tienen cuenta), solo aparecen como personal agendable.
enum Rol {
  administrador('Administrador'),
  recepcionista('Recepcionista');

  const Rol(this.etiqueta);
  final String etiqueta;
}

/// La sesión activa: quién es y qué rol tiene.
class Perfil {
  const Perfil({required this.id, required this.nombre, required this.rol});

  final String id;
  final String nombre;
  final Rol rol;

  bool get esAdministrador => rol == Rol.administrador;
}
