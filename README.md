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
- [Arquitectura](#arquitectura)
- [Servicios externos](#servicios-externos)
- [Privacidad y datos online](#privacidad-y-datos-online)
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

[Descargar Beatpulse Linux v0.1.0-preview](https://github.com/Israjdkone/beatpulse/releases/tag/v0.1.0-preview)

#### Ejecutar la build de Linux

```sh
chmod +x build/beatpulse-linux.x86_64
./build/beatpulse-linux.x86_64
```

#### Ejecutar desde el código fuente

1. Instala Godot **4.7.x** y clona el repositorio.
2. Desde la carpeta raíz del proyecto, abre `project.godot` en Godot y ejecuta
   el proyecto con **F6/F7** o desde la terminal:

   ```sh
   godot --path .
   ```

#### Exportar para Linux

Instala las plantillas de exportación correspondientes a tu versión de Godot.
El preset **Linux** está configurado para x86_64:

```sh
godot --headless --path . --export-release "Linux" "build/beatpulse-linux.x86_64"
```

#### Ejecutar pruebas

Los scripts de Godot se ejecutan individualmente. Por ejemplo:

```sh
godot --headless --path . --script res://tests/test_mods.gd
```

Para las pruebas del relay Python, crea un entorno e instala sus dependencias:

```sh
python3 -m venv server/.venv
server/.venv/bin/python -m pip install -r server/requirements.txt
server/.venv/bin/python -m unittest discover -s server -p 'test_*.py'
```

La prueba `tests/test_multiplayer_public_relay.gd` necesita un relay aislado;
consulta [server/README.md](server/README.md) antes de ejecutarla. No la apuntes
al relay que usan otros jugadores.

## Tecnología

| Componente | Tecnología |
| --- | --- |
| Cliente | Godot 4.7, GDScript y renderizado 2D |
| Beatmaps | Archivos `.osu` y paquetes `.osz`; solo osu!standard |
| Video de mapas | FFmpeg en escritorio y OGV/Theora en Godot |
| Multijugador LAN | TCP con mensajes JSON enmarcados y CRC32 |
| Relay público | Python, WebSockets y SQLite; conexión WSS |
| Pruebas | Scripts Godot en `tests/` y pruebas Python en `server/` |

## Arquitectura

El proyecto tiene un cliente Godot y un relay Python opcional para las
funciones online. El juego local no necesita que el relay esté disponible.

| Parte | Responsabilidad |
| --- | --- |
| `project.godot`, `juego.tscn` y `juego.gd` | Configuración, escena principal, menús y flujo de juego |
| `biblioteca_personal.gd` y `perfil_manager.gd` | Biblioteca local y perfiles |
| `osu_oficial.gd` | Búsqueda, descarga e importación de beatmaps |
| `net_manager.gd` | Multijugador LAN, conexión al relay, presencia y rankings |
| `replay_beatpulse.gd` | Grabación y reproducción de partidas |
| `server/relay.py` y `server/osr_codec.py` | Relay WebSocket, cuentas, salas, rankings y manejo de replays |
| `server/leaderboard.sqlite3` | Base SQLite del relay; se crea localmente al iniciar el servicio |

El cliente administra el gameplay y la biblioteca local. Para salas públicas,
cuentas, presencia, rankings y replays en línea, se conecta al relay descrito
en la siguiente sección.

## Servicios externos

- **Beatmaps:** las búsquedas comienzan en osu.direct y pueden continuar en
  NeriNyan. Para descargas también se prueban los mirrors configurados,
  incluidos catboy.best y beatconnect.io. La disponibilidad y las condiciones
  de esos servicios dependen de sus operadores.
- **Portadas:** se pueden solicitar imágenes a `assets.ppy.sh`.
- **Relay online:** las funciones públicas se conectan por WSS al servidor
  configurado por el proyecto. Es independiente de los proveedores de
  beatmaps y puede no estar disponible.
- **Videos de beatmaps:** FFmpeg es una herramienta local opcional; se usa
  para convertir formatos de video que Godot no reproduce directamente.

Al buscar o descargar mapas, el cliente realiza solicitudes a esos servicios;
por tanto, las consultas de búsqueda y las solicitudes de descarga llegan al
proveedor correspondiente. Sus políticas de privacidad y disponibilidad son
ajenas a Beatpulse.

## Privacidad y datos online

Usa las funciones online solo si estás de acuerdo con transmitir información
al relay. La conexión pública usa WSS, pero la información que se comparte
puede ser visible para otros usuarios:

- Al registrar o iniciar sesión, se envían el nombre de cuenta y la contraseña
  al relay. El servidor guarda la contraseña derivada con scrypt, no como texto
  plano, y usa un salt aleatorio. Aun así, usa una contraseña única y no
  reutilices una contraseña importante.
- El nombre de perfil y la foto pueden aparecer en la presencia online y en
  las clasificaciones. Las salas y los mensajes de chat se comparten con sus
  participantes; no envíes información privada.
- Los perfiles, las puntuaciones, los datos de beatmap asociados y las replays
  se guardan en la base SQLite del relay y pueden persistir entre reinicios.
  Las puntuaciones no son una verificación oficial ni antitrampas.
- **Mantener sesión iniciada** guarda un token local, no la contraseña. En
  Linux ese token no está cifrado y otros programas ejecutados con el mismo
  usuario podrían leerlo. No actives la opción en una cuenta compartida. Sin
  esa opción, el token solo se mantiene en memoria del cliente. Cuando se
  recuerda la sesión, el relay conserva el hash del token hasta que se cierre
  la sesión o se inicie otra.
- El multijugador LAN usa TCP sin cifrado. No lo uses en redes no confiables
  para enviar información que quieras mantener privada.

Puedes jugar localmente sin iniciar sesión ni conectarte al relay. Para más
detalles técnicos sobre cuentas, retención y datos del servidor, consulta
[server/README.md](server/README.md).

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
código, corregir reglas, mejorar rendimiento o ampliar el soporte. Para
contribuir:

1. Revisa si ya existe un
   [reporte similar en Issues](https://github.com/Israjdkone/beatpulse/issues).
2. Describe el problema o cambio propuesto y mantén los cambios enfocados.
3. En los errores, incluye pasos para reproducirlos y, si aplica, versión de
   Godot, sistema operativo, mapa y mods utilizados. No adjuntes credenciales,
   tokens ni información privada.
4. Abre un [pull request](https://github.com/Israjdkone/beatpulse/pulls) con
   un resumen de los cambios y las pruebas que ejecutaste.

Para recibir contribuciones de cualquier persona, el repositorio debe estar
público en GitHub.

El repositorio todavía no tiene un archivo de licencia. El código puede
consultarse y estudiarse, pero no se debe asumir permiso para reutilizarlo o
redistribuirlo hasta que se elija una licencia.
