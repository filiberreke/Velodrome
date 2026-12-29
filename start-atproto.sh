#!/bin/sh
set -eu

# Git Bash runs a double-clicked script (or .\start-atproto.sh from PowerShell) as an interactive
# shell, where "node" is an alias for "winpty node.exe". That fails inside $(...) with
# "stdout is not a tty", so drop all aliases.
unalias -a

# On Windows the window closes as soon as this script ends. Keep it open after an error.
hold_window() {
    status=$?
    trap - EXIT
    if [ "$status" -ne 0 ] && [ -t 0 ]; then
        printf '\nStarten mislukt (code %s). Druk op Enter om te sluiten.' "$status" >&2
        read -r _ || :
    fi
    exit "$status"
}
if command -v cygpath >/dev/null 2>&1; then
    trap hold_window EXIT
fi

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
sync_dir=$repo_dir/sync-service
game_dir=$repo_dir/game

godot=${1:-${GODOT_BIN:-}}
if [ -z "$godot" ]; then
    if [ -x "$repo_dir/../../Godot.exe" ]; then
        godot=$repo_dir/../../Godot.exe
    elif [ -x "$repo_dir/Godot.exe" ]; then
        godot=$repo_dir/Godot.exe
    else
        godot=godot
    fi
fi
if ! command -v "$godot" >/dev/null 2>&1; then
    printf '%s\n' 'Godot niet gevonden. Start met sh start-atproto.sh "/pad/naar/Godot.exe".' >&2
    exit 1
fi
if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1 ||
    ! node -e 'process.exit(Number(process.versions.node.split(".")[0]) >= 24 ? 0 : 1)'; then
    printf '%s\n' 'Voor de ATProto-sidecar zijn Node.js 24 of hoger en npm nodig.' >&2
    exit 1
fi

if [ ! -f "$sync_dir/node_modules/.package-lock.json" ]; then
    npm --prefix "$sync_dir" ci --ignore-scripts
fi
npm --prefix "$sync_dir" run build

VELODROME_SYNC_ENTRY=$sync_dir/dist/server.js
VELODROME_SYNC_NODE=$(node -p 'process.execPath')
if command -v cygpath >/dev/null 2>&1; then
    VELODROME_SYNC_ENTRY=$(cygpath -am "$VELODROME_SYNC_ENTRY")
    game_dir=$(cygpath -am "$game_dir")
fi
export VELODROME_SYNC_ENTRY VELODROME_SYNC_NODE

if command -v cygpath >/dev/null 2>&1; then
    # The editor writes no log of its own; keep its output next to the logs of the game.
    log_dir=$(cygpath -u "$APPDATA")/Godot/app_userdata/"Velodrome 250 - Sprint Beta"/logs
    mkdir -p "$log_dir"
    log=$log_dir/editor.log
    printf 'Godot opent. Laat dit venster open. Log: %s\n' "$log"
    status=0
    "$godot" --editor --path "$game_dir" </dev/null >"$log" 2>&1 || status=$?
    if [ "$status" -ne 0 ]; then
        tail -n 25 "$log" >&2
    fi
    exit "$status"
fi

exec "$godot" --editor --path "$game_dir"
