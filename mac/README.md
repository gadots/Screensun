# Screensun para Mac

App de barra de menú que pone la escena de luz como fondo de escritorio vivo, en todas las pantallas.
Incluye un salvapantallas y mantiene la pantalla de bloqueo con una imagen de la misma escena.

Requisitos: macOS 13 (Ventura) o posterior, Xcode 15 o posterior.

## Instalar la versión compilada

La app se compila y se prueba en las Macs de GitHub Actions (`.github/workflows/mac.yml`) solo cuando se pide, porque esos minutos se pagan: con la etiqueta `qa` (una Mac) o `qa-all` (las tres) en un PR, con **Actions › mac › Run workflow**, y siempre al publicar una versión. Ver `docs/QA.md`.

1. En GitHub: **Releases** (columna derecha del repo) › la última versión › bajá `Screensun.zip`.
   Para un build de prueba de un PR: **Actions › mac › el run** › artefacto **Screensun** (viene un zip dentro de otro).
2. Descomprimilo y mové `Screensun.app` a **Aplicaciones**.
3. La app tiene firma ad-hoc, sin notarizar: la primera vez abrila con **clic derecho › Abrir** y confirmá.
   Si macOS igual la bloquea: *Ajustes del Sistema › Privacidad y seguridad › Abrir igualmente*, o en la Terminal
   `xattr -dr com.apple.quarantine /Applications/Screensun.app`.
4. Aparece un sol en la barra de menú. Desde ahí se elige escena y lugar, y se instala el salvapantallas.

Para publicar una versión nueva: **Releases › Draft a new release**, creá un tag `vX.Y.Z` sobre `main` y publicalo.
El workflow compila esa versión (con ese número) y adjunta `Screensun.zip` al release en unos 10 minutos.

El workflow también prueba la app en tres Macs de GitHub (Apple silicon con macOS 15 y 26, e Intel con macOS 15):
que arranque y siga abierta, que haya una ventana de fondo en cada pantalla, que no toque tu fondo al abrirse, que la
opción de pantalla de bloqueo ponga su imagen y devuelva la tuya al salir (también después de un cierre forzado),
que la bienvenida aparezca solo la primera vez y sin pedir la ubicación antes, que cargue el salvapantallas y cuánta CPU y memoria usa. El resultado queda en el resumen del run y las capturas
en los artefactos **qa-…**. Un release solo recibe el zip si pasó en las tres. Lo que necesita una Mac real está en
[`docs/QA.md`](../docs/QA.md).

## Compilar en tu Mac

```sh
brew install xcodegen          # una sola vez
cd mac
xcodegen generate              # crea Screensun.xcodeproj a partir de project.yml
open Screensun.xcodeproj
```

En Xcode:

1. Elegí tu equipo en **Signing & Capabilities** para los dos targets (`Screensun` y `ScreensunSaver`),
   o poné tu Team ID en `DEVELOPMENT_TEAM` dentro de `project.yml` y volvé a generar el proyecto.
2. Elegí el esquema **Screensun** y apretá ▶︎.

El proyecto toma `../web/index.html` directamente: cualquier cambio en la escena web aparece en la app
y en el salvapantallas en la próxima compilación.

## Cómo funciona

