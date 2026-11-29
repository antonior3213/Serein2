# Fase 5 — Huella, Android Keystore y capturas

En Android, Serein bloquea capturas de pantalla y oculta su contenido en la
vista de aplicaciones recientes. La protección se aplica a toda la ventana de
la app.

El desbloqueo con huella es opcional. Para activarlo, abre primero la bóveda,
toca el icono de huella, confirma la contraseña maestra y autoriza el registro
con la huella del sistema. La contraseña maestra y la ruta del archivo quedan
cifradas con AES-GCM en el espacio privado de Serein. La clave de cifrado está
en Android Keystore y exige una biometría fuerte cada vez que se usa.

La huella solo facilita volver a abrir la última bóveda seleccionada en este
teléfono. La contraseña maestra sigue siendo necesaria para activar o desactivar
la función y para recuperarse si Android deja de aceptar la huella. Si cambias
las huellas del teléfono o restableces su bloqueo, Android puede invalidar la
clave del Keystore: abre la bóveda con la contraseña maestra, desactiva el
acceso biométrico y configúralo otra vez. Al desinstalar Serein o borrar sus
datos, se elimina el acceso guardado; conserva siempre el archivo `.kdbx` y su
contraseña maestra.

La función usa el diálogo biométrico del sistema y no transmite datos por red.
El manifiesto no declara permiso de Internet. La huella no sustituye el cifrado
de la bóveda KDBX ni permite recuperar una contraseña maestra olvidada.

## Prueba manual en Android

Usa una bóveda de prueba con una contraseña inventada. No pruebes con tus
credenciales reales.

1. Abre la bóveda con la contraseña maestra.
2. Toca el icono de huella y vuelve a escribir la contraseña maestra.
3. Acepta el diálogo biométrico del sistema y comprueba que aparece el mensaje
   de activación.
4. Bloquea la bóveda. En la pantalla inicial, toca **Desbloquear con huella** y
   autentícate; confirma que aparecen las entradas de prueba.
5. Haz una captura de pantalla y abre la vista de aplicaciones recientes:
   el contenido de Serein debe quedar oculto.
6. Bloquea la bóveda, vuelve a abrirla con la contraseña maestra y desactiva la
   huella con el icono de la barra superior. Confirma que desaparece el botón de
   desbloqueo biométrico de la pantalla inicial.
7. Cancela el diálogo biométrico una vez y confirma que puedes volver a abrir la
   bóveda con la contraseña maestra.

La integración depende del hardware y del bloqueo seguro del teléfono. Solo se
aceptan biometrías fuertes compatibles con Android Keystore; si el dispositivo
no las ofrece, la app conserva el acceso normal con contraseña maestra.
