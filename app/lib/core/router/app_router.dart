import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/agenda/agenda_page.dart';
import '../../features/auth/auth_page.dart';
import '../../features/auth/auth_repository.dart';
import '../../features/cabinas/cabinas_page.dart';
import '../../features/clientes/clientes_page.dart';
import '../../features/home/home_page.dart';
import '../../features/masajistas/masajistas_page.dart';
import '../../features/reportes/reportes_page.dart';
import '../../features/servicios/servicios_page.dart';
import '../../features/usuarios/usuarios_page.dart';
import '../widgets/app_shell.dart';

/// Avisa al router cuando cambia la sesión, para que reevalúe a dónde mandar al usuario.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen(sesionProvider, (_, _) => notifyListeners());
  }
}

abstract class Rutas {
  static const ingresar = '/ingresar';
  static const inicio = '/';
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: Rutas.inicio,
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final perfil = ref.read(sesionProvider);

      // Sin sesión, solo la pantalla de ingreso.
      if (perfil == null) return loc == Rutas.ingresar ? null : Rutas.ingresar;
      if (loc == Rutas.ingresar) return Rutas.inicio;

      // Escribir la dirección a mano no debe saltarse el menú: las rutas solo-admin se
      // protegen aquí, no solo se ocultan. (La protección real de los datos irá en la base.)
      final protegida = destinos.any(
        (d) => d.soloAdmin && d.ruta != '/' && loc.startsWith(d.ruta),
      );
      if (protegida && !perfil.esAdministrador) return Rutas.inicio;
      return null;
    },
    routes: [
      GoRoute(path: Rutas.ingresar, builder: (_, _) => const AuthPage()),
      ShellRoute(
        builder: (_, state, child) =>
            AppShell(ubicacion: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: Rutas.inicio, builder: (_, _) => const HomePage()),
          GoRoute(path: '/agenda', builder: (_, _) => const AgendaPage()),
          GoRoute(path: '/clientes', builder: (_, _) => const ClientesPage()),
          GoRoute(path: '/servicios', builder: (_, _) => const ServiciosPage()),
          GoRoute(path: '/cabinas', builder: (_, _) => const CabinasPage()),
          GoRoute(
            path: '/masajistas',
            builder: (_, _) => const MasajistasPage(),
          ),
          GoRoute(
            path: '/reportes',
            builder: (_, _) => const ReportesPage(),
          ),
          GoRoute(path: '/usuarios', builder: (_, _) => const UsuariosPage()),
        ],
      ),
    ],
  );
});
