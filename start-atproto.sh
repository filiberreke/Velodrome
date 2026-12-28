#!/bin/sh
set -eu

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

set -- --editor --path "$game_dir"
if command -v cygpath >/dev/null 2>&1; then
    # Windows: native OpenGL can crash Godot at startup (signal 11); ANGLE draws through Direct3D 11.
    # This only covers the editor. The game reads its driver from project.godot or game/override.cfg.
    set -- --rendering-driver opengl3_angle "$@"
fi
exec "$godot" "$@"
