#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "La compilación de macOS debe ejecutarse en un Mac con Xcode instalado." >&2
  exit 2
fi
./tool/flutterw build macos --release
printf '\nAplicación macOS lista en: %s\n' "$PWD/build/macos/Build/Products/Release/Serein.app"
