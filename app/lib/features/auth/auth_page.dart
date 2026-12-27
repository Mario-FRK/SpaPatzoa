import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/env.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import 'auth_repository.dart';

/// Pantalla de ingreso. No hay registro abierto: las cuentas las da de alta el administrador.
class AuthPage extends ConsumerStatefulWidget {
  const AuthPage({super.key});

  @override
  ConsumerState<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends ConsumerState<AuthPage> {
  final _formKey = GlobalKey<FormState>();
  final _usuario = TextEditingController();
  final _contrasena = TextEditingController();
  bool _cargando = false;
  bool _ocultar = true;
  String? _error;

  @override
  void dispose() {
    _usuario.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      await ref
          .read(sesionProvider.notifier)
          .iniciar(_usuario.text, _contrasena.text);
      // Al cambiar la sesión el router redirige solo; no se navega desde aquí.
    } on CredencialesInvalidas catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } catch (_) {
      // Sin red o servidor caído: se dice, en vez de quedarse "cargando" o sin respuesta.
      if (mounted) setState(() => _error = 'No se pudo conectar. Revisa tu internet e inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  String? _requerido(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Obligatorio' : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FractionalPanel(
        child: Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Image.asset(
                  'assets/logo_recortado.png',
                  height: 160,
                  semanticLabel: 'Logotipo de Patzoa',
                ),
                const SizedBox(height: 24),
                Text(
                  'Iniciar sesión',
                  style: context.sectionTitle,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // Si se arrancó sin env.json, que se vea: así nadie busca su cuenta real en una app que no
                // está conectada a la base (pasaba al lanzar con el botón de play sin la configuración).
                if (!Env.configurado) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.science_outlined, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Modo de prueba, sin base de datos. Entra con admin o recep, contraseña 123.',
                          style: context.metaStyle,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                AppTextField(
                  // Con la base real se entra con el correo; en modo de prueba, con "admin" o "recep".
                  label: Env.configurado ? 'Correo' : 'Usuario',
                  icon: Icons.person_outline,
                  keyboardType: Env.configurado ? TextInputType.emailAddress : null,
                  controller: _usuario,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.username],
                  validator: _requerido,
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: 'Contraseña',
                  icon: Icons.lock_outline,
                  controller: _contrasena,
                  obscureText: _ocultar,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  validator: _requerido,
                  onSubmitted: (_) => _entrar(),
                  suffix: IconButton(
                    tooltip: _ocultar
                        ? 'Mostrar contraseña'
                        : 'Ocultar contraseña',
                    icon: Icon(
                      _ocultar
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() => _ocultar = !_ocultar),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: const TextStyle(color: Tokens.semanticRed),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 20),
                PillButton(
                  label: 'Entrar',
                  icon: Icons.login,
                  onPressed: _entrar,
                  loading: _cargando,
                ),
                const SizedBox(height: 12),
                Text(
                  '¿Olvidaste tu contraseña? La administradora te pone una nueva en «Usuarios».',
                  style: context.metaStyle,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
