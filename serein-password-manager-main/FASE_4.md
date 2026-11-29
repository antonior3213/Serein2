# Fase 4 — Android y selector de bóvedas

La interfaz usa una barra de navegación inferior en pantallas estrechas. En
Android, los botones de abrir y crear usan el selector de documentos del
sistema, sin permiso amplio de almacenamiento ni permiso de Internet. Serein
copia el archivo elegido a su espacio privado para trabajar y escribe los
cambios de vuelta en el documento elegido. Si el proveedor de archivos no
permite escribir, aparece una opción para reintentar el guardado.

La bóveda y sus copias automáticas se guardan cifradas en el espacio privado de
la app. Android tiene desactivada la copia de seguridad automática del sistema.
La huella del documento seleccionado se comprueba al guardar: si cambia desde
fuera de Serein, se bloquea el guardado y se pide volver a abrirlo.

## Para compilar e instalar

El Android SDK está instalado en `$HOME/Android/Sdk` y Flutter está configurado
para usarlo. Desde PyCharm se puede ejecutar `tool/build_android.sh`; el script
informa la ruta del APK al terminar. El APK se firma con una clave de depuración
y sirve para pruebas locales. La publicación en una tienda requiere configurar
una firma propia.

## Prueba manual en Android

1. Instala el APK de depuración cuando esté disponible o ejecuta la app desde
   PyCharm con un teléfono Android conectado.
2. Crea una bóveda ficticia y elige una carpeta local en el selector del
   sistema.
3. Añade una entrada y guarda; confirma que el archivo elegido cambia y se
   puede volver a abrir con la misma contraseña.
4. Abre una bóveda de prueba existente y comprueba que mantiene sus entradas.
5. Si el proveedor permite solo lectura, comprueba que Serein explica el fallo
   y ofrece reintentar cuando se recupere el acceso.
6. Prueba la navegación inferior, la creación de entradas y el bloqueo de la
   bóveda en una pantalla estrecha.

La detección y revisión de copias `.sync-conflict` está disponible por ahora
con archivos en carpetas visibles directamente para el sistema de archivos.
Android usa una copia privada del documento SAF y aún no explora conflictos
hermanos desde el proveedor; la integración completa de Syncthing en Android
queda pendiente de una fase posterior. Usa datos ficticios y no compartas el
archivo `.kdbx` ni contraseñas.
