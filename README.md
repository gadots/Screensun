# Screensun

Fondo de pantalla vivo: luz del sol que entra por una ventana y cae sobre una pared, siguiendo la posición real del sol según tu ubicación.

## Prototipo web

`web/index.html` es un único archivo, sin dependencias (WebGL + Canvas 2D):

- Posición del sol calculada en el navegador (algoritmo de SunCalc) para la ubicación elegida.
- 4 escenas procedurales: Limonero, Persiana, Arco y Prisma.
- Barra de 24 h con salida y puesta del sol, botón "Ahora" y modo "Ver el día entero".
- Tocá la pared o apretá `H` para ocultar los controles. `#t-1830` en la URL fija la hora (útil para pruebas).

Abrilo directo en el navegador: `open web/index.html`.
