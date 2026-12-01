# Beatpulse public room relay

The relay keeps the public room directory and routes game packets between the
room host and its players. It binds to localhost by default; expose it through
the existing Cloudflare Tunnel rather than opening the game port to the public
Internet.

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

The relay is intentionally unauthenticated: room names and player names are
public, room capacity is limited to eight, and rooms disappear when their host
disconnects. Do not send private information in those fields.

Global map rankings are stored in `server/leaderboard.sqlite3` and persist
across relay restarts. Each local profile has one best score per difficulty,
identified by the difficulty file's SHA-256 hash. Ranking submissions are not
authenticated or anti-cheat validated; treat the public scores as community
records, not verified competition results.
