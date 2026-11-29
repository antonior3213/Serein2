# Sincronizar Serein entre PC y móvil (sin internet en Serein)

Serein no tiene permiso de red y no lo tendrá: Android exige el permiso
`INTERNET` incluso para hablar con otro dispositivo de tu red local, así que una
sincronización integrada rompería la regla de "nunca internet". La solución es
dejar la red a **Syncthing**, una app aparte que copia el archivo cifrado `.kdbx`
entre tus dispositivos, de forma directa y sin servidores.

## En el PC (Fedora)

```bash
sudo dnf install -y syncthing
systemctl --user enable --now syncthing
```

Abre `http://127.0.0.1:8384` (es la interfaz de Syncthing, no de Serein). Crea una
carpeta, por ejemplo `~/Serein-boveda`, y guarda dentro tu bóveda `.kdbx`.

## En el móvil

1. Instala **Syncthing-Fork** desde F-Droid.
2. En ambos dispositivos, pulsa *Añadir dispositivo* y escanea o copia el ID del otro.
3. Comparte la carpeta `Serein-boveda` desde el PC y acéptala en el móvil.

## Imprescindible

- Crea en la carpeta sincronizada, en cada dispositivo, un archivo `.stignore`
  con esta línea, para no replicar las copias de seguridad:

  ```
  *.backup-*
  ```

- En Serein, en el PC y en el móvil, usa **Abrir una bóveda** y elige el mismo
  `.kdbx` dentro de esa carpeta.
- Espera a que Syncthing termine antes de abrir la bóveda, y no la edites en los
  dos dispositivos a la vez. Si hay conflicto, Serein avisa y permite fusionar.
- Prueba primero con una bóveda de datos inventados.
