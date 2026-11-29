# Fase 3 — Syncthing y copias en conflicto

Serein no realiza conexiones de red. La sincronización la hace Syncthing en una
carpeta que el usuario configura; Serein revisa localmente esa carpeta cada diez
segundos mientras la bóveda está abierta.

Si Syncthing crea un archivo vecino con el sufijo `.sync-conflict-...`, Serein
muestra un aviso. Al revisarlo, vuelve a pedir la contraseña maestra, compara
las entradas por su UUID y fecha de modificación y muestra un resumen por
entrada antes de fusionar. En una edición normal prevalece la copia con fecha
más reciente y la anterior queda en el historial KDBX. Si las fechas empatan
pero los campos difieren, se conserva la versión actual como entrada principal
y la copia sincronizada completa queda archivada y cifrada para recuperarla.
Las eliminaciones también se comparan con la fecha de la última edición para
no borrar una entrada modificada después.

Antes de guardar una fusión se conserva la bóveda local mediante la copia
cifrada automática. Tras una fusión correcta, la copia de conflicto original se
renombra con `.serein-merged-...kdbx`; permanece cifrada y dentro de la carpeta
sincronizada para que puedas recuperarla. Esta copia también se sincronizará y
puede ocupar espacio. Los cambios en el archivo principal
hechos fuera de Serein se detectan mediante una huella SHA-256 y bloquean el
guardado, para evitar sobrescribirlos.

## Uso y límites importantes

1. Instala y configura Syncthing por separado, y guarda allí una bóveda `.kdbx`.
2. Espera a que Syncthing termine de sincronizar antes de abrir o editar la
   bóveda desde Serein.
3. Usa primero dos copias de prueba del mismo archivo y una contraseña
   inventada. Comprueba entradas nuevas, cambios en la misma entrada,
   eliminaciones y recuperación desde las copias conservadas.

La biblioteca KDBX que usa el proyecto incluye fusión por UUID, fechas e
historial, pero advierte de posibles inconsistencias al combinar réplicas
antiguas en un esquema entre pares. Por eso esta fase debe considerarse
experimental: mantén las copias cifradas y no uses todavía credenciales reales
en una fusión. La fusión elige una versión completa de cada entrada; no combina
campo por campo.

## Prueba manual

1. Crea una bóveda ficticia y haz dos copias del archivo después de guardarla.
2. Abre cada copia por separado y añade una entrada distinta en cada una.
3. Deja una como bóveda principal y coloca la otra en la misma carpeta con un
   nombre similar a `mi-boveda.sync-conflict-fecha-dispositivo.kdbx`.
4. Vuelve a abrir la principal. En un máximo de diez segundos debería aparecer
   el aviso de conflicto; revisa la lista, fusiona y confirma que existen las
   dos entradas y que se conservó una copia original.
5. Repite con una edición de la misma entrada en ambas copias, esperando unos
   segundos entre cambios para que sus fechas sean distintas.
6. Mientras la bóveda está abierta, cambia una copia de prueba desde otro
   programa e intenta guardar en Serein. Debe impedir el guardado y pedir que
   vuelvas a abrir la versión actualizada.

Usa únicamente datos inventados. No compartas la bóveda ni la contraseña; dime
qué paso hiciste y qué mensaje viste.
