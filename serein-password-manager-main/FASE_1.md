# Fase 1 — app de escritorio básica

Este documento registra el punto de partida de la Fase 1. La Fase 2 ya está
implementada después; su estado actual se resume en `FASE_2.md`. Usa datos
ficticios mientras pruebas la aplicación.

## Abrir y ejecutar desde PyCharm

1. Abre en PyCharm la carpeta del proyecto que contiene `pubspec.yaml`.
2. Configura Flutter en `$HOME/development/flutter` y Dart en
   `$HOME/development/flutter/bin/cache/dart-sdk` si PyCharm no los detecta.
3. En la terminal integrada ejecuta:

```bash
flutter pub get
flutter run -d linux
```

Usa la configuración Flutter `main.dart` que ya está guardada en el proyecto y
selecciona `Linux (desktop)` como dispositivo.

## Recorrido de prueba

1. Crea una bóveda de prueba con una contraseña maestra inventada de al menos
   12 caracteres.
2. Añade una entrada ficticia con usuario, contraseña, URL, notas y etiquetas.
3. Prueba buscarla, marcarla como favorita y verla desde la sección Favoritas.
4. Edita la entrada; después muévela a la Papelera y restáurala.
5. Bloquea la bóveda y vuelve a abrir el archivo con la contraseña de prueba.
6. Comprueba que existe una copia cifrada con el sufijo `.backup-...kdbx` tras
   cada guardado posterior al primero.

La app oculta la contraseña al mostrar una entrada. Puedes verla desde el icono
del ojo o copiarla al portapapeles.

## Comportamiento del archivo

Las bóvedas nuevas se crean como KDBX 4 con Argon2id (64 MiB, 3 rondas, 2
paralelismos). Los cambios se escriben en un temporal de la misma carpeta y se
renombra al destino. Antes de actualizar un archivo existente se crea una copia
cifrada; en Linux/macOS el proceso aplica permisos `600` a ambas copias.

La papelera usa el grupo Recycle Bin del propio formato KDBX. Favoritos y
etiquetas se almacenan como campos personalizados para conservarlos al abrir la
bóveda en KeePassXC.

## Alcance y puntos frágiles

- Los campos y el archivo se guardan dentro del KDBX, pero Dart no asegura el
  borrado físico de contraseñas ya convertidas a `String` en memoria.
- La protección tras cinco intentos fallidos solo dura mientras este proceso
  sigue abierto; no sustituye el coste de Argon2id ni un bloqueo del sistema.
- Las copias automáticas no se rotan y pueden acumularse.
- La selección de archivos usa cuadros nativos GTK/AppKit. El canal de AppKit
  está preparado, pero no se ha podido compilar en este equipo Linux.
- Android aún requiere su selector de bóvedas, planificado para la Fase 4.
- La compilación Linux funcionó, pero no se ha probado la app de forma
  interactiva ni se ha compilado esta fase en un Mac o Android. Tampoco empieces
  a usar una bóveda real hasta completar revisión de seguridad y probar la
  recuperación desde una copia.

El recorrido original de Fase 1 sirve como referencia. Para probar lo más
reciente, sigue la lista de `FASE_2.md`. Si falla, comparte el mensaje de error
y el paso; no compartas bóvedas ni contraseñas.

### Resumen de estado

- Fase 1: implementada para Linux. Fase 2: implementada y pendiente de tu
  prueba manual.
- Proyecto Flutter: la carpeta que contiene este archivo y `pubspec.yaml`.
- Ejecutar: `flutter run -d linux` desde el terminal de PyCharm, o la
  configuración Flutter `main.dart`.
- Funciones: crear/abrir KDBX, campos de entrada, búsqueda, favoritos,
  edición, papelera/restauración/borrado permanente.
- Guardado: Argon2id, KDBX AES-256 verificado en Fase 0, respaldo cifrado,
  temporal + renombrado y permisos `600` en Linux/macOS.
- Permisos: no se encontró permiso Android `INTERNET` ni entitlement de red
  macOS; dependencias sin paquete HTTP.
- Verificación realizada: `flutter analyze` sin incidencias y compilación
  Linux debug exitosa. No se ejecutó la app para dejarte el recorrido manual.
- Límites: Dart no garantiza borrar secretos de memoria; contador de intentos
  solo vive en el proceso; no hay rotación de copias; macOS/Android aún no
  compilados en este equipo.
