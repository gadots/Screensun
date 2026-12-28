# Screensun

Fondo de pantalla vivo: luz del sol que entra por una ventana y cae sobre una pared, siguiendo la posición real del sol según tu ubicación.

## Prototipo web

`web/index.html` es un único archivo, sin dependencias (WebGL + Canvas 2D):

- Posición del sol calculada en el navegador (algoritmo de SunCalc) para la ubicación elegida.
- La pared se tiñe según la hora: granate al amanecer, terracota de día, marrón de noche (con una luz tenue que deja ver la ventana).
- 7 escenas procedurales: Limonero, Arco (con una botella de vidrio que tiñe la luz de ámbar), Persiana, Follaje (luz entre hojas), Agua (reflejos), Lluvia (gotas en el vidrio) y Prisma.
- Barra de 24 h con salida y puesta del sol, botón "Ahora" y modo "Ver el día entero".
- Botón "Clima real" (prototipo, apagado de entrada): con datos de Open-Meteo, la luz se pone gris con las nubes, la lluvia o la niebla de ahora. Para eso manda la ubicación redondeada a unos 10 km cada 30 minutos. Detalles en [`docs/weather.md`](docs/weather.md).
- Tocá la pared o apretá `H` para ocultar los controles. `#t-1830` en la URL fija la hora (útil para pruebas).

Abrilo directo en el navegador: `open web/index.html`.

## App de Mac

`mac/` tiene la app de barra de menú (fondo vivo en todas las pantallas, salvapantallas, pantalla de bloqueo, ubicación automática y ahorro de batería). Usa este mismo `web/index.html` en modo `?mode=wallpaper`. Instrucciones para compilar en [`mac/README.md`](mac/README.md).

## In English

Screensun is a live desktop wallpaper for the Mac: sunlight through a window falling on a wall, following the
real position of the sun where you are. It also gives you a matching screen saver and lock screen picture.

### Install

1. On GitHub, open **Releases** and download `Screensun.zip` from the latest version.
2. Unzip it and move `Screensun.app` to your **Applications** folder.
3. Apple hasn't checked the app yet (it isn't notarized), so the first time macOS asks for one extra permission:
   - **macOS 15 or later:** open it once and click **Done**, then go to **System Settings › Privacy & Security**,
     click **Open Anyway** under Security and confirm. Open it again and click **Open**.
   - **macOS 13 or 14:** right-click it, choose **Open**, then click **Open**.

   The same steps come in the zip, in `How to open Screensun.txt` and `Cómo abrir Screensun.txt`.
4. Screensun lives in the menu bar (the window of light at the top right). From there you pick a scene and a
   place (your location, a listed city or any city with **Search City…**), pause it, use it on the lock screen
   and install the screen saver.

Requires macOS 13 or later, on Apple silicon or Intel. To build it yourself, see [`mac/README.md`](mac/README.md)
(in Spanish). What changed in each version is in [`CHANGELOG.md`](CHANGELOG.md).

The app is in English and Spanish and follows your Mac's language. To use another language for Screensun
only, go to **System Settings › General › Language & Region › Applications**.
