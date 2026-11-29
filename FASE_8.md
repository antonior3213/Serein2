# Fase 8 — Personalización en Linux y Android

En la pantalla inicial y dentro de la bóveda encontrarás el botón de paleta
**Personalización**. Puedes elegir el modo del sistema, claro u oscuro; seis
paletas; una fuente sans serif, serif o monoespaciada; y botones suaves,
redondeados o rectos. La vista previa cambia al momento y **Restaurar inicial**
vuelve a los ajustes originales.

En Android las preferencias quedan en el espacio privado de Serein. En Linux se
guardan en `~/.config/serein/customization.json` o en la carpeta indicada por
`XDG_CONFIG_HOME`. No guardan datos de la bóveda. Los ajustes se conservan al
cerrar y volver a abrir la app.

## Corrección del botón junto al candado

El icono de llave a la izquierda del candado abre la selección del proveedor de
autocompletado de Android cuando Serein aún no está seleccionado. Al volver de
los ajustes, la app comprueba el resultado y muestra si Serein quedó activado.
El icono indica el estado y explica si el teléfono no admite el servicio. Si
Serein ya está seleccionado, tocarlo confirma ese estado.

## Prueba manual

1. Abre **Personalización** desde la pantalla inicial antes de abrir una
   bóveda, y cambia modo, paleta, fuente y forma de botones.
2. Comprueba en la vista previa que los cambios se aplican inmediatamente.
3. Abre una bóveda de prueba y confirma que la paleta y la forma también se
   aplican dentro de la app.
4. Cierra y vuelve a abrir Serein. Los ajustes elegidos deben seguir activos.
5. Pulsa **Restaurar inicial** y confirma que vuelve el aspecto original.
6. En Android, toca la llave a la izquierda del candado. Si el autocompletado
   no está configurado, Android debe abrir la selección del proveedor; elige
   Serein y vuelve a la app. El icono debe indicar que quedó activado.
7. Vuelve a tocar la llave. Debe confirmar que Serein ya está seleccionado sin
   abrir una pantalla vacía. Si Android bloquea el servicio, la app debe decir
   que no está disponible.

Prueba con datos ficticios. La pantalla de proveedor de autocompletado depende
de Android; la app solo solicita abrirla y verifica el estado al regresar.
