import 'package:uuid/uuid.dart';

import 'modelos_servicio.dart';

/// Catálogo de Patzoa tal como viene en "Precios-Patzoa_2025_Esp.pdf". Son los datos con los
/// que arranca el repositorio falso; al conectar Supabase se cargan una sola vez desde aquí.
///
/// Precios en pesos enteros (el helper los pasa a centavos). Lo que el PDF no dice se marca:
///  - sin duración (Dermapen, verrugas y lunares, Limpia tradicional): 40 min y `porConfirmar`;
///  - limpieza entre reservas: 10 min para todos (supuesto de Mario, pendiente de confirmar).
List<Servicio> serviciosIniciales() {
  const uuid = Uuid();

  Servicio s(
    String nombre,
    CategoriaServicio cat,
    int min,
    int precio, {
    int? zona,
    int personas = 1,
    int terapeutas = 1,
    int terapeutasMin = 1,
    TipoPrecio tipo = TipoPrecio.fijo,
    Lugar lugar = Lugar.cabina,
    bool grupal = false,
    bool porConfirmar = false,
    String notas = '',
  }) => Servicio(
    id: uuid.v7(),
    nombre: nombre,
    categoria: cat,
    duracionMin: min,
    tipoPrecio: tipo,
    precioCentavos: tipo == TipoPrecio.segunValoracion ? null : precio * 100,
    precioZonaCentavos: zona == null ? null : zona * 100,
    personasMax: personas,
    terapeutas: terapeutas,
    terapeutasMin: terapeutasMin,
    lugar: lugar,
    grupal: grupal,
    duracionPorConfirmar: porConfirmar,
    notas: notas,
  );

  const ind = CategoriaServicio.masajeIndividual;
  const par = CategoriaServicio.masajePareja;
  const spa = CategoriaServicio.diaDeSpa;
  const fac = CategoriaServicio.facial;
  const rit = CategoriaServicio.ritual;

  return [
    // Masajes individuales
    s('Shiatsu', ind, 30, 350),
    s('Zen (masaje para niños)', ind, 40, 450),
    s('Reflexología', ind, 35, 450),
    s('Piernas cansadas', ind, 50, 500),
    s('Piernas cansadas + Reflexología', ind, 55, 550),
    s('Masaje Exprés Personalizado', ind, 35, 400),
    s(
      'Raíz de Madre (prenatal)',
      ind,
      50,
      600,
      notas: 'A partir del 4.º mes de embarazo; no se trabajan los pies.',
    ),
    s('Masaje Relajante', ind, 55, 600),
    s('Masaje Descontracturante', ind, 70, 700),
    s('Masaje con Piedras Calientes', ind, 65, 650),
    s('Masaje con Piedras Frías', ind, 65, 650),
    s('Masaje Tailandés', ind, 70, 700),
    s('Masaje con Bambú', ind, 60, 700),
    s('Masaje Sueco', ind, 70, 700),
    s(
      'Masaje Renovación',
      ind,
      70,
      700,
      notas: 'Solo columna y músculos de espalda.',
    ),
    s(
      'Terapia Quiropráctica',
      ind,
      75,
      750,
      notas: 'Solo columna y músculos de espalda.',
    ),
    s('Masaje Holístico', ind, 75, 750),
    s('Masaje de Pindas', ind, 70, 800),
    s('Masaje Gotas de Lluvia', ind, 70, 800),
    s('Masaje Tejido Profundo', ind, 80, 800),
    s('Masaje Reductivo', ind, 60, 750, zona: 350),
    s('Masaje Californiano', ind, 85, 850),
    s('Drenaje Linfático', ind, 90, 1100, zona: 400),
    s('Danza 4 Manos', ind, 60, 1100, terapeutas: 2, terapeutasMin: 2),

    // Masajes en pareja: el precio es por las dos personas. Llevan 1 o 2 masajistas (abierto, por
    // decisión de Mario): el PDF no lo dice; es editable en el catálogo.
    s('Esencia en Pareja', par, 60, 1100, personas: 2, terapeutas: 2),
    s('Encuentro de Energías', par, 70, 1300, personas: 2, terapeutas: 2),
    s('Corazón Espejo', par, 80, 1500, personas: 2, terapeutas: 2),
    s('Manos de Río', par, 80, 1500, personas: 2, terapeutas: 2),

    // Días de spa. El PDF los imprime bajo el encabezado de masajes individuales, pero la
    // sección "Días de spa" arranca en Raíz y Cielo; por confirmar con el negocio.
    s('Raíz y Cielo', spa, 90, 950),
    s('Eterna Armonía', spa, 120, 1300),
    s('Corazón de Copal', spa, 90, 950),
    s('Flor de Patzoa', spa, 85, 950),

    // Faciales y estéticos
    s('Facial Básico', fac, 30, 350),
    s('Facial Profundo', fac, 40, 500),
    s('Facial Intensivo', fac, 60, 600),
    s('Dermapen', fac, 40, 1000, porConfirmar: true),
    s(
      'Eliminación de verrugas y lunares',
      fac,
      40,
      0,
      tipo: TipoPrecio.segunValoracion,
      porConfirmar: true,
      notas:
          'Incluye valoración, anestesia local y cotización previa al procedimiento.',
    ),

    // Rituales
    s('Limpia Tradicional Mexicana', rit, 40, 350, porConfirmar: true),
    s(
      'Temazcal comunitario',
      rit,
      80,
      500,
      tipo: TipoPrecio.porPersona,
      personas: 10,
      lugar: Lugar.temazcal,
      grupal: true,
    ),
    s(
      'Temazcal privado',
      rit,
      80,
      1800,
      personas: 3,
      lugar: Lugar.temazcal,
      notas: 'De 1 a 3 personas.',
    ),
  ];
}
