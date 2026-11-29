#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bundle="$project_root/build/linux/x64/release/bundle"
install_root="${HOME}/.local/share/serein"
applications_dir="${HOME}/.local/share/applications"

if [[ ! -x "$bundle/serein" ]]; then
  printf 'No encuentro la app Linux compilada. Ejecuta tool/build_linux.sh primero.\n' >&2
  exit 1
fi

mkdir -p "$install_root" "$applications_dir"
cp -a "$bundle/." "$install_root/"
printf '[Desktop Entry]\nType=Application\nName=Serein\nComment=Gestor local de contraseñas\nExec="%s/serein"\nIcon=dialog-password\nTerminal=false\nCategories=Utility;Security;\nStartupNotify=true\n' \
  "$install_root" > "$applications_dir/serein.desktop"
chmod 644 "$applications_dir/serein.desktop"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$applications_dir" >/dev/null 2>&1 || true
fi

printf 'Serein quedó instalado en: %s\n' "$install_root"
printf 'También aparece en el menú de aplicaciones como Serein.\n'
