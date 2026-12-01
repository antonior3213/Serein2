# Fase 6 — Autocompletado en Android

Serein se registra como servicio de autocompletado del sistema Android 8.0 o
posterior. Para
activarlo, abre una bóveda, toca el icono de llave que está en la barra superior
y elige Serein en los ajustes del teléfono. Android requiere que el usuario
seleccione explícitamente su proveedor de autocompletado.

Cuando una app o una web presenta campos de usuario o contraseña, Android
muestra **Desbloquear Serein**. Al tocarlo, Serein abre la última bóveda usada y
pide la contraseña maestra o la huella si estaba activada. Después muestra
solo entradas cuyo dominio coincide exactamente con el de la página. Para una
app Android, añade a la entrada una etiqueta `app:nombre.del.paquete`; el valor
debe ser el nombre de paquete exacto de esa app. Para una web, la entrada debe
tener la URL del dominio correspondiente. Serein usa el dominio que comunica
el navegador predeterminado de Android. En las demás aplicaciones usa la
etiqueta de paquete. Si los campos anuncian dominios distintos, se omite el
formulario.

En un formulario con campo de contraseña puedes elegir **Generar contraseña
nueva**. La genera Serein localmente con el generador seguro existente. El
autocompletado no guarda automáticamente esa contraseña en la bóveda: después
de crear la cuenta, añade o actualiza la entrada en Serein.

Serein no copia las credenciales a preferencias compartidas ni las ofrece antes
de que se desbloquee la bóveda. La respuesta de Android contiene únicamente los
campos del formulario que el sistema detectó y la entrada que elegiste. El
servicio reconoce campos estándar de usuario, email y contraseña. Algunas apps
usan campos personalizados que Android no identifica; esas pantallas pueden no
mostrar Serein.

## Prueba manual

Usa una bóveda y una cuenta de prueba, nunca tus credenciales reales.

1. Abre la bóveda en Android y activa el autocompletado con el botón de llave.
2. En una entrada de prueba, guarda la URL exacta de una web de pruebas que
   tenga un formulario de inicio de sesión.
3. Abre esa web en el navegador, toca el campo de usuario y elige
   **Desbloquear Serein**.
4. Desbloquea con la contraseña maestra o huella. Comprueba que solo aparece la
   entrada asociada al dominio y tócala para completar.
5. Repite en una app de prueba después de añadir a su entrada una etiqueta
   `app:paquete.exacto.de.la.app`.
6. En un formulario de alta, toca el campo de contraseña y comprueba que puedes
   insertar una contraseña nueva generada. Guárdala luego manualmente en la
   bóveda.
7. Prueba en una app o web con otro dominio/paquete y confirma que la entrada
   anterior no aparece.
8. Cambia temporalmente el proveedor de autocompletado de Android al anterior y
   confirma que Serein deja de ofrecerse.

La compatibilidad depende de que cada app y navegador exponga correctamente
sus campos al servicio Android. La generación está disponible solo cuando se
detecta un campo de contraseña. Usa datos inventados mientras validas esta
función.
