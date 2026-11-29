#!/usr/bin/env bash
# Comprueba que Serein no puede acceder a internet. Ejecútalo antes de cada compilación.
set -u
cd "$(dirname "$0")/.."
fail=0
if grep -rnE "HttpClient|Socket\.connect|WebSocket|package:(http|dio|web_socket)" lib android/app/src/main/kotlin; then
  echo "FALLO: hay código de red"; fail=1; fi
if grep -nE "^  (http|dio|web_socket_channel):" pubspec.lock; then
  echo "FALLO: hay una dependencia de red"; fail=1; fi
if grep -rn "permission.INTERNET" android/app/src --include=AndroidManifest.xml | grep -v 'tools:node="remove"'; then
  echo "FALLO: algún manifiesto pide INTERNET"; fail=1; fi
for f in $(find build -path '*merged_manifests*' -name AndroidManifest.xml 2>/dev/null); do
  if grep -q "permission.INTERNET" "$f"; then echo "FALLO: INTERNET en $f"; fail=1; fi
done
[ "$fail" -eq 0 ] && echo "OK: sin código, dependencias ni permisos de red."
exit "$fail"
