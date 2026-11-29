#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  printf 'Uso: %s chrome <ID-de-extensión> | chromium <ID-de-extensión> | firefox\n' "$0" >&2
  exit 2
fi

browser="$1"
extension_id="${2:-}"
project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
host_path="$project_root/tool/native_messaging_host.sh"
host_name="com.serein.autofill"

case "$browser" in
  chrome)
    if [[ ! "$extension_id" =~ ^[a-p]{32}$ ]]; then
      printf 'Para Chrome, copia el ID de 32 letras que aparece en chrome://extensions.\n' >&2
      exit 2
    fi
    manifest_dir="$HOME/.config/google-chrome/NativeMessagingHosts"
    ;;
  chromium)
    if [[ ! "$extension_id" =~ ^[a-p]{32}$ ]]; then
      printf 'Para Chromium, copia el ID de 32 letras que aparece en chrome://extensions.\n' >&2
      exit 2
    fi
    manifest_dir="$HOME/.config/chromium/NativeMessagingHosts"
    ;;
  firefox)
    extension_id="serein-autofill@local.invalid"
    manifest_dir="$HOME/.mozilla/native-messaging-hosts"
    ;;
  *)
    printf 'Navegador no reconocido: %s\n' "$browser" >&2
    exit 2
    ;;
esac

mkdir -p "$manifest_dir"
python3 - "$browser" "$host_name" "$host_path" "$extension_id" \
  "$manifest_dir/$host_name.json" <<'PY'
import json
import sys

browser, name, host_path, extension_id, output_path = sys.argv[1:]
manifest = {
    "name": name,
    "description": "Conector local de Serein",
    "path": host_path,
    "type": "stdio",
}
if browser == "firefox":
    manifest["allowed_extensions"] = [extension_id]
else:
    manifest["allowed_origins"] = [f"chrome-extension://{extension_id}/"]
with open(output_path, "w", encoding="utf-8") as output:
    json.dump(manifest, output, ensure_ascii=False, indent=2)
    output.write("\n")
PY

printf 'Conector local instalado para %s. Reinicia el navegador para que lo detecte.\n' "$browser"
