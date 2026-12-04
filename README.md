# Juegos de control automático

Juegos didácticos para estudiantes de Sistemas de Control Automático (Escuela de Electrónica, Universidad Don Bosco).

| Carpeta | Juego | Funciona en GitHub Pages |
|---|---|---|
| `realimentacion/` | Ponle la realimentación: dibujar la rama de realimentación en diagramas de bloques con los módulos del laboratorio (3 niveles) | Sí |
| `nivel/` | Cierra el lazo de nivel: cablear la realimentación sobre el esquema del sistema de nivel (respuesta correcta: punto 7 con punto 3) | Sí |
| `plan-s-en-linea/` | Plan S en línea: juego de cartas multijugador (polos ↔ respuesta al escalón) | Todavía no (ver abajo) |
| `cartas/` | PDF con el mazo Plan S Principiante para imprimir | Sí |

## Publicar con GitHub Pages

1. Crea un repositorio nuevo en GitHub (por ejemplo `juegos-control`) y sube **el contenido** de esta carpeta, con `index.html` en la raíz.
2. En el repositorio: **Settings → Pages → Build and deployment → Source: Deploy from a branch**, rama `main`, carpeta `/ (root)`, y guarda.
3. Al cabo de uno o dos minutos el sitio queda en `https://TU-USUARIO.github.io/juegos-control/`.

El archivo `.nojekyll` evita que GitHub procese los archivos; déjalo.

## Nota sobre Plan S en línea

Este juego usa la sala en tiempo real de claude.ai para pasar las jugadas entre dispositivos. En GitHub Pages esa sala no existe, así que la página carga pero muestra que no hay conexión. Para que funcione aquí hay que conectarla a un servicio de tiempo real (por ejemplo Supabase Realtime): solo cambia la capa de conexión, las reglas y las cartas quedan igual.

## Nota sobre el mazo impreso

El PDF de `cartas/` es la primera versión del mazo (26 sistemas + 28 respuestas). Las reglas finales para 4 jugadores usan 4 sistemas + 4 respuestas por tipo (56 cartas), igual que la versión en línea.
