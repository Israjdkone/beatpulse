# Beatpulse

> Un cliente experimental de ritmo inspirado en osu!, creado con Godot para
> explorar una experiencia de escritorio cómoda y ligera.

Beatpulse está hecho en **GDScript con Godot 4.7** y actualmente implementa
**osu!standard**. Es un proyecto personal desarrollado con ayuda de IA mediante
GitHub Copilot Pro. La idea es explorar otra opción frente a osu!lazer y a
ejecutar osu! mediante Wine, sin descalificar esos proyectos ni pretender
reemplazarlos.

El código se publica para que la comunidad pueda leerlo, estudiarlo y proponer
mejoras. El proyecto sigue en desarrollo y algunas reglas todavía no coinciden
con osu!stable o osu!lazer.

> Beatpulse no es un cliente oficial de osu! ni está afiliado con ppy.

## Contenido

- [Demo y capturas](#demo-y-capturas)
- [Qué es y qué incluye](#qué-es-y-qué-incluye)
- [Estado y limitaciones](#estado-y-limitaciones)
- [Descargar y ejecutar](#descargar-y-ejecutar)
- [Tecnología](#tecnología)
- [Relay online](#relay-online)
- [Contribuir y licencia](#contribuir-y-licencia)

## Demo y capturas

Los GIF muestran momentos breves del gameplay y se reproducen directamente en
GitHub:

| Inicio de partida | Seguimiento de sliders | Tramo final |
| --- | --- | --- |
| <img src="media/gameplay-inicio.gif" alt="Primeros golpes" width="300"> | <img src="media/gameplay-sliders.gif" alt="Slider en gameplay" width="300"> | <img src="media/gameplay-tramo-final.gif" alt="Gameplay al final del mapa" width="300"> |

El recorte completo dura 100 segundos, está en 720p e incluye la partida y los
resultados. Se publica **sin audio** para no redistribuir la pista musical del
beatmap sin autorización. Haz clic en la imagen para abrir el MP4:

[![Abrir el gameplay completo](media/gameplay.png)](media/gameplay-completo.mp4)

### Pantallas del cliente

| Configuración | Cuenta online |
| --- | --- |
| <img src="media/configuracion.png" alt="Configuración de pantalla y audio" width="480"> | <img src="media/inicio-sesion.png" alt="Inicio de sesión de la cuenta online" width="480"> |

| Selector de mapas | Sala multijugador |
| --- | --- |
| <img src="media/descarga-mapas.png" alt="Búsqueda y descarga de beatmaps" width="480"> | <img src="media/multijugador.png" alt="Sala multijugador y usuarios conectados" width="480"> |

Para ver el comienzo con más detalle, abre la captura del
[primer gameplay](media/primer-gameplay.png).

## Qué es y qué incluye

### Juego y beatmaps

- Lee beatmaps `.osu` de **osu!standard** y permite importar paquetes `.osz`.
- Incluye círculos, sliders, spinners, juicios, combo, precisión y puntuación.
- Permite buscar mapas en osu.direct. Si no hay resultados o falla una
  descarga, prueba NeriNyan y otros mirrors configurados.
- Incluye mods EZ, NF, HR, HD, SD, DT, HT, FL, PF, NC, RX, AP y SO. El
  comportamiento y las combinaciones compatibles son parciales; RX y AP son
  modos de práctica y no cuentan para el ranking propio.

### Perfiles, skins y video

- Perfiles locales y carga de skins de osu!; la gestión de skins aún tiene
  errores conocidos.
- Extrae videos incluidos en los `.osz`. En escritorio, FFmpeg puede convertir
  formatos compatibles a OGV para el reproductor Theora de Godot.
- FFmpeg es opcional para jugar y solo se necesita para convertir esos videos.

### Multijugador y funciones online

- Salas por LAN y salas públicas, con presencia, chat y hasta ocho jugadores.
- Cuentas, clasificaciones y replays experimentales.
- Las puntuaciones online no se validan contra una replay autoritativa; el
  ranking es comunitario y no representa competencia oficial.

## Estado y limitaciones

- **Solo osu!standard:** no hay otros modos de juego.
- **Reglas en progreso:** hay inconsistencias de timing, puntuación y
  comportamiento frente a osu!stable/lazer.
- **Skins:** la compatibilidad existe, pero algunas skins pueden verse mal o
  no cargar como se espera.
- **Replays y online:** son experimentales; las puntuaciones no tienen
  verificación antitrampas.
- **Android:** se hicieron pruebas, pero los problemas de multitouch impidieron
  ofrecer una versión usable. No se distribuyen APKs.
- **Linux:** la build disponible es para x86_64.

## Descargar y ejecutar

La pre-release para Linux es un ejecutable x86_64 con el PCK integrado:

[Descargar Beatpulse Linux v0.1.0-preview](https://github.com/dmcisrael9-beep/beatpulse/releases/tag/v0.1.0-preview)

Desde la carpeta del proyecto:

```sh
chmod +x build/beatpulse-linux.x86_64
./build/beatpulse-linux.x86_64
```

Para ejecutar desde el código fuente, instala Godot 4.7 o compatible, abre
`project.godot` y ejecuta la escena principal desde el editor.

## Tecnología

| Componente | Tecnología |
| --- | --- |
| Cliente | Godot 4.7, GDScript y renderizado 2D |
| Beatmaps | Archivos `.osu` y paquetes `.osz`; solo osu!standard |
| Video de mapas | FFmpeg en escritorio y OGV/Theora en Godot |
| Multijugador LAN | TCP con mensajes JSON enmarcados y CRC32 |
| Relay público | Python, WebSockets y SQLite; conexión WSS |
| Pruebas | Scripts Godot en `tests/` y pruebas Python en `server/` |

## Relay online

El relay público es un servicio de prueba que el autor ejecuta desde su propio
equipo mediante un dominio. Puede estar desconectado o cambiar sin aviso, y no
tiene garantía de disponibilidad. Las cuentas y los rankings son
experimentales: no uses contraseñas reutilizadas ni compartas información
sensible.

La configuración, el protocolo y las instrucciones del servidor están en
[server/README.md](server/README.md).

## Contribuir y licencia

Se agradecen reportes de errores, sugerencias y pull requests para revisar el
código, corregir reglas, mejorar rendimiento o ampliar el soporte. Incluye
pasos para reproducir los problemas y, si aplica, el sistema operativo, mapa y
mods utilizados.

El repositorio todavía no tiene un archivo de licencia. El código puede
consultarse y estudiarse, pero no se debe asumir permiso para reutilizarlo o
redistribuirlo hasta que se elija una licencia.
