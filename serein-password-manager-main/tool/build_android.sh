#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
./tool/flutterw build apk --release
printf '\nAPK listo en: %s\n' "$PWD/build/app/outputs/flutter-apk/app-release.apk"
