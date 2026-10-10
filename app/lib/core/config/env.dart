/// Configuración que entra al compilar: `flutter run --dart-define-from-file=env.json` (ver env.example.json).
///
/// Solo lleva la URL del proyecto y la llave PÚBLICA (publishable): están pensadas para viajar dentro de
/// la app, la seguridad real la ponen las políticas de la base (RLS). La llave `service_role` NUNCA va aquí.
///
/// Sin esos datos la app arranca en MODO DE PRUEBA con datos en memoria (admin/recep, contraseña 123).
abstract class Env {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const llave = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static bool get configurado => url.isNotEmpty && llave.isNotEmpty;
}
