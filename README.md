# Beatpulse

> An experimental osu!-inspired rhythm game client built with Godot, exploring
> a lightweight and comfortable desktop experience.

Beatpulse is written in **GDScript with Godot 4.7** and currently supports
**osu!standard**. This personal project was developed with the help of AI
through GitHub Copilot Pro. It explores an alternative to osu!lazer and
running osu! through Wine, without dismissing those projects or claiming to
replace them.

The source is shared so people can read, study, and improve it. Beatpulse is
still in development, and some gameplay rules do not yet match osu!stable or
osu!lazer.

> Beatpulse is not an official osu! client and is not affiliated with ppy.

## Contents

- [Demo and screenshots](#demo-and-screenshots)
- [Features](#features)
- [Status and limitations](#status-and-limitations)
- [Download and run](#download-and-run)
- [Technology](#technology)
- [Architecture](#architecture)
- [External services](#external-services)
- [Privacy and online data](#privacy-and-online-data)
- [Public relay](#public-relay)
- [Contributing and license](#contributing-and-license)

## Demo and screenshots

These GIFs show short gameplay moments and play directly on GitHub:

| Starting a map | Following sliders | Late gameplay |
| --- | --- | --- |
| <img src="media/gameplay-inicio.gif" alt="Early gameplay" width="300"> | <img src="media/gameplay-sliders.gif" alt="Following a slider during gameplay" width="300"> | <img src="media/gameplay-tramo-final.gif" alt="Gameplay near the end of a map" width="300"> |

The full 720p clip is 100 seconds long and includes gameplay and the results
screen. It is published **without audio** to avoid redistributing a beatmap's
music without permission. Click the image to open the MP4:

[![Watch the full gameplay clip](media/gameplay.png)](media/gameplay-completo.mp4)

### Client screens

| Settings | Online account |
| --- | --- |
| <img src="media/configuracion.png" alt="Display and audio settings" width="480"> | <img src="media/inicio-sesion.png" alt="Online account sign-in" width="480"> |

| Beatmap browser | Multiplayer room |
| --- | --- |
| <img src="media/descarga-mapas.png" alt="Beatmap search and download" width="480"> | <img src="media/multijugador.png" alt="Multiplayer room and connected players" width="480"> |

See the [first gameplay screenshot](media/primer-gameplay.png) for a closer
look at the start of a map.

## Features

### Gameplay and beatmaps

- Reads `.osu` beatmaps for **osu!standard** and imports `.osz` beatmap packs.
- Supports circles, sliders, spinners, judgements, combo, accuracy, and score.
- Searches osu.direct for beatmaps. If search or download fails, it tries
  NeriNyan and other configured mirrors.
- Includes EZ, NF, HR, HD, SD, DT, HT, FL, PF, NC, RX, AP, and SO mods.
  Mod behavior and combinations are partial; RX and AP are practice modes and
  do not count toward Beatpulse's own rankings.

### Profiles, skins, and video

- Local profiles and osu! skin loading; skin management still has known bugs.
- Extracts videos bundled in `.osz` files. On desktop, FFmpeg can convert
  supported formats to OGV for Godot's Theora player.
- FFmpeg is optional for playing and is only needed to convert those videos.

### Multiplayer and online features

- LAN and public rooms with presence, chat, and up to eight players.
- Experimental accounts, leaderboards, and replays.
- Online scores are not checked against an authoritative replay. Rankings are
  community records, not official competition results.

## Status and limitations

- **osu!standard only:** no other game modes are supported.
- **Gameplay rules are a work in progress:** timing, scoring, and behavior can
  differ from osu!stable and osu!lazer.
- **Skins:** support is available, but some skins may render incorrectly or
  fail to load as expected.
- **Replays and online play:** experimental; scores do not have anti-cheat
  verification.
- **Android:** it was tested, but multitouch issues prevented a usable release.
  No APKs are distributed.
- **Linux:** the available build targets x86_64.

## Download and run

The Linux pre-release is an x86_64 executable with the PCK embedded:

[Download Beatpulse Linux v0.1.0-preview](https://github.com/Israjdkone/beatpulse/releases/tag/v0.1.0-preview)

### Run the Linux build

```sh
chmod +x build/beatpulse-linux.x86_64
./build/beatpulse-linux.x86_64
```

### Run from source

1. Install Godot **4.7.x** and clone the repository.
2. From the project root, open `project.godot` in Godot and run the project
   with **F6/F7**, or start it from a terminal:

   ```sh
   godot --path .
   ```

### Export for Linux

Install the export templates matching your Godot version. The **Linux**
export preset targets x86_64:

```sh
godot --headless --path . --export-release "Linux" "build/beatpulse-linux.x86_64"
```

### Run tests

Godot test scripts are run individually. For example:

```sh
godot --headless --path . --script res://tests/test_mods.gd
```

To run the Python relay tests, create a virtual environment and install the
declared dependencies:

```sh
python3 -m venv server/.venv
server/.venv/bin/python -m pip install -r server/requirements.txt
server/.venv/bin/python -m unittest discover -s server -p 'test_*.py'
```

The `tests/test_multiplayer_public_relay.gd` test needs an isolated relay.
See [server/README.md](server/README.md) before running it; do not point it at
the relay used by players.

## Technology

| Component | Technology |
| --- | --- |
| Client | Godot 4.7, GDScript, and 2D rendering |
| Beatmaps | `.osu` files and `.osz` packs; osu!standard only |
| Beatmap video | FFmpeg on desktop and OGV/Theora in Godot |
| LAN multiplayer | TCP with length-framed JSON messages and CRC32 |
| Public relay | Python, WebSockets, and SQLite; WSS connection |
| Tests | Godot scripts in `tests/` and Python tests in `server/` |

## Architecture

The project has a Godot client and an optional Python relay for online
features. Local gameplay does not require the relay to be available.

| Component | Responsibility |
| --- | --- |
| `project.godot`, `juego.tscn`, and `juego.gd` | Project configuration, main scene, menus, and gameplay flow |
| `biblioteca_personal.gd` and `perfil_manager.gd` | Local library and profiles |
| `osu_oficial.gd` | Beatmap search, download, and import |
| `net_manager.gd` | LAN multiplayer, relay connection, presence, and leaderboards |
| `replay_beatpulse.gd` | Gameplay recording and replay playback |
| `server/relay.py` and `server/osr_codec.py` | WebSocket relay, accounts, rooms, leaderboards, and replay handling |
| `server/leaderboard.sqlite3` | Relay SQLite database, created locally when the service starts |

The client handles gameplay and the local library. Public rooms, accounts,
presence, leaderboards, and online replays use the relay described below.

## External services

- **Beatmaps:** searches start with osu.direct and may continue with NeriNyan.
  Downloads may also try configured mirrors, including catboy.best and
  beatconnect.io. Availability and terms are controlled by those providers.
- **Beatmap covers:** images may be requested from `assets.ppy.sh`.
- **Online relay:** public features connect over WSS to the server configured
  in the project. It is separate from beatmap providers and may be unavailable.
- **Beatmap videos:** FFmpeg is an optional local tool used to convert video
  formats that Godot cannot play directly.

When searching for or downloading beatmaps, the client sends requests to the
relevant providers. Search queries and download requests are therefore
received by those services. Their privacy policies and availability are
outside Beatpulse's control.

## Privacy and online data

Use online features only if you are comfortable sending information to the
relay. Public connections use WSS, but some shared information may be visible
to other players:

- When registering or signing in, the account name and password are sent to
  the relay. The server stores a scrypt-derived password hash with a random
  salt, not the plaintext password. Use a unique password and do not reuse an
  important password.
- Your profile name and picture may appear in online presence and leaderboards.
  Room names and chat messages are shared with room participants; do not send
  private information.
- Profiles, scores, associated beatmap data, and replays are stored in the
  relay's SQLite database and may persist across restarts. Scores are not
  official or anti-cheat verified.
- **Keep me signed in** stores a local token, not your password. On Linux the
  token is not encrypted, and other programs running as the same user could
  read it. Do not enable this on a shared account. Without this option, the
  token is kept only in the client's memory. When a session is remembered,
  the relay keeps a hash of the token until you sign out or sign in again.
- LAN multiplayer uses unencrypted TCP. Avoid sending private information
  over untrusted networks.

You can play locally without signing in or connecting to the relay. For
technical details about accounts, data retention, and the server, see
[server/README.md](server/README.md).

## Public relay

The public relay is a test service run by the author from a personal computer
through a domain. It may be offline or change without notice, and has no
availability guarantee. Accounts and leaderboards are experimental; do not
reuse passwords or share sensitive information.

Relay configuration, protocol details, and server instructions are in
[server/README.md](server/README.md).

## Contributing and license

Bug reports, suggestions, and pull requests are welcome, especially for
reviewing the code, correcting gameplay rules, improving performance, and
expanding support. To contribute:

1. Check for an existing [issue](https://github.com/Israjdkone/beatpulse/issues).
2. Describe the proposed change or problem and keep changes focused.
3. For bug reports, include reproduction steps and, when relevant, the Godot
   version, operating system, beatmap, and mods. Do not include credentials,
   tokens, or private information.
4. Open a [pull request](https://github.com/Israjdkone/beatpulse/pulls) with a
   summary of the changes and the tests you ran.

The original Beatpulse source code is licensed under
[GNU GPL-3.0-only](LICENSE). Beatmap media, osu! trademarks, and other
third-party materials may have separate rights; this license does not grant
rights to those materials.
