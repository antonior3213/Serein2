#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app="$project_root/build/linux/x64/release/bundle/serein"
if [[ ! -x "$app" ]]; then
  printf 'No encuentro Serein compilado en %s. Ejecuta tool/build_linux.sh primero.\n' "$app" >&2
  exit 1
fi

exec "$app" --native-messaging
