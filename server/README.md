# Beatpulse public room relay

The relay keeps the public room directory and routes game packets between the
room host and its players. It binds to localhost by default; expose it through
the existing Cloudflare Tunnel rather than opening the game port to the public
Internet.

Al iniciar una partida, el cliente busca la dificultad exacta mediante su
huella SHA-256. Si falta, intenta descargar el beatmapset indicado por el
anfitrión desde los espejos configurados y verifica la huella antes de
guardarlo, sin sobrescribir mapas existentes. Los mapas modificados o no
disponibles en esos espejos pueden requerir una instalación manual de la
misma versión.

La prueba `tests/test_multiplayer_public_relay.gd` necesita un relay aislado y
una base SQLite temporal. Indica su dirección con
`BEATPULSE_TEST_RELAY_URL`; no uses el servidor de jugadores para esa prueba.

```sh
./server/start.sh
```

The relay handles `/lobby` for room discovery and `/sala` for room creation and
game traffic. If `cloudflared` is installed and `~/.cloudflared/config.yml`
routes `juego.lecthorium.com` to `http://127.0.0.1:27016`, the command starts
that tunnel alongside the relay. Keep the terminal open while players use
public rooms; stop both with `Ctrl+C`. This is independent of Beatpulse, so
players can create and join rooms without you opening the game. The first run
creates `server/.venv` and installs the declared dependencies. Without a valid
tunnel config, it starts locally and prints a warning.

## Perfil online y clasificaciones

`/lobby` también admite cuentas, presencia y rankings. Registro e inicio de
sesión requieren nombre (3–24 caracteres: letras, números, espacios, `_` o
`-`) y contraseña (10–128 caracteres). Las contraseñas se guardan mediante
scrypt con salt aleatorio; no existe recuperación por correo. El cliente solo
envía credenciales por WSS o a un servidor local. Sin la opción de recordar,
el token se conserva solo en memoria, dura hasta 12 horas y se invalida al
reiniciar el relay. En Linux, **Mantener sesión iniciada** guarda el token
(no la contraseña) en `user://sesiones_online`, con permisos 0700 para el
directorio y 0600 para el archivo. El token no está cifrado: otros programas
que se ejecuten como el mismo usuario pueden leerlo. El servidor guarda solo
su hash y lo conserva sin vencimiento, incluso después de reiniciar, hasta
cerrar sesión o iniciar sesión de nuevo. No actives esta opción en una cuenta
compartida. La opción no está disponible en otras plataformas.

Cerrar sesión conectado elimina el token local y solicita su revocación en el
servidor; el juego informa cuando recibe la confirmación. Sin conexión solo
puede eliminarse el token local, y se muestra que no fue posible revocarlo
en el servidor. Las cuentas se asocian al perfil local activo durante la
sesión: cambiar de perfil local cierra la sesión online. La opción requiere
actualizar y reiniciar el relay; el cliente avisa si el servidor no la admite.

- `{"op":"account_register","username":"…","password":"…","remember":true}`
  crea una cuenta; `account_login` inicia sesión. `remember` es opcional.
- `account_authenticated` devuelve `account_id`, `username` y un `token`.
  También devuelve `remembered` cuando el servidor pudo conservar el token.
  `account_resume` con ese token reanuda la sesión al reconectar;
  `account_logout` cierra la sesión. No registrar contraseñas ni tokens.
- Solo una conexión autenticada puede enviar `profile_update`,
  `presence_update` o `leaderboard_submit`. El servidor determina el ID y
  nombre desde la sesión; ignora los valores declarados por el cliente.
- Las consultas de ranking y el navegador de salas siguen disponibles sin
  iniciar sesión.

- `{"op":"presence_update","profile_id":"…","name":"…","photo":"…","status":"menu"}`
  publica una presencia. `status` solo acepta `menu`, `sala` o `jugando`.
  Cada conexión mantiene una presencia por perfil; se reemplaza una sesión
  anterior del mismo perfil y se elimina al enviar `presence_leave` o al
  desconectarse.
- El servidor transmite `{"op":"presence","users":[...]}` al conectar y cada
  vez que cambia la lista. Cada usuario contiene `profile_id`, `name`, `photo`
  (PNG base64 o cadena vacía) y `status`. El snapshot contiene hasta 32 perfiles.
- `{"op":"profile_update","profile_id":"…","name":"…","photo":"…"}` guarda el
  nombre y foto actuales, incluso si el usuario aún no tiene puntuaciones.
- `{"op":"leaderboard_get","map_key":"<sha256>","player_id":"…"}` conserva la
  consulta por dificultad existente. Cada entrada incluye `photo`, `mods`,
  `created_at` (fecha Unix del récord) y `replay_id`.
- `{"op":"leaderboard_general_get","player_id":"…"}` devuelve
  `leaderboard_general`, con `entries`, `player_rank`, `player_score` y
  `maps_played`. Cada entrada contiene `rank`, `player_id`, `name`, `score`,
  `maps_played` y `photo`. El total general es la **suma de los mejores scores
  guardados por perfil, uno por dificultad/huella de mapa**; no representa pp
  de osu!. La suma se satura en el máximo entero con signo de 64 bits.

Los clientes nuevos comparten automáticamente `foto_local` en los paquetes de
perfil y en las operaciones de presencia/ranking. La foto debe ser PNG RGBA8
128x128, no entrelazado, hasta 96 KiB decodificados (más estricto que el máximo
de 256 KiB/512x512 del cliente). Se verifica la estructura, CRC y datos
comprimidos; rutas locales, otros formatos y payloads inválidos se rechazan.
El nombre se normaliza y limita a 24 caracteres; el identificador de perfil,
a 128. Las fotos y perfiles se guardan en SQLite; al iniciar, el relay migra el
esquema existente sin eliminar puntuaciones.

