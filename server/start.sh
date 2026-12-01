#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
VENV_DIR="$ROOT_DIR/server/.venv"
PYTHON="$VENV_DIR/bin/python"
CLOUDFLARED_CONFIG="${CLOUDFLARED_CONFIG:-$HOME/.cloudflared/config.yml}"
RELAY_PID=""
TUNNEL_PID=""

if ! command -v python3 >/dev/null 2>&1; then
	echo "Python 3 is required to run the Beatpulse relay." >&2
	exit 1
fi

if [[ ! -x "$PYTHON" ]]; then
	python3 -m venv "$VENV_DIR"
fi

if ! "$PYTHON" -c 'import websockets' >/dev/null 2>&1; then
	"$PYTHON" -m pip install -r "$ROOT_DIR/server/requirements.txt"
fi

detener_servicios() {
	trap - EXIT INT TERM
	for pid in "$RELAY_PID" "$TUNNEL_PID"; do
		if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
			kill "$pid" 2>/dev/null || true
		fi
	done
	for pid in "$RELAY_PID" "$TUNNEL_PID"; do
		if [[ -n "$pid" ]]; then
			wait "$pid" 2>/dev/null || true
		fi
	done
}

trap detener_servicios EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

"$PYTHON" "$ROOT_DIR/server/relay.py" --host 127.0.0.1 --port 27016 &
RELAY_PID=$!
sleep 1
if ! kill -0 "$RELAY_PID" 2>/dev/null; then
	wait "$RELAY_PID" || true
	echo "No se pudo iniciar el relay local en 127.0.0.1:27016." >&2
	exit 1
fi

if command -v cloudflared >/dev/null 2>&1 && [[ -f "$CLOUDFLARED_CONFIG" ]]; then
	if grep -Fq 'hostname: juego.lecthorium.com' "$CLOUDFLARED_CONFIG" \
		&& grep -Fq 'service: http://127.0.0.1:27016' "$CLOUDFLARED_CONFIG"; then
		cloudflared tunnel --config "$CLOUDFLARED_CONFIG" run &
		TUNNEL_PID=$!
		sleep 1
		if ! kill -0 "$TUNNEL_PID" 2>/dev/null; then
			wait "$TUNNEL_PID" || true
			echo "Cloudflare Tunnel no pudo iniciarse; el relay no se expondrá públicamente." >&2
			exit 1
		fi
		echo "Túnel público juego.lecthorium.com iniciado."
	else
		echo "Aviso: la configuración de Cloudflare no apunta el dominio al relay; solo habrá acceso local." >&2
	fi
else
	echo "Aviso: Cloudflare Tunnel no está configurado; solo habrá acceso local." >&2
fi

PIDS=("$RELAY_PID")
if [[ -n "$TUNNEL_PID" ]]; then
	PIDS+=("$TUNNEL_PID")
fi
wait -n "${PIDS[@]}"
