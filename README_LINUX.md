# Preparar y compilar Serein en Linux

Esta guía prepara un equipo Fedora para compilar Serein. Los comandos se
ejecutan en una terminal de Linux. La aplicación compilada funciona en Linux
de 64 bits.

## 1. Instalar las herramientas

En Fedora, instala Git y las herramientas de compilación:

```bash
sudo dnf install git curl unzip xz zip clang cmake ninja-build pkgconf-pkg-config gtk3-devel
```

Descarga el SDK estable de Flutter en tu carpeta personal. Si ya tienes
Flutter instalado, comprueba su versión con `flutter --version` y continúa
en el siguiente apartado.

```bash
mkdir -p ~/development
git clone https://github.com/flutter/flutter.git -b stable ~/development/flutter
export PATH="$HOME/development/flutter/bin:$PATH"
flutter --version
flutter doctor -v
```

La línea `export PATH` afecta a la terminal actual. Para usar Flutter en una
terminal nueva, vuelve a ejecutarla o añade esa línea al archivo de configuración
de tu shell. El proyecto también encuentra Flutter automáticamente en
`~/development/flutter/bin/flutter`.

Si `flutter doctor -v` señala alguna dependencia de Linux pendiente, instálala
antes de compilar. La primera ejecución de Flutter descarga componentes y
dependencias, por lo que el equipo necesita conexión durante la preparación.

## 2. Llevar el proyecto a Linux

Copia la carpeta del proyecto desde Windows al equipo Linux, incluidos los
archivos modificados. Los cambios que aún no estén publicados en Git no aparecen
al clonar el repositorio. También puedes compartir la carpeta mediante un
dispositivo externo o una carpeta compartida.

Abre una terminal en la carpeta que contiene `pubspec.yaml`. Por ejemplo, si
copiaste la carpeta a tu directorio personal:

```bash
cd ~/Serein21
```

## 3. Compilar

```bash
flutter pub get
tool/check_no_network.sh
tool/build_linux.sh
```

El resultado queda en `build/linux/x64/release/bundle`. Conserva toda esa
carpeta al copiar la aplicación, porque el ejecutable necesita sus archivos
acompañantes. Puedes probarla con:

```bash
build/linux/x64/release/bundle/serein
```

Usa una bóveda con datos ficticios para las primeras pruebas.

## 4. Instalar para tu usuario

Cuando hayas comprobado la aplicación, ejecuta:

```bash
tool/install_linux.sh
```

El instalador copia el resultado a `~/.local/share/serein` y crea el lanzador
**Serein** en el menú de aplicaciones. Escribe en esa ubicación si ya existe
una instalación anterior. También puedes abrirla directamente:

```bash
~/.local/share/serein/serein
```

Para configurar la extensión del navegador, sigue [FASE_7.md](FASE_7.md).
