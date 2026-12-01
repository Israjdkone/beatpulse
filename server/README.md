# Beatpulse public room relay

The relay maintains the public room directory and routes game packets between
room hosts and their players. It binds to localhost by default; expose it
through the existing Cloudflare Tunnel instead of opening the game port to the
public Internet.

When a game starts, the client looks up the exact difficulty by its SHA-256
hash. If it is missing, the client attempts to download the beatmap set
provided by the host from configured mirrors and verifies the hash before
saving it, without overwriting existing maps. Modified maps or maps
unavailable from those mirrors may need to be installed manually.

The `tests/test_multiplayer_public_relay.gd` test requires an isolated relay
and a temporary SQLite database. Set its address with
`BEATPULSE_TEST_RELAY_URL`; do not point this test at the player relay.

```sh
./server/start.sh
```

The relay handles `/lobby` for room discovery and `/sala` for room creation
and game traffic. If `cloudflared` is installed and
`~/.cloudflared/config.yml` routes `juego.lecthorium.com` to
`http://127.0.0.1:27016`, the command starts that tunnel alongside the relay.
Keep the terminal open while players use public rooms; stop both with
`Ctrl+C`. The relay runs independently of Beatpulse, so players can create and
join rooms without you opening the game. On first run, the script creates
`server/.venv` and installs the declared dependencies. Without a valid tunnel
configuration, it starts locally and prints a warning.

## Online accounts and leaderboards

`/lobby` also supports accounts, presence, and leaderboards. Registration and
sign-in require a username (3–24 characters: letters, numbers, spaces, `_`,
or `-`) and a password (10–128 characters). Passwords are stored using scrypt
with a random salt; there is no email-based recovery. The client sends
credentials only over WSS or to a local server. Without the remember option,
the token is kept only in memory, expires after 12 hours, and is invalidated
when the relay restarts. On Linux, **Keep me signed in** stores the token (not
the password) in `user://sesiones_online`, with mode 0700 on the directory and
0600 on the file. The token is not encrypted: other programs running as the
same user can read it. The server stores only its hash and retains it without
expiration, including across restarts, until sign-out or another sign-in. Do
not enable this option on a shared account. This option is unavailable on
other platforms.

Signing out while connected removes the local token and requests its
revocation on the server; the game reports when it receives confirmation.
When offline, only the local token can be removed, and the game reports that
the server could not revoke it. Accounts are associated with the local profile
active during the session: switching local profiles signs out of the online
account. This feature requires an updated and restarted relay; the client
warns if the server does not support it.

- `{"op":"account_register","username":"…","password":"…","remember":true}`
  creates an account; `account_login` signs in. `remember` is optional.
- `account_authenticated` returns `account_id`, `username`, and a `token`.
  It also returns `remembered` when the server could retain the token.
  `account_resume` with that token resumes the session after reconnecting;
  `account_logout` signs out. Do not log passwords or tokens.
- Only an authenticated connection can send `profile_update`,
  `presence_update`, or `leaderboard_submit`. The server uses the ID and name
  from the session and ignores values declared by the client.
- Leaderboard queries and the room browser remain available without signing
  in.

- `{"op":"presence_update","profile_id":"…","name":"…","photo":"…","status":"menu"}`
  publishes a presence. `status` only accepts `menu`, `sala`, or `jugando`.
  Each connection maintains one presence per profile; it replaces an earlier
  session for the same profile and is removed by `presence_leave` or on
  disconnect.
- The server sends `{"op":"presence","users":[...]}` on connection and when
  the list changes. Each user contains `profile_id`, `name`, `photo` (PNG
  base64 or an empty string), and `status`. A snapshot contains up to 32
  profiles.
- `{"op":"profile_update","profile_id":"…","name":"…","photo":"…"}`
  stores the current name and picture, even if the user has no scores yet.
