# Cuestionario de negocio: sistema de reservas para spa

**Para quién:** el dueño o encargado del spa (y quien opere la recepción).
**Para qué:** entender cómo trabaja hoy el spa para que el sistema refleje la realidad y no una suposición.
**Cómo llenarlo:** respuestas cortas; si algo no aplica, escribir "no aplica"; si no se sabe, "no sé" (eso también es información útil).
**Tip:** lo mejor es llenarlo viendo cómo se agenda hoy (libreta, WhatsApp, Excel, lo que sea) y mostrar un ejemplo real.

> Nota técnica para quien lo aplique (Mario): cada sección dice entre paréntesis *qué decisión de diseño destraba*. Las respuestas literales importan más que el resumen; conviene grabar o anotar tal cual.

---

## A. El negocio en general
1. Nombre comercial del spa y ciudad. ¿Es un solo local o hay (o habrá) sucursales? *(modelo de un negocio vs varios)* R=solo una sucursal 
2. ¿Cuántos años lleva operando? ¿Cuántas reservas atiende en un día normal, en un día muy lleno y en un día flojo? *(volumen, rendimiento)* R= 4 años operando En un 
3. ¿Cómo se agenda hoy exactamente? (libreta, WhatsApp, llamada, Excel, otro sistema). ¿Quién lo hace y desde qué dispositivo? *(qué dolor resolvemos)* hoy hay una persona encargada de atender y agendar por medio de whtssap
4. ¿Qué es lo que más problemas le da hoy? (empalmes, clientes que no llegan, cambios de último minuto, no saber qué cabina está libre, cobros, etc.) *(prioridades)* la administracion en general que no hay recordatorios  
5. Horario de atención por día de la semana. ¿Hay días cerrados, festivos que cierran, temporadas con otro horario? *(calendario del negocio)* se 

## B. Espacios
6. Lista de **todos** los espacios reservables. Para cada uno: nombre, tipo, capacidad (personas a la vez), características. *(recursos)*

   | Espacio | Tipo (cabina individual / parejas / sauna / vapor / alberca / jacuzzi / sala de relajación / otro) | Capacidad | Notas (regadera, camilla doble, solo ciertos servicios...) |
   |---|---|---|---|
   | | | | |

7. ¿Hay áreas **compartidas** donde caben varios clientes a la vez (circuito de agua, alberca, sauna)? ¿Con qué aforo máximo? ¿Se reservan o solo se controla el aforo? *(recurso con capacidad vs recurso exclusivo)*
8. ¿Alguna cabina solo puede dar ciertos servicios (por ejemplo, la del jacuzzi solo para tratamientos de agua)? *(compatibilidad servicio-espacio)*
9. ¿Se cierran espacios por mantenimiento o limpieza profunda? ¿Con qué frecuencia y cómo se avisa hoy? *(bloqueos)*

## C. Personal
10. Lista de terapeutas y personal que da servicios. Para cada uno: nombre, qué servicios da, días y horarios que trabaja. ¿Alguno solo da ciertos servicios (el especialista en faciales, etc.)? *(personal y habilidades)*
11. ¿La reserva **necesita** terapeuta asignado, o basta con que haya cabina y alguien disponible? ¿El cliente puede **elegir** terapeuta? ¿Puede pedir "mujer" o "hombre"? *(terapeuta como recurso obligatorio u opcional)*
12. ¿Los terapeutas tienen descansos o comida a ciertas horas? ¿Cuántos servicios seguidos pueden dar sin descanso? *(restricciones de personal)*
13. ¿El personal usa el sistema (ve su agenda del día) o solo recepción? *(roles)*

## D. Servicios (el catálogo)
14. Lista completa de servicios. Una fila por servicio, lo más exacta posible. *(catálogo y motor de huecos)*

   | Servicio | Categoría (masaje, facial, corporal, agua, paquete...) | Duración (min) | Tiempo de limpieza o preparación después (min) | Precio | Personas que atiende a la vez (1 o 2) | Espacio(s) donde se puede dar | ¿Necesita terapeuta? | Contraindicaciones o avisos |
   |---|---|---|---|---|---|---|---|---|
   | | | | | | | | | |

