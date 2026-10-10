import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/env.dart';
import 'core/router/app_router.dart';
import 'core/supabase/acceso_supabase.dart';
import 'core/supabase/catalogo_supabase.dart';
import 'core/supabase/reservas_supabase.dart';
import 'core/theme/app_theme.dart';
import 'features/agenda/reservas_repository.dart';
import 'features/auth/auth_repository.dart';
import 'features/cabinas/cabinas.dart';
import 'features/clientes/clientes.dart';
import 'features/masajistas/personal.dart';
import 'features/pagos/movimientos.dart';
import 'features/servicios/servicios_repository.dart';
import 'features/usuarios/usuarios.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // La sesión se recupera ANTES de dibujar: así quien recarga la página no ve parpadear el ingreso.
  final almacen = AlmacenSesionDispositivo(
    await SharedPreferences.getInstance(),
  );
  // Con env.json (URL y llave pública de Supabase) se usa la base real; sin él, el modo de prueba en memoria.
  final conBase = Env.configurado;
  if (conBase) {
    await Supabase.initialize(url: Env.url, publishableKey: Env.llave);
  }
  final c = conBase ? Supabase.instance.client : null;
  final AuthRepository repo = c == null
      ? AuthRepositoryFalso()
      : AuthRepositorySupabase(c);
  final id = almacen.leer();
  final perfil = id == null ? null : await repo.restaurar(id);
  // Una sesión guardada de alguien que ya no existe se limpia, no se deja colgada.
  if (id != null && perfil == null) await almacen.guardar(null);

  runApp(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        almacenSesionProvider.overrideWithValue(almacen),
        sesionInicialProvider.overrideWithValue(perfil),
        if (c != null) ...[
          serviciosRepositoryProvider.overrideWithValue(
            ServiciosRepositorySupabase(c),
          ),
          cabinasRepositoryProvider.overrideWithValue(
            CabinasRepositorySupabase(c),
          ),
          personalRepositoryProvider.overrideWithValue(
            PersonalRepositorySupabase(c),
          ),
          clientesRepositoryProvider.overrideWithValue(
            ClientesRepositorySupabase(c),
          ),
          reservasRepositoryProvider.overrideWithValue(
            ReservasRepositorySupabase(c),
          ),
          movimientosRepositoryProvider.overrideWithValue(
            MovimientosRepositorySupabase(c),
          ),
          usuariosRepositoryProvider.overrideWithValue(
            UsuariosRepositorySupabase(c),
          ),
        ],
      ],
      child: const PatzoaApp(),
    ),
  );
}

class PatzoaApp extends ConsumerWidget {
  const PatzoaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Patzoa',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      // Solo español de México, como se decidió: fechas y calendarios salen en es_MX.
      locale: const Locale('es', 'MX'),
      supportedLocales: const [Locale('es', 'MX')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
