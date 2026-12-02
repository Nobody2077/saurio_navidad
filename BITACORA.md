# Bitácora de cambios

Lo más nuevo arriba. Cada entrada: qué cambió y, si aplica, qué arreglo o
decisión hubo detrás.

## 2026-12-01: v1.1.3, recuerdos de diciembre y gran final

- **Lo guardado en diciembre sale el 31:** al guardar (antes del 31) la esfera
  vuela al cofre en vez de colgarse y Saurio lo explica. El contador del cofre
  suma esos recuerdos y la hoja del cofre muestra cuántos esperan. Los que ya
  se habían visto con la versión anterior (están en `december_revealed_<año>`)
  siguen colgados.
- Los avisos ya no cuentan esos recuerdos en su día: cuentan todos el 31.
- **Gran final (31 de diciembre):** la ceremonia anuncia «¡Gran final!» y al
  terminar hay fuegos artificiales (cohete con easeOut, estallido de 70 chispas
  con resistencia del aire v·e^(−k·t) y gravedad) y el resumen «Este año
  colgaste N recuerdos». Una sola vez por año (`gran_final_shown_<año>`).
- Arreglo: la hoja del cofre mostraba «Se abre el 24/12»; ahora usa la fecha
  real de apertura (25).
- Probado en el emulador: el 10 de diciembre (en el cofre, aviso en la hoja,
  guardado nuevo vuela al cofre) y el 31 (ceremonia y fuegos).

## 2026-12-01: v1.1.2, avisos de diciembre

- **Avisos de 8:00 y 21:00:** en cada apertura se reprograman del día siguiente
  al 31 (ids 1201–1231 y 2201–2231) con la cantidad de recuerdos que sale cada
  día; textos especiales el 1, 24, 25 y 31. Los de hoy no se programan: si la
  app se abre, ya entró hoy, así el de las 21:00 solo llega los días sin entrar.
- En diciembre se pausan los recordatorios de Ajustes (aviso en esa pantalla) y
  se reprograman al abrir la app en enero.
- El permiso de notificaciones se pide una sola vez, al terminar la ceremonia.
- **Hora exacta:** `USE_EXACT_ALARM` (y `SCHEDULE_EXACT_ALARM` hasta API 32);
  si no se concede, cae a modo inexacto (Android puede atrasar hasta ~1 h).
- Ícono propio de notificación (`ic_stat_saurio`, estrella blanca) con acento
  dorado; `res/raw/keep.xml` evita que la reducción de recursos lo borre.
- **Arreglo importante:** en release, R8 rompía flutter_local_notifications con
  «Missing type parameter» (Gson). Se agregan `proguard-rules.pro` y su
  referencia en `build.gradle.kts`. Esto también dejaba sin funcionar los
  recordatorios de Ajustes en todas las versiones release anteriores.
- Probado en el emulador: permiso, buenos días sin recuerdos (día 4), buenas
  noches sin entrar (4), día con recuerdo (6), sin aviso nocturno el día que se
  entra (6) y llegada a las 8:00 en punto (7). 50 alarmas exactas del 7 al 31.

## 2026-12-01: v1.1.1, árbol nuevo

- **Fotos dentro de las esferas:** miniaturas de 120 px (`instantiateImageCodec`
  con `targetWidth`) recortadas en círculo, con reflejo de vidrio y aro dorado.
  Las demás esferas son de vidrio de color con el ícono de su tipo.
- **Lugares estables:** cada esfera recibe un lugar según un hash FNV-1a de su
  id; al salir una nueva del cofre las demás no se mueven. Los lugares detrás de
  Saurio se usan solo cuando el resto está lleno. La separación depende del
  tamaño (46 px); con más de ~20 recuerdos pasa a modo denso (30 px).
- **Tocar una esfera abre ese recuerdo** (hit test con la misma función que
  ubica las esferas); tocar el resto del árbol abre la lista.
- Guirnalda en espiral con bombillas que titilan, bordes nevados en las ramas,
  estrella con rayos que giran y brillo que late, esferas que se mecen.
- Árbol más grande (330×420) y corrido 24 px a la derecha.
- El botón «+ Recuerdo» pasa a ser redondo y ya no tapa el cofre.

## 2026-12-01: v1.1.0, diciembre mágico (parte 1) y villancicos

- **Salida del cofre:** al abrir la app en diciembre, los recuerdos del día N
  (y los de los días que no se abrió) salen del cofre como polaroids con
  chispas, zoom lento sobre la foto (Ken Burns) y vuelan a colgarse en el árbol.
  Tocar adelanta; «Saltar» cuelga todo. Lo ya visto se guarda en una clave nueva
  `december_revealed_<año>`, sin tocar la lista de recuerdos.