15. ¿Algún servicio tiene **duración variable** (el cliente elige 60, 90 o 120 min)? ¿Con precio distinto por duración? *(variantes de servicio)*
16. ¿Hay **extras o complementos** que se agregan a un servicio (aromaterapia, piedras calientes, 15 min más)? ¿Alteran la duración o el precio? *(extras)*
17. ¿Hay **paquetes** de varios servicios seguidos en una misma visita (por ejemplo masaje + facial + circuito)? Para cada paquete: qué incluye, en qué orden, ¿con pausas entre uno y otro?, ¿puede cada parte ir en un espacio distinto? ¿Con precio especial? *(itinerarios)*
18. ¿Hay servicios para **parejas** o grupos pequeños? ¿Van en la misma cabina o en cabinas contiguas? ¿Con el mismo terapeuta o con dos? *(reserva con varias personas)*
19. ¿Hay servicios que **no se pueden combinar** el mismo día o que piden un orden (por ejemplo, exfoliación antes del masaje)? *(reglas de combinación)*

## E. Reglas de las reservas
20. ¿Con cuánta anticipación mínima se puede reservar (mismo día, 2 horas antes)? ¿Y con cuánta máxima (30, 60, 90 días)? *(ventana de reserva)*
21. ¿A qué horas pueden empezar los servicios: en punto, cada 30 min, cada 15 min, a cualquier hora? *(granularidad de huecos)*
22. ¿Qué pasa si un cliente llega tarde? ¿Se recorta el servicio, se mueve, se pierde? ¿Cuántos minutos de tolerancia? *(políticas)*
23. Política de **cancelación y cambios**: ¿hasta cuántas horas antes es gratis? ¿Hay penalización o se pierde el anticipo? ¿Cuántas veces se puede reprogramar? *(reglas de cambio)*
24. ¿Qué se hace con los **no-show** (no llegó y no avisó)? ¿Se anota? ¿Se bloquea al cliente después de X veces? *(historial del cliente)*
25. ¿Se permite **sobrecupo** (aceptar una reserva aunque ya no quepa) por decisión del encargado? *(excepciones con confirmación)*
26. ¿La reserva se confirma sola o alguien debe **confirmarla**? ¿Qué estados manejan hoy (pendiente, confirmada, llegó, en servicio, terminada, cancelada, no llegó)? *(ciclo de vida)*

## F. Spa privado y eventos
27. Explicar con un ejemplo real: **apartar el spa completo** por un tiempo en privado (cumpleaños, despedida, empresa). ¿Se cierra todo o solo ciertas áreas? ¿Con cuánta anticipación? ¿Mínimo de personas o de horas? ¿Cuánto se cobra y cómo se calcula (por hora, por persona, tarifa fija)? ¿Anticipo? *(bloqueo privado y su precio)*
28. **Evento público que se va llenando**: ¿qué tipo de eventos son (noche de spa, día de las madres, talleres)? ¿Tienen fecha y horario fijo? ¿Cupo máximo? ¿Precio por persona o por boleto, con tipos de boleto distintos? ¿Hasta cuándo se venden lugares? *(evento con cupo)*
29. ¿Cada asistente se registra con nombre y teléfono, o se vende por número de lugares? ¿Pueden llegar acompañados? ¿Se cobra anticipo para apartar? ¿Hay lista de espera cuando se llena? *(inscripciones)*
30. Durante un evento o un privado, ¿las cabinas siguen dando servicios normales, o se usan para el evento? ¿Los terapeutas se asignan al evento? *(consumo de recursos)*
31. ¿Un evento puede **cancelarse** o cambiar de fecha? ¿Qué pasa con lo que ya pagaron? *(políticas de evento)*

