# Cambiar de tecnología sin perder los recuerdos

Análisis del 2026-11-21. Surgió la idea de rehacer la app con **Blender** (Saurio y
el árbol en 3D) y **Godot** (interfaz). Este documento explica el riesgo para los
datos de quien ya usa la app y qué se decidió.

## Por qué importa

La app ya está instalada en un teléfono con recuerdos reales: fotos, audios y
notas guardados durante meses. Esos datos **existen solo en ese teléfono**, porque
por regla nunca se suben a GitHub ni a ningún servidor. Si se pierden, no hay
copia de dónde recuperarlos.

## Cuándo Android conserva los datos

Android trata un APK nuevo como **actualización**, y no toca los datos, solo si
se cumplen estas dos condiciones:

1. **Mismo nombre de paquete:** `com.saurionavidad.saurio_navidad`.
2. **Misma firma:** la app instalada está firmada con la llave debug de la PC de
   desarrollo (`C:\Users\Usuario\.android\debug.keystore`, en
   `android/app/build.gradle.kts`: `signingConfigs.getByName("debug")`).

Si la firma no coincide, Android rechaza la instalación
(`INSTALL_FAILED_UPDATE_INCOMPATIBLE`). **El peligro real es que se desinstale la
versión vieja para poder instalar la nueva: eso borra todos los recuerdos.**

> ⚠️ Esa llave debug es la única que permite actualizar la app instalada. Hay que
> guardar una copia fuera de la PC y **nunca subirla a GitHub**. Si se pierde (por
> ejemplo, al formatear), ya no se podrá actualizar la app sin borrar sus datos.

## Dónde guarda los datos la app de Flutter

| Qué | Dónde (dentro del teléfono) | Formato |
|---|---|---|
| Recuerdos, visitas, ajustes | `/data/data/com.saurionavidad.saurio_navidad/shared_prefs/FlutterSharedPreferences.xml` | XML con valores JSON (claves con prefijo `flutter.`) |
| Fotos y audios | `/data/data/com.saurionavidad.saurio_navidad/app_flutter/` | archivos sueltos |

## El riesgo extra de pasar a Godot

Aunque se respeten el nombre del paquete y la firma, **Godot no entiende el
formato de Flutter**. Los datos seguirían en el teléfono, pero la app nueva no los
mostraría hasta que alguien programe una **migración**:

1. Al abrir por primera vez, leer `FlutterSharedPreferences.xml` y decodificar el
   JSON de los recuerdos.
2. Copiar o enlazar las fotos y audios de `app_flutter/` al formato de Godot.
3. Guardar una marca de «ya migrado» para no repetirlo.
4. **No borrar los archivos viejos** hasta confirmar que todo se ve bien.

Si la migración tiene un error en el teléfono real, no hay forma de corregirlo
desde afuera. Por eso tiene que probarse varias veces en el emulador Pixel_5,
con datos de prueba, antes de entregar el APK.

## Riesgos de rehacer todo en otra tecnología

- **Tiempo:** rehacer la app completa, el arte 3D y la migración no cabe en los
  días que faltan para diciembre. Apurarse es justo cuando se pierden datos.
- **Funciones que se tienen que volver a programar:** notificaciones, grabación de
  audio, selector de fotos, zona horaria, sonidos, cofre, calendario. En Flutter
  ya funcionan; en Godot muchas necesitan plugins de Android.
- **Peso y batería:** una escena 3D en tiempo real pesa más que la app actual.
- **Un solo intento:** no se puede «volver atrás» una actualización en el
  teléfono de otra persona.

## Decisión (2026-11-21)

1. **Este diciembre se queda en Flutter.** Se termina el «diciembre mágico» como
   una actualización normal: mismo paquete, misma firma, mismos datos.
2. **Blender sí se puede usar ya:** Saurio y el árbol se modelan en 3D y se
   **renderizan** como imágenes o secuencias de cuadros, que Flutter muestra igual
   que los PNG actuales. Mejora el arte sin cambiar de motor.
3. **Godot queda para después (2027, si se quiere):** con calma, con la migración
   probada en el emulador y, antes de actualizar, un botón en la app de Flutter
   para **exportar una copia de seguridad** de los recuerdos.

## Antes de entregar cualquier APK nuevo

- [ ] Mismo `applicationId`.
- [ ] Firmado con la misma llave (`debug.keystore` de esta PC).
- [ ] `versionCode` mayor al instalado.
- [ ] Probado en el emulador como **actualización** sobre una instalación con
      datos de prueba (instalar la versión vieja, guardar recuerdos, instalar la
      nueva encima y comprobar que siguen ahí).
- [ ] Indicar que se instale **encima**, nunca desinstalando primero.
