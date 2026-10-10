# MedicApp — Guía de diseño visual

Receta de diseño que Mario quiere para los módulos, tomada de otra app suya (HollandAdmiC).
Se aplica a TODAS las pantallas de la app Flutter. Lo único que cambia entre apps es el color de acento;
la estructura (radios, opacidades, roles de color, patrones de campo/tarjeta/botón) es lo que la hace sentir diseñada a propósito.

> Pendiente: elegir el tono del acento de MedicApp (uno solo). Hasta entonces, ningún widget debe
> escribir un color directamente: todo sale del tema (`ThemeData`/tokens), así el acento se cambia en un solo lugar.

## Reglas

1. **Un solo color de acento, consistente en toda la app.** No una paleta de varios colores de marca.
   Define foco, selección, botón primario y AppBar, y se repite siempre en el mismo rol.
2. **El acento casi nunca va plano sobre el fondo.** Se usa a baja opacidad (8–35 %) para rellenos y
   bordes de tarjetas y chips, y a color sólido solo en el elemento realmente interactivo
   (botón, borde de foco). Eso evita que se vea "parchado" u ocupado.
3. **Dos radios de esquina, no más, cada uno con un rol fijo.** Uno fijo para casi todo (tarjetas,
   campos, chips, diálogos) y uno más redondeado, visualmente distinto, reservado solo para botones
   de acción tipo pill / flotantes.
4. **Un solo estilo de campo de formulario**, reutilizado en toda la app: mismo relleno neutro, mismo
   ícono prefijo, mismo borde en reposo vs. foco. Ninguna pantalla inventa el suyo.
5. **Colores semánticos (rojo / verde / ámbar / azul) solo en botones de acción puntuales**
   (cancelar, confirmar, exportar). Nunca como color base de la interfaz.
6. **Las secciones pesadas** (filtros, paneles largos) van **colapsables**, no fijas ocupando espacio permanente.
7. **El layout reacciona a orientación y ancho con fracciones de pantalla**, no con tamaños fijos.
   Los grupos de controles usan `Wrap` en lugar de `Row` rígido.
8. **Jerarquía tipográfica de dos niveles:** título de sección en negrita y algo más grande;
   labels y metadatos en gris pequeño. Sin fuentes nuevas: solo se varía peso y tamaño del tema por defecto.

## Cómo se traduce a Flutter (propuesta, a validar con la primera pantalla)

- Un único archivo de tema (`app/lib/core/theme/`) con: el acento, los dos radios, el estilo de
  `InputDecoration`, y los tamaños de texto. Las pantallas solo consumen el tema.
- Un widget de campo de formulario compartido y un widget de tarjeta compartido; no se repiten
  `TextField`/`Card` con estilos sueltos.
- Se prohíben colores literales (`Colors.xxx`) fuera de los botones semánticos y del archivo de tema.
- Tema claro y oscuro: el acento mantiene su rol y la regla de baja opacidad en ambos.
- Tablet (captura en consulta) y web/PC (revisión de historiales) usan el mismo tema y los mismos
  componentes; solo cambia cuántas columnas caben, calculadas por fracción del ancho disponible.

## Contexto específico de una app médica

Estas notas no vienen de la receta original; son decisiones mías para validar con Mario:
- Los colores semánticos tienen más peso en salud (por ejemplo, una alergia grave o un valor fuera de
  rango). Se mantienen, pero **solo como indicador puntual** (chip o ícono), nunca como fondo de pantalla,
  y no se usan como único portador de información (siempre con texto o ícono, por accesibilidad).
- La captura durante la consulta es con el paciente enfrente: objetivos táctiles grandes en la
  tablet y poco texto por pantalla.