## G. Clientes
32. ¿Qué datos se piden al cliente hoy? (nombre, teléfono, correo, cumpleaños, cómo se enteró). ¿Cuáles son **obligatorios**? *(ficha del cliente)*
33. ¿Los clientes **reservan solos** (un enlace público, WhatsApp, redes) o solo recepción captura? Si reservan solos: ¿necesitan crear cuenta o basta nombre y teléfono? *(reserva pública)*
34. ¿Se guarda historial por cliente (qué servicios ha tomado, preferencias de terapeuta o de aceites, cumpleaños)? ¿Para qué lo usan? *(historial y preferencias)*
35. **Datos de bienestar:** ¿se pregunta por alergias (aceites, látex), embarazo, lesiones, presión alta, medicamentos antes de un tratamiento? ¿Hoy se firma una hoja de consentimiento? *(ficha de contraindicaciones; ojo: es un dato sensible, se guarda lo mínimo)*
36. ¿Hay clientes frecuentes, VIP o con membresía? ¿Reciben trato o precio distinto? *(segmentos)*

## H. Recordatorios y disponibilidad
37. ¿Hoy se manda recordatorio al cliente? ¿Por qué medio (WhatsApp, llamada, SMS, correo)? ¿Cuánto antes? ¿Quién lo manda? *(recordatorios)*
38. ¿Qué debería decir el recordatorio? (fecha, hora, servicio, terapeuta, dirección, cómo llegar, qué llevar, política de cancelación). ¿Se pide que el cliente **confirme** respondiendo? *(contenido y confirmación)*
39. Cuando un cliente **pregunta disponibilidad** y no hay lugar: ¿qué se hace hoy? ¿Se anota una lista de espera? ¿Se le avisa si se libera algo? ¿Cuánto tiempo se le espera la respuesta? *(lista de espera con aviso)*
40. ¿Se quiere mandar mensajes de **seguimiento** (agradecimiento, promoción, felicitación de cumpleaños)? *(mensajes salientes, fase posterior)*

## I. Registro contable (para el administrador)
> El sistema **no cobrará** dentro de la app; solo llevará un **registro** para que el administrador controle el dinero.

41. ¿Qué quiere ver el administrador? (ventas por día, por servicio, por terapeuta, por forma de pago, anticipos pendientes, propinas, comisiones, comparativo contra el mes pasado). *(reportes)*
42. ¿Cómo se paga hoy? (efectivo, tarjeta, transferencia, plataformas, vales, cortesías, canje). ¿Se paga antes, al llegar o al terminar? *(formas de pago y momento)*
43. **Anticipos y depósitos:** ¿cuándo se piden y de cuánto? ¿Cómo se registran, se aplican al total y se devuelven si cancela? *(movimientos ligados a la reserva)*
44. **Propinas:** ¿se registran? ¿Se reparten, y cómo? *(registro de propinas)*
45. **Comisiones del personal:** ¿hay? ¿Fijas, por servicio, por porcentaje, por producto vendido? ¿Quién las calcula? *(reglas de comisión)*
46. **Descuentos y cortesías:** ¿quién puede autorizarlos? ¿Se registra el motivo? *(autorización y trazabilidad)*
47. **Venta de productos** (cremas, aceites, regalos): ¿se vende en el spa? ¿Se quiere controlar inventario o solo registrar la venta? *(producto vs servicio)*
48. **Egresos y gastos:** ¿el administrador quiere registrar también lo que sale (insumos, nómina, renta, servicios) o solo ingresos? *(alcance contable)*
49. **Corte de caja:** ¿se hace diario? ¿Por turno? ¿Quién lo cierra y quién lo revisa? ¿Se necesita comparar lo esperado contra lo contado? *(cierres)*
50. ¿Se **factura** (CFDI)? ¿Quién factura y con qué sistema? ¿El registro debe poder exportarse a Excel o a su contador? *(exportación e integración)*
51. **Correcciones:** si se capturó mal un monto, ¿se puede corregir o debe quedar el rastro de la corrección (quién, cuándo, por qué)? *(recomendación: no se borra, se corrige con otro movimiento)*

## J. Paquetes, membresías y promociones
52. ¿Se venden **bonos de sesiones** (paquete de 5 masajes), membresías mensuales, tarjetas de regalo? ¿Caducan? ¿Se pueden transferir? *(saldos y vigencias)*
53. ¿Hay **promociones** (2x1, descuento entre semana, cupones, temporadas)? ¿Cómo se aplican hoy? *(reglas de precio)*
54. ¿Hay convenios con empresas, hoteles o agencias que mandan clientes? ¿Se les paga comisión o se les da tarifa especial? *(canales y convenios)*

