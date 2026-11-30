# VolumeDeck

[English](README.md) · [Türkçe](README.tr.md) · [简体中文](README.zh-Hans.md) · Español · [हिन्दी](README.hi.md) · [العربية](README.ar.md) · [Français](README.fr.md)

Una pequeña app para la barra de menús de macOS que muestra las apps que están reproduciendo sonido y permite bajar el volumen de cada una o silenciarla por separado.

## Requisitos

- macOS 14.2 o posterior
- Herramientas de línea de comandos de Xcode (Swift)

## Compilación e instalación

```sh
./build.sh            # compila y firma build/VolumeDeck.app
./build.sh --install  # además la instala en ~/Applications y la abre
```

Para firmar se usa la primera identidad "Apple Development" del llavero, o la indicada en `VOLUMEDECK_SIGN_ID`. Si no hay ninguna, se usa una firma ad hoc y los permisos pueden restablecerse en cada compilación.

Para usar otro bundle ID, define `VOLUMEDECK_BUNDLE_ID` (por omisión, `app.volumedeck.VolumeDeck`).

## Permiso

La primera vez, macOS pide el permiso "Grabación del audio del sistema". Sin él no se puede ajustar ninguna app. Si una app ajustada se queda sin sonido, autoriza VolumeDeck en Ajustes del Sistema > Privacidad y seguridad > Grabación de pantalla y del audio del sistema.

## Uso

- **Reproduciendo ahora**: apps que suenan en este momento. **Recientes**: apps que dejaron de sonar en los últimos 10 minutos. **Ajustadas**: otras apps cuyo ajuste se ha cambiado.
- El control deslizante baja el volumen, el botón del altavoz silencia la app y "Silenciar todo" lo silencia todo.
- El icono de la barra de menús muestra el volumen del sistema en diez niveles. El altavoz aparece relleno cuando suena una app y tachado cuando el sistema está silenciado.
- Teclas de volumen: el nivel de las apps sube y vuelve a bajar con el volumen del sistema; la tecla de silencio y "Silenciar todo" son un mismo estado. Con el volumen del sistema al máximo, sigue pulsando subir volumen para recuperar las apps atenuadas y silenciadas.
- El menú ⋯ contiene el idioma (English, Türkçe, 简体中文, Español, हिन्दी, العربية, Français o el idioma del sistema), "Abrir al iniciar sesión" y salir.
- Los ajustes se conservan al cerrar la app.

## Limitaciones

- El sonido se controla por app, no por pestaña del navegador.
- El volumen por app solo funciona mientras VolumeDeck está abierta; al cerrarla, el sonido vuelve a la normalidad.
- El volumen solo se puede bajar; no puede superar el 100 %.
- Una app ajustada suena por el dispositivo de salida predeterminado, unos 22 ms más tarde de lo habitual.

## Cómo funciona

VolumeDeck observa mediante Core Audio los procesos que emiten sonido. Para cada app ajustada crea un tap de proceso de Core Audio que silencia la salida original, aplica la ganancia elegida y reproduce el resultado en el dispositivo de salida predeterminado. Las apps al 100 % no se tocan. No se graba ni se guarda ningún audio.

## Desarrollo

```sh
swift test                                      # pruebas
swift run VolumeDeck --dump                     # lista los procesos de audio (sin interfaz)
open -n build/VolumeDeck.app --args --popover   # abre la ventana real de la barra de menús
```

## Licencia

[MIT](LICENSE)
