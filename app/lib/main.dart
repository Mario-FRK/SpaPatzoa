import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/auth_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // La sesión se recupera ANTES de dibujar: así quien recarga la página no ve parpadear el ingreso.
  final almacen = AlmacenSesionDispositivo(
    await SharedPreferences.getInstance(),
  );
  final repo = AuthRepositoryFalso();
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
