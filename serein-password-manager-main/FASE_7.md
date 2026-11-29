# Fase 7 — Extensión de navegador y Native Messaging

Esta fase añade una extensión para Chrome/Chromium y Firefox en Linux. No
instala un servidor local: el navegador inicia el conector de Serein y ambos
procesos intercambian mensajes por entrada/salida estándar. La extensión no
solicita permisos de red ni acceso permanente a todos los sitios. Solo actúa
cuando pulsas su botón y comprueba la pestaña activa.

Serein abre una ventana separada, pide que selecciones el archivo `.kdbx` y
solicita la contraseña maestra. Después muestra únicamente las entradas cuya
URL coincide exactamente con el dominio de la página. Al elegir una entrada,
el conector devuelve esos campos al navegador y cierra la ventana de solicitud.
El valor generado para un registro no se guarda automáticamente; guárdalo luego
en la bóveda.

## Compilar e instalar en Linux

1. Desde la carpeta del proyecto, ejecuta `tool/build_linux.sh`. Debe aparecer
   el paquete en `build/linux/x64/release/bundle`.
2. En Chrome o Chromium, abre `chrome://extensions`, activa **Modo de
   desarrollador** y elige **Cargar descomprimida**. Selecciona la carpeta
   `browser_extension` del proyecto.
3. Copia el ID de la extensión que aparece en esa página.
4. En el terminal de PyCharm, registra el conector; sustituye `ID` por el valor
   copiado:

   ```bash
   tool/install_native_messaging.sh chrome ID
   ```

   Para Chromium usa `tool/install_native_messaging.sh chromium ID`.
5. Reinicia el navegador.

Para Firefox, crea una copia de la carpeta de extensión, usa en ella el
manifiesto Firefox y cárgala temporalmente desde `about:debugging`:

```bash
cp -r browser_extension /tmp/serein-firefox
cp /tmp/serein-firefox/manifest.firefox.json /tmp/serein-firefox/manifest.json
tool/install_native_messaging.sh firefox
```

En Firefox, abre `about:debugging#/runtime/this-firefox`, pulsa **Cargar
complemento temporal** y elige `/tmp/serein-firefox/manifest.json`. Firefox
elimina complementos temporales al cerrar el navegador; vuelve a cargarlo al
reiniciarlo.

El conector apunta al ejecutable dentro de `build/linux/x64/release/bundle` y
al proyecto en su ubicación actual. Si mueves la carpeta del proyecto,
recompila y vuelve a ejecutar el instalador. La integración de escritorio de
esta fase se preparó para Linux; macOS aún necesita su empaquetado y registro
propios de Native Messaging.

## Prueba manual

Usa una página y una bóveda de prueba, nunca tus credenciales reales.

1. En una entrada ficticia, guarda una URL de una página que tenga un formulario
   de inicio de sesión.
2. En esa página, enfoca el campo de usuario o contraseña y pulsa el icono de
   Serein en el navegador.
3. Pulsa **Elegir credencial**. Se abrirá Serein; selecciona la bóveda de
   prueba, escribe la contraseña maestra y elige la entrada de ese dominio.
4. Confirma que solo se rellenan los campos detectados en la página.
5. Repite en otro dominio y confirma que la entrada anterior no aparece.
6. En un formulario de alta, pulsa el icono y elige **Generar contraseña
   nueva**; confirma que se rellena el campo de contraseña y luego guárdala
   manualmente en la bóveda.
7. Cierra la ventana de Serein o cancela la selección y confirma que la página
   no recibe ningún valor.

La extensión puede no detectar campos dentro de iframes, campos ocultos o
formularios personalizados. Solo lee el dominio y los tipos/cantidad de campos;
no lee el texto que ya estaba escrito en ellos. Las credenciales solo se envían
después de desbloquear la bóveda y elegir una entrada.
