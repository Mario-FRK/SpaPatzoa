/// Datos del negocio que salen en los avisos al cliente. Constantes a propósito: aún no hay
/// pantalla de configuración. Dirección y teléfono vienen del catálogo de precios de Patzoa.
abstract class Negocio {
  static const nombre = 'Patzoa';
  static const direccion = 'Calle Netzahualcóyotl #8, Santísima Trinidad, C.P. 62520, Tepoztlán, Morelos';
  static const telefono = '777 341 3529';

  /// Indicaciones al final del aviso. SUPUESTO de Claude: Mario aún no define la política de
  /// llegada ni de cancelación (cuestionario, preguntas 22 y 23); este texto es genérico y
  /// no promete plazos ni cobros.
  static const indicaciones =
      'Le pedimos llegar unos minutos antes de su cita. Si no puede asistir, le agradeceremos '
      'avisarnos con anticipación para ofrecer ese horario a otra persona.';
}
