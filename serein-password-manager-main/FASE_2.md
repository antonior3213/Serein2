# Fase 2 — generador, portapapeles y bloqueo

La app ahora propone una contraseña aleatoria al crear una entrada y permite
generar otra con longitud de 8 a 64 caracteres y clases configurables. También
puede crear frases aleatorias de 6 a 10 palabras usando una lista incorporada
en el programa. El generador utiliza el generador aleatorio seguro del sistema;
el cálculo de fortaleza es una estimación basada en el espacio de búsqueda.

Los botones de copia limpian el portapapeles a los 30 segundos si el contenido
sigue siendo el que copió Serein. Si el usuario o el sistema lo cambia antes,
Serein no borra ese contenido nuevo. La bóveda se bloquea tras cinco minutos
sin teclado o ratón y cuando la app pasa a segundo plano o se oculta. Los
sistemas operativos pueden limitar la limpieza del portapapeles mientras una
app móvil está en segundo plano.

## Plataformas y compilación

El mismo proyecto Flutter incluye Linux, Android y macOS. Desde Linux se puede
crear el paquete de Linux con `tool/build_linux.sh`. Para Android se necesita
instalar Android SDK (API/build tools compatibles con Flutter) y aceptar sus
licencias desde el equipo de desarrollo; luego se puede generar un APK con
`tool/build_android.sh`. macOS solo se compila en un Mac con Xcode mediante
`tool/build_macos.sh`. El APK generado permite instalación local; para publicar
en una tienda habrá que configurar una clave de firma propia.

La compilación Linux de esta fase se verificó aquí. El selector Android se
añadió en la Fase 4. En este equipo no hay SDK Android y no se dispone de
macOS/Xcode, por lo que esos dos paquetes aún no se pueden construir aquí. Los
iconos que traen las plantillas son provisionales; el icono final se integrará
cuando el usuario lo facilite.

## Prueba manual sugerida

1. Crea una entrada ficticia y comprueba que ya aparece una contraseña sugerida.
2. Abre el generador, cambia longitud y tipos, genera varias veces y comprueba
   que las opciones marcadas aparecen en cada resultado.
3. Genera una frase de seis palabras y copia una contraseña de prueba.
4. Comprueba que el portapapeles se limpia tras 30 segundos y que no se borra
   si copias otro texto antes de que venza el plazo.
5. Deja la bóveda sin usar cinco minutos y comprueba que vuelve a la pantalla
   bloqueada; prueba también minimizar/cambiar a otra app.
6. Crea una entrada, guarda, cierra y vuelve a abrir la bóveda para confirmar
   que la contraseña permanece guardada.

Usa datos ficticios. No pegues contraseñas reales ni archivos `.kdbx` en el
chat; comparte solo el paso y el mensaje de error si algo falla.
