# Fase 0 — preparar el proyecto y validar KDBX

Esta fase solo crea una bóveda con datos ficticios para comprobar el paquete
KDBX. No uses todavía contraseñas reales: la biblioteca y el archivo generado
deben revisarse antes de confiarles secretos.

## Entorno observado y resultado

- Fedora Linux 45 Workstation.
- Flutter 3.50.1 (stable) y Dart 3.14.0, instalados en
  `$HOME/development/flutter`; la ruta quedó añadida a `~/.zshrc`.
- KeePassXC 2.8.0 y PyCharm OSS 2026.3 instalados como Flatpak de usuario.
- Plugins Dart y Flutter instalados en PyCharm.
- La prueba se ejecutó correctamente. KeePassXC abrió el archivo y confirmó
  **AES 256-bit**, **Argon2id** (3 rondas, 65536 KB) y una entrada ficticia.
- `flutter doctor` aún marca que faltan `clang++`, CMake y GTK 3 de desarrollo
  para compilar la interfaz de escritorio. Android SDK tampoco está instalado;
  no hace falta para esta prueba KDBX.
- El escritorio exacto, el modelo/versión de Android y el acceso a Mac siguen
  pendientes.

## Instalar herramientas en Fedora

En una terminal, instala las dependencias para compilar aplicaciones Flutter
de escritorio:

```bash
sudo dnf install git curl unzip xz zip mesa-libGLU clang cmake ninja-build pkgconf-pkg-config gtk3-devel
```

Instala Flutter estable en tu carpeta de usuario y agrega Flutter y Dart al
`PATH` de zsh:

```bash
mkdir -p "$HOME/development"
git clone https://github.com/flutter/flutter.git --branch stable "$HOME/development/flutter"
printf '\nexport PATH="$HOME/development/flutter/bin:$PATH"\n' >> "$HOME/.zshrc"
source "$HOME/.zshrc"
flutter doctor -v
```

Instala KeePassXC desde Fedora:

```bash
sudo dnf install keepassxc
```

En PyCharm, instala los plugins **Dart** y **Flutter** desde *Settings →
Plugins*. En *Settings → Languages & Frameworks → Flutter*, selecciona
`$HOME/development/flutter`. Si PyCharm solicita el Dart SDK, selecciona
`$HOME/development/flutter/bin/cache/dart-sdk`.

## Abrir el proyecto en PyCharm

Abre la carpeta que contiene este `pubspec.yaml` como proyecto. Cuando PyCharm
pregunte, acepta *Get dependencies* o ejecuta desde la terminal integrada:

```bash
cd "/ruta/a/la/carpeta/del/proyecto"
dart pub get
```

El archivo `tool/phase0_kdbx_check.dart` es una pequeña prueba ejecutable. En
PyCharm puedes abrirlo y usar **Run** junto a `main`, o ejecutarlo en la
terminal:

```bash
dart run tool/phase0_kdbx_check.dart
```

Para guardar la prueba en otra ubicación, añade una ruta como argumento:

```bash
dart run tool/phase0_kdbx_check.dart "$HOME/Documents/phase0-demo.kdbx"
```

La contraseña maestra de demostración está escrita en el código y es pública.
El archivo contiene solo datos inventados: bórralo al terminar. No lo uses
como bóveda personal.

## Comprobación manual en KeePassXC

1. Abre `phase0-demo.kdbx` en KeePassXC.
2. Introduce `phase0-demo-only-not-for-real-passwords`.
3. Confirma que aparece el registro **Fictional example**.
4. Abre *Database → Database Settings → Security* (los nombres pueden variar
   ligeramente por versión) y confirma **KDBX 4**, **Argon2id** y **AES-256**
   o **ChaCha20**.
5. Si KeePassXC no abre el archivo, o los parámetros no son los indicados,
   detén la fase y comparte el mensaje de error y la versión de KeePassXC.

## Qué comprueba y qué no

El script crea el archivo, lo vuelve a abrir con la misma biblioteca y
comprueba que sigue existiendo un registro. La validación independiente de
KeePassXC confirma la interoperabilidad y los parámetros guardados. Esto no
es una auditoría de seguridad ni demuestra que la biblioteca esté libre de
errores. La prueba usa `tom_kpasslib`, una variante MIT de `kpasslib` que
documenta creación KDBX 3/4, Argon2id y cifrados AES/ChaCha20; su publicador no
está verificado y tiene poca adopción, por lo que la trataremos como candidata
de fase 0, no como criptografía auditada.

## Fin de la fase

La validación técnica de KDBX se completó: el script creó y reabrió el archivo,
y KeePassXC lo abrió con los parámetros esperados. La compilación de la app de
escritorio aún requerirá los paquetes de desarrollo GTK/Clang/CMake. No avances
a la fase 1 hasta que confirmes que quieres continuar y que el resultado de
Fase 0 te funciona. Para ajustar las siguientes instrucciones, añade también
tu escritorio Linux, modelo/versión de Android y si tienes acceso a un Mac.

### Resumen para retomar

- Fase actual: 0, validación KDBX completada en Fedora 45; falta tu confirmación
  antes de empezar fase 1.
- Proyecto: `vault_phase0`; dependencia fijada a `tom_kpasslib 1.1.2+tom.4`.
- Resultado: script creó/reabrió el archivo; KeePassXC CLI 2.8.0 confirmó
  AES-256-bit, Argon2id (3 rondas, 65536 KB), y una entrada.
- Instalado: Flutter 3.50.1, Dart 3.14.0, KeePassXC 2.8.0, PyCharm OSS 2026.3,
  plugins Dart y Flutter.
- Pendiente para compilar escritorio: instalar `clang++`, CMake y GTK 3 de
  desarrollo con permisos de administrador. Android SDK queda para la fase
  Android.
- No empezar fase 1 hasta que lo confirmes.
