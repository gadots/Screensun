# Screensun

Fondo de pantalla vivo: luz del sol que entra por una ventana y cae sobre una pared, siguiendo la posición real del sol según tu ubicación.

## Prototipo web

`web/index.html` es un único archivo, sin dependencias (WebGL + Canvas 2D):

- Posición del sol calculada en el navegador (algoritmo de SunCalc) para la ubicación elegida.
- La pared se tiñe según la hora: granate al amanecer, terracota de día, marrón de noche (con una luz tenue que deja ver la ventana).
- 7 escenas procedurales: Limonero, Arco (con una botella de vidrio que tiñe la luz de ámbar), Persiana, Follaje (luz entre hojas), Agua (reflejos), Lluvia (gotas en el vidrio) y Prisma.
- Barra de 24 h con salida y puesta del sol, botón "Ahora" y modo "Ver el día entero".
- Tocá la pared o apretá `H` para ocultar los controles. `#t-1830` en la URL fija la hora (útil para pruebas).

Abrilo directo en el navegador: `open web/index.html`.

## App de Mac

`mac/` tiene la app de barra de menú (fondo vivo en todas las pantallas, salvapantallas, pantalla de bloqueo, ubicación automática y ahorro de batería). Usa este mismo `web/index.html` en modo `?mode=wallpaper`. Instrucciones para compilar en [`mac/README.md`](mac/README.md).