## K. Roles y permisos
55. ¿Qué tipos de usuarios habría? (dueño, administrador, recepción, terapeuta, contador). Para cada uno: ¿qué **sí** puede hacer y qué **no**? (ver agenda, crear y mover reservas, cancelar, dar descuentos, ver dinero, cambiar precios, ver reportes). *(matriz de permisos)*
56. ¿Hay turnos de recepción (mañana, tarde)? ¿Importa saber **quién** capturó cada reserva y cada pago? *(auditoría)*

## L. Operación diaria
57. ¿Qué dispositivos hay en el spa (tablet, computadora, celular de recepción)? ¿Hay internet estable? ¿Qué pasaría si se cae el internet un rato? *(modo sin conexión: ¿hace falta?)*
58. ¿Qué información debe ver un terapeuta o recepción **de un vistazo** durante el día? (quién llega ahora, qué cabinas están libres, quién sigue). *(pantalla principal)*
59. ¿Se necesita imprimir algo (comprobante de reserva, recibo, comanda)? *(documentos)*
60. ¿Se maneja idioma inglés para turistas, o solo español? *(idiomas)*

## M. Marca y presentación
61. Nombre definitivo del spa, logo (de preferencia en PNG con fondo transparente), colores principales, tipografía si tiene, redes sociales, dirección y teléfono. *(identidad en la app y en los mensajes)*
62. Tono de los mensajes a clientes: formal, cercano, de "tú" o de "usted". *(redacción de recordatorios)*

## N. Material que conviene pedirle
- [ ] Catálogo de servicios con precios y duraciones (el real, como lo usan).
- [ ] Logo y fotos del spa.
- [ ] Una **semana de agenda real** (foto de la libreta o captura del Excel/WhatsApp) para ver casos verdaderos.
- [ ] Sus políticas de cancelación y de anticipos por escrito (o lo que digan de palabra).
- [ ] Formatos que usan hoy: ficha de cliente, consentimiento, recibo.
- [ ] Ejemplo de un evento o privado pasado: cuánto se cobró y cómo se organizó.

## O. Casos difíciles para validar la lógica (pedir que los resuelva a mano)
Sirven para comprobar que entendimos las reglas. Pedir qué haría el encargado en cada uno:

1. Son las 4:00 pm. Llega una pareja sin reserva y quiere masaje para dos de 60 min. Hay una sola cabina doble libre hasta las 5:00 pm y otra a partir de las 5:30 pm. ¿Qué le ofrece?
2. Una clienta reservó masaje de 90 min y facial de 60 min seguidos. A medio masaje se descompone la cabina del facial. ¿Qué se hace?
3. Se aparta el spa completo el sábado de 6 a 10 pm para una despedida de soltera, pero ya hay tres reservas normales ese sábado a las 7 pm. ¿Qué pasa con ellas?
4. Un evento de "noche de spa" tiene 20 lugares y ya se vendieron 19. Dos personas piden al mismo tiempo el último. ¿Cómo se decide quién lo tiene?
5. Un cliente pagó anticipo de $500 por un masaje de $1,200 y cancela con 3 horas de aviso (su política pide 24). ¿Qué se registra y qué se devuelve?
6. Una terapeuta falta por enfermedad en la mañana; tenía 6 reservas con ella. ¿Cómo las reacomoda y cómo se avisa a los clientes?
7. Un cliente pide "lo más pronto posible" un masaje de 60 min y no hay nada hoy. ¿Qué le responde y qué anota para avisarle si se libera?
8. Una reserva con terapeuta específica dura 60 min pero el servicio anterior de esa terapeuta se extendió 15 min. ¿Quién avisa y qué se mueve?

## P. Lo que **no** se necesita decidir todavía (no bloquear la plática por esto)
Pagos en línea, app propia para clientes, integraciones con WhatsApp automático o con facturación, programa de lealtad, inventario completo. Si salen en la plática, anotarlos como fase 2.
