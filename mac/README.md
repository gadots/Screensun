# Screensun para Mac

App de barra de menú que pone la escena de luz como fondo de escritorio vivo, en todas las pantallas.
Incluye un salvapantallas y mantiene la pantalla de bloqueo con una imagen de la misma escena.

Requisitos: macOS 13 (Ventura) o posterior, Xcode 15 o posterior.

## Compilar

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
| Escena | `Shared/SceneWebView.swift` | Carga `web/index.html?mode=wallpaper` (sin panel) y la controla con `window.screensun` (escena, lugar, pausa, fps). |
| Menú | `Screensun/MenuBarController.swift` | Escena, lugar (automático o ciudad), pausa, pantalla de bloqueo, abrir al iniciar sesión, instalar salvapantallas. |
| Ubicación | `Screensun/LocationProvider.swift` | Ubicación aproximada (precisión reducida, redondeada a ~1 km) cada 6 horas. Sin permiso usa la ciudad elegida o la zona horaria. |
| Batería | `Screensun/PowerMonitor.swift` | 30 fps enchufada, 15 con batería, 8 en modo de bajo consumo. Deja de dibujar con las pantallas apagadas, la sesión bloqueada o una ventana que tapa todo el escritorio. |
| Pantalla de bloqueo | `Screensun/LockScreenUpdater.swift` | macOS no permite una pantalla de bloqueo animada; cada 10 minutos (y antes de dormir) se guarda una imagen de la escena como fondo del sistema, que es lo que se ve al bloquear. Al desactivar la opción se restaura el fondo anterior. |
| Salvapantallas | `Saver/ScreensunSaverView.swift` | Bundle `.saver` incluido dentro de la app; se instala desde el menú. Tiene su propio panel de opciones (escena y lugar). |

## Antes de publicar

- **Firma y notarización:** con una cuenta de Apple Developer, `Product › Archive` y después
  `Distribute App › Developer ID` (venta directa) o `App Store Connect`.
- **App Store:** la app ya usa sandbox. Revisá que el salvapantallas no se pueda distribuir dentro de la
  versión de App Store (Apple no acepta `.saver`); en ese caso hay que sacarlo de esa variante.
- **Consumo:** medir con *Monitor de Actividad › Energía*. Si hace falta bajarlo, el siguiente paso es
  portar el shader de `web/index.html` a Metal (es un solo fragment shader).