Para iniciar el ranking de cuentas desde cero, detén el relay y ejecuta:

```sh
server/.venv/bin/python server/migrate_accounts.py \
  --database server/leaderboard.sqlite3 \
  --backup /ruta/privada/copia-anterior.sqlite3 \
  --confirm-server-stopped
```

La copia se crea con permisos restringidos y se verifica antes de eliminar
solo las puntuaciones antiguas. La migración no se ejecuta dos veces. Después
reinicia el relay; los clientes anteriores podrán consultar las clasificaciones,
pero necesitarán una versión con cuentas para publicar puntuaciones.

En `NetManager`, la API cliente es `iniciar_presencia(id_perfil = "",
direccion_directorio = ENDPOINT_SALAS_PUBLICAS)`, `configurar_perfil_online(
id_perfil, nombre, foto_base64)`, `actualizar_presencia()` y
`detener_presencia()`. Si su padre expone `perfil_manager`, el cliente refresca
automáticamente el ID, nombre y `foto_activa_base64(128)` mientras mantiene la
presencia. Si se pierde el directorio, reintenta conectarse cada cinco
segundos mientras la presencia siga activa. El estado se deriva de la
conexión/partida: `menu`, `sala`, `jugando`. `presencia_cambiada(usuarios)`
entrega una copia del snapshot; cada elemento usa `profile_id`, `name`,
`photo`, `status`.

Para clasificaciones, `solicitar_ranking_global(clave_mapa, id_perfil)` sigue
consultando una dificultad y emite `ranking_global_recibido(clave_mapa,
entradas, puesto_local, puntuacion_local)`. `solicitar_ranking_general(
id_perfil)` consulta el agregado y emite `ranking_general_recibido(entradas,
puesto_local, puntuacion_local, mapas_locales)`. Los errores generales y de
presencia usan `error_ranking_general(mensaje)` y
`error_presencia(mensaje)`. Cada entrada de ranking tiene `photo` además de
los campos ya existentes.

## Replays en PC

El relay acepta `FL`, `PF`, `NC` y `SO` en rankings y replays, y los
mods de práctica `RX` (Relax) y `AP` en replays importados. Las partidas
propias con RX o AP no se guardan ni se incluyen en los rankings. Los
archivos `.osr` de NC y PF incluyen los bits heredados de DT y SD,
respectivamente.

Con una cuenta conectada se conserva un solo récord y su replay por jugador y
dificultad. Una puntuación estrictamente mayor sustituye ambos de forma
atómica; los empates y puntuaciones menores no se guardan. Las derrotas y los
intentos abandonados o reiniciados tampoco se guardan. Si la grabación o la
subida falla, el juego muestra el error. El servidor exige una replay válida
para aceptar una puntuación: los clientes anteriores deben actualizarse.

En el selector, la fecha y hora de cada récord del ranking abren su replay.
El botón **Replays** permite verla o exportarla en `.osr`, y **Gestionar**
incluye **Mis replays de este mapa**. Las consultas son públicas y devuelven
solo metadatos; el archivo se descarga al seleccionar una acción. Ver una
replay no actualiza las estadísticas ni la clasificación. Hace falta tener
seleccionada la dificultad cuyo archivo `.osu` coincide exactamente.

Desde **Gestionar** se puede importar una replay `.osr` de osu!standard. Su
archivo se envía al servidor para convertirlo y no se incorpora al historial.
Se admiten NF, EZ, HD, HR, SD, DT, HT, FL, PF, NC, RX, AP y SO en
combinaciones compatibles;
otros modos o mods se rechazan con un mensaje. La exportación `.osr` es
experimental: el formato se ha probado con un lector independiente, pero no se
ha verificado su apertura en osu!stable y se genera sin checksum de replay.
Beatpulse vuelve a calcular los juicios al reproducir; el resultado puede
diferir del original por diferencias entre motores o frecuencia de cuadros.

Cada archivo tiene límites de seguridad: 250.000 fotogramas, cuatro horas,
4 MiB comprimidos y 16 MiB de datos descomprimidos. La captura incluye cuadros
del juego y movimientos de entrada, por lo que un FPS o una frecuencia de
ratón altos pueden alcanzar el límite de fotogramas antes de cuatro horas.
La compresión se realiza en el cliente al terminar la partida y podría causar
una pausa con archivos grandes.

Protocolo de `/lobby`: `leaderboard_submit` acepta el campo `replay` en base64
y lo requiere para guardar el mejor score; `replay_save` se rechaza.
`leaderboard_submit` requiere cuenta. `replay_list` recibe `map_key`,
`player_id` y opcionalmente `before`, y devuelve `entries` y `next_before`.
`replay_get` y `replay_export_osr` reciben `replay_id`;
`replay_import_osr` recibe el archivo base64 en `data`. La importación y la
exportación usan el relay; los errores se devuelven al cliente.

Las salas y su chat no requieren cuenta y sus nombres siguen siendo públicos.
No enviar información privada. Las salas admiten hasta ocho jugadores y
desaparecen al desconectarse su anfitrión; este puede expulsar jugadores o
cancelar una partida.
Las versiones compatibles incluyen chat de sala: el anfitrión retransmite los
mensajes a los jugadores conectados. El historial es temporal y se borra al
salir. En LAN no está cifrado; el relay público usa WSS.

Map rankings and profile photos are stored in `server/leaderboard.sqlite3` and
persist across relay restarts. Each profile has one best score per difficulty,
identified by the difficulty file's SHA-256 hash. Ranking submissions are not
verified against beatmap replays or authoritative gameplay. Authentication
prevents submitting as another account but cannot prevent a modified client
from inventing its own scores; treat the rankings as community records, not
verified competition results.