| Pieza | Archivo | Qué hace |
|---|---|---|
| Fondo vivo | `Screensun/WallpaperController.swift` | Una ventana sin bordes por pantalla, debajo de los íconos del escritorio y en todos los Espacios. |
| Escena | `Shared/SceneWebView.swift` | Carga `web/index.html?mode=wallpaper` (sin panel) y la controla con `window.screensun` (escena, lugar, pausa, fps). Sin WebGL la página dibuja una versión quieta de la escena y avisa a la app, que muestra "Modo simple" en el menú. |
| Menú | `Screensun/MenuBarController.swift` | Escena, lugar (automático, una de las 12 ciudades, las últimas buscadas o "Buscar ciudad…"), pausa, pantalla de bloqueo, abrir al iniciar sesión, instalar salvapantallas, bienvenida y Ajustes… (⌘,). |
| Ajustes | `Screensun/SettingsWindow.swift` | Ventana con tres pestañas. Escenas: una vista previa grande y una miniatura en vivo de cada escena, con una barra para mover la hora y "Ver el día" (el día entero en 20 s). Las vistas previas son páginas propias (`mode=preview`), así que probar una escena o una hora no toca el escritorio, y al cerrar la ventana no queda nada que volver atrás; "Usar esta escena" la pasa al escritorio. General: lugar, pausa, pantalla de bloqueo (pide confirmación, igual que el menú), abrir al iniciar sesión, salvapantallas y bienvenida. Acerca de: versión y build. También se abre al abrir Screensun de nuevo desde el Finder o Spotlight. |
| Bienvenida | `Screensun/WelcomeWindow.swift` | Se abre la primera vez (y desde el menú): qué hace la app, ubicación (explica antes de que macOS la pida, o elegís una ciudad), pantalla de bloqueo, abrir al iniciar sesión y salvapantallas, y dónde está el ícono. Si se cierra antes del paso de ubicación, la luz sigue la zona horaria y no se pide permiso. |
| Ubicación | `Screensun/LocationProvider.swift` | Ubicación aproximada (precisión reducida, redondeada a ~1 km) cada 6 horas. Sin permiso usa la ciudad elegida antes o la ciudad de la lista con la misma zona horaria, y el menú lo dice ("falta el permiso de ubicación") con un ítem que abre Ajustes del Sistema › Ubicación. Vuelve a mirar el permiso cuando cambia en Ajustes y al volver a la app, así que no hace falta reiniciarla. |
| Buscar ciudad | `Screensun/CitySearch.swift` | Busca cualquier ciudad con los mapas de Apple (`MKLocalSearchCompleter`, solo direcciones y, desde macOS 15, solo ciudades) mientras escribís. Al elegir una, toma sus coordenadas (redondeadas a ~1 km) y su zona horaria, y la guarda entre las 5 últimas, que aparecen en el menú Lugar. Solo viaja a Apple el texto que escribís, nunca tu ubicación. |
| Batería | `Screensun/PowerMonitor.swift` | 30 fps enchufada, 15 con batería, 8 en modo de bajo consumo. 8 también con la Mac caliente (estado térmico serio o crítico). Deja de dibujar con las pantallas apagadas o la sesión bloqueada. |
| Escritorio tapado | `Screensun/DesktopVisibility.swift` | Mira cada 2 s (y al cambiar de app o de Space) las ventanas de las otras apps. Si tapan toda una pantalla (app en pantalla completa), esa escena se pausa; si dejan ver solo la barra de menús y el Dock (ventana maximizada), dibuja a 4 fps. No pide permisos: solo lee posiciones de ventanas. |
| Pantalla de bloqueo | `Screensun/LockScreenUpdater.swift` | macOS no permite una pantalla de bloqueo animada; cada 10 minutos (y antes de dormir) la página dibuja un cuadro a la resolución propia de la pantalla (`screensun.capture(escala)`, el doble en Retina) que se guarda como fondo del sistema, que es lo que se ve al bloquear. Viene apagada: al activarla desde el menú se pide confirmación, porque reemplaza tu fondo de escritorio (y avisa si tu fondo es dinámico o Aerial, que puede no volver igual). Tu fondo se guarda por pantalla y vuelve al desactivar la opción, al salir de la app (también con `kill`) y en el siguiente arranque si la app se cerró de golpe. macOS solo cambia el fondo del Space activo de cada pantalla; con varios Spaces, los demás quedan como estaban (a confirmar en una Mac real, ver `docs/QA.md`). |
| Salvapantallas | `Saver/ScreensunSaverView.swift` | Bundle `.saver` incluido dentro de la app; se instala desde el menú. Tiene su propio panel de opciones (escena y lugar). |
| Idiomas | `Shared/L10n.swift`, `Shared/es.lproj/Localizable.strings`, `Screensun/es.lproj/InfoPlist.strings` | Inglés como idioma base y español (#19), según el idioma de la Mac. En el código cada texto es `L10n.text("English text")`; la traducción va en `es.lproj/Localizable.strings` con la misma clave (`%@` para texto, `%lld` para números). Escenas y ciudades se guardan con su nombre en inglés y se muestran con `displayName`. La página web recibe `?lang=` y tiene su propia tabla (`STRINGS` en `web/index.html`). `web/tests/mac-strings.test.mjs` avisa si falta una traducción. |
| Marca | `brand/make_icons.py` | Dibuja el ícono de la app (luz de una ventana con arco sobre una pared cálida), el ícono de la barra de menú (la misma ventana, plana, como imagen plantilla) y la miniatura del salvapantallas. Se corre con `python3 mac/brand/make_icons.py` y escribe `Screensun/Assets.xcassets` y `Saver/thumbnail*.png`. |

## Antes de publicar

- **Firma y notarización:** con una cuenta de Apple Developer, `Product › Archive` y después
  `Distribute App › Developer ID` (venta directa) o `App Store Connect`.
- **App Store:** la app ya usa sandbox. Revisá que el salvapantallas no se pueda distribuir dentro de la
  versión de App Store (Apple no acepta `.saver`); en ese caso hay que sacarlo de esa variante.
- **Consumo:** medir con *Monitor de Actividad › Energía*. Si hace falta bajarlo, el siguiente paso es
  portar el shader de `web/index.html` a Metal (es un solo fragment shader).
