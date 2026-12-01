# Serein — gestor local de contraseñas

Aplicación Flutter para Linux, macOS y Android. La bóveda se guarda en un
archivo KeePass `.kdbx`; el formato se puede abrir también con KeePassXC.

## Qué incluye la Fase 1

- Crear una bóveda nueva o abrir un `.kdbx`.
- Añadir, buscar, editar, marcar como favorita y borrar entradas.
- Papelera con restauración y borrado permanente.
- Campos de título, usuario, contraseña, URL, notas y etiquetas.
- Escritura mediante archivo temporal y renombrado; copia cifrada de la versión
  anterior antes de cada actualización.
- En Linux y macOS, el archivo y la copia quedan con permisos de usuario (`600`).
- Tema claro/oscuro y diseño Material 3.

## Fase 2

- Generador seguro de contraseñas aleatorias y frases de palabras sin conexión.
- Contraseña sugerida al crear una entrada.
- Copia de usuario y contraseña; el portapapeles se limpia a los 30 segundos,
  si aún contiene el valor que copió Serein.
- Bloqueo tras cinco minutos sin actividad y cuando la aplicación se oculta o
  pasa a segundo plano.

## Fase 5 — Seguridad biométrica en Android

- La pantalla se protege contra capturas y vistas previas recientes de Android.
- El desbloqueo con huella es opcional. Para activarlo, Serein vuelve a pedir la
  contraseña maestra y el sistema solicita una huella fuerte.
- La contraseña maestra y la ruta de la bóveda quedan cifradas en el espacio
  privado de la app con AES-GCM. La clave AES vive en Android Keystore y exige
  autenticación biométrica para cada uso.
- Si cambian las huellas registradas, Android invalida la clave; se puede volver
  a abrir con la contraseña maestra y configurar la huella otra vez.

Lee `FASE_5.md` antes de probar esta función. Usa una bóveda ficticia.

## Fase 6 — Autocompletado en Android

Serein puede completar campos de usuario y contraseña después de que
desbloquees la bóveda y elijas una entrada. Android exige activar Serein como
servicio de autocompletado en los ajustes del teléfono. En formularios de alta
también puede generar una contraseña aleatoria; esa contraseña se debe guardar
después como entrada dentro de la bóveda.

En el navegador predeterminado de Android, las páginas se relacionan por
coincidencia exacta del dominio. Para apps
Android, añade a la entrada una etiqueta `app:nombre.del.paquete` con el nombre
de paquete exacto. Lee `FASE_6.md` para configurarlo y probarlo.

## Fase 7 — Extensión de navegador en Linux

La extensión Chromium/Firefox se activa solo al pulsar su botón. Se comunica
con Serein mediante Native Messaging local por entrada/salida estándar, sin
sockets ni permisos de red. Serein abre su ventana, pide la contraseña maestra
y devuelve únicamente la entrada que elijas para el dominio exacto. Lee
`FASE_7.md` para compilar, instalar el conector y cargar la extensión.

## Preparar paquetes por plataforma

Para preparar Fedora desde cero, consulta [README_LINUX.md](README_LINUX.md).

- Linux (Fedora): desde la terminal de PyCharm, ejecuta:

  ```bash
  tool/build_linux.sh
  tool/install_linux.sh
  ```

  El segundo comando instala Serein solo para tu usuario, sin `sudo`, en
  `~/.local/share/serein` y crea un lanzador en el menú de aplicaciones. También
  puedes abrir `~/.local/share/serein/serein` directamente.
- Linux: el paquete compilado queda en `build/linux/x64/release/bundle`.
- Android: instala Android SDK y acepta sus licencias en el equipo de
  desarrollo; después ejecuta `tool/build_android.sh`. Android ya tiene
  selector de documentos del sistema.
- macOS: en un Mac con Xcode, ejecuta `tool/build_macos.sh`.

Usa solo datos inventados para probar esta fase. La contraseña maestra de cada
bóveda nueva debe tener al menos 12 caracteres. El guardado usa Argon2id y el
cifrado AES-256 de KDBX, probado en la Fase 0.

## Fase 3 y mejoras futuras

La Fase 3 detecta copias de conflicto de Syncthing y permite revisar una fusión
KDBX por entrada. Lee `FASE_3.md` antes de probarla: sigue siendo experimental
y debe probarse solo con bóvedas ficticias y copias cifradas.

## Fase 8 — Personalización en Linux y Android

La sección **Personalización** permite cambiar el modo claro/oscuro, la paleta,
la tipografía y la forma de los botones. Muestra una vista previa y permite
restaurar el aspecto inicial. Los ajustes se guardan localmente en el dispositivo.
Puedes introducir un color hexadecimal y guardar, aplicar o eliminar temas con
nombre. Los temas se conservan en cada dispositivo.

La Fase 7 ya añade el autocompletado del navegador en Linux; lee `FASE_7.md`.

## Seguridad y límites actuales

- El manifiesto Android no declara `INTERNET`; los entitlements de macOS no
  habilitan red. Los cuadros de abrir/guardar se implementan con GTK y AppKit,
  sin paquete de selección de archivos ni cliente HTTP.
- Dart no garantiza que las cadenas secretas puedan borrarse físicamente de la
  memoria. La app limpia los campos de edición al cerrarlos, pero esto es una
  medida de mejor esfuerzo, no una garantía de borrado seguro.
- Cada actualización conserva una copia cifrada de la versión anterior. Serein
  mantiene las diez más recientes junto a la bóveda de trabajo. En Android,
  si falla la exportación al documento elegido, puedes reintentar o guardar
  la copia privada cifrada en otro archivo.
- La biblioteca KDBX es una candidata pequeña y no auditada externamente.
  Mantén una copia recuperable y no confíes aún en la app con tus credenciales
  reales.

## Cambios de la revisión móvil

- Android: los permisos `INTERNET` y `ACCESS_NETWORK_STATE` se eliminan al fusionar manifiestos (`tools:node="remove"`), aunque una dependencia los pidiera. Tráfico en claro desactivado.
- `tool/check_no_network.sh` verifica código, dependencias y manifiestos (incluido el fusionado tras compilar). Ejecútalo antes de instalar.
- Móvil: botón flotante «Nueva entrada», vibración al copiar, más espacio al final de la lista y gesto Atrás predictivo de Android.
- Campos secretos: sin autocorrección ni aprendizaje del teclado.
- Copias de seguridad: se conservan solo las 10 más recientes.
- Se eliminó `app-release.apk` del proyecto: compila el tuyo con `tool/build_android.sh`.

## Cambios de la revisión 2

- Logo definitivo como icono en Android, macOS y Linux (el instalador de Linux copia el icono y lo usa en el lanzador).
- Móvil: la pantalla de bienvenida se desplaza y deja margen bajo los botones superiores; en la bóveda, las acciones secundarias pasan a un menú ⋮ para que el título no se recorte.
- `SINCRONIZACION.md`: guía paso a paso para sincronizar PC y móvil con Syncthing.