- **Música:** 6 villancicos de dominio público (bandas de la Fuerza Aérea de
  EE. UU., Wikimedia Commons) en lista, con volumen igualado. Encendida por
  defecto; si se apagó a mano, se respeta. Botón «siguiente» en Ajustes →
  Sonidos. Créditos en `assets/music/CREDITOS.md`. Se quita la caja musical
  sintetizada.
- **Esferas de ejemplo:** ya no se crean. Las guardadas se quitan solo si siguen
  intactas (mismo id, título y texto, sin foto ni audio). Antes se guarda una
  copia de la lista original en `saurio_memories_backup_v1_0`.
- **Cápsulas:** se abren a las 00:00 del 25 (las guardadas con el 24 a las 00:00
  se interpretan así al leer, sin reescribirlas).
- Calendario de 31 días con el contador «X de Y recuerdos ya salieron del cofre».
- La frase «El árbol te extraña» pasa a «Saurio guardó un ratito para ti. 🎄».
- **Prueba de actualización** en el emulador: APK de junio con datos de prueba,
  luego v1.1.0 encima (`install -r`). Mismo certificado (SHA-256 `14de6966…`),
  `firstInstallTime` intacto, fotos con el mismo SHA-1, campos de los recuerdos
  idénticos. Se probaron el 1, 3, 24 (23:00) y 25 (00:05) de diciembre.
- **Peso:** imágenes reducidas al tamaño en que se muestran (Saurio 1024→640 px,
  cofre 1536→640 px, logo 1254→512 px): −11,5 MB sin diferencia visible. El APK
  para el teléfono se compila solo para arm64 con
  `flutter build apk --release --target-platform android-arm64` (39 MB). No se
  usa `--split-per-abi` porque suma 2000 al versionCode y las versiones
  siguientes quedarían como «anteriores».

## 2026-10-29: Sonidos y limpieza

- **Sonidos:** 16 efectos propios sintetizados con código (`tool/gen_sounds.dart`),
  sin descargas ni derechos de terceros. Suenan al guardar un recuerdo, tocar una
  esfera (uno por tipo), tocar a Saurio, abrir el cofre, grabar audio y borrar.
  Reemplazan al «click» del sistema, que en Android casi nunca suena.
- **Ajustes → Sonidos:** interruptores de efectos (encendido) y música navideña
  (apagada), más una lista para escuchar cada sonido.
- Los efectos no pausan la música de otras apps; la música se detiene al salir.
- Saurio ahora responde al toque.
- Generados y aún sin usar: abrir cápsula, desbloquear día, «llegó diciembre» y
  la música de fondo (caja musical original de 30 s en bucle).
- **Rive descartado:** se quitó la carpeta `assets/rive/` y su especificación.
- **Limpieza:** se quitaron del repo 10 logs de errores de Kotlin y se ignora
  `android/.kotlin/`.
- Se agregan `CLAUDE.md` (reglas del proyecto) y esta bitácora.

## 2026-06-08: Ambiente y header

- Menú de Ajustes y limpieza del header.
- Zona horaria nativa vía MethodChannel y soporte Kotlin.
- Ícono de la app con el logo de Saurio.
- Rediseño del cofre con imagen, flotación y apertura al tocar.
- Suelo nevado y cielo según el momento del día.
- Contador hacia diciembre; se quita el chip «frase del día».
- Header con chips en forma de nube.
- Mejor diálogo de Saurio, nubes flotantes y acentos.
- Cielo nocturno con estrellas y estrellas fugaces.
- Saludo de bienvenida e incentivo según la actividad, en la burbuja de Saurio.

## 2026-06-05: Saurio con imágenes y notificaciones

- Saurio rediseñado con imágenes por estado y chips de emoción.
- La burbuja de Saurio sube para que no la tape la imagen.
- Notificaciones locales configurables (diarias o semanales).
- Arreglo: se habilita core library desugaring, que exige
  `flutter_local_notifications`.

## 2026-05-19

- Se quita el botón «lugar» y se agrega el botón para borrar.

## 2026-05-15

- Primer commit: árbol, Saurio, cofre, calendario de diciembre y formulario.

## Pendientes conocidos

- En diciembre el árbol se vacía y el calendario cuenta recuerdos de cualquier
  mes. Se rediseña en la próxima rama (ver decisiones en curso).
- Las cápsulas se abren el 24 a las 00:00; la hora final está por decidir.
- El botón «+ Recuerdo» tapa parte del cofre.
- La app trae 4 esferas de ejemplo en la primera instalación (`starterMemories`).
