import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/auth_repository.dart';
import '../datos.dart';
import 'estado_datos.dart';

class Destino {
  const Destino(
    this.ruta,
    this.etiqueta,
    this.icono,
    this.iconoActivo, {
    this.soloAdmin = false,
  });
  final String ruta;
  final String etiqueta;
  final IconData icono;
  final IconData iconoActivo;

  /// Lo que maneja el dinero o la configuración del negocio no se ofrece a recepción.
  final bool soloAdmin;
}

/// Única lista de destinos: el menú y la protección de rutas del router salen de aquí,
/// así un módulo nuevo se agrega en un solo lugar y no queda visible sin estar protegido.
const destinos = [
  Destino('/', 'Inicio', Icons.home_outlined, Icons.home),
  Destino(
    '/agenda',
    'Agenda',
    Icons.calendar_month_outlined,
    Icons.calendar_month,
  ),
  Destino('/clientes', 'Clientes', Icons.contacts_outlined, Icons.contacts),
  Destino('/servicios', 'Servicios', Icons.spa_outlined, Icons.spa),
  Destino(
    '/cabinas',
    'Cabinas',
    Icons.meeting_room_outlined,
    Icons.meeting_room,
  ),
  Destino('/masajistas', 'Masajistas', Icons.groups_outlined, Icons.groups),
  Destino(
    '/reportes',
    'Reportes',
    Icons.bar_chart_outlined,
    Icons.bar_chart,
    soloAdmin: true,
  ),
  Destino(
    '/usuarios',
    'Usuarios',
    Icons.manage_accounts_outlined,
    Icons.manage_accounts,
    soloAdmin: true,
  ),
];

/// Marco común de las pantallas con sesión: barra superior y navegación lateral (tablet y
/// escritorio) o inferior (teléfono), con los mismos destinos.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.ubicacion, required this.child});

  final String ubicacion;
  final Widget child;

  /// Cada cuánto se vuelve a leer lo que hayan capturado otros equipos.
  static const cadaCuanto = Duration(seconds: 60);

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver {
  Timer? _reloj;
  bool _leyendo = false;
  bool _sinConexion = false;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reloj = Timer.periodic(AppShell.cadaCuanto, (_) => _refrescar());
  }

  @override
  void dispose() {
    _reloj?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Con la app en segundo plano no se gastan datos; al volver se lee de inmediato.
    _visible = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (state == AppLifecycleState.resumed) _refrescar();
  }

  Future<void> _refrescar() async {
    if (!mounted || _leyendo || !_visible) return;
    // Con un diálogo abierto no se cambian los datos debajo de quien está capturando.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _leyendo = true;
    var fallo = false;
    try {
      await ref.read(sesionProvider.notifier).revalidar();
      if (mounted && ref.read(sesionProvider) != null) await refrescarDatos(ref);
    } catch (_) {
      fallo = true;
    } finally {
      _leyendo = false;
    }
    if (mounted && fallo != _sinConexion) setState(() => _sinConexion = fallo);
  }

  @override
  Widget build(BuildContext context) {
    final ubicacion = widget.ubicacion;
    final child = EstadoDatos(sinConexion: _sinConexion, onReintentar: _refrescar, child: widget.child);
    final perfil = ref.watch(sesionProvider);
    final ancho = MediaQuery.sizeOf(context).width;
    final lateral = ancho >= 720;
    final visibles = [
      for (final d in destinos)
        if (!d.soloAdmin || (perfil?.esAdministrador ?? false)) d,
    ];
    final i = visibles.indexWhere(
      (d) => d.ruta != '/' && ubicacion.startsWith(d.ruta),
    );
    final indice = i == -1 ? 0 : i;

    void ir(int n) => context.go(visibles[n].ruta);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Patzoa'),
        actions: [
          if (perfil != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Center(child: Text(perfil.rol.etiqueta)),
            ),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(sesionProvider.notifier).cerrar(),
          ),
        ],
      ),
      body: lateral
          ? Row(
              children: [
                NavigationRail(
                  extended: ancho >= 1200,
                  selectedIndex: indice,
                  onDestinationSelected: ir,
                  labelType: ancho >= 1200
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  destinations: [
                    for (final d in visibles)
                      NavigationRailDestination(
                        icon: Icon(d.icono),
                        selectedIcon: Icon(d.iconoActivo),
                        label: Text(d.etiqueta),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            )
          : child,
      bottomNavigationBar: lateral ? null : _menuTelefono(context, visibles, indice, ir),
    );
  }

  /// Destinos fijos en la barra del teléfono; el resto va en "Más". Siete u ocho iconos no caben
  /// en 393 px (iPhone 16) con etiqueta legible ni con un dedo que acierte.
  static const _fijosEnTelefono = 4;

  Widget _menuTelefono(BuildContext context, List<Destino> visibles, int indice, void Function(int) ir) {
    if (visibles.length <= _fijosEnTelefono + 1) {
      return NavigationBar(
        selectedIndex: indice,
        onDestinationSelected: ir,
        destinations: [
          for (final d in visibles)
            NavigationDestination(icon: Icon(d.icono), selectedIcon: Icon(d.iconoActivo), label: d.etiqueta),
        ],
      );
    }
    final masIndice = _fijosEnTelefono;
    return NavigationBar(
      // Si la pantalla actual vive dentro de "Más", ese botón se ve elegido.
      selectedIndex: indice < _fijosEnTelefono ? indice : masIndice,
      onDestinationSelected: (n) async {
        if (n < _fijosEnTelefono) return ir(n);
        final elegido = await showModalBottomSheet<int>(
          context: context,
          showDragHandle: true,
          builder: (_) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var k = _fijosEnTelefono; k < visibles.length; k++)
                  ListTile(
                    key: ValueKey('mas-${visibles[k].ruta}'),
                    leading: Icon(k == indice ? visibles[k].iconoActivo : visibles[k].icono),
                    title: Text(visibles[k].etiqueta),
                    selected: k == indice,
                    onTap: () => Navigator.of(context).pop(k),
                  ),
              ],
            ),
          ),
        );
        if (elegido != null) ir(elegido);
      },
      destinations: [
        for (var k = 0; k < _fijosEnTelefono; k++)
          NavigationDestination(
            icon: Icon(visibles[k].icono),
            selectedIcon: Icon(visibles[k].iconoActivo),
            label: visibles[k].etiqueta,
          ),
        const NavigationDestination(icon: Icon(Icons.more_horiz), label: 'Más'),
      ],
    );
  }
}
