# SaurioNavidad - decisiones de diseño

## Aprobado por el usuario

- Rediseñar a Saurio con silueta clara de dinosaurio.
- Agregar animación al guardar un recuerdo: la esfera debe aparecer/subir al arbol.
- Usar a Saurio como guía/reactivo dentro de la app.
- Mantener colores por tipo de recuerdo.
- Mejorar la pantalla/vista del cofre.
- Agregar microinteracciones: vibración suave, luces, sonidos sutiles y respuestas al toque.

## Desaprobado por el usuario

- Estados del arbol basados en cantidad de recuerdos. El usuario quiere que la app se sienta viva desde que entra, incluso si no agrego recuerdos por mucho tiempo.
- Detalle de recuerdo mas emocional y visual. No queda claro visualmente todavia y no se implementara por ahora.

## Direccion de vida de la app

- La app debe sentirse viva al entrar, sin depender de que el usuario agregue recuerdos constantemente.
- Evitar mecanicas que hagan sentir abandono, culpa o tristeza por no haber agregado contenido.
- La vida de la app debe venir de ambiente, Saurio, hora del dia, clima visual navideno, microanimaciones y frases calidas.

## Direccion recomendada para Saurio

- Saurio debe leerse como dinosaurio aun en tamano pequeno.
- Priorizar silueta: cabeza lateral, hocico, cola grande, patas cortas y espinas.
- Evitar que parezca solo una mascota verde redonda.
- Estilo sugerido: baby dinosaurio navideno, tierno, expresivo y emocional.

## Opcion tecnica

- Rive descartado (2026-10-29): no hay forma de crear ni editar el `.riv` desde el flujo de trabajo actual y nunca llego a estar en `pubspec.yaml`.
- Saurio se anima con sus PNG por estado + `flutter_animate` (y cuadros extra si se dibujan).
- Estados de Saurio: idle/cozy, feliz/excited, grabando, foto, sorpresa y dormido (pendiente).
- Mantener Flutter Animate para microinteracciones de UI.
- Rehacer en Godot descartado por ahora (2026-11-21): pondría en riesgo los
  recuerdos ya guardados y no llega a diciembre. Este diciembre sigue en Flutter;
  Blender se usa para renderizar a Saurio y el árbol como imágenes. Godot, si se
  hace, queda para 2027 con migración probada. Detalle en `docs/migracion_tecnologia.md`.

## Cómo funciona hoy el cofre y las esferas (revisado 2026-11-21)

- Al guardar se elige entre **esfera** (va al árbol) y **cápsula** (va al cofre).
- Cápsula: queda bloqueada hasta el **24 de diciembre a las 00:00**
  (`nextChristmasEve`). Está por decidir si pasa al 25 a las 00:00.
- Esferas fuera de diciembre: se ven todas.
- Esferas en diciembre: se ven las guardadas un día del mes **menor o igual** al de
  hoy (`memory.date.day <= now.day`), así que se van acumulando hasta el 31.

## Implementado en Flutter como primera iteracion

- Saurio tiene silueta mas dinosaurio: hocico, cola, espinas y patas con garras.
- Saurio tiene estados visuales en Flutter: cozy, excited, recording, photo y surprise.
- Saurio muestra mensajes calidos como guia sin culpar al usuario por no entrar.
- Al guardar una esfera hay vibracion suave, sonido del sistema y una esfera que sube hacia el arbol.
- El cofre usa tarjetas visuales con candado, fecha y estado.
- Se agrego `flutter_animate` como base tecnica para microinteracciones.
