#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
./tool/flutterw build linux --release
printf '\nAplicación Linux lista en: %s\n' "$PWD/build/linux/x64/release/bundle"
