# Juegos de control automático

Juegos didácticos para estudiantes de Sistemas de Control Automático (Escuela de Electrónica, Universidad Don Bosco).

| Carpeta | Juego | Funciona en GitHub Pages |
|---|---|---|
| `realimentacion/` | Ponle la realimentación: dibujar la rama de realimentación en diagramas de bloques con los módulos del laboratorio (3 niveles) | Sí |
| `nivel/` | Cierra el lazo: cablear la realimentación sobre esquemas del laboratorio (nivel, velocidad, posición angular y Elemento PT2) | Sí |
| `emparejar/` | Plano S: empareja: unir sistemas con su respuesta al escalón en desafíos continuos; tabla de récords con puntos acumulados | Sí |
| `sintoniza/` | Sintoniza el PID: ajustar Kp, Ki y Kd mirando la respuesta al escalón hasta meterla en la zona meta (Elemento PT2, tanque y motor–generador) | Sí |
| `carrera/` | Carrera (4 jugadores): solo registrados; sala de espera, arranca al llegar a 4; 5 rondas con desafíos al azar de Empareja, Ponle la realimentación y Cierra el lazo; 100/60/30/0 según el orden de llegada, −20 por error | Sí (usa Supabase Realtime) |
| `plan-s-en-linea/` | Plano S en línea: juego de cartas multijugador (polos ↔ respuesta al escalón) | Sí (usa Supabase Realtime) |
| armar-lazo/ | Arma el lazo: arrastrar las figuras de los módulos a los espacios del diagrama de bloques del control de nivel de un tanque | Sí |

## Publicar con GitHub Pages

1. Crea un repositorio nuevo en GitHub (por ejemplo `juegos-control`) y sube **el contenido** de esta carpeta, con `index.html` en la raíz.
2. En el repositorio: **Settings → Pages → Build and deployment → Source: Deploy from a branch**, rama `main`, carpeta `/ (root)`, y guarda.
3. Al cabo de uno o dos minutos el sitio queda en `https://TU-USUARIO.github.io/juegos-control/`.

El archivo `.nojekyll` evita que GitHub procese los archivos; déjalo.

## Cuenta única y tabla general (Supabase)

Los estudiantes se registran **una sola vez** (en la página de inicio o en cualquier juego) y la sesión queda abierta en todo el sitio. Cada juego suma puntos a la misma cuenta y la página de inicio muestra la tabla general y el desglose por juego.

En todos los juegos los aciertos suman, los errores restan y al resolver un desafío sale otro, hasta que el estudiante decida parar. El total de la tabla general nunca baja de 0.

| Juego | Suma | Resta | Desafíos |
|---|---|---|---|
| Plano S: empareja | 100 por pareja + bono por rapidez | 30 por error | Continuos (4, 5 y luego 6 parejas) |
| Plano S en línea | 20 por acierto, 100 al ganador | 10 por respuesta equivocada | Una partida tras otra |
| Ponle la realimentación | 100 por cada rama de realimentación (×1.5 con ojos vendados) | 20 por revisión equivocada | Continuos, 6 diagramas al azar |
| Sintoniza el PID | 150 por desafío (200 sin errores; 50 si se usó la pista) | 20 por cada ajuste que aleja la respuesta de la meta | Continuos |
| Carrera (4 jugadores) | 100 / 60 / 30 / 0 según el orden en que se resuelve cada ronda | 20 por revisión equivocada | 5 rondas por carrera |
| Cierra el lazo | 150 por esquema resuelto (×1.5 con ojos vendados) | 20 por revisión equivocada | Continuos: nivel, velocidad, posición y PT2, con bornes renumerados al azar |

Ver la solución deja pasar al siguiente desafío, pero ese desafío no suma puntos.

Archivos compartidos en `comun/`: `config.js` (URL y clave pública del proyecto), `cuenta.js` (sesión y registro de puntos) y `supabase.sql` (tabla, reglas de seguridad y vistas `ranking` y `ranking_juego`).

Configuración, una sola vez:

1. Proyecto gratuito en https://supabase.com.
2. **SQL Editor → New query**: pega `comun/supabase.sql` y pulsa **Run** (se puede volver a ejecutar sin perder datos).
3. **Authentication → Sign In / Providers → Email**: desactiva **Confirm email**.
4. Pon la Project URL y la clave publicable en `comun/config.js` (nunca la clave secreta).

Plano S en línea también usa este proyecto (Supabase Realtime) para pasar las jugadas entre dispositivos; no guarda nada de la partida.

Limitación: los puntos se calculan en el navegador, así que alguien con conocimientos técnicos podría enviar puntajes falsos (cada registro está limitado a 1000 puntos). Puedes revisar y borrar filas en **Table Editor → scores**.

## Torneo y panel de control

- **`torneo/`**: página del torneo para los estudiantes. Cuando el profesor habilita una sesión, todos los conectados juegan las mismas etapas con el mismo reloj (hora del servidor). Etapas individuales: +100 por desafío resuelto, −20 por error. Etapas en grupo (Carrera, Plano S en línea): el sistema reparte a los conectados en grupos de 2 a 4 y puntúa como en ese juego; quien queda solo o llega tarde juega contra la máquina (desafíos individuales). Los puntos del torneo van en tablas aparte del score general. Se puede jugar varias sesiones: cuenta la mejor. Al cerrar el torneo se publican los 3 primeros.
- **`panel/`**: solo para administradores (enlace al pie de la página de inicio). Crear torneos y sus etapas, habilitar/terminar sesiones, ver conectados y ranking, cerrar torneos; práctica por estudiante y juego (desafíos, aciertos, errores, CSV); reiniciar el score general guardándolo como temporada; historial con visibilidad configurable; agregar o quitar administradores.
- **Base de datos**: ejecutar `comun/torneo.sql` una vez en Supabase → SQL Editor (después de `comun/supabase.sql`). Se puede volver a ejecutar sin perder datos. Administradores iniciales: carlos.montoya@udb.edu.sv y carlos.montoya@docente.udb.edu.sv.

## Nota sobre los esquemas de "Cierra el lazo"

`esq_nivel.png` es el esquema original del laboratorio. `esq_velocidad.png`, `esq_posicion.png` y `esq_pt2.png` se armaron con los mismos dibujos de los módulos (rack de fuente, referencia, PID y amplificador, motor–generador, sensor de ángulo y Elemento PT2). Conviene revisar que los bornes elegidos coincidan con los del montaje real: salida del tacogenerador (borne B), salida S del sensor de ángulo y salida del Elemento PT2.
