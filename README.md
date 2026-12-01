# Beatpulse

**Beatpulse es un cliente experimental de ritmo inspirado en osu!, hecho con
GDScript y Godot 4.7.** El modo implementado es osu!standard.

Nació como un proyecto personal, desarrollado con ayuda de IA mediante
GitHub Copilot Pro, para explorar una experiencia de escritorio cómoda y
menos pesada que osu!lazer o que ejecutar osu! mediante Wine. No pretende
descalificar esos proyectos ni reemplazarlos: busca probar otra alternativa,
compartir lo aprendido y recibir ayuda para mejorarla.

El código está publicado para que cualquiera pueda leerlo, estudiarlo y
proponer optimizaciones o correcciones. Se agradecen los *issues* y pull
requests, especialmente los que incluyan pasos para reproducir un problema.
El repositorio todavía no tiene un archivo de licencia: por ahora no se debe
asumir permiso para redistribuir o reutilizar el código.

> Beatpulse no es un cliente oficial de osu! ni está afiliado con ppy.
> Es un prototipo en desarrollo: las reglas y puntuaciones todavía pueden
> diferir de osu!stable y osu!lazer.

## Muestra

El video muestra una partida completa con mods y su pantalla de resultados.
Es un recorte de la grabación original a 720p y se publica **sin audio** para
no redistribuir la pista musical del beatmap sin autorización.

[▶ Ver el gameplay completo (MP4)](media/gameplay-completo.mp4)

### Momentos clave

![Configuración de pantalla y audio](media/configuracion.png)

![Inicio de sesión de la cuenta online](media/inicio-sesion.png)

![Primeros segundos del gameplay](media/primer-gameplay.png)

![Gameplay con mods](media/gameplay.png)

### Más pantallas

![Sala multijugador y usuarios conectados](media/multijugador.png)

![Búsqueda y descarga de beatmaps](media/descarga-mapas.png)

## Funciones

- **Beatmaps:** biblioteca local, importación de `.osz` y lectura de mapas
  `.osu` de osu!standard.
- **Búsqueda y descarga:** osu.direct es la fuente principal; si la búsqueda o
  descarga falla, el cliente prueba NeriNyan y otros mirrors configurados.
- **Gameplay:** círculos, sliders, spinners, juicios, combo, precisión y
  puntuación. La implementación sigue en desarrollo y algunas reglas aún no
  coinciden con osu!.
- **Mods:** incluye implementaciones de EZ, NF, HR, HD, SD, DT, HT, FL, PF,
  NC, RX, AP y SO. El comportamiento y las combinaciones compatibles son
  parciales; RX y AP se tratan como modos de práctica y no cuentan para el
  ranking propio.
- **Perfiles y skins:** perfiles locales y carga de skins de osu!; la gestión
  de skins todavía tiene errores conocidos.
- **Video de beatmaps:** extrae videos incluidos en los `.osz`. En escritorio,
  FFmpeg puede convertir formatos comunes a OGV para el reproductor Theora de
  Godot. Se necesita FFmpeg para esa conversión; no es necesario para iniciar
  el juego.
- **Online experimental:** salas LAN y públicas, presencia, chat, cuentas,
  clasificaciones y replays. Las salas admiten hasta ocho jugadores. Las
  puntuaciones online no se verifican contra una replay autoritativa y no
  deben considerarse resultados competitivos oficiales.

## Compilación Linux

La compilación Linux x86_64 incluida es un ejecutable con el PCK integrado:

[Descargar la pre-release Linux v0.1.0-preview](https://github.com/dmcisrael9-beep/beatpulse/releases/tag/v0.1.0-preview).

```sh
chmod +x build/beatpulse-linux.x86_64
./build/beatpulse-linux.x86_64
```

Solo se incluye esa build de Linux. **No se publican APK ni otras builds de
Android** en este repositorio. Hubo pruebas para Android, pero los problemas
de multitouch impidieron considerarla lista para uso; el código Android que
permanece en el proyecto es experimental.

Para abrir el proyecto desde el editor, se requiere Godot 4.7 o compatible:
importa `project.godot` y ejecuta la escena principal. FFmpeg es opcional,
pero necesario para convertir videos de beatmaps que no estén en OGV.

## Detalles técnicos

| Área | Tecnología / alcance |
| --- | --- |
| Cliente | Godot 4.7, GDScript, proyecto 2D |
| Build distribuida | Linux x86_64, ejecutable autónomo con PCK integrado |
| Beatmaps | Formatos `.osu` y `.osz`; modo osu!standard |
| Videos | FFmpeg en escritorio y reproducción OGV/Theora de Godot |
| Relay online | Python, WebSockets y SQLite |
| Multijugador LAN | TCP con paquetes JSON enmarcados y CRC32 |
| Relay público | WSS; el cliente también conserva un endpoint por defecto |
| Pruebas | Scripts de prueba Godot en `tests/` y pruebas Python en `server/` |

El relay público es un servicio de prueba que el autor ejecuta en su propio
equipo a través de un dominio propio. Puede estar desconectado o cambiar sin
aviso; no tiene garantía de disponibilidad. La configuración, el protocolo y
las limitaciones están descritos en [server/README.md](server/README.md).

Las cuentas y clasificaciones son experimentales. No uses contraseñas que
reutilices en otros servicios ni compartas información sensible. El ranking
es una tabla comunitaria, no una verificación antitrampas.

## Colaborar

Se aceptan reportes de errores, sugerencias y pull requests para corregir
reglas, mejorar rendimiento, revisar el código o ampliar el soporte. Para
ayudar, indica tu sistema operativo, la versión de Godot si ejecutas desde
fuente, el mapa/mods implicados y los pasos para reproducir el problema.