- `{"op":"leaderboard_get","map_key":"<sha256>","player_id":"…"}`
  preserves the existing per-difficulty query. Each entry includes `photo`,
  `mods`, `created_at` (the record's Unix timestamp), and `replay_id`.
- `{"op":"leaderboard_general_get","player_id":"…"}` returns
  `leaderboard_general`, with `entries`, `player_rank`, `player_score`, and
  `maps_played`. Each entry contains `rank`, `player_id`, `name`, `score`,
  `maps_played`, and `photo`. The overall total is the **sum of each
  profile's best score per difficulty/map hash**; it is not osu! pp. The sum
  saturates at the maximum signed 64-bit integer.

New clients automatically share `foto_local` in profile packets and presence
and leaderboard operations. Pictures must be non-interlaced 128x128 RGBA8 PNG
files up to 96 KiB decoded (stricter than the client's 256 KiB/512x512 limit).
The server validates the structure, CRC, and compressed data; local paths,
other formats, and invalid payloads are rejected. Names are normalized and
limited to 24 characters; profile IDs are limited to 128. Pictures and
profiles are stored in SQLite; on startup, the relay migrates the existing
schema without deleting scores.

To reset account leaderboards, stop the relay and run:

```sh
server/.venv/bin/python server/migrate_accounts.py \
  --database server/leaderboard.sqlite3 \
  --backup /path/to/private/previous-copy.sqlite3 \
  --confirm-server-stopped
```

The backup is created with restricted permissions and verified before only
the old scores are removed. The migration cannot be run twice. Restart the
relay afterward; older clients can still query leaderboards but need an
updated version to submit scores.

In `NetManager`, the client API is `iniciar_presencia(id_perfil = "",
direccion_directorio = ENDPOINT_SALAS_PUBLICAS)`,
`configurar_perfil_online(id_perfil, nombre, foto_base64)`,
`actualizar_presencia()`, and `detener_presencia()`. If its parent exposes
`perfil_manager`, the client automatically refreshes the ID, name, and
`foto_activa_base64(128)` while maintaining presence. If the directory
connection is lost, it retries every five seconds while presence remains
enabled. The status is derived from the connection/game state: `menu`,
`sala`, or `jugando`. `presencia_cambiada(usuarios)` sends a copy of the
snapshot; each item uses `profile_id`, `name`, `photo`, and `status`.

For leaderboards, `solicitar_ranking_global(clave_mapa, id_perfil)` continues
to query a single difficulty and emits
`ranking_global_recibido(clave_mapa, entradas, puesto_local,
puntuacion_local)`. `solicitar_ranking_general(id_perfil)` queries the
aggregate and emits
`ranking_general_recibido(entradas, puesto_local, puntuacion_local,
mapas_locales)`. General leaderboard and presence errors use
`error_ranking_general(mensaje)` and `error_presencia(mensaje)`. Each
leaderboard entry includes `photo` in addition to the existing fields.

## PC replays

The relay accepts `FL`, `PF`, `NC`, and `SO` in leaderboards and replays, as
well as the practice mods `RX` (Relax) and `AP` in imported replays. The
player's own games with RX or AP are not saved or included in leaderboards.
The `.osr` files for NC and PF include the inherited DT and SD bits,
respectively.

For a signed-in account, one best score and replay are kept per player and
difficulty. A strictly higher score replaces both atomically; ties and lower
scores are not saved. Failed, abandoned, and restarted attempts are not saved
either. If recording or upload fails, the game displays the error. The server
requires a valid replay to accept a score; older clients must be updated.

In the selector, clicking the date and time of a leaderboard record opens its
replay. The **Replays** button can view or export it as `.osr`, and
**Manage** includes **My replays for this map**. Queries are public and return
metadata only; the file is downloaded when an action is selected. Viewing a
replay does not update stats or leaderboards. The selected difficulty must
match the `.osu` file exactly.

From **Manage**, an osu!standard `.osr` replay can be imported. The file is
sent to the server for conversion and is not added to the history. Compatible
combinations of NF, EZ, HD, HR, SD, DT, HT, FL, PF, NC, RX, AP, and SO are
supported; other modes or mods are rejected with a message. `.osr` export is
experimental: the format has been tested with an independent reader, but
opening it in osu!stable has not been verified, and the file is generated
without a replay checksum. Beatpulse recalculates judgements during playback,
so results may differ from the original because of engine or frame-rate
differences.

Each replay file has safety limits: 250,000 frames, four hours, 4 MiB
compressed, and 16 MiB uncompressed. The recording includes game frames and
input movement, so a high FPS or mouse polling rate can reach the frame limit
before four hours. Compression happens on the client when a game ends and may
cause a pause for large files.

The `/lobby` protocol: `leaderboard_submit` accepts a base64 `replay` field
and requires it to save a best score; `replay_save` is rejected.
`leaderboard_submit` requires an account. `replay_list` receives `map_key`,
`player_id`, and optional `before`, and returns `entries` and `next_before`.
`replay_get` and `replay_export_osr` receive `replay_id`;
`replay_import_osr` receives the base64 file in `data`. Import and export use
the relay; errors are returned to the client.

Rooms and room chat do not require an account, and room names remain public.
Do not send private information. Rooms support up to eight players and
disappear when their host disconnects; the host can kick players or cancel a
game. Compatible versions include room chat: the host relays messages to
connected players. Chat history is temporary and is cleared on exit. LAN
traffic is unencrypted; the public relay uses WSS.

Map leaderboards and profile pictures are stored in
`server/leaderboard.sqlite3` and persist across relay restarts. Each profile
has one best score per difficulty, identified by the difficulty file's
SHA-256 hash. Leaderboard submissions are not verified against beatmap replays
or authoritative gameplay. Authentication prevents submissions as another
account, but cannot stop a modified client from inventing scores; treat
leaderboards as community records, not verified competition results.
